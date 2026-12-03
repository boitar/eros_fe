#version 320 es

// Top-to-bottom translation wipe shader for a single bubble region.
// Below the wipe frontier: progressively blurs the previous layer (0 -> 4.5px)
// and tints it with a subtle white veil before revealing the translated text.

precision highp float;

#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;
uniform sampler2D u_texture;
// Normalized frontier Y in [0, 1]; pixels above it are wiped away (alpha 0).
uniform float u_frontier;
// Blur radius in physical pixels (0.0 -> 4.5).
uniform float u_blur_px;
// Light white veil intensity in [0.0, 0.18].
uniform float u_veil_alpha;

out vec4 frag_color;

void main() {
  vec2 coord = FlutterFragCoord().xy;
  vec2 uv = coord / max(u_size, vec2(1.0));
  float norm_y = uv.y;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif

  // Smooth fade across the moving top-to-bottom frontier.
  float band = 0.06;
  float below = smoothstep(u_frontier - band, u_frontier + band * 0.5, norm_y);
  if (below <= 0.001) {
    frag_color = vec4(0.0);
    return;
  }

  vec2 texel = 1.0 / max(u_size, vec2(1.0));
  float r = clamp(u_blur_px, 0.0, 6.0);
  vec4 acc = texture(u_texture, uv) * 0.24;
  if (r > 0.1) {
    vec2 d = texel * r;
    acc += texture(u_texture, clamp(uv + vec2( d.x,  0.0), 0.0, 1.0)) * 0.12;
    acc += texture(u_texture, clamp(uv + vec2(-d.x,  0.0), 0.0, 1.0)) * 0.12;
    acc += texture(u_texture, clamp(uv + vec2( 0.0,  d.y), 0.0, 1.0)) * 0.12;
    acc += texture(u_texture, clamp(uv + vec2( 0.0, -d.y), 0.0, 1.0)) * 0.12;
    acc += texture(u_texture, clamp(uv + vec2( d.x,  d.y) * 0.7, 0.0, 1.0)) * 0.07;
    acc += texture(u_texture, clamp(uv + vec2(-d.x,  d.y) * 0.7, 0.0, 1.0)) * 0.07;
    acc += texture(u_texture, clamp(uv + vec2( d.x, -d.y) * 0.7, 0.0, 1.0)) * 0.07;
    acc += texture(u_texture, clamp(uv + vec2(-d.x, -d.y) * 0.7, 0.0, 1.0)) * 0.07;
  } else {
    acc = texture(u_texture, uv);
  }

  vec3 veiled = mix(acc.rgb, vec3(1.0), clamp(u_veil_alpha, 0.0, 0.35));
  float out_alpha = acc.a * below;
  frag_color = vec4(veiled * below, out_alpha);
}
