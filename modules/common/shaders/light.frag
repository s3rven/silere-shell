#version 440
// the light a picture casts on what is round it (CoverLight)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // how strong it is at the picture's edge, and how far it carries to the sides, up and down
    float strength;
    vec3 reach;
    // how far the picture that fades in covers the one before it, and that one's own opacity
    float over;
    float under;
    vec2 extent;
    // the picture, inside the item
    vec4 box;
    // the pixels of the copies below, a wide one cut to a square as the picture itself is
    vec2 nextGrain;
    vec2 lastGrain;
    // 1 for a picture cut to a disc
    float rounded;
};
layout(binding = 1) uniform sampler2D next;
layout(binding = 2) uniform sampler2D last;

// a small copy stretched this far shows its pixels as diamonds; a cubic blend of four samples leaves only its colours
vec4 smoothed(sampler2D from, vec2 grain, vec2 at) {
    vec2 p = 0.5 * grain + (at - 0.5) * min(grain.x, grain.y) - 0.5, f = fract(p);
    p -= f;
    vec2 g = 1.0 - f, a = g * g * g / 6.0, d = f * f * f / 6.0;
    vec2 b = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0, c = 1.0 - a - b - d;
    vec2 low = p - 0.5 + b / (a + b), high = p + 1.5 + d / (c + d), share = c + d;
    low /= grain; high /= grain;
    return mix(mix(texture(from, low), texture(from, vec2(high.x, low.y)), share.x),
        mix(texture(from, vec2(low.x, high.y)), texture(from, high), share.x), share.y);
}

void main() {
    vec2 p = qt_TexCoord0 * extent;
    vec2 at = clamp((p - box.xy) / box.zw, 0.0, 1.0);
    // the further up or down, the earlier the sides give way, so it ends as a pool and not as a box
    vec2 away = max(box.xy - p, p - box.xy - box.zw);
    if (rounded > 0.5) away = vec2(length(p - box.xy - 0.5 * box.zw) - 0.5 * box.z);
    // the picture covers its own middle, half of all there is to work out; its corners are open, however round
    if (max(away.x, away.y) < -32.0) {
        fragColor = vec4(0.0);
        return;
    }
    float far = max(away.y, 0.0);
    // round a disc there is no line where above ends and below begins
    float way = rounded > 0.5 ? mix(reach.y, reach.z, clamp((p.y - box.y) / box.w, 0.0, 1.0)) : p.y < box.y ? reach.y : reach.z;
    float fall = clamp(1.0 - far / way, 0.0, 1.0);
    fall *= fall * (1.0 - smoothstep(-0.9 * far - 1.0, reach.x, away.x));
    vec4 light = mix(smoothed(last, lastGrain, at) * under, smoothed(next, nextGrain, at), over);
    // colour carries further than white, which only greys the surface
    float white = min(light.r, min(light.g, light.b));
    light *= strength * (1.0 - 0.6 * white) * fall * qt_Opacity;
    // so faint a ramp has fewer steps than pixels, and each step would show as a band: half a step of noise hides them
    float noise = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    fragColor = light + (light.a > 0.0 ? noise / 255.0 : 0.0);
}
