#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float time; float ratio; };
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float clouds(vec2 p) { float v = 0.0, a = 0.5; for (int i = 0; i < 4; i++) { v += a * noise(p); p = p * 2.03 + 17.1; a *= 0.5; } return v; }
// Breaks up the steps that dark colours would show.
vec3 grain(vec3 c) { return c + (hash(gl_FragCoord.xy + fract(time)) - 0.5) / 160.0; }
void main() {
    vec2 uv = qt_TexCoord0;
    vec2 p = (uv - 0.5) * vec2(ratio, 1.0);
    float turn = time * 0.006;
    p = mat2(cos(turn), -sin(turn), sin(turn), cos(turn)) * p;
    float band = exp(-pow(abs(p.y + p.x * 0.35) * 2.6, 2.0));
    float dust = clouds(p * 3.0 + vec2(time * 0.008, 4.0));
    vec3 c = vec3(0.006, 0.008, 0.022) + band * dust * dust * mix(vec3(0.16, 0.20, 0.52), vec3(0.62, 0.26, 0.50), clouds(p * 1.7 + 8.0)) * 1.25;
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        vec2 q = p * (26.0 + k * 22.0) + k * 37.0;
        vec2 cell = floor(q), f = fract(q) - 0.5;
        float seed = hash(cell);
        float lit = step(0.80 - 0.14 * band, seed);
        vec2 off = (vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5) * 0.7;
        float size = 0.05 + 0.07 * hash(cell + 1.7);
        float blink = 0.65 + 0.35 * sin(time * (0.6 + 2.0 * seed) + seed * 60.0);
        c += lit * blink * smoothstep(size, 0.0, length(f - off)) * mix(vec3(0.75, 0.85, 1.0), vec3(1.0, 0.85, 0.7), hash(cell + 9.0)) * (1.0 - 0.2 * k);
    }
    fragColor = vec4(grain(c), 1.0) * qt_Opacity;
}
