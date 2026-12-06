#version 440

// The played part of a progress line, drawn as a round-capped stroke along a sine
// wave that flattens near both ends. Drawn here on the GPU, so moving the wave only
// changes "phase" (no repainting on the CPU every frame).
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,300 es,120,150,330" --hlsl 50 --msl 12 -o wave.frag.qsb wave.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 colour;
    float thick;
    float amp;
    float phase;
    float wavelength;
    float taper;
    float w;
    float h;
};

float curveY(float x, float x0, float x1, float mid) {
    float edge = clamp(min((x - x0) / taper, (x1 - x) / taper), 0.0, 1.0);
    return mid + sin(x / wavelength * 6.28318530718 - phase) * amp * edge;
}

void main() {
    vec2 p = qt_TexCoord0 * vec2(w, h);
    float r = thick * 0.5;
    float x0 = r;
    float x1 = max(r, w - r);
    float mid = h * 0.5;
    // The nearest point of the curve is within reach of this pixel or it isn't covered;
    // clamping the samples to the ends gives the round caps.
    float reach = r + 1.5;
    float d = 1e6;
    for (int i = 0; i <= 24; ++i) {
        float xs = clamp(p.x - reach + float(i) * (reach / 12.0), x0, x1);
        d = min(d, distance(p, vec2(xs, curveY(xs, x0, x1, mid))));
    }
    float aa = max(fwidth(p.x), 0.001);
    float cov = w < thick ? 0.0 : clamp((r - d) / aa + 0.5, 0.0, 1.0);
    fragColor = vec4(colour.rgb * colour.a, colour.a) * (cov * qt_Opacity);
}
