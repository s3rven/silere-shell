// what spectrum.vert and spectrum.frag are both given: one block, so they cannot disagree on it
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // what a device pixel measures in the item's own units
    float pixel;
    vec2 extent;
    vec4 color;
    // the straight run's two ends and the line levels rise from, then how far a full one rises
    vec4 run;
    // 0 a wave, 1 bars, 2 a pulse
    float kind;
    float bars;
    float barWidth;
    // the corner a rim turns at each end, under 0 where there is no rim to follow
    float corner;
    // the level's mean, which a pulse breathes with
    float loud;
    // where playback stands: what lies ahead of it is dimmed
    float played;
    float fade;
    // the heights the ink changes at, as shares of the item's, and how strong it is at the top, at each and at the foot
    vec2 knees;
    vec4 line;
    vec4 body;
    mat4 levelsA;
    mat4 levelsB;
    mat4 levelsC;
    mat4 levelsD;
    mat4 levelsE;
    mat4 levelsF;
};
