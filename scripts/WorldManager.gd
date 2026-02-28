extends Node3D

@export var terrain_node: VoxelLodTerrain # 把你的 VoxelTerrain 节点拖到这里
@export var world_seed: int = 9999     # 暴露种子，方便每次生成不同世界
@export var world_size: int = 512

# 准备给 Shader 用的材质（如果你已经建好了地形材质，拖进来）
@export var terrain_material: ShaderMaterial 

var lod_images: Array[Image] = []
const MAX_LOD = 3
const SEA_LEVEL = 5.0  # 与生成器中的常量保持一致

var global_data_image: Image

func _ready():
	# 游戏一运行，立刻开始烘焙全局数据
	print("开始烘焙全局地形数据...")
	var start_time = Time.get_ticks_msec()
	
	_bake_global_map()
	_generate_lod_maps()
	_save_lod_maps_for_debug()
	
	print("烘焙完成！耗时: %d ms" % (Time.get_ticks_msec() - start_time))
	
	# 数据就绪，开始装配并启动体素引擎
	_start_voxel_engine()

func _bake_global_map():
	# 1. 初始化带种子的噪声
	var rng = RandomNumberGenerator.new()
	rng.seed = world_seed
	
	var t_noise = FastNoiseLite.new()
	t_noise.seed = world_seed
	t_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	t_noise.frequency = 0.01
	t_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	t_noise.fractal_octaves = 5

	var m_noise = FastNoiseLite.new()
	m_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	m_noise.seed = world_seed + 1 # 湿度错开种子
	m_noise.frequency = 0.006
	m_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	m_noise.fractal_octaves = 4
	m_noise.fractal_lacunarity = 2.0
	m_noise.fractal_gain = 0.5
	
	var temp_noise = FastNoiseLite.new()
	temp_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	temp_noise.seed = world_seed + 2 # 温度错开种子
	temp_noise.frequency = 0.008
	temp_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	temp_noise.fractal_octaves = 4
	temp_noise.fractal_lacunarity = 2.0
	temp_noise.fractal_gain = 0.5
	
	var shape_noise = FastNoiseLite.new()
	shape_noise.seed = world_seed + 3
	shape_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX 
	shape_noise.frequency = 0.004
	shape_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	
	var biome_noise = FastNoiseLite.new()
	biome_noise.seed = world_seed + 4
	biome_noise.frequency = 0.002 
	# 非常低频，大区域变化 
	biome_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	
	var island_radius = rng.randf_range(128.0, 384.0)
	var center = world_size / 2.0
	var sea_level = 5.0
	
	# 2. 创建高精度浮点数图像
	global_data_image = Image.create_empty(world_size, world_size, false, Image.FORMAT_RGBF)
	
	# 3. 烘焙像素数据
	for x in range(world_size):
		for z in range(world_size):
			# --- 算高度 (复用你之前的完美逻辑) ---
			var n = t_noise.get_noise_2d(x, z)
			var normalized_n = (n + 1.0) * 0.5
			var ground_shape = pow(normalized_n, 2.2)
			var biome = biome_noise.get_noise_2d(x, z)
			var is_mountainous = smoothstep(-0.2, 0.5, biome) 
			var current_height_scale = lerp(4.0, 45.0, is_mountainous)
			var base_height = ground_shape * current_height_scale
			
			var dx = x - center
			var dz = z - center
			var true_dist = sqrt(dx*dx + dz*dz)
			var warped_dist = true_dist + (shape_noise.get_noise_2d(x, z) * 60.0)
			
			var penalty = 0.0
			var safe_radius = island_radius * 0.4
			if warped_dist > safe_radius:
				var t = (warped_dist - safe_radius) / (island_radius - safe_radius)
				penalty = pow(clamp(t, 0.0, 1.0), 1.5) * 60.0
				
			var final_height = max(0.0, base_height - penalty) + sea_level
			
			# --- 算温湿度 ---
			var moisture = (m_noise.get_noise_2d(x, z) + 1.0) * 0.5 
			var temperature = (temp_noise.get_noise_2d(x, z) + 1.0) * 0.5

			# 4. 写入像素 (R=高度, G=湿度, B=温度)
			global_data_image.set_pixel(x, z, Color(final_height, moisture, temperature))
			
