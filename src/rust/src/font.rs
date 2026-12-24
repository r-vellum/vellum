//! Glyph outline rasterization.
//!
//! Shaping and font resolution happen on the R side (via `textshaping` /
//! `systemfonts`), so the backend receives, per glyph: a font file + face
//! index, a glyph id, a pixel size, and a position. This module loads the font
//! with `skrifa` (the FreeType-equivalent), extracts the glyph outline at the
//! requested size, and returns it as a tiny-skia path in glyph-local pixels
//! (y-up, origin at the glyph's baseline pen position).

use std::cell::RefCell;
use std::path::Path;
use std::rc::Rc;

use crate::cache::TwoGenCache;

use skrifa::instance::{LocationRef, Size};
use skrifa::outline::{DrawSettings, OutlinePen};
use skrifa::{FontRef, GlyphId, MetadataProvider};
use tiny_skia::{FillRule, Paint, PathBuilder, Pixmap, Transform};

/// Sub-pixel phase counts for the glyph-bitmap (sprite) cache: a sprite is cached
/// per quantised sub-pixel pen offset, so worst-case placement error is
/// `1/(2*PHASE)` px per axis (≈ 1/16 px here → ≈ 16/255 coverage at a glyph
/// edge). MUST match the fast-path phase computation in `render/raster.rs`.
pub const PHASE_X: u32 = 8;
pub const PHASE_Y: u32 = 8;

/// A rasterised glyph coverage bitmap (colour baked in), plus the integer offset
/// `(dx, dy)` from the pen's integer cell to the sprite's top-left pixel.
pub struct GlyphSprite {
    pub pixmap: Pixmap,
    pub dx: i32,
    pub dy: i32,
}

/// Caches font file bytes, extracted glyph outlines, and rasterised glyph
/// sprites. Outlines are keyed by `(path, face, glyph, size-bits)`; sprites also
/// by `(colour, phase_x, phase_y)` (see `GlyphSprite`). A repeated glyph — within
/// a render and, via the persistent cache below, across renders — is extracted
/// and rasterised once. Each cache uses two-generation eviction (see `cache.rs`)
/// so exceeding a cap ages half the entries instead of wiping everything.
/// A glyph sprite's cache key: font path, face index, glyph id, size bits,
/// packed colour and sub-pixel phase, as `FontCache::glyph_sprite` builds it.
type SpriteKey = (String, u32, u32, u32, u32, u8, u8);

pub struct FontCache {
    files: TwoGenCache<String, Option<Rc<Vec<u8>>>>,
    // `Rc<Path>` so a repeated glyph (the outline-fill fallback runs once per glyph
    // *instance*) bumps a refcount instead of deep-copying the path's two Vecs.
    outlines: TwoGenCache<(String, u32, u32, u32), Option<Rc<tiny_skia::Path>>>,
    sprites: TwoGenCache<SpriteKey, Option<Rc<GlyphSprite>>>,
    /// The glyphs each face maps white-space characters to.
    spaces: TwoGenCache<(String, u32), Rc<Vec<u32>>>,
    sprite_hits: i64,
    sprite_misses: i64,
}

/// Per-generation caps. Font bytes: few distinct files, but bound it so a
/// long session opening many fonts can't grow it without limit. Outlines are
/// immutable; sprites carry a colour + phase axis on top of the glyph alphabet,
/// so their key space is larger.
const FILES_CAP: usize = 128;
const OUTLINE_CAP: usize = 20_000;
const SPRITE_CAP: usize = 16_384;
const SPACES_CAP: usize = 128;
/// Never cache an absurdly large sprite (defensive; the R/size gate already keeps
/// sprited glyphs small). A glyph this big falls back to the outline-fill path.
const SPRITE_MAX_DIM: i64 = 512;
/// Per-generation byte budgets. A sprite is up to `SPRITE_MAX_DIM` squared RGBA,
/// so 16,384 of them could reach gigabytes; a font file can be tens of MB.
const SPRITE_BUDGET: usize = 32 << 20;
const FILES_BUDGET: usize = 256 << 20;

