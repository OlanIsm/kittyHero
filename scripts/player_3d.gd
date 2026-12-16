extends CharacterBody3D

@export var speed: float = 6.0
@export var jump_velocity: float = 8.4
@export var gravity_up: float = 24.0
@export var gravity_down: float = 32.0

const BASE_CAM_OFFSET := Vector3(0.0, 7.6, 13.4)
const INDOOR_CAM_OFFSET := Vector3(0.0, 6.6, 10.6)
const DIALOGUE_CAM_OFFSET := Vector3(0.0, 5.4, 9.6)

var input_locked: bool = false
var is_indoors_cam: bool = false
var dialogue_focus_active: bool = false
var dialogue_focus_point: Vector3 = Vector3.ZERO

var _look_ahead: Vector3 = Vector3.ZERO
var _step_timer: float = 0.0
var _was_on_floor: bool = true
var _rng := RandomNumberGenerator.new()

var _sfx_grass: AudioStreamPlayer = null
var _sfx_wood: AudioStreamPlayer = null
var _sfx_jump: AudioStreamPlayer = null

@onready var anim: AnimatedSprite3D = $AnimatedSprite3D
@onready var cam: Camera3D = $Camera3D


func _ready() -> void:
	_rng.randomize()
	if cam:
		cam.top_level = true
		cam.global_position = global_position + BASE_CAM_OFFSET

	_sfx_grass = _make_sfx("res://assets/audio/sfx_step_grass.wav", -9.0)
	_sfx_wood = _make_sfx("res://assets/audio/sfx_step_wood.wav", -7.5)
	_sfx_jump = _make_sfx("res://assets/audio/sfx_jump.wav", -6.5)


func _exit_tree() -> void:
	for p in [_sfx_grass, _sfx_wood, _sfx_jump]:
		if p:
			p.stop()
			p.stream = null


func _make_sfx(path: String, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	if ResourceLoader.exists(path):
		p.stream = load(path)
	p.volume_db = vol_db
	add_child(p)
	return p


func snap_camera_immediately() -> void:
	if cam:
		_look_ahead = Vector3.ZERO
		var off := INDOOR_CAM_OFFSET if is_indoors_cam else BASE_CAM_OFFSET
		cam.global_position = global_position + off


func _physics_process(delta: float) -> void:
	var on_fl := is_on_floor()
	if not on_fl:
		var g := gravity_up if velocity.y > 0.0 else gravity_down
		velocity.y -= g * delta

	# Soft landing step sound when touching down from a jump
	if on_fl and not _was_on_floor:
		_play_footstep(0.88)
	_was_on_floor = on_fl

	if input_locked:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_update_animation(Vector2.ZERO)
		_update_smooth_camera(delta, Vector3.ZERO)
		return

	if Input.is_action_just_pressed("ui_accept") and on_fl:
		velocity.y = jump_velocity
		if _sfx_jump and _sfx_jump.stream:
			_sfx_jump.pitch_scale = _rng.randf_range(0.95, 1.06)
			_sfx_jump.play()
	elif Input.is_action_just_released("ui_accept") and velocity.y > 2.5:
		velocity.y *= 0.55

	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var move_dir := Vector3(input_dir.x, 0.0, input_dir.y).normalized()

	if move_dir != Vector3.ZERO:
		velocity.x = move_dir.x * speed
		velocity.z = move_dir.z * speed
		if on_fl:
			_step_timer -= delta
			if _step_timer <= 0.0:
				_step_timer = 0.28
				_play_footstep(_rng.randf_range(0.92, 1.10))
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 12.0 * delta)
		_step_timer = 0.06

	move_and_slide()
	_update_animation(input_dir)
	_update_smooth_camera(delta, move_dir)


func _play_footstep(pitch: float) -> void:
	var on_wood := is_indoors_cam
	if not on_wood:
		var p := global_position
		# Wooden Cliff Stairs, Creek Footbridge, or Koi Pond Fishing Pier
		if (p.x >= -11.2 and p.x <= -8.4 and p.z >= 0.1 and p.z <= 2.8) \
			or (p.x >= 9.0 and p.x <= 14.0 and p.z >= -1.9 and p.z <= 0.7) \
			or (p.x >= 6.8 and p.x <= 11.4 and p.z >= 4.4 and p.z <= 6.4):
			on_wood = true

	var player_sfx := _sfx_wood if on_wood else _sfx_grass
	if player_sfx and player_sfx.stream:
		player_sfx.pitch_scale = pitch
		player_sfx.play()


func _update_smooth_camera(delta: float, move_dir: Vector3) -> void:
	if cam == null:
		return

	var target_lead := move_dir * (0.35 if is_indoors_cam else 0.85)
	if dialogue_focus_active:
		target_lead = Vector3.ZERO
	_look_ahead = _look_ahead.lerp(target_lead, 1.0 - exp(-4.5 * delta))

	var anchor := global_position + _look_ahead
	var off := INDOOR_CAM_OFFSET if is_indoors_cam else BASE_CAM_OFFSET
	var target_fov := 33.5 if is_indoors_cam else 35.0

	if dialogue_focus_active:
		anchor = global_position.lerp(dialogue_focus_point, 0.45)
		off = DIALOGUE_CAM_OFFSET
		target_fov = 31.5

	var desired_pos := anchor + off
	cam.global_position = cam.global_position.lerp(desired_pos, 1.0 - exp(-7.5 * delta))
	cam.fov = lerpf(cam.fov, target_fov, 1.0 - exp(-6.5 * delta))


func _update_animation(input_dir: Vector2) -> void:
	if input_dir == Vector2.ZERO:
		if anim.animation != &"idle":
			anim.play(&"idle")
		return

	if absf(input_dir.x) >= absf(input_dir.y):
		var target := &"walk_right" if input_dir.x > 0.0 else &"walk_left"
		if anim.animation != target:
			anim.play(target)
	else:
		var target := &"walk_down" if input_dir.y > 0.0 else &"walk_up"
		if anim.animation != target:
			anim.play(target)
