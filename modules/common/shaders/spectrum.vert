#version 440
// one column of vertices per eighth of a level's slot, each carrying the height and the slope of the spectrum there
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 spot;
layout(location = 1) out vec2 crest;
#extension GL_GOOGLE_include_directive : require
#include "spectrum.glsl"

float slot() { return (run.y - run.x) / bars; }

// how far a level rises, along a rim eased out where the straight run meets an arc, so the line turns the corner at rest
float level(float at, float least) {
    int k = int(clamp(at, 0.0, bars - 1.0) + 0.5);
    int set = k / 16;
    int cell = k - set * 16;
    int row = cell / 4;
    int column = cell - row * 4;
    float value = set == 0 ? levelsA[column][row] : set == 1 ? levelsB[column][row] : set == 2 ? levelsC[column][row]
        : set == 3 ? levelsD[column][row] : set == 4 ? levelsE[column][row] : levelsF[column][row];
    value = (least + value * (1.0 - least)) * run.w;
    if (corner < 0.0) return value;
    vec2 ends = vec2(at + 0.5, bars - at - 0.5) * slot();
    vec2 ease = clamp(ends / min(36.0, (run.y - run.x) * 0.12), 0.0, 1.0);
    ease *= ease * (3.0 - 2.0 * ease);
    return value * ease.x * ease.y;
}

void main() {
    float cells = bars * 8.0;
    float k = floor(qt_MultiTexCoord0.x * (cells + 2.0) + 0.5);
    float s = clamp((k - 1.0) / 8.0, 0.0, bars);
    spot = vec2(k < 0.5 ? 0.0 : k > cells + 1.5 ? extent.x : run.x + s * slot(), qt_MultiTexCoord0.y * extent.y);

    float i = min(floor(s), bars - 1.0);
    float t = s - i;
    float here = level(i, 0.0);
    if (kind < 0.5) {
        // a level is the control point of a quadratic that runs from halfway to its left neighbour to halfway to its right
        float from = i > 0.5 ? 0.5 * (level(i - 1.0, 0.0) + here) : corner >= 0.0 ? 0.0 : here;
        float to = i < bars - 1.5 ? 0.5 * (here + level(i + 1.0, 0.0)) : corner >= 0.0 ? 0.0 : here;
        crest = vec2((1.0 - t) * (1.0 - t) * from + 2.0 * t * (1.0 - t) * here + t * t * to,
            2.0 * ((1.0 - t) * (here - from) + t * (to - here)) / slot());
    } else if (kind < 1.5) {
        crest = vec2(max(1.5, here), 0.0);
    } else {
        // straight from level to level, each raised a quarter so a quiet track still shows its line
        float rest = corner >= 0.0 ? 0.0 : max(1.5, loud * run.w);
        float left = floor(s - 0.5);
        float a = left < -0.5 ? rest : level(left, 0.25);
        float b = left > bars - 1.5 ? rest : level(left + 1.0, 0.25);
        float wide = left < -0.5 || left > bars - 1.5 ? 0.5 : 1.0;
        float along = left < -0.5 ? s / 0.5 : (s - left - 0.5) / wide;
        crest = vec2(mix(a, b, along), (b - a) / (wide * slot()));
    }
    crest.x = (kind > 0.5 && kind < 1.5 ? extent.y : run.z) - crest.x;
    gl_Position = qt_Matrix * vec4(spot, 0.0, 1.0);
}
