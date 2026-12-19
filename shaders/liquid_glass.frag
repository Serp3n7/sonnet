// Liquid glass lens for Sonnet, applied as a backdrop image filter (Impeller).
//
// The refraction model (a rounded-rect signed distance field, a circular falloff across an edge
// band, displacement along the SDF gradient with a slight depth bias, optional dispersion)
// follows Kyant0/backdrop (https://github.com/Kyant0/backdrop), Apache License 2.0,
// Copyright 2025 Kyant0. Reimplemented in Flutter GLSL; no source code copied.
#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;      // set by the engine: size of the input texture, in pixels
uniform vec4 u_rect;      // glass rect inside the input texture: x, y, width, height (px)
uniform float u_radius;   // corner radius (px)
uniform float u_height;   // width of the refracting edge band (px)
uniform float u_amount;   // maximum displacement (px)
uniform float u_dispersion; // 0..1 chromatic aberration strength
uniform float u_debug;    // 1 = output the coordinate space instead (calibration)
uniform sampler2D u_input;

out vec4 frag_color;

float sdRoundRect(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

vec2 gradRoundRect(vec2 p, vec2 b, float r) {
  const float e = 1.0;
  return vec2(
    sdRoundRect(p + vec2(e, 0.0), b, r) - sdRoundRect(p - vec2(e, 0.0), b, r),
    sdRoundRect(p + vec2(0.0, e), b, r) - sdRoundRect(p - vec2(0.0, e), b, r)
  );
}

vec4 sampleAt(vec2 px) {
  // Backdrop-filter input and FlutterFragCoord share a top-down space on every backend
  // (checked on Impeller GLES): no y-flip here, unlike the docs' example for layer filters.
  vec2 uv = clamp(px / u_size, vec2(0.0), vec2(1.0));
  return texture(u_input, uv);
}

void main() {
  vec2 c = FlutterFragCoord().xy;
  if (u_debug > 0.5) {
    frag_color = vec4(c.x / u_size.x, c.y / u_size.y, 0.0, 1.0);
    return;
  }
  vec2 halfSize = u_rect.zw * 0.5;
  vec2 p = c - (u_rect.xy + halfSize);
  float r = min(u_radius, min(halfSize.x, halfSize.y));
  float sd = sdRoundRect(p, halfSize, r);

  if (sd >= 0.0 || -sd >= u_height) {
    frag_color = sampleAt(c);
    return;
  }
  // 1 at the edge, 0 where the band ends; a circular profile like a rounded glass lip.
  float t = 1.0 - (-sd) / u_height;
  float d = (1.0 - sqrt(max(1.0 - t * t, 0.0))) * u_amount;
  float gr = min(r * 1.5, min(halfSize.x, halfSize.y));
  vec2 g = gradRoundRect(p, halfSize, gr);
  vec2 n = normalize(g + vec2(1e-5)) + 0.15 * normalize(p + vec2(1e-5));
  n = normalize(n);
  // Light bends inward at the lip: sample from further inside the glass.
  vec2 base = c - d * n;
  if (u_dispersion > 0.0) {
    float k = 0.12 * u_dispersion * d;
    vec4 cr = sampleAt(base - k * n);
    vec4 cg = sampleAt(base);
    vec4 cb = sampleAt(base + k * n);
    frag_color = vec4(cr.r, cg.g, cb.b, cg.a);
  } else {
    frag_color = sampleAt(base);
  }
}
