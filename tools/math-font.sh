#!/usr/bin/env sh
# Rebuild the bundled math font, inst/fonts/STIXTwoMath-Regular.otf, and its
# compressed copy STIXTwoMath-Regular.otf.xz from the upstream STIX Two Math
# release. Run from anywhere; needs curl, xz and Python with fontTools
# 4.69.1 (`pip install fonttools==4.69.1`), the version that reproduces the
# committed files byte for byte.
#
# Why a subset: CRAN caps a source tarball at 5 MB and the upstream font is
# 644 KB of it. The subset keeps every character the upstream font maps to
# outside the Private Use Area (U+E000-U+F8FF), the OpenType MATH table with
# all the size variants and assembly parts it reaches, and the `ssty` script
# alternates: everything vellum's math engine reads (cmap, hmtx, CFF outlines,
# MATH, GSUB `ssty`). It drops the Private Use codepoints, which carry no
# standard meaning, and the glyphs only other GSUB features (stylistic sets,
# small caps) reach, which vellum never applies. It also drops the CFF hints:
# vellum draws outlines unhinted in every backend, and only a PDF viewer that
# hints embedded fonts at small screen sizes would have used them. Outlines
# are desubroutinized, which compresses better.
#
# Why the .xz copy: the source tarball ships only the .xz (see .Rbuildignore),
# which is 67 KB smaller than the .otf takes in the gzipped tarball.
# tools/config.R, run by configure, unpacks it into inst/fonts before
# R CMD INSTALL copies inst/, and
# .Rinstignore keeps the .xz out of the installed package. The .otf stays in
# git for devtools::load_all() and the Rust unit tests.
set -eu

PKG_ROOT=$(cd "$(dirname "$0")/.." && pwd)
FONTS="$PKG_ROOT/inst/fonts"
URL="https://raw.githubusercontent.com/stipub/stixfonts/v2.13b171/fonts/static_otf/STIXTwoMath-Regular.otf"
SHA256="3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c"
PYTHON=${PYTHON:-python3}

command -v curl >/dev/null 2>&1 || { echo "error: curl not found on PATH" >&2; exit 1; }
command -v xz >/dev/null 2>&1 || { echo "error: xz not found on PATH" >&2; exit 1; }
"$PYTHON" -c "import fontTools" 2>/dev/null || {
  echo "error: $PYTHON cannot import fontTools (pip install fonttools==4.69.1)" >&2
  exit 1
}
FONTTOOLS_VERSION=$("$PYTHON" -c "import fontTools; print(fontTools.version)")
[ "$FONTTOOLS_VERSION" = "4.69.1" ] || {
  echo "error: fontTools $FONTTOOLS_VERSION found; 4.69.1 reproduces the committed font (pip install fonttools==4.69.1)" >&2
  exit 1
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "== downloading STIX Two Math 2.13 b171 =="
curl -sSfL -o "$TMP/upstream.otf" "$URL"
got=$(shasum -a 256 "$TMP/upstream.otf" 2>/dev/null || sha256sum "$TMP/upstream.otf")
[ "${got%% *}" = "$SHA256" ] || {
  echo "error: upstream font checksum ${got%% *}, expected $SHA256" >&2
  exit 1
}

echo "== subsetting and checking the subset keeps what vellum reads =="
"$PYTHON" - "$TMP/upstream.otf" "$FONTS/STIXTwoMath-Regular.otf" <<'EOF'
import sys
from fontTools import subset
from fontTools.ttLib import TTFont

src, out = sys.argv[1:]
load = lambda path: TTFont(path, recalcTimestamp=False)
up = load(src)
unicodes = [c for c in up.getBestCmap() if not 0xE000 <= c <= 0xF8FF]

opts = subset.Options()
opts.layout_features = ["ssty"]
opts.name_IDs = ["*"]
opts.name_languages = ["*"]
opts.name_legacy = True
opts.notdef_outline = True
opts.prune_unicode_ranges = False
opts.prune_codepage_ranges = False
opts.desubroutinize = True
opts.hinting = False

# fontTools closes the glyph set over MATH before GSUB, so a glyph only the
# `ssty` lookups reach would lose its italic correction, kerning and size
# variants. Asking for the whole closed set again keeps them; repeat until
# the set stops growing.
glyphs = set()
while True:
    font = load(src)
    s = subset.Subsetter(opts)
    s.populate(unicodes=unicodes, glyphs=sorted(glyphs))
    s.subset(font)
    kept = set(font.getGlyphOrder())
    if kept == glyphs:
        break
    glyphs = kept
font.save(out)

sub = load(out)
missing = set(unicodes) - set(sub.getBestCmap())
assert not missing, "subset lost codepoints: %s" % sorted(missing)[:10]
feats = {r.FeatureTag for r in sub["GSUB"].table.FeatureList.FeatureRecord}
assert feats == {"ssty"}, "unexpected GSUB features: %s" % feats


def math_info(font, names):
    """Every MATH table entry of the glyphs `names`, keyed by glyph name."""
    info = {}
    gi = font["MATH"].table.MathGlyphInfo
    ic = gi.MathItalicsCorrectionInfo
    for n, v in zip(ic.Coverage.glyphs, ic.ItalicsCorrection):
        info[("italic", n)] = v.Value
    ta = gi.MathTopAccentAttachment
    for n, v in zip(ta.TopAccentCoverage.glyphs, ta.TopAccentAttachment):
        info[("accent", n)] = v.Value
    for n in gi.ExtendedShapeCoverage.glyphs:
        info[("extended", n)] = True
    ki = gi.MathKernInfo
    for n, r in zip(ki.MathKernCoverage.glyphs, ki.MathKernInfoRecords):
        for corner in ("TopRight", "TopLeft", "BottomRight", "BottomLeft"):
            k = getattr(r, corner + "MathKern")
            if k:
                info[(corner, n)] = (
                    [h.Value for h in k.CorrectionHeight],
                    [v.Value for v in k.KernValue],
                )
    mv = font["MATH"].table.MathVariants
    for axis in ("Vert", "Horiz"):
        cov = getattr(mv, axis + "GlyphCoverage")
        for n, c in zip(cov.glyphs if cov else [], getattr(mv, axis + "GlyphConstruction")):
            parts = None
            if c.GlyphAssembly:
                parts = [
                    (p.glyph, p.StartConnectorLength, p.EndConnectorLength,
                     p.FullAdvance, p.PartFlags)
                    for p in c.GlyphAssembly.PartRecords
                ]
            info[(axis, n)] = (
                [(v.VariantGlyph, v.AdvanceMeasurement) for v in c.MathGlyphVariantRecord],
                parts,
            )
    return {k: v for k, v in info.items() if k[1] in names}


names = set(sub.getGlyphOrder())
a, b = math_info(up, names), math_info(sub, names)
lost = sorted(k for k in a if a[k] != b.get(k))
assert not lost, "subset changed MATH entries: %s" % lost[:10]
assert all(up["hmtx"][n] == sub["hmtx"][n] for n in names), "advances changed"
print("   %d codepoints, %d glyphs (upstream %d)" %
      (len(unicodes), len(names), len(up.getGlyphOrder())))
EOF

echo "== compressing =="
# A 1 MiB dictionary holds the whole font, so it compresses as well as the
# 64 MiB -9e default and unpacks in 1 MiB of memory instead of 65.
xz -T1 --format=xz --check=crc32 --lzma2=preset=9e,dict=1MiB \
  -c "$FONTS/STIXTwoMath-Regular.otf" > "$FONTS/STIXTwoMath-Regular.otf.xz"
ls -l "$FONTS"/STIXTwoMath-Regular.otf*
