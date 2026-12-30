// the bent surface of a level bar, shared by water.frag and ink.frag
const float PI = 3.14159265;

// how far below the surface a point is, square to it where it stands; `waves` are the heights of three standing waves,
// which are highest at the walls
float below(vec2 p, vec2 extent, float inset, float level, vec3 waves) {
    float a = PI * clamp((p.y - inset) / max(extent.y - 2.0 * inset, 1.0), 0.0, 1.0);
    vec3 turns = vec3(1.0, 2.0, 3.0);
    float slope = dot(waves * turns, sin(a * turns)) * PI / max(extent.y, 1.0);
    return (level + dot(waves, cos(a * turns)) - p.x) / sqrt(1.0 + slope * slope);
}