impl Default for FontCache {
    fn default() -> Self {
        FontCache {
            files: TwoGenCache::with_budget(FILES_CAP, FILES_BUDGET, |f| {
                f.as_ref().map_or(0, |b| b.len())
            }),
            outlines: TwoGenCache::new(OUTLINE_CAP),
            sprites: TwoGenCache::with_budget(SPRITE_CAP, SPRITE_BUDGET, |s| {
                s.as_ref().map_or(0, |s| s.pixmap.data().len())
            }),
            spaces: TwoGenCache::new(SPACES_CAP),
            sprite_hits: 0,
            sprite_misses: 0,
        }
    }
}

impl FontCache {
    fn bytes(&mut self, path: &str) -> Option<Rc<Vec<u8>>> {
        let key = path.to_string();
        if let Some(cached) = self.files.get(&key) {
            return cached; // cached success, or a cached read failure (`None`)
        }
        // Not cached: read once. A failure is cached too (a comment below notes
        // the staleness trade-off); realistically fonts don't appear mid-session.
        let bytes = std::fs::read(Path::new(path)).ok().map(Rc::new);
        self.files.insert(key, bytes.clone());
        bytes
    }

    /// Outline of `glyph_id` in `font_path`/`face_index`, scaled to `size_px`
    /// (pixels per em). Coordinates are y-up with the origin at the baseline
    /// pen position; the caller places and flips them. Memoised.
    pub fn glyph_outline(
        &mut self,
        font_path: &str,
        face_index: u32,
        glyph_id: u32,
        size_px: f32,
    ) -> Option<Rc<tiny_skia::Path>> {
        let key = (
            font_path.to_string(),
            face_index,
            glyph_id,
            size_px.to_bits(),
        );
        if let Some(o) = self.outlines.get(&key) {
            return o;
        }
        // A negative result (`None`: unreadable font, missing glyph, or a
        // whitespace glyph with no outline) is cached like any other. Whitespace
        // is the common, intended case; a transient read failure staying `None`
        // until `clear_glyph_cache` is an accepted trade-off (fonts don't appear
        // mid-session in practice).
        let out = self
            .extract(font_path, face_index, glyph_id, size_px)
            .map(Rc::new);
        self.outlines.insert(key, out.clone());
        out
    }

    fn extract(
        &mut self,
        font_path: &str,
        face_index: u32,
        glyph_id: u32,
        size_px: f32,
    ) -> Option<tiny_skia::Path> {
        let bytes = self.bytes(font_path)?;
        let font = FontRef::from_index(bytes.as_slice(), face_index).ok()?;
        let outlines = font.outline_glyphs();
        let glyph = outlines.get(GlyphId::new(glyph_id))?;

        let mut pen = PathPen::default();
        let settings = DrawSettings::unhinted(Size::new(size_px), LocationRef::default());
        glyph.draw(settings, &mut pen).ok()?;
        pen.builder.finish()
    }

    /// A rasterised sprite for `glyph_id` at `size_px`, colour `color`, and
    /// sub-pixel phase `(phase_x/PHASE_X, phase_y/PHASE_Y)`. Memoised; `None` for
    /// a whitespace glyph (no outline) or an out-of-range sprite size (caller
    /// falls back to filling the outline). See [`GlyphSprite`].
    // The parameters are the parts of the sprite cache key.
    #[allow(clippy::too_many_arguments)]
    pub fn glyph_sprite(
        &mut self,
        font_path: &str,
        face_index: u32,
        glyph_id: u32,
        size_px: f32,
        color: [u8; 4],
        phase_x: u8,
        phase_y: u8,
    ) -> Option<Rc<GlyphSprite>> {
        let key = (
            font_path.to_string(),
            face_index,
            glyph_id,
            size_px.to_bits(),
            u32::from_be_bytes(color),
            phase_x,
            phase_y,
        );
        if let Some(s) = self.sprites.get(&key) {
            self.sprite_hits += 1;
            return s;
        }
        self.sprite_misses += 1;
        let sprite = self
            .build_sprite(
                font_path, face_index, glyph_id, size_px, color, phase_x, phase_y,
            )
            .map(Rc::new);
        self.sprites.insert(key, sprite.clone());
        sprite
    }

