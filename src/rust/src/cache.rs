//! A small bounded cache with two-generation ("retain-half") eviction.
//!
//! An LRU approximation that never drops the entire working set at once — unlike
//! a bare `clear()` at capacity, which collapses the hit rate the moment the key
//! space exceeds the cap. Lookups check the *hot* generation, then the *cold*
//! one, promoting a cold hit back to hot. When hot fills to `cap`, it ages to
//! cold and the previous cold is dropped, so at most ~`2*cap` entries stay
//! resident and any working set that fits in `cap` keeps a ~100% hit rate.
//!
//! A cache of large values (page-sized pixmaps, font files) also bounds the
//! bytes a generation holds ([`TwoGenCache::with_budget`]): a count alone lets
//! 32 entries of a 4000 x 3000 page hold 1.5 GB per generation, per thread.
//!
//! A key is never resident in both generations at once: `insert` drops any
//! cold copy of the key it stores, including one left by the ageing a re-insert
//! of a hot key triggers.

use std::collections::HashMap;
use std::hash::Hash;

pub struct TwoGenCache<K, V> {
    hot: HashMap<K, V>,
    cold: HashMap<K, V>,
    cap: usize,
    /// Most bytes the hot generation holds before it ages (`usize::MAX`: no
    /// byte bound), as `weigh` measures an entry.
    budget: usize,
    hot_bytes: usize,
    weigh: fn(&V) -> usize,
}

impl<K: Eq + Hash + Clone, V: Clone> TwoGenCache<K, V> {
    pub fn new(cap: usize) -> Self {
        Self::with_budget(cap, usize::MAX, |_| 0)
    }

    /// A cache whose hot generation ages at `cap` entries or `budget` bytes,
    /// whichever comes first, so at most about `2 * budget` bytes stay
    /// resident. An entry larger than `budget` is still cached; the next insert
    /// ages it.
    pub fn with_budget(cap: usize, budget: usize, weigh: fn(&V) -> usize) -> Self {
        TwoGenCache {
            hot: HashMap::new(),
            cold: HashMap::new(),
            cap: cap.max(1),
            budget,
            hot_bytes: 0,
            weigh,
        }
    }

    /// Look up `k`, promoting a cold hit into the hot generation. Returns a clone
    /// of the value, so a large value is stored behind an `Rc` and a hit
    /// shares it rather than copying it.
    pub fn get(&mut self, k: &K) -> Option<V> {
        if let Some(v) = self.hot.get(k) {
            return Some(v.clone());
        }
        if let Some(v) = self.cold.remove(k) {
            self.insert(k.clone(), v.clone());
            return Some(v);
        }
        None
    }

    pub fn insert(&mut self, k: K, v: V) {
        let w = (self.weigh)(&v);
        let full = self.hot.len() >= self.cap
            || (!self.hot.is_empty() && self.hot_bytes.saturating_add(w) > self.budget);
        if full {
            // Age the hot generation; the previous cold is dropped here.
            self.cold = std::mem::take(&mut self.hot);
            self.hot_bytes = 0;
        }
        // A re-inserted hot key is in cold after the ageing above; the stale
        // copy would count towards `len` and hold its bytes until the next one.
        self.cold.remove(&k);
        if let Some(old) = self.hot.insert(k, v) {
            self.hot_bytes -= (self.weigh)(&old);
        }
        self.hot_bytes += w;
    }

    pub fn clear(&mut self) {
        self.hot.clear();
        self.cold.clear();
        self.hot_bytes = 0;
    }

    pub fn len(&self) -> usize {
        self.hot.len() + self.cold.len()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_byte_budget_ages_the_hot_generation_before_the_count_cap() {
        let mut c: TwoGenCache<u32, Vec<u8>> = TwoGenCache::with_budget(100, 10, |v| v.len());
        for k in 0..3 {
            c.insert(k, vec![0; 4]);
        }
        // 4 + 4 fit the budget of 10, a third entry ages them: 1 hot, 2 cold.
        assert_eq!(c.len(), 3);
        c.insert(3, vec![0; 4]);
        c.insert(4, vec![0; 4]);
        // The second ageing drops the first cold generation.
        assert_eq!(c.len(), 3);
        assert!(c.get(&0).is_none());
        assert!(c.get(&4).is_some());
    }

    #[test]
    fn an_entry_over_the_budget_is_cached_until_the_next_insert() {
        let mut c: TwoGenCache<u32, Vec<u8>> = TwoGenCache::with_budget(100, 10, |v| v.len());
        c.insert(0, vec![0; 50]);
        assert!(c.get(&0).is_some());
        c.insert(1, vec![0; 1]);
        c.insert(2, vec![0; 50]);
        assert!(c.get(&0).is_none());
    }

    #[test]
    fn the_count_cap_still_applies_without_a_budget() {
        let mut c: TwoGenCache<u32, u32> = TwoGenCache::new(2);
        for k in 0..5 {
            c.insert(k, k);
        }
        assert!(c.len() <= 4);
        assert!(c.get(&0).is_none());
    }

    #[test]
    fn re_inserting_a_key_while_hot_is_full_keeps_one_copy() {
        let mut c: TwoGenCache<u32, u32> = TwoGenCache::new(2);
        c.insert(0, 0);
        c.insert(1, 1);
        // Hot is full: this ages it, and the old value of 0 moves to cold.
        c.insert(0, 10);
        assert_eq!(c.len(), 2, "0 in hot, 1 in cold, no stale 0");
        assert_eq!(c.get(&0), Some(10));
        assert_eq!(c.get(&1), Some(1));
    }

    #[test]
    fn a_cold_hit_moves_to_hot_and_leaves_cold() {
        let mut c: TwoGenCache<u32, u32> = TwoGenCache::new(2);
        c.insert(0, 0);
        c.insert(1, 1);
        c.insert(2, 2); // ages {0, 1} to cold
        assert_eq!(c.get(&0), Some(0));
        assert_eq!(c.len(), 3);
    }

    #[test]
    fn a_hit_on_a_shared_value_shares_it_instead_of_copying() {
        use std::rc::Rc;
        let mut c: TwoGenCache<u32, Rc<Vec<u8>>> =
            TwoGenCache::with_budget(2, usize::MAX, |v| v.len());
        let layer = Rc::new(vec![7u8; 1024]);
        c.insert(0, layer.clone());
        assert!(Rc::ptr_eq(&c.get(&0).unwrap(), &layer));
        // Two more inserts age {0, 1} to cold; a cold hit is promoted
        // without a copy too.
        c.insert(1, Rc::new(Vec::new()));
        c.insert(2, Rc::new(Vec::new()));
        assert!(Rc::ptr_eq(&c.get(&0).unwrap(), &layer));
    }
}
