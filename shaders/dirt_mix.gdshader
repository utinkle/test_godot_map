shader_type spatial;

// ==========================================
// 1. 材质与噪声输入
// ==========================================
uniform sampler2D moisture_map;      // 宏观湿度图 (大尺度，极低频)
uniform sampler2D dirt_detail_noise; // 泥土细节斑纹 (中低频 Simplex)
uniform sampler2D grass_stroke_noise;// 草地手绘笔触 (高频 Simplex)

// ==========================================
// 2. 核心调色盘 (随时在材质面板微调)
// ==========================================
uniform vec3 dirt_dry_color : source_color = vec3(0.65, 0.55, 0.45); // 干燥缺水时的偏白泥土
uniform vec3 dirt_wet_color : source_color = vec3(0.25, 0.18, 0.12); // 极度湿润时的深黑褐色
uniform vec3 grass_base_color : source_color = vec3(0.35, 0.60, 0.25); // 草地主色
uniform vec3 grass_highlight_color : source_color = vec3(0.45, 0.75, 0.30); // 草地笔触亮色

// ==========================================
// 3. 游戏级控制参数
// ==========================================
const float CLIMATE_SCALE = 512.0;       // 气候图覆盖的世界大小
uniform float dirt_uv_scale = 0.2;       // 泥土斑纹的缩放
uniform float grass_uv_scale = 1.0;      // 草地笔触的缩放
uniform float grass_threshold = 0.45;    // 草地出现的基准湿度阈值 (0.0~1.0)
uniform float edge_bevel_size = 0.08;    // 边缘圆角/磨损的宽度

varying vec3 world_pos;
varying vec3 world_normal;

// 极简三面投影采样
vec4 triplanar_sample(sampler2D tex, vec3 w_pos, vec3 blend) {
    vec4 cx = texture(tex, w_pos.zy);
    vec4 cy = texture(tex, w_pos.xz);
    vec4 cz = texture(tex, w_pos.xy);
    return cx * blend.x + cy * blend.y + cz * blend.z;
}

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = abs(NORMAL);
}

void fragment() {
    // --- 基础三面投影权重 ---
    vec3 blending = pow(world_normal, vec3(8.0));
    blending /= dot(blending, vec3(1.0));
    
    // ==========================================
    // 步骤 A：获取环境与噪声数据
    // ==========================================
    vec2 climate_uv = world_pos.xz / CLIMATE_SCALE;
    float moisture = texture(moisture_map, climate_uv).r;
    
    // 泥土的黑白斑纹噪声 (用于提亮和压暗)
    float dirt_pattern = triplanar_sample(dirt_detail_noise, world_pos * dirt_uv_scale, blending).r;
    
    // ==========================================
    // 步骤 B：纯正的泥土渲染 (无缝且自然)
    // ==========================================
    // 1. 根据湿度计算基础色 (湿度越高，越靠近黑褐色)
    vec3 base_dirt = mix(dirt_dry_color, dirt_wet_color, moisture);
    
    // 2. 利用噪声乘以基础色，产生深浅不一的斑块 (极其自然的融合)
    // dirt_pattern 通常在 0~1 之间。我们将其映射到 0.6 ~ 1.4 的乘数
    float dirt_multiplier = mix(0.6, 1.4, dirt_pattern);
    vec3 final_dirt = base_dirt * dirt_multiplier;

    // ==========================================
    // 步骤 C：硬边缘随机草皮 (非线性停止)
    // ==========================================
    // 1. 草皮的出现判定：当 (湿度 + 边缘扰动) 大于阈值时，直接出现草皮
    // 使用 dirt_pattern 作为扰动，让草皮的边缘呈现不规则的犬牙交错状
    float grass_growth_factor = moisture + (dirt_pattern * 0.3 - 0.15);
    float is_grass = step(grass_threshold, grass_growth_factor); // 核心：step 产生绝对的硬边缘
    
    // 限制：草只能长在朝上的面
    is_grass *= step(0.5, world_normal.y);
    
    // 2. 草地的内部手绘细节 (线条感)
    // 我们在 XZ 平面上拉伸噪声的采样，形成类似划痕/排线的笔触感
    vec3 stretched_pos = vec3(world_pos.x * 2.0, world_pos.y, world_pos.z * 0.5);
    float grass_strokes = triplanar_sample(grass_stroke_noise, stretched_pos * grass_uv_scale, blending).r;
    
    // 用硬切的方式将草地分为基色和高光笔触色
    float stroke_mask = step(0.6, grass_strokes);
    vec3 final_grass = mix(grass_base_color, grass_highlight_color, stroke_mask);
    
    // 让草地也受到一点点底层泥土深浅的影响，增加层次感
    final_grass *= mix(0.85, 1.15, dirt_pattern);

    // ==========================================
    // 步骤 D：视觉倒角与边缘磨损 (黑魔法)
    // ==========================================
    // 取世界坐标的小数部分，范围 0.0 ~ 1.0。0 和 1 就是体素方块的物理边缘
    vec3 local_pos = fract(world_pos);
    
    // 计算距离最近边缘的距离 (0.0 表示在边缘，0.5 表示在方块中心)
    vec3 dist_to_edge = min(local_pos, 1.0 - local_pos);
    
    // 找出一个面上距离边缘最近的值
    float min_dist = min(min(dist_to_edge.x, dist_to_edge.y), dist_to_edge.z);
    
    // 制造一个边缘遮罩 (靠近边缘时为 1，中心为 0)
    float edge_mask = 1.0 - smoothstep(0.0, edge_bevel_size, min_dist);
    
    // 1. 颜色上的边缘高亮 (手绘风常见的边缘磨损白边)
    vec3 edge_highlight_color = mix(final_dirt, vec3(1.0), 0.15); // 稍微提亮
    final_dirt = mix(final_dirt, edge_highlight_color, edge_mask);
    
    // 2. 法线上的视觉弯曲 (核心倒角效果)
    // 根据离边缘的方向，向外推法线
    vec3 edge_dir = (local_pos - 0.5) * 2.0; 
    vec3 fake_bevel_normal = normalize(NORMAL + edge_dir * edge_mask * 1.5);

    // ==========================================
    // 最终输出整合
    // ==========================================
    ALBEDO = mix(final_dirt, final_grass, is_grass);
    
    // 如果是草地，法线朝上；如果是泥土，应用我们的倒角法线
    NORMAL_MAP = mix(fake_bevel_normal, vec3(0.0, 0.0, 1.0), is_grass);
    
    ROUGHNESS = 0.85; // 手绘风通常比较哑光
    SPECULAR = 0.1;
}