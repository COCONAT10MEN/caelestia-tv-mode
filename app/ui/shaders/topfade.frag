#version 440

// Fades what's drawn out towards the top edge, over the top `fade` of its height
// (0..1), so a row scrolled up under a clip goes softly instead of being cut.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,300 es,120,150,330" --hlsl 50 --msl 12 -o topfade.frag.qsb topfade.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float fade;
};

layout(binding = 1) uniform sampler2D source;

void main() {
    float a = fade > 0.0 ? smoothstep(0.0, fade, qt_TexCoord0.y) : 1.0;
    fragColor = texture(source, qt_TexCoord0) * a * qt_Opacity;
}
