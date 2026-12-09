// Refraction at the rim of a Liquid Glass panel, applied to the backdrop
// with ImageFilter.shader (Impeller only).
//
// The panel is a rounded rectangle; its rim is a convex lip that bends
// light. A pixel on the rim shows the backdrop a little further out, so the
// content just beyond the edge appears to wrap into it, with red, green and
// blue bent by slightly different amounts. The middle stays flat; blur and
// tint are separate passes after this one.
#version 460 core

#include <flutter/runtime_effect.glsl>

precision highp float;

// Set by the engine for ImageFilter.shader: the input texture's size.
uniform vec2 uSize;
// The panel in input-texture pixels: left, top, width, height.
uniform vec4 uRect;
uniform float uRadius;
// Width of the rim that bends, and how far its outer edge shifts (pixels).
uniform float uBand;
uniform float uRefraction;
// How much more blue bends than red, as a fraction of the shift.
uniform float uDispersion;

uniform sampler2D uTexture;

out vec4 fragColor;

float roundedRectDistance(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - halfSize + radius;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

vec4 backdropAt(vec2 p) {
  return texture(uTexture, clamp(p, vec2(0.5), uSize - 0.5) / uSize);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 halfSize = uRect.zw * 0.5;
  vec2 local = p - (uRect.xy + halfSize);
  float radius = min(uRadius, min(halfSize.x, halfSize.y));
  float depth = -roundedRectDistance(local, halfSize, radius);
  if (depth < 0.0 || depth > uBand) {
    fragColor = backdropAt(p);
    return;
  }

  // 1 at the edge, 0 where the rim meets the flat middle; squared, the lip
  // curves ever more steeply towards the edge, as a rounded edge does.
  float t = 1.0 - depth / uBand;
  float bend = t * t;

  // The outward normal, from the distance field's gradient.
  const float e = 0.5;
  vec2 normal = vec2(
    roundedRectDistance(local + vec2(e, 0.0), halfSize, radius) -
        roundedRectDistance(local - vec2(e, 0.0), halfSize, radius),
    roundedRectDistance(local + vec2(0.0, e), halfSize, radius) -
        roundedRectDistance(local - vec2(0.0, e), halfSize, radius));
  normal /= max(length(normal), 1e-4);

  vec2 shift = normal * uRefraction * bend;
  float spread = uDispersion * bend;
  vec4 green = backdropAt(p + shift);
  float red = backdropAt(p + shift * (1.0 - spread)).r;
  float blue = backdropAt(p + shift * (1.0 + spread)).b;
  fragColor = vec4(red, green.g, blue, green.a);
}
