use super::group::*;
use super::text::*;
use super::*;

fn clip0() -> Clip<'static> {
    Clip { id: 0, shapes: &[] }
}

fn pen(w: f32) -> StrokeStyle {
    StrokeStyle {
        width: w,
        dash: Vec::new(),
        cap: LineCap::Butt,
        join: LineJoin::Mitre,
        miter: 10.0,
        crisp: false,
        paint: None,
        phase: 0.0,
    }
}

const RED: Rgba = Rgba {
    r: 255,
    g: 0,
    b: 0,
    a: 255,
};

#[test]
fn a_rect_fill_is_a_preset_rect_at_its_emu_box() {
    let mut b = DmlBackend::new(
        100,
        100,
        96.0,
        Rgba {
            r: 0,
            g: 0,
            b: 0,
            a: 0,
        },
        0,
        0,
        false,
    );
    let p = rect_path(10.0, 20.0, 30.0, 40.0).unwrap();
    b.fill_path(
        &p,
        Transform::identity(),
        &ResolvedPaint::Solid(RED),
        FillRule::Winding,
        &clip0(),
    );
    let (xml, media, warns) = b.finish();
    assert!(media.is_empty() && warns.is_empty());
    // 1 px = 9525 EMU at 96 dpi
    assert!(
        xml.contains("<a:off x=\"95250\" y=\"190500\"/><a:ext cx=\"285750\" cy=\"381000\"/>"),
        "{xml}"
    );
    assert!(xml.contains("prst=\"rect\""));
    assert!(xml.contains("<a:solidFill><a:srgbClr val=\"FF0000\"/></a:solidFill>"));
}

#[test]
fn a_translucent_dashed_stroke_maps_width_cap_join_and_dash() {
    let mut b = DmlBackend::new(
        100,
        100,
        96.0,
        Rgba {
            r: 0,
            g: 0,
            b: 0,
            a: 0,
        },
        0,
        0,
        false,
    );
    let mut pb = PathBuilder::new();
    pb.move_to(0.0, 0.0);
    pb.line_to(50.0, 50.0);
    let mut st = pen(2.0);
    st.dash = vec![4.0, 2.0];
    st.cap = LineCap::Round;
    st.join = LineJoin::Round;
    let col = Rgba {
        r: 0,
        g: 0,
        b: 255,
        a: 128,
    };
    b.stroke_path(
        &pb.finish().unwrap(),
        Transform::identity(),
        col,
        &st,
        &clip0(),
    );
    let (xml, _, _) = b.finish();
    assert!(xml.contains("<a:ln w=\"19050\" cap=\"rnd\">"), "{xml}");
    assert!(xml.contains("<a:alpha val=\"50196\"/>"));
    assert!(xml.contains("<a:custDash><a:ds d=\"200000\" sp=\"100000\"/></a:custDash><a:round/>"));
    assert!(xml.contains("<a:path w=\"476250\" h=\"476250\" fill=\"none\">"));
}

#[test]
fn dash_phase_rotates_the_pattern() {
    let mut b = DmlBackend::new(10, 10, 96.0, Rgba::WHITE, 0, 0, false);
    let mut st = pen(1.0);
    st.dash = vec![4.0, 2.0];
    st.phase = 1.0;
    // starts 1 into the 4-dash: 3 on, 2 off, then the 1 left of the dash
    assert_eq!(
        b.dash_xml(&st),
        "<a:custDash><a:ds d=\"300000\" sp=\"200000\"/><a:ds d=\"100000\" sp=\"0\"/></a:custDash>"
    );
    assert!(b.warnings.is_empty());
    st.phase = 5.0; // inside the gap
    st.cap = LineCap::Round;
    let x = b.dash_xml(&st);
    assert!(
        x.starts_with("<a:custDash><a:ds d=\"0\" sp=\"100000\"/>"),
        "{x}"
    );
    assert_eq!(b.warnings.len(), 1);
}

