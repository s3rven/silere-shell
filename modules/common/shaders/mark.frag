#version 440
// the colour of an icon as light on what it stands on, strongest at one corner (CoverArt)
#extension GL_GOOGLE_include_directive : require
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // how strong it is where it starts and where it ends, and which way that is
    vec2 strength;
    vec2 way;
};
layout(binding = 1) uniform sampler2D mark;
#include "mark.glsl"

void main() {
    float at = clamp(dot(qt_TexCoord0, way), 0.0, 1.0);
    float much = mix(strength.x, strength.y, at * at * (3.0 - 2.0 * at));
    float noise = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    fragColor = (vec4(markColour(mark), 1.0) * much + noise / 255.0) * qt_Opacity;
}
