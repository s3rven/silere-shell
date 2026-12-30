#version 440
// a level bar as a tank: water up to `level`, its surface bent by three standing waves (LevelBar, Slosh). It runs along x
// whichever way the bar stands
#extension GL_GOOGLE_include_directive : require
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // what a device pixel measures in the item's own units
    float pixel;
    vec2 extent;
    vec4 water;
    vec4 empty;
    vec4 crest;
    vec3 waves;
    // drawn in by this much on the two long sides, and round at the corners by that
    float inset;
    float corner;
    float level;
    // how thick the bright line along the surface is
    float line;
    float shine;
};

#include "water.glsl"

void main() {
    vec2 p = qt_TexCoord0 * extent;
    vec2 half_ = vec2(extent.x * 0.5, extent.y * 0.5 - inset);
    vec2 q = abs(p - extent * 0.5) - half_ + corner;
    float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
    float inside = clamp(0.5 - edge / pixel, 0.0, 1.0);

    float under = below(p, extent, inset, level, waves);
    float front = clamp(under / pixel + 0.5, 0.0, 1.0);
    // the far side of the surface swings the other way, and shows only above the near one
    float back = clamp(below(p, extent, inset, level, waves * -0.8) / pixel + 0.5, 0.0, 1.0);
    // lightest just under the surface
    float glow = exp(-max(under, 0.0) / 26.0) * 0.10;

    vec4 color = mix(empty, mix(empty, water, 0.42), back);
    vec4 body = mix(water, crest * water.a, glow);
    color = mix(color, body, front);
    // at an end the line stays inside the bar
    float top = below(p, extent, inset, clamp(level, line, extent.x), waves);
    float lit = clamp(top / pixel + 0.5, 0.0, 1.0) * clamp((line - top) / pixel + 0.5, 0.0, 1.0);
    color = mix(color, crest, lit * shine);
    fragColor = color * (inside * qt_Opacity);
}
