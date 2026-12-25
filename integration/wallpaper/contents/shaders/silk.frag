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
    vec2 p = qt_TexCoord0 * vec2(ratio, 1.0) * 1.4;
    float t = time * 0.05;
    vec2 q = vec2(clouds(p + t), clouds(p + vec2(5.2, 1.3) - t));
    vec2 r = vec2(clouds(p + 2.2 * q + vec2(1.7, 9.2) + 0.7 * t), clouds(p + 2.2 * q + vec2(8.3, 2.8) - 0.5 * t));
    float f = clouds(p + 2.6 * r);
    vec3 c = mix(vec3(0.025, 0.02, 0.07), vec3(0.20, 0.10, 0.62), smoothstep(0.15, 0.75, f));
    c = mix(c, vec3(0.92, 0.22, 0.48), smoothstep(0.42, 0.95, length(q)) * 0.62);
    c = mix(c, vec3(1.0, 0.60, 0.30), smoothstep(0.52, 0.80, r.y) * 0.72);
    float fold = abs(sin(f * 14.0 + r.x * 6.0));
    c *= 0.62 + 0.5 * fold;
    fragColor = vec4(grain(c * c * 1.25), 1.0) * qt_Opacity;
}
