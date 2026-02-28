#tool
extends VoxelGeneratorScript

var lod_images: Array
var world_size: int = 512
const SEA_LEVEL = 5

# 由 WorldManager 调用，注入数据
func setup(in_lod_images: Array, in_size: int):
	lod_images = in_lod_images
	world_size = in_size

func _get_used_channels_mask() -> int:
	return (1 << VoxelBuffer.CHANNEL_TYPE)

func _generate_block(out_buffer: VoxelBuffer, origin_in_voxels: Vector3i, lod: int):
	# 确保有对应 LOD 的图像
	if lod >= lod_images.size():
		return

	var img: Image = lod_images[lod]
	var img_size = img.get_width()  # 当前 LOD 的图像尺寸，比如 LOD0=512, LOD1=256...
	
	# 计算当前区块在世界坐标中的范围
	var block_size = out_buffer.get_size()  # 假设是 Vector3i(16,16,16)
	var origin_x = origin_in_voxels.x
	var origin_y = origin_in_voxels.y
	var origin_z = origin_in_voxels.z
	
	# 注意：对于 LOD>0，每个体素对应 2^lod 个原始体素，因此世界坐标需要除以 2^lod 来映射到图像索引
	var step = 1 << lod  # 步长 = 2^lod
	
	for x in range(block_size.x):
		for z in range(block_size.z):
			# 当前体素对应的世界坐标（在 LOD 0 空间中的坐标）
			var world_x = origin_x + x * step
			var world_z = origin_z + z * step

			# 边界检查（世界范围 0~world_size-1）
			if world_x < 0 or world_x >= world_size or world_z < 0 or world_z >= world_size:
				continue

			# 将世界坐标映射到图像像素坐标（注意 step 已经隐含了降采样）
			# 因为图像已经预下采样，所以直接用 world_x / step 索引即可，但要确保整数索引不越界
			var img_x = world_x >> lod  # 等同于 world_x / step
			var img_z = world_z >> lod
			# 安全起见，可再 clamp 一下
			img_x = clampi(img_x, 0, img_size-1)
			img_z = clampi(img_z, 0, img_size-1)

			# 从图像中读取数据（R=高度, G=湿度, B=温度）
			var pixel = img.get_pixel(img_x, img_z)
			var target_height = pixel.r

			# 填充体素列
			for y in range(block_size.y):
				var world_y = origin_y + y * step
				var block_min = world_y
				var block_max = world_y + step - 1
				if target_height > SEA_LEVEL and block_max >= SEA_LEVEL and block_min < target_height:
					out_buffer.set_voxel(1, x, y, z, VoxelBuffer.CHANNEL_TYPE)
					
	out_buffer.compress_uniform_channels()
					