#[test]
fn overlapping_subpaths_are_normalised_disjoint_ones_kept() {
    let mut pb = PathBuilder::new();
    pb.push_rect(tiny_skia::Rect::from_xywh(0.0, 0.0, 10.0, 10.0).unwrap());
    pb.push_rect(tiny_skia::Rect::from_xywh(20.0, 0.0, 10.0, 10.0).unwrap());
    let dp = DevPath::from_path(&pb.finish().unwrap(), Transform::identity());
    let n0 = dp.segs.len();
    assert_eq!(normalize_fill(dp, FillRule::EvenOdd).segs.len(), n0);
    // two overlapping squares under even-odd: the overlap is a hole
    let mut pb = PathBuilder::new();
    pb.push_rect(tiny_skia::Rect::from_xywh(0.0, 0.0, 10.0, 10.0).unwrap());
    pb.push_rect(tiny_skia::Rect::from_xywh(5.0, 0.0, 10.0, 10.0).unwrap());
    let dp = DevPath::from_path(&pb.finish().unwrap(), Transform::identity());
    let out = normalize_fill(dp, FillRule::EvenOdd);
    let rings = out.flatten();
    assert_eq!(rings.len(), 2, "{rings:?}");
}

#[test]
fn circles_become_preset_ellipses() {
    let mut b = DmlBackend::new(
        100,
        100,
        96.0,
        Rgba {
            r: 0,
            g: 0,
            b: 0,
            a: 0,
        },
        0,
        0,
        false,
    );
    let mut pb = PathBuilder::new();
    pb.push_circle(0.0, 0.0, 1.0);
    let t = Transform::from_row(5.0, 0.0, 0.0, 5.0, 50.0, 50.0);
    b.fill_and_stroke_path(
        &pb.finish().unwrap(),
        t,
        &ResolvedPaint::Solid(RED),
        FillRule::Winding,
        Rgba::BLACK,
        &pen(1.0),
        &clip0(),
    );
    let (xml, _, _) = b.finish();
    assert_eq!(xml.matches("<p:sp>").count(), 1, "{xml}");
    assert!(xml.contains("prst=\"ellipse\""), "{xml}");
    assert!(
        xml.contains("<a:off x=\"428625\" y=\"428625\"/><a:ext cx=\"95250\" cy=\"95250\"/>"),
        "{xml}"
    );
    // the 1 px pen scales with the transform
    assert!(xml.contains("<a:ln w=\"47625\""), "{xml}");
}

#[test]
fn media_tokens_resolve_and_dedupe() {
    let mut b = DmlBackend::new(10, 10, 96.0, Rgba::WHITE, 0, 0, false);
    let px = [255u8, 0, 0, 255];
    for _ in 0..2 {
        b.draw_image(
            &px,
            1,
            1,
            5.0,
            5.0,
            4.0,
            4.0,
            true,
            Transform::identity(),
            &clip0(),
        );
    }
    let (xml, media, _) = b.finish();
    assert_eq!(media.len(), 1);
    let out = resolve_media(&xml, |i| format!("rId{}", i + 7));
    assert_eq!(out.matches("r:embed=\"rId7\"").count(), 2, "{out}");
    assert!(!out.contains(MEDIA_TOKEN));
}

#[test]
fn face_flags_read_bold_italic_and_weights() {
    assert_eq!(face_flags("plain"), (false, false));
    assert_eq!(face_flags("bold.italic"), (true, true));
    assert_eq!(face_flags("italic@300"), (false, true));
    assert_eq!(face_flags("plain@700"), (true, false));
}

#[test]
fn rotated_bounds_grow_with_rotation() {
    assert_eq!(rotated_bounds(0, 0, 10, 2, 0.0), [0, 0, 10, 2]);
    let b = rotated_bounds(0, 0, 10, 2, 90.0);
    assert_eq!(b, [4, -4, 6, 6]);
}

#[test]
fn control_characters_are_dropped_from_xml_text() {
    assert_eq!(
        dml_escape("a\u{1}b\tc\u{B}d & <e>\u{FFFF}"),
        "ab\tcd &amp; &lt;e&gt;"
    );
}