func _save_lod_maps_for_debug():
	for i in range(lod_images.size()):
		var img: Image = lod_images[i]
		var width = img.get_width()
		var height = img.get_height()

		# 创建三个灰度图像（RGB8）
		var img_height = Image.create(width, height, false, Image.FORMAT_RGB8)
		var img_moisture = Image.create(width, height, false, Image.FORMAT_RGB8)
		var img_temperature = Image.create(width, height, false, Image.FORMAT_RGB8)

		for x in range(width):
			for y in range(height):
				var pixel = img.get_pixel(x, y)
				
				# 高度通道 (R) - 归一化到 0~1（假设最大高度为 SEA_LEVEL+128）
				var h_norm = (pixel.r - SEA_LEVEL) / 128.0
				h_norm = clamp(h_norm, 0.0, 1.0)
				var gray_h = Color(h_norm, h_norm, h_norm)
				img_height.set_pixel(x, y, gray_h)

				# 湿度通道 (G) - 直接使用 (0~1)
				var m_norm = clamp(pixel.g, 0.0, 1.0)
				var gray_m = Color(m_norm, m_norm, m_norm)
				img_moisture.set_pixel(x, y, gray_m)

				# 温度通道 (B) - 直接使用 (0~1)
				var t_norm = clamp(pixel.b, 0.0, 1.0)
				var gray_t = Color(t_norm, t_norm, t_norm)
				img_temperature.set_pixel(x, y, gray_t)

		# 保存文件
		var file_path_h = "user://lod_height_%d.png" % i
		var file_path_m = "user://lod_moisture_%d.png" % i
		var file_path_t = "user://lod_temp_%d.png" % i

		var result_h = img_height.save_png(file_path_h)
		var result_m = img_moisture.save_png(file_path_m)
		var result_t = img_temperature.save_png(file_path_t)

		if result_h == OK:
			print("保存高度图成功: ", file_path_h)
		else:
			print("保存高度图失败: ", file_path_h, " 错误码: ", result_h)

		if result_m == OK:
			print("保存湿度图成功: ", file_path_m)
		else:
			print("保存湿度图失败: ", file_path_m, " 错误码: ", result_m)

		if result_t == OK:
			print("保存温度图成功: ", file_path_t)
		else:
			print("保存温度图失败: ", file_path_t, " 错误码: ", result_t)
			
func _generate_lod_maps():
	lod_images.clear()
	lod_images.append(global_data_image) # LOD0

	var prev_image = global_data_image

	for i in range(1, MAX_LOD + 1):
		var new_size = world_size >> i
		var img = Image.create_empty(new_size, new_size, false, Image.FORMAT_RGBF)

		for x in range(new_size):
			for z in range(new_size):
				var px = x * 2
				var pz = z * 2

				var c1 = prev_image.get_pixel(px, pz)
				var c2 = prev_image.get_pixel(px+1, pz)
				var c3 = prev_image.get_pixel(px, pz+1)
				var c4 = prev_image.get_pixel(px+1, pz+1)

				# 检查四个子像素中是否有任何一个高于海平面
				var any_above_sea = (c1.r > SEA_LEVEL or c2.r > SEA_LEVEL or 
									 c3.r > SEA_LEVEL or c4.r > SEA_LEVEL)

				var max_height = max(c1.r, c2.r, c3.r, c4.r)
				var result_height = max_height if any_above_sea else SEA_LEVEL  # 或设为 0

				# 湿度、温度仍取平均
				var avg_moisture = (c1.g + c2.g + c3.g + c4.g) * 0.25
				var avg_temp = (c1.b + c2.b + c3.b + c4.b) * 0.25

				img.set_pixel(x, z, Color(result_height, avg_moisture, avg_temp))

		lod_images.append(img)
		prev_image = img

	print("LOD maps generated with sea-level clamp")

func _start_voxel_engine():
	# 1. 实例化我们的极速版 Generator
	var script = load("res://scripts/WorldGenerator.gd")
	var generator = script.new()

	# 2. 把内存里的图传给 Generator
	generator.setup(lod_images, world_size)
	
	# 3. 赋予 Terrain，此时 Voxel 引擎才会真正开始多线程生成网格！
	terrain_node.generator = generator

	# 4. (进阶) 把图传给材质的 Shader
	if terrain_material:
		var tex = ImageTexture.create_from_image(global_data_image)
		terrain_material.set_shader_parameter("global_data_map", tex)
