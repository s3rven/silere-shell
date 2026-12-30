#version 440
// what a clip holds, fading out over the width of each side that is cut (EdgeFadeClip)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // the left and the right fade, as shares of the width
    vec2 cut;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 ramp = clamp(vec2(qt_TexCoord0.x, 1.0 - qt_TexCoord0.x) / max(cut, vec2(1e-5)), 0.0, 1.0);
    ramp *= ramp * (3.0 - 2.0 * ramp);
    fragColor = texture(source, qt_TexCoord0) * (ramp.x * ramp.y * qt_Opacity);
}