#[test]
fn far_coordinates_stay_in_range_and_off_page_shapes_drop() {
    let mut b = DmlBackend::new(
        100,
        100,
        96.0,
        Rgba {
            r: 0,
            g: 0,
            b: 0,
            a: 0,
        },
        0,
        0,
        false,
    );
    let paint = ResolvedPaint::Solid(RED);
    // wholly off the page: dropped
    let far = rect_path(1e9, 0.0, 1e9, 10.0).unwrap();
    b.fill_path(
        &far,
        Transform::identity(),
        &paint,
        FillRule::Winding,
        &clip0(),
    );
    // from the page to 1e12, with a pen 1e9 px wide: kept, cut to the
    // page; a pen that wide is drawn as its filled outline
    let mut pb = PathBuilder::new();
    pb.move_to(10.0, 10.0);
    pb.line_to(1e12, 50.0);
    b.stroke_path(
        &pb.finish().unwrap(),
        Transform::identity(),
        RED,
        &pen(1e9),
        &clip0(),
    );
    let (xml, _, _) = b.finish();
    assert_eq!(xml.matches("<p:sp>").count(), 1, "{xml}");
    let nums: Vec<i64> = xml
        .split('"')
        .filter_map(|t| t.parse::<i64>().ok())
        .collect();
    assert!(nums.iter().all(|v| v.abs() <= 10_000_000), "{xml}");
    assert!(
        xml.contains("<a:solidFill><a:srgbClr val=\"FF0000\"/>"),
        "{xml}"
    );
}

#[test]
fn a_phase_rounding_to_a_whole_cycle_does_not_panic() {
    let mut b = DmlBackend::new(10, 10, 96.0, Rgba::WHITE, 0, 0, false);
    let mut st = pen(1.0);
    st.dash = vec![1.0, 3.0];
    st.phase = -1e-17;
    assert_eq!(
        b.dash_xml(&st),
        "<a:custDash><a:ds d=\"100000\" sp=\"300000\"/></a:custDash>"
    );
}

fn panel() -> [ClipShape; 1] {
    [ClipShape::Rect {
        w: 50.0,
        h: 50.0,
        transform: Transform::from_translate(10.0, 10.0),
    }]
}

#[test]
fn fills_are_cut_to_a_rect_clip_and_dropped_outside_it() {
    let shapes = panel();
    let clip = Clip {
        id: 1,
        shapes: &shapes,
    };
    let mut b = DmlBackend::new(
        100,
        100,
        96.0,
        Rgba {
            r: 0,
            g: 0,
            b: 0,
            a: 0,
        },
        0,
        0,
        false,
    );
    let paint = ResolvedPaint::Solid(RED);
    // straddles the right edge (x = 60): cut to 40..60
    let p = rect_path(40.0, 20.0, 40.0, 10.0).unwrap();
    b.fill_path(&p, Transform::identity(), &paint, FillRule::Winding, &clip);
    // wholly outside: dropped
    let q = rect_path(70.0, 70.0, 5.0, 5.0).unwrap();
    b.fill_path(&q, Transform::identity(), &paint, FillRule::Winding, &clip);
    let (xml, _, warns) = b.finish();
    assert!(warns.is_empty(), "{warns:?}");
    assert_eq!(xml.matches("<p:sp>").count(), 1, "{xml}");
    // 40 px wide in, 20 px left: x 40..60 = 381000..571500 EMU
    assert!(
        xml.contains("<a:off x=\"381000\" y=\"190500\"/><a:ext cx=\"190500\" cy=\"95250\"/>"),
        "{xml}"
    );
    assert!(
        xml.contains("prst=\"rect\""),
        "a cut rectangle stays a rectangle: {xml}"
    );
}

#[test]
fn strokes_are_cut_at_the_clip_edge() {
    let shapes = panel();
    let clip = Clip {
        id: 1,
        shapes: &shapes,
    };
    let mut b = DmlBackend::new(
        100,
        100,
        96.0,
        Rgba {
            r: 0,
            g: 0,
            b: 0,
            a: 0,
        },
        0,
        0,
        false,
    );
    let mut pb = PathBuilder::new();
    pb.move_to(0.0, 30.0);
    pb.line_to(100.0, 30.0);
    b.stroke_path(
        &pb.finish().unwrap(),
        Transform::identity(),
        RED,
        &pen(1.0),
        &clip,
    );
    let (xml, _, _) = b.finish();
    assert!(
        xml.contains("<a:off x=\"95250\" y=\"285750\"/><a:ext cx=\"476250\""),
        "{xml}"
    );
}

