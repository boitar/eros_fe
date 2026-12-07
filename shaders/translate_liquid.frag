#version 320 es

// Nebula liquid fill for the reader translate button.
// Renders a dual-sine animated liquid surface, cobalt depth gradient,
// drifting blue-violet nebula glows, and subtle starlight sparkles.

precision highp float;

#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;
uniform float u_time;
// 0.0 (empty) to 1.12 (full overfill).
uniform float u_level;
// 1.0 while filling, 0.35 when settled full.
uniform float u_amp_scale;

out vec4 frag_color;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

void main() {
  vec2 coord = FlutterFragCoord().xy;
  vec2 uv = coord / max(u_size, vec2(1.0));
  if (u_level <= 0.005) {
    frag_color = vec4(0.0);
    return;
  }

  float px_x = uv.x * 88.0;
  float base_y = 1.0 - u_level;
  float amp = 0.045 * u_amp_scale;
  float wave = sin(px_x * 0.16 + u_time * 3.1) * amp
             + sin(px_x * 0.07 - u_time * 2.2) * amp * 0.7;
  float surface_y = base_y + wave;

  float aa = max(1.25 / max(u_size.y, 1.0), 0.01);
  float fill_mask = smoothstep(surface_y - aa, surface_y + aa, uv.y);

  // Base vertical gradient: #2a63c9 -> #0a1a44
  vec3 top_col = vec3(0.165, 0.388, 0.788);
  vec3 bot_col = vec3(0.039, 0.102, 0.267);
  vec3 col = mix(top_col, bot_col, clamp(uv.y, 0.0, 1.0));

  // Drifting nebula radial glows.
  vec2 c1 = vec2(0.30 + 0.20 * sin(u_time * 0.7), 0.55);
  float g1 = smoothstep(0.55, 0.0, length(uv - c1));
  col = mix(col, vec3(0.431, 0.706, 1.0), g1 * 0.55);

  vec2 c2 = vec2(0.75, 0.40 + 0.15 * cos(u_time * 0.9));
  float g2 = smoothstep(0.45, 0.0, length(uv - c2));
  col = mix(col, vec3(0.588, 0.431, 1.0), g2 * 0.35);

  vec2 c3 = vec2(0.50 + 0.30 * cos(u_time * 0.5), 0.85);
  float g3 = smoothstep(0.50, 0.0, length(uv - c3));
  col = mix(col, vec3(0.157, 0.471, 1.0), g3 * 0.45);

  // Drifting starlight sparkles.
  vec2 star_uv = vec2(fract(uv.x - u_time * 0.02), uv.y) * vec2(5.0, 5.0);
  vec2 cell = floor(star_uv);
  vec2 local = fract(star_uv);
  float seed = hash21(cell);
  vec2 center = vec2(fract(seed * 17.3), fract(seed * 31.7)) * 0.6 + 0.2;
  float dist = length(local - center);
  float radius = mix(0.04, 0.09, fract(seed * 7.1));
  float twinkle = 0.45 + 0.55 * sin(u_time * 2.0 + seed * 6.28318);
  float star = smoothstep(radius, 0.0, dist) * twinkle * step(0.42, seed);
  col += vec3(0.902, 0.949, 1.0) * star * 0.85;

  // Crisp luminous crest line along the wave.
  float crest_w = max(1.6 / max(u_size.y, 1.0), 0.018);
  float crest = exp(-pow((uv.y - surface_y) / crest_w, 2.0)) * 0.75;
  vec3 crest_col = vec3(0.725, 0.882, 1.0);

  float alpha = clamp(fill_mask + crest * 0.5, 0.0, 1.0);
  vec3 final_col = mix(col, crest_col, clamp(crest, 0.0, 1.0));
  frag_color = vec4(final_col * alpha, alpha);
}
