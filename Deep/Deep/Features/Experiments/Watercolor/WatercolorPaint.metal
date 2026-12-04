#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// The Watercolor experiment's paint (used by `WatercolorPainter.swift`, which only
// exists in builds with the EXPERIMENTS condition). Metal can't see Swift compilation
// conditions, so this shader compiles into every build; in Prod nothing references it.
//
// Swift draws each ring's brush marks as plain blurred shapes; these shaders turn that
// soft mask into wet-in-wet watercolour on cold-press paper: a wandering edge, pigment
// pooled at the rim, granulation in the paper's grain, backruns, and the dark-to-pale
// grade of a loaded brush. Paper and paint read the same height field
// (`wc_paper`), which is what makes the paint look like it is in the sheet rather
// than on top of it.
// Origin: `FlowerPaint.metal` in the EEG art prototype (`prototype/eeg-art`).

static float wc_hash(float2 p) {
  p = fract(p * float2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

static float wc_noise(float2 p) {
  float2 i = floor(p);
  float2 f = fract(p);
  float2 u = f * f * (3.0 - 2.0 * f);
  float a = wc_hash(i);
  float b = wc_hash(i + float2(1, 0));
  float c = wc_hash(i + float2(0, 1));
  float d = wc_hash(i + float2(1, 1));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float wc_fbm(float2 p) {
  float sum = 0.0;
  float amp = 0.5;
  for (int i = 0; i < 4; i++) {
    sum += amp * wc_noise(p);
    p = p * 2.03 + float2(17.1, 9.2);
    amp *= 0.5;
  }
  return sum / 0.9375;
}

/// The sheet's surface, 0 valley … 1 peak: rough cold-press cotton, all grain.
static float wc_paper(float2 p) {
  return mix(wc_fbm(p * 0.42), wc_noise(p * 1.9), 0.4);
}

/// The sheet itself: a flat paper colour, shaded by its own surface.
[[ stitchable ]] half4 watercolorPaper(float2 position, half4 color, float seed) {
  float2 p = position + seed;
  float h = wc_paper(p);
  // Light from the upper left: compare with the height a step up-left.
  float lit = h - wc_paper(p - float2(0.9, 0.9));
  float mottle = wc_fbm(p * 0.012) - 0.5;
  float shade = 1.0 + lit * 0.2 + mottle * 0.035;
  return half4(half3(color.rgb * shade), color.a);
}

/// One layer of brush marks → paint.
/// centre/rIn/rOut: the ring the marks belong to (marks are radial, so the brush
/// direction is known without passing each stroke).
/// a = (wet, dry, pool, grain)   b = (seed, grade, streak, bloom)
/// c = (load, warp, lift)
[[ stitchable ]] half4 watercolorPaint(
  float2 position, SwiftUI::Layer layer,
  float2 centre, float rIn, float rOut,
  float4 a, float4 b, float3 c
) {
  float wet = a.x, dry = a.y, pool = a.z, grain = a.w;
  float seed = b.x, grade = b.y, streak = b.z, bloom = b.w;
  float load = c.x, warp = c.y, lift = c.z;

  float2 d = position - centre;
  float r = length(d);
  float ang = atan2(d.y, d.x);
  float t = clamp((r - rIn) / max(rOut - rIn, 0.001), 0.0, 1.2);

  // The edge wanders: a slow wobble of the hand plus a fine ragged tooth.
  float2 slow = float2(wc_fbm(position * 0.035 + seed), wc_fbm(position * 0.035 + seed + 31.7)) - 0.5;
  float2 fine = float2(wc_noise(position * 0.5 + seed), wc_noise(position * 0.5 + seed + 11.3)) - 0.5;
  float2 at = position + slow * warp * (4.0 + 9.0 * wet) + fine * warp * (0.6 + 2.2 * dry);
  half4 s = layer.sample(at);
  float cover = s.a;
  if (cover < 0.002) { return half4(0); }
  half3 pigment = s.rgb / max(s.a, half(0.001));

  float paper = wc_paper(position + 40.0);

  // Where the mark ends. Wet paint feathers out; dry paint breaks on the paper's
  // peaks. Lost and found: the same edge is soft where the paper was wetter and
  // crisp where it had begun to dry.
  float damp = clamp(wet * (0.3 + 1.3 * wc_fbm(position * 0.022 + seed * 1.7)), 0.0, 1.0);
  float feather = mix(0.045, 0.4, damp);
  float edge = 0.5 + (paper - 0.5) * 0.5 * dry;
  float inside = smoothstep(edge - feather, edge + feather, cover);

  // Pigment carried to the drying edge: strongest where the edge is crisp, and
  // never an even line.
  float carried = 0.35 + 1.3 * wc_noise(position * 0.09 + seed * 2.3);
  float rim = exp(-pow((cover - (edge + 0.13)) / 0.11, 2.0)) * pool * carried * (1.0 - 0.8 * damp);

  // An uneven wash, and backruns where water crept back into damp paint.
  float wash = 0.72 + 0.56 * wc_fbm(position * 0.028 + seed * 3.1);
  float run = wc_fbm(position * 0.055 + seed * 7.3);
  float runEdge = smoothstep(0.5, 0.56, run) - smoothstep(0.56, 0.7, run);
  float runInside = smoothstep(0.56, 0.75, run);
  wash = wash * (1.0 - bloom * 0.55 * runInside) + bloom * 0.45 * runEdge;

  // A loaded brush: dark where it lands, pale where it lifts.
  float along = mix(1.0 - t, t, grade);
  float gradeTone = mix(0.22, 1.0, pow(clamp(along, 0.0, 1.0), 1.3));
  // The stroke lifts off the paper at its base.
  float lifted = smoothstep(0.0, 0.08 + 0.4 * lift, t);

  // Bristles: streaks along the stroke, which open into gaps as it runs dry.
  float bristle = wc_noise(float2(ang * 46.0, r * 0.06) + seed * 5.0) * 0.6
    + wc_noise(float2(ang * 120.0, r * 0.11) + seed * 9.0) * 0.4;
  float runOut = mix(t, 1.0 - t, grade);
  float gapAt = dry * (0.25 + 0.75 * runOut);
  float gaps = smoothstep(gapAt - 0.12, gapAt + 0.12, bristle * 0.62 + paper * 0.38 + 0.12);
  float bristleTone = 1.0 - streak * 0.7 * (bristle - 0.35);

  // Granulation: pigment settles in the valleys.
  float settle = 1.0 + grain * 1.7 * (0.5 - paper);

  float density = inside * gaps * lifted * load * (wash * gradeTone * bristleTone * settle + rim);
  density = clamp(density, 0.0, 0.97);
  return half4(pigment * half(density), half(density));
}