#[test]
fn a_path_clip_cuts_fills_to_its_shape() {
    let mut pb = PathBuilder::new();
    pb.push_circle(50.0, 50.0, 20.0);
    let shapes = [ClipShape::Path {
        path: pb.finish().unwrap(),
        evenodd: false,
        transform: Transform::identity(),
    }];
    let clip = Clip {
        id: 2,
        shapes: &shapes,
    };
    let mut b = DmlBackend::new(
        100,
        100,
        96.0,
        Rgba {
            r: 0,
            g: 0,
            b: 0,
            a: 0,
        },
        0,
        0,
        false,
    );
    let p = rect_path(0.0, 0.0, 100.0, 50.0).unwrap();
    b.fill_path(
        &p,
        Transform::identity(),
        &ResolvedPaint::Solid(RED),
        FillRule::Winding,
        &clip,
    );
    let (xml, _, _) = b.finish();
    // the top half disc: 40 px wide, 20 px tall
    assert!(xml.contains("<a:custGeom>"), "{xml}");
    assert!(
        xml.contains("<a:ext cx=\"381000\" cy=\"190500\"/>"),
        "{xml}"
    );
}

#[test]
fn an_upright_raster_is_cropped_to_a_rect_clip() {
    let shapes = panel();
    let clip = Clip {
        id: 1,
        shapes: &shapes,
    };
    let mut b = DmlBackend::new(
        100,
        100,
        96.0,
        Rgba {
            r: 0,
            g: 0,
            b: 0,
            a: 0,
        },
        0,
        0,
        false,
    );
    let px = [255u8; 16];
    // a 40 x 40 cell centred at (60, 60): its top-left quarter is visible
    b.draw_image(
        &px,
        2,
        2,
        60.0,
        60.0,
        40.0,
        40.0,
        true,
        Transform::identity(),
        &clip,
    );
    let (xml, media, warns) = b.finish();
    assert_eq!(media.len(), 1);
    assert!(warns.is_empty());
    assert!(
        xml.contains("<a:srcRect l=\"0\" t=\"0\" r=\"50000\" b=\"50000\"/>"),
        "{xml}"
    );
    assert!(
        xml.contains("<a:off x=\"381000\" y=\"381000\"/><a:ext cx=\"190500\" cy=\"190500\"/>"),
        "{xml}"
    );
}

#[test]
fn a_linear_gradient_maps_onto_the_shape_box() {
    let mut b = DmlBackend::new(
        100,
        100,
        96.0,
        Rgba {
            r: 0,
            g: 0,
            b: 0,
            a: 0,
        },
        0,
        0,
        false,
    );
    let stops = vec![
        Stop {
            offset: 0.0,
            color: RED,
        },
        Stop {
            offset: 1.0,
            color: Rgba::BLACK,
        },
    ];
    // the gradient line spans the middle half of a 0..100 box
    let paint = ResolvedPaint::Linear {
        x1: 25.0,
        y1: 0.0,
        x2: 75.0,
        y2: 0.0,
        stops,
        extend: Extend::Pad,
    };
    let x = b.fill_xml(&paint, Transform::identity(), Some([0.0, 0.0, 100.0, 50.0]));
    assert!(x.contains("<a:lin ang=\"0\" scaled=\"0\"/>"), "{x}");
    // padded ends, the stops at 25% and 75%
    assert!(x.contains("<a:gs pos=\"0\"><a:srgbClr val=\"FF0000\"/></a:gs><a:gs pos=\"25000\"><a:srgbClr val=\"FF0000\"/></a:gs>"), "{x}");
    assert!(x.contains("<a:gs pos=\"75000\"><a:srgbClr val=\"000000\"/></a:gs><a:gs pos=\"100000\"><a:srgbClr val=\"000000\"/></a:gs>"), "{x}");
    // a vertical gradient points down: 90 degrees clockwise
    let down = ResolvedPaint::Linear {
        x1: 0.0,
        y1: 0.0,
        x2: 0.0,
        y2: 50.0,
        stops: vec![
            Stop {
                offset: 0.0,
                color: RED,
            },
            Stop {
                offset: 1.0,
                color: Rgba::BLACK,
            },
        ],
        extend: Extend::Pad,
    };
    let y = b.fill_xml(&down, Transform::identity(), Some([0.0, 0.0, 100.0, 50.0]));
    assert!(y.contains("ang=\"5400000\""), "{y}");
    assert_eq!(y.matches("<a:gs ").count(), 2, "{y}");
}

#[test]
fn fold_alpha_scales_every_colour_and_picture() {
    let xml = "<a:srgbClr val=\"FF0000\"/><a:srgbClr val=\"00FF00\"><a:alpha val=\"50000\"/></a:srgbClr><a:blip r:embed=\"x\"/>";
    let out = fold_alpha(xml, 0.5);
    assert_eq!(
        out,
        "<a:srgbClr val=\"FF0000\"><a:alpha val=\"50000\"/></a:srgbClr><a:srgbClr val=\"00FF00\"><a:alpha val=\"25000\"/></a:srgbClr><a:blip r:embed=\"x\"><a:alphaModFix amt=\"50000\"/></a:blip>"
    );
}

