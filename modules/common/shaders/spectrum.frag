#version 440
// the spectrum behind a title or along the bar's edge (MediaVisualizer)
layout(location = 0) in vec2 spot;
layout(location = 1) in vec2 crest;
layout(location = 0) out vec4 fragColor;
#extension GL_GOOGLE_include_directive : require
#include "spectrum.glsl"

float ink(vec4 at, float y) {
    return y < knees.x ? mix(at.x, at.y, y / knees.x)
        : y < knees.y ? mix(at.y, at.z, (y - knees.x) / (knees.y - knees.x))
        : mix(at.z, at.w, (y - knees.y) / (1.0 - knees.y));
}
float stroke(float away, float wide) { return clamp((wide * 0.5 - away) / pixel + 0.5, 0.0, 1.0); }

void main() {
    float y = clamp(spot.y / extent.y, 0.0, 1.0);
    float beyond = max(run.x - spot.x, spot.x - run.y);
    float a = 0.0;
    if (kind > 0.5 && kind < 1.5) {
        float slot = (run.y - run.x) / bars;
        // whole device pixels, or bars of one width look uneven
        float left = run.x + slot * floor((spot.x - run.x) / slot) + (slot - barWidth) * 0.5;
        float middle = floor(left / pixel + 0.5) * pixel + barWidth * 0.5;
        float r = min(barWidth * 0.5, 3.0);
        vec2 q = vec2(abs(spot.x - middle) - barWidth * 0.5, crest.x - spot.y) + r;
        float away = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
        a = beyond > 0.0 ? 0.0 : clamp(0.5 - away / pixel, 0.0, 1.0) * ink(line, y);
    } else {
        float wide = kind > 1.5 ? 1.5 + loud * 1.2 : 1.5;
        float away = abs(spot.y - crest.x) / sqrt(1.0 + crest.y * crest.y);
        if (beyond > 0.0) {
            // past the straight run the line follows the corner, a hair inside it
            vec2 q = vec2(beyond, spot.y - (extent.y - corner));
            away = q.y < 0.0 || corner < 0.75 ? 1e3 : abs(length(q) - (corner - 0.75));
        }
        a = stroke(away, wide) * ink(line, y);
        float under = kind > 1.5 ? clamp(1.0 - (extent.y - spot.y) / max(3.0, loud * extent.y), 0.0, 1.0) * (0.18 + loud * 0.20)
            : clamp((spot.y - crest.x) / pixel + 0.5, 0.0, 1.0) * ink(body, y);
        if (beyond <= 0.0) a += under * (1.0 - a);
    }
    if (spot.x > played) a *= 0.38;
    a *= clamp(min(spot.x, extent.x - spot.x) / fade, 0.0, 1.0);
    fragColor = color * (a * qt_Opacity);
}
