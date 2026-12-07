#version 440

// Fades what's drawn out towards the top and bottom edges, over the top `fadeTop` and the
// bottom `fadeBottom` of its height (0..1), so rows scrolled past a clip go softly instead
// of being cut.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,300 es,120,150,330" --hlsl 50 --msl 12 -o edgefade.frag.qsb edgefade.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float fadeTop;
    float fadeBottom;
};

layout(binding = 1) uniform sampler2D source;

void main() {
    float y = qt_TexCoord0.y;
    float a = fadeTop > 0.0 ? smoothstep(0.0, fadeTop, y) : 1.0;
    if (fadeBottom > 0.0)
        a *= smoothstep(0.0, fadeBottom, 1.0 - y);
    fragColor = texture(source, qt_TexCoord0) * a * qt_Opacity;
}