#[test]
fn group_opacity_folds_over_disjoint_shapes_and_rasterises_overlaps() {
    let run = |second_x: f64| {
        let mut b = DmlBackend::new(
            100,
            100,
            96.0,
            Rgba {
                r: 0,
                g: 0,
                b: 0,
                a: 0,
            },
            0,
            0,
            false,
        );
        b.begin_group(None, 0.5, BlendKind::Normal, GroupEffect::default());
        for x in [10.0, second_x] {
            let p = rect_path(x, 10.0, 20.0, 20.0).unwrap();
            b.fill_path(
                &p,
                Transform::identity(),
                &ResolvedPaint::Solid(RED),
                FillRule::Winding,
                &clip0(),
            );
        }
        b.end_group();
        b.finish()
    };
    let (xml, media, warns) = run(50.0);
    assert!(media.is_empty() && warns.is_empty(), "{warns:?}");
    assert_eq!(xml.matches("<a:alpha val=\"50000\"/>").count(), 2, "{xml}");
    let (xml, media, warns) = run(20.0);
    assert_eq!(media.len(), 1);
    assert_eq!(warns.len(), 1);
    assert!(xml.contains("<p:pic>") && !xml.contains("<p:sp>"), "{xml}");
}

fn blank(w: u32, h: u32) -> DmlBackend {
    DmlBackend::new(
        w,
        h,
        96.0,
        Rgba {
            r: 0,
            g: 0,
            b: 0,
            a: 0,
        },
        0,
        0,
        false,
    )
}

#[test]
fn point_levels_keep_overlapping_marks_in_order() {
    // Disjoint boxes (touching edges included) share level 0.
    let disjoint = [
        [0.0, 0.0, 1.0, 1.0],
        [1.0, 0.0, 2.0, 1.0],
        [5.0, 5.0, 6.0, 6.0],
    ];
    assert_eq!(point_levels(&disjoint), vec![0, 0, 0]);
    // A chain of overlaps climbs a level per step; a box overlapping
    // only the first goes just above it.
    let chain = [
        [0.0, 0.0, 2.0, 2.0],
        [1.0, 1.0, 3.0, 3.0],
        [2.5, 2.5, 4.0, 4.0],
        [-1.0, -1.0, 0.5, 0.5],
    ];
    assert_eq!(point_levels(&chain), vec![0, 1, 2, 1]);
    // A wide box (many grid cells) still sees every box it covers.
    let mut wide = vec![[0.0, 0.0, 1.0, 1.0]; 1];
    wide.push([3.0, 0.0, 4.0, 1.0]);
    wide.push([-100.0, -100.0, 100.0, 100.0]);
    wide.push([50.0, 50.0, 51.0, 51.0]);
    assert_eq!(point_levels(&wide), vec![0, 0, 1, 2]);
}

#[test]
fn point_levels_match_the_pairwise_definition() {
    // A deterministic scatter, dense in the middle, of mixed sizes.
    let mut seed = 12345u64;
    let mut rnd = || {
        seed = seed
            .wrapping_mul(6364136223846793005)
            .wrapping_add(1442695040888963407);
        (seed >> 11) as f64 / (1u64 << 53) as f64
    };
    let boxes: Vec<[f64; 4]> = (0..3000)
        .map(|_| {
            let (x, y) = (rnd() * rnd() * 300.0, rnd() * rnd() * 200.0);
            let r = if rnd() < 0.05 {
                30.0
            } else {
                1.0 + rnd() * 4.0
            };
            [x - r, y - r, x + r, y + r]
        })
        .collect();
    let got = point_levels(&boxes);
    let ov = |a: &[f64; 4], b: &[f64; 4]| a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3];
    let mut want = vec![0usize; boxes.len()];
    for i in 0..boxes.len() {
        for j in 0..i {
            if ov(&boxes[i], &boxes[j]) {
                want[i] = want[i].max(want[j] + 1);
            }
        }
    }
    assert_eq!(got, want);
}

