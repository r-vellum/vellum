//! The direction a line of text is set in, by the Unicode bidi rule the
//! shaper follows: the bidi class of its first character of a strong class.

mod table;

/// A strong bidi class: left to right (`L`) or right to left (`R`, which
/// also stands for Arabic letters, class AL).
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) enum Strong {
    L,
    R,
}

/// The strong bidi class of `c`, or `None` for a weak or neutral character
/// (digits, punctuation such as the Arabic comma, white space, combining
/// marks).
pub(crate) fn strong_class(c: char) -> Option<Strong> {
    let u = c as u32;
    let t = &table::STRONG;
    let i = t.partition_point(|&(_, hi, _)| hi < u);
    match t.get(i) {
        Some(&(lo, _, s)) if lo <= u => Some(s),
        _ => None,
    }
}

/// Whether `text` reads right to left: its first character of a strong
/// class is right to left. Text with no strong character reads left to right.
pub(crate) fn starts_right_to_left(text: &str) -> bool {
    text.chars().find_map(strong_class) == Some(Strong::R)
}

/// The directional marks (left-to-right, right-to-left and Arabic letter
/// mark) `text` starts with. They are strong but have no ink; the shaper
/// sets each as an empty glyph.
pub(crate) fn leading_marks(text: &str) -> usize {
    text.chars()
        .take_while(|&c| matches!(c, '\u{200E}' | '\u{200F}' | '\u{061C}'))
        .count()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn text_reads_right_to_left_by_its_first_strong_character() {
        assert!(starts_right_to_left("שלום"));
        assert!(starts_right_to_left("مرحبا   "));
        assert!(starts_right_to_left("  12 שלום abc"));
        assert!(!starts_right_to_left("abc שלום"));
        assert!(!starts_right_to_left("Ünïcode"));
        assert!(!starts_right_to_left("٣ abc"));
        assert!(!starts_right_to_left("   "));
        assert!(!starts_right_to_left(""));
    }

    #[test]
    fn directional_marks_are_strong() {
        assert!(starts_right_to_left("\u{200F}abc"));
        assert!(!starts_right_to_left("\u{200E}שלום"));
        assert!(starts_right_to_left("\u{061C}abc"));
    }

    #[test]
    fn arabic_comma_combining_marks_and_digits_are_not_strong() {
        // ARABIC COMMA is a common separator, FATHA a non-spacing mark,
        // ARABIC PERCENT SIGN and the end-of-ayah sign number-like.
        for c in ['\u{060C}', '\u{064E}', '\u{066A}', '\u{06DD}', '\u{0660}'] {
            assert_eq!(strong_class(c), None, "{c:?}");
        }
        assert!(!starts_right_to_left("\u{060C} abc"));
        assert!(!starts_right_to_left("\u{064E}abc"));
        // The Arabic question mark and semicolon are Arabic letters to the
        // bidi algorithm, and so to the shaper.
        assert!(starts_right_to_left("\u{061F} abc"));
        assert!(starts_right_to_left("\u{061B} abc"));
    }

    #[test]
    fn strong_classes_cover_scripts_beyond_latin() {
        assert_eq!(strong_class('a'), Some(Strong::L));
        assert_eq!(strong_class('中'), Some(Strong::L));
        assert_eq!(strong_class('ß'), Some(Strong::L));
        assert_eq!(strong_class('\u{0710}'), Some(Strong::R)); // Syriac
        assert_eq!(strong_class('\u{10900}'), Some(Strong::R)); // Phoenician
        assert_eq!(strong_class('1'), None);
        assert_eq!(strong_class(' '), None);
    }

    #[test]
    fn leading_marks_count_only_the_marks_a_text_starts_with() {
        assert_eq!(leading_marks("\u{200F}\u{200F}abc\u{200F}"), 2);
        assert_eq!(leading_marks("abc"), 0);
        assert_eq!(leading_marks(" \u{200F}abc"), 0);
    }
}
