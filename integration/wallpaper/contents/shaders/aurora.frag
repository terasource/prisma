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
    float x = uv.x * ratio;
    vec3 c = mix(vec3(0.008, 0.012, 0.035), vec3(0.015, 0.05, 0.075), uv.y);
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        float drift = clouds(vec2(x * (1.1 + 0.4 * k) + time * 0.035 * (1.0 + 0.3 * k), time * 0.045 + k * 9.0));
        float edge = 0.30 + 0.13 * k + (drift - 0.5) * 0.55;
        float above = edge - uv.y;
        float curtain = above > 0.0 ? exp(-above * 5.0) : exp(above * 38.0);
        float rays = 0.55 + 0.45 * noise(vec2(x * 16.0 + time * 0.22 + k * 31.0, uv.y * 0.8 + time * 0.08));
        vec3 tone = i == 0 ? vec3(0.10, 0.95, 0.62) : i == 1 ? vec3(0.12, 0.62, 0.95) : vec3(0.58, 0.26, 0.95);
        c += tone * curtain * rays * (0.42 - 0.09 * k);
    }
    fragColor = vec4(grain(c), 1.0) * qt_Opacity;
}
