shader_type spatial;

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 color_shallow : source_color = vec3(0.05, 0.25, 0.35);
uniform vec3 color_deep    : source_color = vec3(0.02, 0.12, 0.2);

uniform float shallow_level = 2.0;   // 高度差影响
uniform float transparency : hint_range(0.0, 1.0) = 0.85;

uniform sampler2D normal_a;
uniform sampler2D normal_b;

uniform float normal_scale = 0.05;
uniform float wave_speed_a = 0.03;
uniform float wave_speed_b = 0.02;

uniform float normal_strength = 0.4;
uniform float metallic = 0.0;
uniform float roughness = 0.2;

varying vec2 world_uv;

void vertex() {
    world_uv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {

    // --------------------------
    // 双层滚动法线（波浪效果）
    // --------------------------

    vec2 uv1 = world_uv * normal_scale + vec2(TIME * wave_speed_a, 0.0);
    vec2 uv2 = world_uv * normal_scale + vec2(0.0, TIME * wave_speed_b);

    vec3 n1 = texture(normal_a, uv1).rgb * 2.0 - 1.0;
    vec3 n2 = texture(normal_b, uv2).rgb * 2.0 - 1.0;

    vec3 blended_normal = normalize(mix(vec3(0.0,1.0,0.0), normalize(n1 + n2), normal_strength));
    NORMAL = blended_normal;

    // --------------------------
    // 深浅水渐变（基于视距）
    // --------------------------

    float depth_factor = clamp(length(VIEW) / shallow_level, 0.0, 1.0);
    vec3 water_color = mix(color_shallow, color_deep, depth_factor);

    ALBEDO = water_color;
    METALLIC = metallic;
    ROUGHNESS = roughness;
    ALPHA = transparency;
}
