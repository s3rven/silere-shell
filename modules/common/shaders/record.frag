#version 440
// a record in its light: grooves that glint as they turn, a sheen in the cover's own colours, and the cover on its label
// (Record). The sleeve it comes out of lies over the left of it and throws its shadow there
#extension GL_GOOGLE_include_directive : require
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
    // the sleeve's edge, from the middle of the record
    float lip;
    vec4 base;
    vec4 shine;
    vec4 plate;
    // the angle it has turned by, as its cosine and sine
    vec2 turn;
    // how far the cover that fades in hides the one before it, and that one's own opacity
    float over;
    float under;
    // the pixels of each, a wide one cut to a square
    vec2 nextGrain;
    vec2 lastGrain;
    // 1 with the player's icon on the label, for a track without a cover
    float marked;
};
layout(binding = 1) uniform sampler2D next;
layout(binding = 2) uniform sampler2D last;
layout(binding = 3) uniform sampler2D mark;
#include "mark.glsl"

float noise(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

// the cover at a place in it, from -0.5 to 0.5 each way
vec4 cover(vec2 at) {
    vec4 a = texture(next, 0.5 + at * min(nextGrain.x, nextGrain.y) / nextGrain) * over;
    vec4 b = texture(last, 0.5 + at * min(lastGrain.x, lastGrain.y) / lastGrain) * under;
    return a + b * (1.0 - a.a);
}

void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * side;
    float far = length(p), rim = 0.5 * side;
    float inside = clamp((rim - far) / pixel + 0.5, 0.0, 1.0);
    if (inside <= 0.0 || p.x < lip - 24.0) {
        fragColor = vec4(0.0);
        return;
    }
    vec2 way = p / max(far, 0.001);
    vec2 turned = vec2(p.x * turn.x + p.y * turn.y, p.y * turn.x - p.x * turn.y);
    float within = clamp((label - far) / pixel + 0.5, 0.0, 1.0);
    vec3 stands = marked > 0.5 ? markColour(mark) : vec3(0.0);
    vec3 colour;
    if (within < 1.0) {
        // from the label's edge to the rim: nothing is cut in the first and the last of it, nor between the tracks
        float at = (far - label) / (rim - label);
        float cut = smoothstep(0.05, 0.09, at) * (1.0 - smoothstep(0.93, 0.96, at));
        for (int i = 1; i < 4; i++) cut *= smoothstep(0.006, 0.022, abs(at - 0.06 - 0.225 * float(i) - 0.03 * noise(float(i))));
        // a groove is three pixels wide, or it shimmers against the screen's own grid
        float ring = far / (3.0 * pixel), cell = floor(ring + 0.5);
        float groove = (0.5 + 0.5 * cos(6.2831853 * ring)) * (0.45 + 0.55 * noise(cell)) * cut;
        // each groove is cut a little deeper on one side, and that side comes round: the light flickers along with it
        float spot = dot(turned / max(far, 0.001), vec2(cos(cell * 2.4), sin(cell * 2.4)));
        // two wedges of light across the disc, and a fainter pair beside them
        float wedge = pow(abs(dot(way, vec2(0.752, -0.659))), 14.0) + 0.40 * pow(abs(dot(way, vec2(0.814, 0.581))), 30.0);
        wedge *= mix(0.55, 0.30 + 0.45 * groove + 0.30 * spot * spot * cut, cut);
        // the light a cover gives back, taken from the side of it that faces there
        vec4 own = cover(0.36 * way);
        if (marked > 0.5) own += vec4(stands, 1.0) * (1.0 - own.a);
        vec3 sheen = mix(shine.rgb, clamp(own.rgb / max(own.a, 0.001) * 1.25, 0.0, 1.0), 0.62 * step(0.01, own.a));
        float edge = smoothstep(rim - 2.4 * pixel, rim - 0.8 * pixel, far);
        colour = mix(base.rgb, shine.rgb, 0.05 * groove + 0.13 * edge);
        colour = mix(colour, sheen, clamp(0.46 * wedge + 0.10 * edge * max(0.0, -way.y), 0.0, 1.0));
    }
    if (within > 0.0) {
        vec2 at = turned / (2.0 * label);
        vec4 on = plate;
        if (marked > 0.5) {
            on.rgb = mix(on.rgb, stands, 0.5) * 0.72;
            vec2 m = at / 0.66;
            if (max(abs(m.x), abs(m.y)) < 0.5) {
                vec4 icon = texture(mark, 0.5 + m);
                on = icon + on * (1.0 - icon.a);
            }
        } else {
            // two printed lines, or a plain label would not show that it turns
            float line = smoothstep(0.018, 0.0, abs(length(at) - 0.33)) * step(0.55, abs(at.x) / max(length(at), 0.001));
            on.rgb = mix(on.rgb, shine.rgb, 0.30 * line);
        }
        vec4 c = cover(at);
        on = c + on * (1.0 - c.a);
        // pressed in a little at its edge
        on.rgb *= 1.0 - 0.28 * smoothstep(label - 2.5 * pixel, label, far);
        colour = mix(colour, on.rgb, within);
    }
    // the hole in the middle
    float hole = max(1.6, 0.017 * side);
    colour = mix(base.rgb * 0.6, colour, clamp((far - hole) / pixel + 0.5, 0.0, 1.0));
    // the sleeve's shadow
    colour *= 1.0 - 0.62 * exp(-max(p.x - lip, 0.0) / (0.055 * side));
    fragColor = vec4(colour, 1.0) * inside * qt_Opacity;
}
