// the one colour an icon stands for: its average, where what has colour counts for more than its greys and its gaps
vec3 markColour(sampler2D mark) {
    vec4 sum = vec4(0.0);
    for (int i = 0; i < 16; i++) {
        vec4 c = texture(mark, vec2(0.2 + 0.2 * mod(float(i), 4.0), 0.2 + 0.2 * floor(float(i) / 4.0)));
        float weight = 0.04 + max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
        sum += c * weight;
    }
    return sum.rgb / max(sum.a, 0.001);
}
