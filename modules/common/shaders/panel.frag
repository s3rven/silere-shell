#version 440
// a soft pool of light on a panel, inside its rounded corners (PanelLight)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    // where it falls from, and how far it carries along and across
    vec2 from;
    vec2 reach;
    vec2 extent;
    vec4 light;
};

void main() {
    vec2 p = qt_TexCoord0 * extent;
    float far = length((p - from) / reach);
    if (far >= 1.0) {
        fragColor = vec4(0.0);
        return;
    }
    // level at both ends, so neither the middle nor the rim shows as a ring
    float fall = 1.0 - far * far * (3.0 - 2.0 * far);
    vec2 corner = abs(p - 0.5 * extent) - 0.5 * extent + radius;
    float edge = length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0) - radius;
    fall *= clamp(0.5 - edge, 0.0, 1.0);
    vec4 lit = light * fall * qt_Opacity;
    // so faint a ramp has fewer steps than pixels, and each step would show as a band: half a step of noise hides them
    float noise = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    fragColor = lit + (lit.a > 0.0 ? noise / 255.0 : 0.0);
}
