shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// 泥土方块着色器，支持泥裂纹理和湿度效果

// 基础颜色
uniform vec3 base_color : source_color = vec3(0.4, 0.3, 0.2);
uniform vec3 wet_color : source_color = vec3(0.2, 0.15, 0.1);

// 金属和粗糙度
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.8;

// 泥裂纹理参数
uniform float crack_scale : hint_range(0.1, 10.0) = 2.0;
uniform float crack_intensity : hint_range(0.0, 1.0) = 0.3;
uniform float crack_depth : hint_range(0.0, 1.0) = 0.2;

// 环境光遮蔽
uniform float ao_intensity : hint_range(0.0, 1.0) = 0.5;

void fragment() {
	// 获取UV坐标（每个方块1x1）
	vec2 uv = fract(UV);

	// 获取世界坐标用于程序化纹理
	vec3 world_pos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 world_uv = world_pos + VERTEX;

	// 生成泥裂效果（Voronoi类型）
	// 使用多层噪声创建自然的泥裂纹理
	vec3 crack_pos = world_uv * crack_scale;

	// 层1：大型裂纹
	float crack_1 = sin(crack_pos.x * 2.0) * sin(crack_pos.z * 2.0) * 0.5 + 0.5;
	crack_1 = smoothstep(0.3, 0.7, crack_1);

	// 层2：中等裂纹（使用不同频率）
	float crack_2 = sin(crack_pos.x * 5.0) * sin(crack_pos.z * 5.0) * 0.5 + 0.5;
	crack_2 = smoothstep(0.35, 0.65, crack_2);

	// 层3：细微裂纹
	float crack_3 = fract(sin(crack_pos.x * 11.0) * 43758.5453);
	crack_3 += fract(sin(crack_pos.z * 11.0) * 43758.5453);
	crack_3 = smoothstep(0.4, 0.6, fract(crack_3));

	// 组合裂纹层
	float crack_pattern = crack_1 * 0.5 + crack_2 * 0.3 + crack_3 * 0.2;
	crack_pattern = pow(crack_pattern, 2.0) * crack_intensity;

	// 基础颜色混合（根据湿度）
	vec3 albedo = mix(base_color, wet_color, crack_pattern);

	// 颜色变化（基于世界位置）
	float color_variation = sin(world_uv.x * 0.5) * sin(world_uv.z * 0.5) * 0.1;
	albedo = mix(albedo, albedo * 0.9, color_variation);

	// 法线
	vec3 normal_map = vec3(0.0, 1.0, 0.0);

	// 泥裂产生的法线凹陷
	float crack_normal = crack_pattern * crack_depth;

	// 调整法线以显示裂纹深度
	normal_map.x += sin(crack_pos.x) * crack_normal * 0.1;
	normal_map.z += sin(crack_pos.z) * crack_normal * 0.1;
	normal_map = normalize(normal_map);

	NORMAL = normal_map;

	// 环境光遮蔽（裂纹区域更暗）
	float ao = mix(1.0, 1.0 - crack_normal * ao_intensity, crack_pattern);

	// 粗糙度根据湿度变化
	float final_roughness = mix(roughness, roughness * 0.7, crack_pattern);

	// 输出
	ALBEDO = albedo;
	ROUGHNESS = final_roughness;
	METALLIC = metallic;
	AO = ao;
	AO_LIGHT_AFFECT = ao_intensity;
}
