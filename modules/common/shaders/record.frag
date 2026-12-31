#version 440
// a record: grooves, the plain rings between tracks, the light that stays put, and the cover that turns under it (Record)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float side;
    // one pixel of the screen
    float pixel;
    // the label's radius
    float label;
    vec4 base;
    vec4 shine;
    // the label's angle, as its cosine and sine
    vec2 turn;
    // how far the cover that fades in hides the one before it, and that one's own opacity
    float over;
    float under;
    // the pixels of each, a wide one cut to a square
    vec2 nextGrain;
    vec2 lastGrain;
};
layout(binding = 1) uniform sampler2D next;
layout(binding = 2) uniform sampler2D last;

float noise(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * side;
    float far = length(p), rim = 0.5 * side;
    float inside = clamp((rim - far) / pixel + 0.5, 0.0, 1.0);
    if (inside <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }
    // what stands on the label where there is no cover lies under this item
    float within = clamp((label - far) / pixel + 0.5, 0.0, 1.0);
    vec4 cover = vec4(0.0);
    if (within > 0.0 && over + under > 0.0) {
        vec2 at = vec2(p.x * turn.x + p.y * turn.y, p.y * turn.x - p.x * turn.y) / (2.0 * label);
        vec4 a = texture(next, 0.5 + at * min(nextGrain.x, nextGrain.y) / nextGrain) * over;
        vec4 b = texture(last, 0.5 + at * min(lastGrain.x, lastGrain.y) / lastGrain) * under;
        cover = a + b * (1.0 - a.a);
        if (within >= 1.0) {
            fragColor = cover * qt_Opacity;
            return;
        }
    }
    // from the label's edge to the rim: nothing is cut in the first and the last of it, nor between the tracks
    float at = (far - label) / (rim - label);
    float cut = smoothstep(0.06, 0.10, at) * (1.0 - smoothstep(0.94, 0.97, at));
    for (int i = 1; i < 4; i++) cut *= smoothstep(0.004, 0.018, abs(at - 0.06 - 0.225 * float(i) - 0.03 * noise(float(i))));
    // a groove is three pixels wide, or it shimmers against the screen's own grid
    float ring = far / (3.0 * pixel);
    float groove = (0.5 + 0.5 * cos(6.2831853 * ring)) * (0.45 + 0.55 * noise(floor(ring + 0.5))) * cut;
    // two wedges of light across the disc, and a fainter pair beside them
    float way = atan(p.y, p.x);
    float light = pow(abs(cos(way + 0.72)), 22.0) + 0.45 * pow(abs(cos(way - 0.62)), 40.0);
    light *= 0.35 + 0.65 * mix(1.0, groove, cut);
    float edge = smoothstep(rim - 2.2 * pixel, rim - 0.8 * pixel, far);
    float lit = 0.055 * groove + 0.20 * light + 0.16 * edge;
    vec3 colour = mix(base.rgb, shine.rgb, clamp(lit, 0.0, 1.0));
    fragColor = mix(vec4(colour, 1.0), cover, within) * inside * qt_Opacity;
}
