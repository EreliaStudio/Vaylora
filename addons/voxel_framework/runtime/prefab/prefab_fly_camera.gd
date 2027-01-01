class_name PrefabFlyCamera
extends Camera3D
## Creative free-fly camera for the prefab creator: WASD moves horizontally (relative to yaw),
## Space goes up, Shift goes down, Ctrl flies fast, Alt flies slow; mouse look with captured mouse.

const BASE_SPEED := 9.0
const FAST_SPEED := 22.0
const SLOW_SPEED := 3.0
const MOUSE_SENSITIVITY := 0.0022
const PITCH_LIMIT := deg_to_rad(88.0)
const MIN_HEIGHT := 0.25

var controls_enabled := false
var yaw := 0.0
var pitch := 0.0
var velocity := Vector3.ZERO


func _ready() -> void:
	fov = 76.0
	near = 0.05
	far = 400.0
	set_process(false)
	set_process_unhandled_input(false)


func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	set_process(enabled)
	set_process_unhandled_input(enabled)
	if not enabled:
		velocity = Vector3.ZERO


func apply_look() -> void:
	rotation = Vector3(pitch, yaw, 0.0)


func set_view(view_position: Vector3, new_yaw: float, new_pitch: float) -> void:
	position = view_position
	yaw = new_yaw
	pitch = new_pitch
	velocity = Vector3.ZERO
	apply_look()


func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		yaw -= motion.relative.x * MOUSE_SENSITIVITY
		pitch = clampf(pitch - motion.relative.y * MOUSE_SENSITIVITY, -PITCH_LIMIT, PITCH_LIMIT)
		apply_look()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not controls_enabled:
		return
	var move := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"):
		move.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"):
		move.y += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"):
		move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"):
		move.x += 1.0
	if move.length_squared() > 1.0:
		move = move.normalized()
	var vertical := 0.0
	if Input.is_physical_key_pressed(KEY_SPACE):
		vertical += 1.0
	if Input.is_physical_key_pressed(KEY_SHIFT):
		vertical -= 1.0
	var speed := BASE_SPEED
	if Input.is_physical_key_pressed(KEY_CTRL):
		speed = FAST_SPEED
	elif Input.is_physical_key_pressed(KEY_ALT):
		speed = SLOW_SPEED
	var horizontal := Basis(Vector3.UP, yaw) * Vector3(move.x, 0.0, move.y) * speed
	var wish := horizontal + Vector3.UP * vertical * speed
	velocity = velocity.move_toward(wish, 60.0 * delta)
	position += velocity * delta
	if position.y < MIN_HEIGHT:
		position.y = MIN_HEIGHT
		velocity.y = maxf(velocity.y, 0.0)