#[test]
fn touching_merged_marks_still_fold_a_group_opacity() {
    // Two squares sharing an edge merge into one shape; a group opacity
    // over them folds into the shape instead of becoming a picture.
    let mut b = blank(200, 100);
    let red = ResolvedPaint::Solid(RED);
    b.begin_group(None, 0.5, BlendKind::Normal, GroupEffect::default());
    for x in [10.0, 20.0] {
        b.set_element_key(None);
        b.begin_marker(1, x + 5.0, 45.0, 5.0, Transform::identity(), &clip0());
        let sq = rect_path(x, 40.0, 10.0, 10.0).unwrap();
        b.fill_path(
            &sq,
            Transform::identity(),
            &red,
            FillRule::Winding,
            &clip0(),
        );
    }
    b.end_group();
    let (xml, media, warns) = b.finish();
    assert!(media.is_empty() && warns.is_empty(), "{warns:?}");
    assert_eq!(xml.matches("<p:sp>").count(), 1, "{xml}");
    assert!(xml.contains("<a:alpha val=\"50000\"/>"), "{xml}");
}

#[test]
fn a_square_cap_reaches_a_half_width_diagonal() {
    let mut st = pen(10.0);
    st.join = LineJoin::Round;
    assert!((stroke_reach(&st, 1.0) - 5.0).abs() < 1e-9);
    st.cap = LineCap::Square;
    assert!((stroke_reach(&st, 1.0) - 5.0 * std::f64::consts::SQRT_2).abs() < 1e-9);
    st.join = LineJoin::Mitre;
    assert!((stroke_reach(&st, 1.0) - 50.0).abs() < 1e-9);
}

#[test]
fn a_circle_batch_merges_disjoint_points_into_one_shape() {
    let mut b = blank(200, 100);
    let red = ResolvedPaint::Solid(RED);
    // Three disjoint discs, then one overlapping the first.
    b.draw_circles(
        &[20.0, 60.0, 100.0, 25.0],
        &[50.0, 50.0, 50.0, 50.0],
        &[5.0, 5.0, 5.0, 5.0],
        Some(&red),
        None,
        Transform::identity(),
        &clip0(),
        &[],
    );
    let (xml, _, _) = b.finish();
    assert_eq!(xml.matches("<p:sp>").count(), 2, "{xml}");
    // The merged shape comes first: three paths, each two half arcs.
    let merged = xml.find("name=\"Points").expect("merged shape");
    let single = xml.find("prst=\"ellipse\"").expect("single disc");
    assert!(merged < single, "{xml}");
    assert_eq!(xml.matches("<a:path ").count(), 3);
    assert_eq!(xml.matches("<a:arcTo ").count(), 6);
    // The shape is the three discs' box: 15..105 px by 45..55 px.
    assert!(
        xml.contains("<a:off x=\"142875\" y=\"428625\"/><a:ext cx=\"857250\" cy=\"95250\"/>"),
        "{xml}"
    );
}

#[test]
fn outlines_keep_marks_apart_by_their_reach() {
    // Discs 12 px apart edge to edge: disjoint as geometry, but a 30 px
    // outline makes them overlap, so they are not merged.
    let mut b = blank(200, 100);
    let red = ResolvedPaint::Solid(RED);
    b.draw_circles(
        &[20.0, 42.0],
        &[50.0, 50.0],
        &[5.0, 5.0],
        Some(&red),
        Some((RED, pen(30.0))),
        Transform::identity(),
        &clip0(),
        &[],
    );
    let (xml, _, _) = b.finish();
    assert_eq!(xml.matches("<p:sp>").count(), 2, "{xml}");
    assert!(!xml.contains("Points"), "{xml}");
    let mut b = blank(200, 100);
    b.draw_circles(
        &[20.0, 60.0],
        &[50.0, 50.0],
        &[5.0, 5.0],
        Some(&red),
        Some((RED, pen(2.0))),
        Transform::identity(),
        &clip0(),
        &[],
    );
    let (xml, _, _) = b.finish();
    assert_eq!(xml.matches("<p:sp>").count(), 1, "{xml}");
    assert!(xml.contains("Points") && xml.contains("<a:ln w="), "{xml}");
}

