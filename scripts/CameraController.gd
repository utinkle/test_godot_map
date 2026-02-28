extends Camera3D
class_name CameraController


# ==============================
# 参数·
# ==============================

@export var terrain_viewer: Node3D

@export var move_acceleration: float = 4000.0
@export var move_damping: float = 6.0

@export var zoom_step: float = 0.15
@export var zoom_smooth: float = 8.0
@export var min_height: float = 20.0
@export var max_height: float = 300.0

@export var edge_scroll_enabled: bool = true
@export var edge_size: int = 20
@export var edge_speed: float = 1500.0

@export var world_min: Vector2 = Vector2(-300, -300)
@export var world_max: Vector2 = Vector2(300, 300)

@export var rotate_acceleration: float = 30.0
@export var rotate_damping: float = 8.0

@export var pitch_acceleration: float = 30.0
@export var pitch_damping: float = 8.0

@export var min_pitch: float = -80.0
@export var max_pitch: float = -30.0

@export var drag_sensitivity: float = 10.0 

# ==============================
# 内部变量
# ==============================

var velocity: Vector3 = Vector3.ZERO
var target_height: float

var is_dragging: bool = false
var is_rotating: bool = false

var rotate_velocity: float = 0.0
var pitch_velocity: float = 0.0

var _last_grid_pos := Vector3.INF

var _drag_velocity_contrib: Vector3 = Vector3.ZERO

# ==============================
# 初始化
# ==============================

func _ready() -> void:
	rotation_degrees.x = -60
	rotation_degrees.y = 45
	target_height = global_position.y


# ==============================
# 主循环
# ==============================

func _physics_process(delta: float) -> void:
	_handle_keyboard(delta)
	#_handle_edge_scroll(delta)
	_handle_drag(delta)
	_apply_inertia(delta)
	_apply_rotation(delta)
	_smooth_zoom(delta)
	_clamp_position()
	_update_terrain_view()


# ==============================
# 键盘控制
# ==============================

func _handle_keyboard(delta: float) -> void:

	var input_dir := Vector3.ZERO

	input_dir.x = Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left")
	input_dir.z = Input.get_action_strength("ui_up") - Input.get_action_strength("ui_down")

	if input_dir != Vector3.ZERO:
		input_dir = input_dir.normalized()

		var right = global_transform.basis.x
		var forward = -global_transform.basis.z
		forward.y = 0
		forward = forward.normalized()

		var move_dir = (right * input_dir.x + forward * input_dir.z)

		var height_factor = global_position.y / max_height

		velocity += move_dir * move_acceleration * height_factor * delta


# ==============================
# 屏幕边缘滚动
# ==============================

func _handle_edge_scroll(delta: float) -> void:
	if not edge_scroll_enabled or not get_viewport().has_focus(): 
		return

	var viewport := get_viewport()
	var mouse_pos := viewport.get_mouse_position()
	var visible_size := viewport.get_visible_rect().size

	var dir := Vector3.ZERO

	if mouse_pos.x < edge_size:
		dir.x -= 1
	elif mouse_pos.x > visible_size.x - edge_size:
		dir.x += 1

	if mouse_pos.y < edge_size:
		dir.z += 1
	elif mouse_pos.y > visible_size.y - edge_size:
		dir.z -= 1

	if dir != Vector3.ZERO:
		dir = dir.normalized()

		var right = global_transform.basis.x
		var forward = -global_transform.basis.z
		forward.y = 0
		forward = forward.normalized()

		var move_dir = (right * dir.x + forward * dir.z)

		var height_factor = global_position.y / max_height

		velocity += move_dir * edge_speed * height_factor * delta


# ==============================
# 鼠标输入
# ==============================

func _unhandled_input(event: InputEvent) -> void:

	if event is InputEventMouseButton:

		# 滚轮缩放（比例缩放）
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_height *= (1.0 - zoom_step)

		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_height *= (1.0 + zoom_step)

		target_height = clamp(target_height, min_height, max_height)
		
		if event.button_index == MOUSE_BUTTON_RIGHT:
			is_rotating = event.pressed

		# 中键拖动
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			is_dragging = event.pressed

	if event is InputEventMouseMotion and is_rotating:

		var delta_move: Vector2 = event.relative

		# 左右移动 → Y 轴旋转
		rotate_velocity -= delta_move.x * rotate_acceleration * 0.01

		# 上下移动 → 俯仰变化
		pitch_velocity -= delta_move.y * pitch_acceleration * 0.01

	if event is InputEventMouseMotion and is_dragging:
		var delta_move: Vector2 = event.relative
		var height_factor = global_position.y / max_height   # 与键盘一致的高度因子

		var right = global_transform.basis.x
		var forward = -global_transform.basis.z
		forward.y = 0
		forward = forward.normalized()

		# 计算世界空间中的移动向量（不归一化，保留鼠标位移长度）
		var move_vector = (-right * delta_move.x + forward * delta_move.y)

		# 累加到临时贡献中，乘以灵敏度与高度因子
		_drag_velocity_contrib += move_vector * drag_sensitivity * height_factor


func _handle_drag(delta: float) -> void:
	velocity += _drag_velocity_contrib
	_drag_velocity_contrib = Vector3.ZERO

# ==============================
# 惯性 + 阻尼
# ==============================

func _apply_inertia(delta: float) -> void:
	global_position += velocity * delta

	var damping_factor = 1.0 - move_damping * delta
	if damping_factor < 0: damping_factor = 0
	velocity *= damping_factor

func _apply_rotation(delta: float) -> void:

	# ======================
	# 水平旋转（Y轴）
	# ======================
	rotation_degrees.y += rotate_velocity * delta

	# 阻尼（指数衰减模型）
	var damping_factor = 1.0 - rotate_damping * delta
	if damping_factor < 0:
		damping_factor = 0

	rotate_velocity *= damping_factor
	
	# ======================
	# 俯仰旋转（X轴）
	# ======================
	rotation_degrees.x += pitch_velocity * delta

	# 限制俯仰角
	rotation_degrees.x = clamp(rotation_degrees.x, min_pitch, max_pitch)

	var pitch_damping_factor = 1.0 - pitch_damping * delta
	if pitch_damping_factor < 0:
		pitch_damping_factor = 0

	pitch_velocity *= pitch_damping_factor
	
func _update_terrain_view():
	if !terrain_viewer:
		return
	
	var cam_pos = global_position
	var grid_pos = cam_pos

	if grid_pos != _last_grid_pos:
		terrain_viewer.global_position = Vector3(
			cam_pos.x,
			clamp(cam_pos.y, 0, 128),
			cam_pos.z
		)
		_last_grid_pos = grid_pos

# ==============================
# 平滑缩放
# ==============================

func _smooth_zoom(delta: float) -> void:
	global_position.y = lerp(
		global_position.y,
		target_height,
		1.0 - exp(-zoom_smooth * delta)
	)


# ==============================
# 限制边界
# ==============================

func _clamp_position() -> void:
	global_position.x = clamp(global_position.x, world_min.x, world_max.x)
	global_position.z = clamp(global_position.z, world_min.y, world_max.y)