    // The parameters are the parts of the sprite cache key.
    #[allow(clippy::too_many_arguments)]
    fn build_sprite(
        &mut self,
        font_path: &str,
        face_index: u32,
        glyph_id: u32,
        size_px: f32,
        color: [u8; 4],
        phase_x: u8,
        phase_y: u8,
    ) -> Option<GlyphSprite> {
        let outline = self.glyph_outline(font_path, face_index, glyph_id, size_px)?;
        let b = outline.bounds();
        // Sub-pixel pen offset within the integer cell; baked into the sprite.
        let fx = phase_x as f32 / PHASE_X as f32;
        let fy = phase_y as f32 / PHASE_Y as f32;
        // Outline is glyph-local y-up (baseline origin). Device (y-down) mapping,
        // pen at (fx, fy): (lx, ly) -> (fx + lx, fy - ly). tiny-skia `bounds()`
        // has top() = min y (descender) and bottom() = max y (ascender), so the
        // device-top is `fy - bottom()` and device-bottom is `fy - top()`.
        let pad = 1.0f32; // >=1px AA fringe on every side, integer via floor/ceil
        let sminx = (fx + b.left() - pad).floor();
        let sminy = (fy - b.bottom() - pad).floor();
        let smaxx = (fx + b.right() + pad).ceil();
        let smaxy = (fy - b.top() + pad).ceil();
        let w = (smaxx - sminx) as i64;
        let h = (smaxy - sminy) as i64;
        if w <= 0 || h <= 0 || w > SPRITE_MAX_DIM || h > SPRITE_MAX_DIM {
            return None;
        }
        let mut pm = Pixmap::new(w as u32, h as u32)?;
        let mut paint = Paint::default();
        paint.set_color(tiny_skia::Color::from_rgba8(
            color[0], color[1], color[2], color[3],
        ));
        paint.anti_alias = true;
        // glyph-local (lx, ly) -> sprite pixel (lx + fx - sminx, -ly + fy - sminy).
        let t = Transform::from_row(1.0, 0.0, 0.0, -1.0, fx - sminx, fy - sminy);
        pm.fill_path(outline.as_ref(), &paint, FillRule::Winding, t, None);
        Some(GlyphSprite {
            pixmap: pm,
            dx: sminx as i32,
            dy: sminy as i32,
        })
    }

    /// The family name a font file declares (typographic family when present,
    /// else the legacy family), for backends that name fonts rather than embed
    /// glyphs. `None` when the file cannot be read or carries no name.
    pub fn family_name(&mut self, font_path: &str, face_index: u32) -> Option<String> {
        use skrifa::string::StringId;
        let bytes = self.bytes(font_path)?;
        let font = FontRef::from_index(bytes.as_slice(), face_index).ok()?;
        [StringId::TYPOGRAPHIC_FAMILY_NAME, StringId::FAMILY_NAME]
            .into_iter()
            .filter_map(|id| font.localized_strings(id).english_or_first())
            .map(|s| s.to_string())
            .find(|s| !s.trim().is_empty())
    }

