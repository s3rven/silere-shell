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
    // 0 none, 1 dots, 2 a grid, 3 contour lines, 4 more lights
    float pattern;
    float dpr;
    vec4 ink;
    // the colours of the lights beside the first
    vec4 second;
    vec4 third;
};

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// a smooth ground of hills, from 0 to 1
float hills(vec2 p) {
    vec2 c = floor(p), f = p - c;
    f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(mix(hash(c), hash(c + vec2(1.0, 0.0)), f.x), mix(hash(c + vec2(0.0, 1.0)), hash(c + vec2(1.0, 1.0)), f.x), f.y);
}
float height(vec2 p) { return 0.72 * hills(p) + 0.28 * hills(p * 2.1 + 17.3); }

// how much of a light shows at `far` of its reach: level at both ends, so neither the middle nor the rim is a ring
float pool(float far) {
    far = min(far, 1.0);
    return 1.0 - far * far * (3.0 - 2.0 * far);
}

void main() {
    vec2 p = qt_TexCoord0 * extent;
    float far = length((p - from) / reach);
    if (far >= 1.0 && pattern < 0.5) {
        fragColor = vec4(0.0);
        return;
    }
    float fall = pool(far);
    vec2 corner = abs(p - 0.5 * extent) - 0.5 * extent + radius;
    float edge = length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0) - radius;
    float inside = clamp(0.5 - edge, 0.0, 1.0);
    vec4 lit = light * fall;
    if (pattern > 3.5) {
        vec2 at = p / extent;
        lit += second * pool(length((at - vec2(1.02, 0.30)) / vec2(0.75, 0.70)));
        lit += third * pool(length((at - vec2(0.22, 1.05)) / vec2(0.85, 0.62)));
    } else if (pattern > 2.5) {
        // the height at each place, and how fast it changes there, which keeps a line as thin on a slope as on a plain
        vec2 q = p / 190.0;
        const float e = 0.01;
        float h = height(q) * 13.0;
        vec2 slope = vec2(height(q + vec2(e, 0.0)) * 13.0 - h, height(q + vec2(0.0, e)) * 13.0 - h) / (e * 190.0);
        float away = abs(fract(h - 0.5) - 0.5) / max(length(slope), 0.004);
        float line = clamp(0.5 * 1.1 + 0.5 - away * dpr, 0.0, 1.0);
        // every fourth is a clearer one, as on a map
        float tall = step(3.5, mod(floor(h + 0.5), 4.0) + 1.0);
        lit += ink * line * (0.55 + 0.45 * tall) * (0.5 + 0.5 * fall) * (1.0 - lit.a);
    } else if (pattern > 0.5) {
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