#[test]
fn only_marker_shapes_are_merged() {
    let mut b = blank(200, 100);
    let red = ResolvedPaint::Solid(RED);
    let sq = |x: f64| rect_path(x, 40.0, 10.0, 10.0).unwrap();
    // Two markers merge...
    for x in [10.0, 40.0] {
        b.set_element_key(None);
        b.begin_marker(
            1,
            x as f64 + 5.0,
            45.0,
            5.0,
            Transform::identity(),
            &clip0(),
        );
        b.fill_path(
            &sq(x),
            Transform::identity(),
            &red,
            FillRule::Winding,
            &clip0(),
        );
    }
    // ...but the next node's rects (no `begin_marker`) stay apart.
    for x in [100.0, 130.0] {
        b.set_element_key(None);
        b.fill_path(
            &sq(x),
            Transform::identity(),
            &red,
            FillRule::Winding,
            &clip0(),
        );
    }
    let (xml, _, _) = b.finish();
    assert_eq!(xml.matches("<p:sp>").count(), 3, "{xml}");
    assert_eq!(xml.matches("name=\"Points").count(), 1, "{xml}");
    assert_eq!(xml.matches("prst=\"rect\"").count(), 2, "{xml}");
}

#[test]
fn gradient_marks_are_not_merged() {
    let mut b = blank(200, 100);
    let grad = ResolvedPaint::Linear {
        x1: 0.0,
        y1: 0.0,
        x2: 100.0,
        y2: 0.0,
        stops: vec![
            Stop {
                offset: 0.0,
                color: RED,
            },
            Stop {
                offset: 1.0,
                color: Rgba {
                    r: 0,
                    g: 0,
                    b: 255,
                    a: 255,
                },
            },
        ],
        extend: Extend::Pad,
    };
    b.draw_circles(
        &[20.0, 60.0],
        &[50.0, 50.0],
        &[5.0, 5.0],
        Some(&grad),
        None,
        Transform::identity(),
        &clip0(),
        &[],
    );
    let (xml, _, _) = b.finish();
    assert_eq!(xml.matches("<p:sp>").count(), 2, "{xml}");
    assert!(!xml.contains("Points"), "{xml}");
}

fn span(text: &str, face: &str, size: f64, dy: f64, glyphs: usize) -> TextSpan {
    TextSpan {
        text: text.to_string(),
        face: face.to_string(),
        size,
        dy,
        glyphs,
        brk: false,
    }
}

#[test]
fn rich_runs_need_spans_covering_every_glyph() {
    let spans = vec![
        span("R", "plain", 10.0, 0.0, 1),
        span("2", "plain", 7.0, 3.5, 1),
        TextSpan {
            brk: true,
            ..TextSpan::default()
        },
        span("ab", "bold", 10.0, 0.0, 2),
    ];
    let gid = [1, 2, 3, 4];
    let g = [0.0; 4];
    let names: Vec<String> = vec![String::new(); 4];
    let cols = [RED; 4];
    let mut run = TextRun {
        ax: 0.0,
        ay: 0.0,
        w: 10.0,
        h: 10.0,
        hjust: 0.5,
        vjust: 0.5,
        rot: 0.0,
        color: RED,
        gid: &gid,
        gx: &g,
        gy: &g,
        gsize: &g,
        gpath: &names,
        gface: &[0, 0, 0, 0],
        gcolor: &cols,
        rules: &[],
        gtext: "",
        spans: &spans,
        halo: None,
        label: "R2\nab",
        family: "sans",
        primary: "",
        face: "plain",
        size: 10.0,
        lineheight: crate::render::LINEHEIGHT,
        dpi: 96.0,
    };
    let paras = rich_paras(&run).expect("native runs");
    assert_eq!(paras.len(), 2);
    assert_eq!(paras[0].len(), 2);
    assert_eq!(paras[1][0].text, "ab");
    // A superscript: the size around it, its baseline raised 35%.
    let rpr = span_rpr(&run, paras[0][1], 1, 1.0, RED);
    assert!(
        rpr.starts_with("<a:rPr sz=\"1000\" baseline=\"35000\""),
        "{rpr}"
    );
    let rpr = span_rpr(&run, paras[1][0], 2, 1.0, RED);
    assert!(rpr.starts_with("<a:rPr sz=\"1000\" b=\"1\" dirty"), "{rpr}");
    // Spans that miss a glyph, or a label with math, stay outlines.
    let short = &spans[..3];
    run.spans = short;
    assert!(rich_paras(&run).is_none());
    run.spans = &spans;
    run.gtext = "R2ab";
    assert!(rich_paras(&run).is_none());
}