    /// The CSS generic family a face belongs to (`"serif"`, `"sans-serif"`
    /// or `"monospace"`), from what the file says of itself: a fixed pitch
    /// (`post`, or an `i` as wide as a `W`), then its PANOSE classification,
    /// then its IBM font class (both in `OS/2`). `None` when the file says nothing either way, as
    /// many recent fonts leave both classifications empty.
    pub fn generic_family(&mut self, font_path: &str, face_index: u32) -> Option<&'static str> {
        use skrifa::raw::TableProvider;
        let bytes = self.bytes(font_path)?;
        let font = FontRef::from_index(bytes.as_slice(), face_index).ok()?;
        if font.post().is_ok_and(|p| p.is_fixed_pitch() != 0) {
            return Some("monospace");
        }
        // Not every monospaced font sets the flag (Monaco does not): an `i`
        // as wide as a `W` says so too.
        let cmap = font.charmap();
        let metrics = font.glyph_metrics(Size::unscaled(), LocationRef::default());
        let advance = |c| cmap.map(c).and_then(|g| metrics.advance_width(g));
        if let (Some(i), Some(w)) = (advance('i'), advance('W')) {
            if i > 0.0 && i == w {
                return Some("monospace");
            }
        }
        let os2 = font.os2().ok()?;
        let panose = os2.panose_10();
        // Family kind 2 is Latin text; its proportion 9 is monospaced, and its
        // serif styles 2-10 have serifs, 11-15 (sans, flared, rounded) none.
        if panose.len() == 10 && panose[0] == 2 {
            if panose[3] == 9 {
                return Some("monospace");
            }
            match panose[1] {
                2..=10 => return Some("serif"),
                11..=15 => return Some("sans-serif"),
                _ => {}
            }
        }
        // IBM classes 1-5 and 7 are serif designs, 8 sans serif.
        match os2.s_family_class() >> 8 {
            1..=5 | 7 => Some("serif"),
            8 => Some("sans-serif"),
            _ => None,
        }
    }

    /// The face's line box at `size` (points, shaped at 72 dpi), as its
    /// height above and below the baseline: the hhea ascender and descent
    /// scaled to the size, each rounded to 1/64 as FreeType's 26.6 metrics
    /// are, which is how textshaping measures a line's height. `None` when
    /// unreadable.
    pub fn line_extent(
        &mut self,
        font_path: &str,
        face_index: u32,
        size: f64,
    ) -> Option<(f64, f64)> {
        use skrifa::raw::TableProvider;
        let bytes = self.bytes(font_path)?;
        let font = FontRef::from_index(bytes.as_slice(), face_index).ok()?;
        let upem = font.head().ok()?.units_per_em() as f64;
        let hhea = font.hhea().ok()?;
        let px64 = |u: i16| (u as f64 * size * 64.0 / upem).round();
        let (a, d) = (
            px64(hhea.ascender().to_i16()) / 64.0,
            -px64(hhea.descender().to_i16()) / 64.0,
        );
        (upem > 0.0 && a + d > 0.0).then_some((a, d))
    }

    /// A glyph's advance width at `size_px`, from the font's horizontal
    /// metrics (no hinting): how far the pen moves past it. `None` when the
    /// file or glyph cannot be read.
    pub fn glyph_advance(
        &mut self,
        font_path: &str,
        face_index: u32,
        glyph_id: u32,
        size_px: f32,
    ) -> Option<f64> {
        let bytes = self.bytes(font_path)?;
        let font = FontRef::from_index(bytes.as_slice(), face_index).ok()?;
        let metrics = font.glyph_metrics(Size::new(size_px), LocationRef::default());
        metrics
            .advance_width(GlyphId::new(glyph_id))
            .map(f64::from)
            .filter(|a| a.is_finite())
    }

    /// Whether a glyph is the one the font maps a white-space character to
    /// (space, no-break space, tab, the ideographic space and the fixed-width
    /// spaces of U+2000-U+200A). `false` when the file cannot be read.
    pub fn is_space_glyph(&mut self, font_path: &str, face_index: u32, glyph_id: u32) -> bool {
        let key = (font_path.to_string(), face_index);
        let spaces = match self.spaces.get(&key) {
            Some(s) => s,
            None => {
                let s = Rc::new(self.space_glyphs(font_path, face_index));
                self.spaces.insert(key, s.clone());
                s
            }
        };
        spaces.contains(&glyph_id)
    }

    /// The glyphs a face maps white-space characters to (see
    /// [`FontCache::is_space_glyph`]); empty when the file cannot be read.
    fn space_glyphs(&mut self, font_path: &str, face_index: u32) -> Vec<u32> {
        let Some(bytes) = self.bytes(font_path) else {
            return Vec::new();
        };
        let Ok(font) = FontRef::from_index(bytes.as_slice(), face_index) else {
            return Vec::new();
        };
        let cmap = font.charmap();
        [' ', '\t', '\u{a0}', '\u{3000}']
            .into_iter()
            .chain('\u{2000}'..='\u{200a}')
            .filter_map(|c| cmap.map(c).map(|g| g.to_u32()))
            .collect()
    }

    fn sprite_stats(&self) -> (i64, i64, i64) {
        (
            self.sprite_hits,
            self.sprite_misses,
            self.sprites.len() as i64,
        )
    }
}

