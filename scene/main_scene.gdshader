shader_type spatial;
render_mode cull_back;

// ===== 参数 =====
uniform float noise_scale = 0.05;
uniform float intensity = 0.15;

// ===== 传递 world 坐标 =====
varying vec3 v_world_pos;

void vertex() {
    v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// ===== hash =====
float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// ===== 平滑 value noise =====
float value_noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);

    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));

    vec2 u = f * f * (3.0 - 2.0 * f);

    return mix(a, b, u.x)
         + (c - a) * u.y * (1.0 - u.x)
         + (d - b) * u.x * u.y;
}

void fragment() {

    vec3 base_color = ALBEDO;

    vec2 world_xz = v_world_pos.xz * noise_scale;

    float n = value_noise(world_xz);
    n = n * 2.0 - 1.0;

    float shade = 1.0 + n * intensity;

    ALBEDO = base_color * shade;
}