shader_type spatial;

render_mode cull_back, depth_draw_opaque;

uniform sampler2D dirt_texture;
uniform float crack_strength = 0.3;
uniform float texture_scale = 4.0;

void fragment() {
    vec2 uv = UV * texture_scale;

    vec3 base = texture(dirt_texture, uv).rgb;

    // 简单裂纹效果（基于噪声）
    float noise = fract(sin(dot(uv ,vec2(12.9898,78.233))) * 43758.5453);
    float crack = smoothstep(0.45, 0.5, noise);

    vec3 cracked = mix(base, vec3(0.1, 0.07, 0.04), crack * crack_strength);

    ALBEDO = cracked;
}