thread_local! {
    /// Process-persistent glyph cache: font bytes + extracted outlines survive
    /// across renders, so repeated and same-size re-renders reuse the work.
    static GLYPH_CACHE: RefCell<FontCache> = RefCell::new(FontCache::default());
}

/// Glyph outline via the persistent cache. See [`FontCache::glyph_outline`].
pub fn glyph_outline_cached(
    font_path: &str,
    face_index: u32,
    glyph_id: u32,
    size_px: f32,
) -> Option<Rc<tiny_skia::Path>> {
    GLYPH_CACHE.with(|c| {
        c.borrow_mut()
            .glyph_outline(font_path, face_index, glyph_id, size_px)
    })
}

/// Family name via the persistent cache. See [`FontCache::family_name`].
pub fn font_family_name(font_path: &str, face_index: u32) -> Option<String> {
    GLYPH_CACHE.with(|c| c.borrow_mut().family_name(font_path, face_index))
}

/// Generic family via the persistent cache. See [`FontCache::generic_family`].
pub fn font_generic_family(font_path: &str, face_index: u32) -> Option<&'static str> {
    GLYPH_CACHE.with(|c| c.borrow_mut().generic_family(font_path, face_index))
}

/// Glyph advance via the persistent cache. See [`FontCache::glyph_advance`].
pub fn glyph_advance_cached(
    font_path: &str,
    face_index: u32,
    glyph_id: u32,
    size_px: f32,
) -> Option<f64> {
    GLYPH_CACHE.with(|c| {
        c.borrow_mut()
            .glyph_advance(font_path, face_index, glyph_id, size_px)
    })
}

/// White-space test via the persistent cache. See [`FontCache::is_space_glyph`].
pub fn is_space_glyph_cached(font_path: &str, face_index: u32, glyph_id: u32) -> bool {
    GLYPH_CACHE.with(|c| {
        c.borrow_mut()
            .is_space_glyph(font_path, face_index, glyph_id)
    })
}

/// Line box extent via the persistent cache. See [`FontCache::line_extent`].
pub fn font_line_extent(font_path: &str, face_index: u32, size: f64) -> Option<(f64, f64)> {
    GLYPH_CACHE.with(|c| c.borrow_mut().line_extent(font_path, face_index, size))
}

/// Glyph sprite via the persistent cache. See [`FontCache::glyph_sprite`].
#[allow(clippy::too_many_arguments)]
pub fn glyph_sprite_cached(
    font_path: &str,
    face_index: u32,
    glyph_id: u32,
    size_px: f32,
    color: [u8; 4],
    phase_x: u8,
    phase_y: u8,
) -> Option<Rc<GlyphSprite>> {
    GLYPH_CACHE.with(|c| {
        c.borrow_mut().glyph_sprite(
            font_path, face_index, glyph_id, size_px, color, phase_x, phase_y,
        )
    })
}

/// `(hits, misses, resident)` for the glyph sprite cache (tests/diagnostics).
pub fn glyph_sprite_stats() -> (i64, i64, i64) {
    GLYPH_CACHE.with(|c| c.borrow().sprite_stats())
}

/// Empty the persistent glyph cache (font bytes + outlines + sprites).
pub fn clear_glyph_cache() {
    GLYPH_CACHE.with(|c| {
        let mut b = c.borrow_mut();
        b.files.clear();
        b.outlines.clear();
        b.sprites.clear();
        b.spaces.clear();
        b.sprite_hits = 0;
        b.sprite_misses = 0;
    });
}

#[derive(Default)]
struct PathPen {
    builder: PathBuilder,
}

impl OutlinePen for PathPen {
    fn move_to(&mut self, x: f32, y: f32) {
        self.builder.move_to(x, y);
    }
    fn line_to(&mut self, x: f32, y: f32) {
        self.builder.line_to(x, y);
    }
    fn quad_to(&mut self, cx: f32, cy: f32, x: f32, y: f32) {
        self.builder.quad_to(cx, cy, x, y);
    }
    fn curve_to(&mut self, c0x: f32, c0y: f32, c1x: f32, c1y: f32, x: f32, y: f32) {
        self.builder.cubic_to(c0x, c0y, c1x, c1y, x, y);
    }
    fn close(&mut self) {
        self.builder.close();
    }
}
