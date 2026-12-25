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
    vec3 c = mix(vec3(0.98, 0.52, 0.36), vec3(0.23, 0.13, 0.42), smoothstep(0.75, 0.0, uv.y));
    vec2 sun = vec2(x - ratio * 0.66, uv.y - 0.40);
    c += vec3(1.0, 0.72, 0.42) * (smoothstep(0.092, 0.086, length(sun)) * 0.75 + 0.18 * exp(-length(sun) * 4.0));
    for (int i = 0; i < 6; i++) {
        float k = float(i);
        float line = 0.46 + k * 0.095 + 0.030 * sin(x * (2.6 - k * 0.22) + time * (0.16 + k * 0.05) + k * 1.9)
                   + 0.014 * sin(x * (5.1 + k) - time * (0.21 + k * 0.03) + k);
        float in_wave = smoothstep(line - 0.002, line + 0.002, uv.y);
        vec3 tone = mix(vec3(0.62, 0.27, 0.45), vec3(0.055, 0.045, 0.16), k / 5.0);
        tone += vec3(0.20, 0.10, 0.10) * exp(-(uv.y - line) * 34.0) * (1.0 - k / 7.0);
        c = mix(c, tone, in_wave);
    }
    fragColor = vec4(grain(c), 1.0) * qt_Opacity;
}
