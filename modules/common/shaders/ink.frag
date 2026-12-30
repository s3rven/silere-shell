#version 440
#extension GL_GOOGLE_include_directive : require
// a level bar's words in one of their two inks: only what is under water, or only what is over it (LevelBar)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float pixel;
    vec2 extent;
    vec3 waves;
    float inset;
    float level;
    // 1 for the words under water, 0 for those over it
    float sunk;
};
layout(binding = 1) uniform sampler2D source;

#include "water.glsl"

void main() {
    float under = clamp(below(qt_TexCoord0 * extent, extent, inset, level, waves) / pixel + 0.5, 0.0, 1.0);
    fragColor = texture(source, qt_TexCoord0) * (mix(1.0 - under, under, sunk) * qt_Opacity);
}
