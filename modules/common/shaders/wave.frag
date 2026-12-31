#version 440
// a sine with round ends, `thick` wide, that swells from and settles back to the centre line (WaveLine)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // what a device pixel measures in the item's own units
    float pixel;
    vec2 extent;
    vec4 color;
    // where the line starts, how long it is, and how much of each end its swell takes
    vec3 span;
    float thick;
    float amplitude;
    // radians a unit, and those it has flowed on
    float turn;
    float shift;
    // a glow round the line, and with it a start that is fainter than its end
    float halo;
};

// height off the centre line and its slope, at `d` along the line
vec2 curve(float d) {
    vec2 t = clamp(vec2(d, span.y - d) / max(span.z, 1e-4), 0.0, 1.0);
    vec2 e = t * t * (3.0 - 2.0 * t);
    vec2 s = 6.0 * t * (1.0 - t) / max(span.z, 1e-4);
    float a = d * turn - shift;
    return amplitude * vec2(e.x * e.y * sin(a),
        (s.x * e.y - e.x * s.y) * sin(a) + e.x * e.y * turn * cos(a));
}

void main() {
    vec2 p = vec2(qt_TexCoord0.x * extent.x - span.x, (qt_TexCoord0.y - 0.5) * extent.y);
    // the nearest point of the line: straight above or below it first, then one step along the slope there
    float d = clamp(p.x, 0.0, span.y);
    vec2 c = curve(d);
    d = clamp(d + ((p.x - d) + (p.y - c.x) * c.y) / (1.0 + c.y * c.y), 0.0, span.y);
    c = curve(d);
    vec2 off = vec2(p.x - d, p.y - c.x);
    // across the line where it runs on, and from its end where it stops
    float away = d > 0.0 && d < span.y ? abs(off.y - off.x * c.y) / sqrt(1.0 + c.y * c.y) : length(off);
    float cover = clamp((thick * 0.5 - away) / pixel + 0.5, 0.0, 1.0);
    if (halo > 0.0) {
        float along = clamp(p.x / max(span.y, 1.0), 0.0, 1.0);
        float soft = max(away - thick * 0.5, 0.0) / (0.5 * extent.y - thick * 0.5);
        cover = cover * mix(0.50, 1.0, along) + (1.0 - cover) * halo * along * along * pow(max(1.0 - soft, 0.0), 3.0);
    }
    fragColor = color * (cover * qt_Opacity);
}
