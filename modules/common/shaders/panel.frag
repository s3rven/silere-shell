#version 440
// a soft pool of light on a panel, inside its rounded corners, and the pattern it falls on (PanelLight)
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
    // 0 none, 1 dots, 2 a grid
    float pattern;
    float dpr;
    vec4 ink;
};

void main() {
    vec2 p = qt_TexCoord0 * extent;
    float far = length((p - from) / reach);
    if (far >= 1.0 && pattern < 0.5) {
        fragColor = vec4(0.0);
        return;
    }
    // level at both ends, so neither the middle nor the rim shows as a ring
    far = min(far, 1.0);
    float fall = 1.0 - far * far * (3.0 - 2.0 * far);
    vec2 corner = abs(p - 0.5 * extent) - 0.5 * extent + radius;
    float edge = length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0) - radius;
    float inside = clamp(0.5 - edge, 0.0, 1.0);
    vec4 lit = light * fall;
    if (pattern > 0.5) {
        // counted in whole pixels of the screen, or every few cells one would be drawn wider than the rest
        float pitch = floor((pattern < 1.5 ? 14.0 : 24.0) * dpr + 0.5);
        vec2 cell = mod(floor(p * dpr + 0.01), pitch) - floor(0.5 * pitch);
        float mark = pattern < 1.5 ? clamp(0.72 * dpr + 0.5 - length(cell), 0.0, 1.0)
            : max(1.0 - min(abs(cell.x), 1.0), 1.0 - min(abs(cell.y), 1.0));
        lit += ink * mark * (0.5 + 0.5 * fall) * (1.0 - lit.a);
    }
    lit *= inside * qt_Opacity;
    // so faint a ramp has fewer steps than pixels, and each step would show as a band: half a step of noise hides them
    float noise = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    fragColor = lit + (lit.a > 0.0 ? noise / 255.0 : 0.0);
}
