extends Node3D

var _cam: Camera3D = null
var _kitty_root: Node3D = null
var _kitty_sp: Sprite3D = null
var _kitty_shadow: Sprite3D = null
var _dog_root: Node3D = null
var _dog_sp: Sprite3D = null
var _dog_shadow: Sprite3D = null
var _buff_light: OmniLight3D = null
var _buff_particles: GPUParticles3D = null
var _bleed_particles: GPUParticles3D = null
var _hit_particles: GPUParticles3D = null

var _tex_kitty_idle: Texture2D = null
var _tex_kitty_walk: Texture2D = null

var _is_active: bool = false
var _time: float = 0.0

const KITTY_HOME := Vector3(-2.35, 0.0, 0.25)
const DOG_HOME := Vector3(2.35, 0.0, 0.25)
const CAM_BASE_POS := Vector3(0.0, 2.30, 9.15)
const CAM_BASE_FOV := 34.0

var _cam_target_pos: Vector3 = CAM_BASE_POS
var _cam_target_fov: float = CAM_BASE_FOV
var _cam_look_target: Vector3 = Vector3(0.0, 1.05, 0.0)
var _shake_trauma: float = 0.0

var _kitty_moving: bool = false
var _kitty_flash: float = 0.0
var _dog_flash: float = 0.0
var _dog_alive: bool = true
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_cam = get_node_or_null("BattleCamera") as Camera3D
	_kitty_root = get_node_or_null("ArenaKitty") as Node3D
	if _kitty_root:
		_kitty_sp = _kitty_root.get_node_or_null("Sprite3D") as Sprite3D
		_kitty_shadow = _kitty_root.get_node_or_null("Shadow") as Sprite3D
		_buff_light = _kitty_root.get_node_or_null("BuffLight") as OmniLight3D
		_buff_particles = _kitty_root.get_node_or_null("BuffParticles") as GPUParticles3D

	_dog_root = get_node_or_null("ArenaDog") as Node3D
	if _dog_root:
		_dog_sp = _dog_root.get_node_or_null("Sprite3D") as Sprite3D
		_dog_shadow = _dog_root.get_node_or_null("Shadow") as Sprite3D
		_bleed_particles = _dog_root.get_node_or_null("BleedParticles") as GPUParticles3D

	_hit_particles = get_node_or_null("HitBurstParticles") as GPUParticles3D

	if ResourceLoader.exists("res://assets/sprites/cat_idle.png"):
		_tex_kitty_idle = load("res://assets/sprites/cat_idle.png") as Texture2D
	if ResourceLoader.exists("res://assets/sprites/cat_walk_right.png"):
		_tex_kitty_walk = load("res://assets/sprites/cat_walk_right.png") as Texture2D


func activate_arena() -> void:
	_is_active = true
	_dog_alive = true
	_kitty_moving = false
	_kitty_flash = 0.0
	_dog_flash = 0.0
	_shake_trauma = 0.0
	_cam_target_pos = CAM_BASE_POS
	_cam_target_fov = CAM_BASE_FOV
	_cam_look_target = Vector3(0.0, 1.05, 0.0)

	if _kitty_root:
		_kitty_root.position = KITTY_HOME
		_kitty_root.scale = Vector3.ONE
		_kitty_root.rotation = Vector3.ZERO
	if _kitty_sp:
		if _tex_kitty_idle:
			_kitty_sp.texture = _tex_kitty_idle
		_kitty_sp.modulate = Color.WHITE
		_kitty_sp.scale = Vector3.ONE
		_kitty_sp.position = Vector3(0.0, 0.92, 0.0)
	if _dog_root:
		_dog_root.visible = true
		_dog_root.position = DOG_HOME
		_dog_root.scale = Vector3.ONE
		_dog_root.rotation = Vector3.ZERO
	if _dog_sp:
		_dog_sp.modulate = Color.WHITE
		_dog_sp.scale = Vector3.ONE
		_dog_sp.position = Vector3(0.0, 1.02, 0.0)

	set_status_vfx(false, false)

	if _cam:
		_cam.position = CAM_BASE_POS
		_cam.fov = CAM_BASE_FOV
		_cam.look_at(global_position + _cam_look_target, Vector3.UP)
		_cam.current = true


func deactivate_arena() -> void:
	_is_active = false
	set_status_vfx(false, false)
	if _cam:
		_cam.current = false


func set_status_vfx(kitty_buffed: bool, dog_bleeding: bool) -> void:
	if _buff_light:
		_buff_light.visible = kitty_buffed
	if _buff_particles:
		_buff_particles.emitting = kitty_buffed
	if _bleed_particles:
		_bleed_particles.emitting = dog_bleeding and _dog_alive


func get_kitty_screen_pos() -> Vector2:
	if _cam and _kitty_root:
		return _cam.unproject_position(_kitty_root.global_position + Vector3(0.0, 1.05, 0.0))
	return Vector2(340, 380)


func get_dog_screen_pos() -> Vector2:
	if _cam and _dog_root:
		return _cam.unproject_position(_dog_root.global_position + Vector3(0.0, 1.10, 0.0))
	return Vector2(920, 380)


func add_shake(amount: float) -> void:
	_shake_trauma = minf(1.0, _shake_trauma + amount)


func _spawn_hit_burst(local_pos: Vector3, col: Color) -> void:
	if _hit_particles == null:
		return
	_hit_particles.position = local_pos
	var pm := _hit_particles.process_material as ParticleProcessMaterial
	if pm:
		pm.color = col
	_hit_particles.restart()
	_hit_particles.emitting = true


func _process(delta: float) -> void:
	if not _is_active:
		return
	_time += delta

	# Animate Kitty 6-frame sprite & ground shadow scaling with jump height
	if _kitty_sp:
		var fps := 11.0 if _kitty_moving else 3.2
		_kitty_sp.frame = int(_time * fps) % max(_kitty_sp.hframes, 1)
		if _kitty_flash > 0.0:
			_kitty_flash = maxf(0.0, _kitty_flash - delta * 4.5)
			_kitty_sp.modulate = Color.WHITE.lerp(Color(1.0, 0.35, 0.32), _kitty_flash)
		else:
			_kitty_sp.modulate = Color.WHITE

	if _kitty_shadow and _kitty_root:
		var h := maxf(0.0, _kitty_root.position.y)
		var sc := clampf(1.0 - h * 0.22, 0.35, 1.0)
		_kitty_shadow.scale = Vector3.ONE * sc
		_kitty_shadow.position.y = 0.025 - h

	# Animate Bad Dog 4-frame sprite & shadow
	if _dog_sp and _dog_alive:
		_dog_sp.frame = int(_time * 4.6) % max(_dog_sp.hframes, 1)
		if _dog_flash > 0.0:
			_dog_flash = maxf(0.0, _dog_flash - delta * 4.5)
			_dog_sp.modulate = Color.WHITE.lerp(Color(1.0, 0.32, 0.32), _dog_flash)
		else:
			_dog_sp.modulate = Color.WHITE

	if _dog_shadow and _dog_root:
		var dh := maxf(0.0, _dog_root.position.y)
		var dsc := clampf(1.0 - dh * 0.22, 0.35, 1.0)
		_dog_shadow.scale = Vector3.ONE * dsc
		_dog_shadow.position.y = 0.025 - dh

	# Flickering golden buff aura light
	if _buff_light and _buff_light.visible:
		_buff_light.light_energy = 1.65 + sin(_time * 9.0) * 0.35

	# Smooth 3D Cinematic Camera with subtle parallax breathing + trauma shake
	if _cam:
		var sway := Vector3(sin(_time * 0.75) * 0.22, cos(_time * 0.55) * 0.07, 0.0)
		var desired_pos := _cam_target_pos + sway
		_cam.position = _cam.position.lerp(desired_pos, 1.0 - exp(-7.5 * delta))
		_cam.fov = lerpf(_cam.fov, _cam_target_fov, 1.0 - exp(-7.5 * delta))

		var shake_off := Vector3.ZERO
		if _shake_trauma > 0.001:
			var sh := _shake_trauma * _shake_trauma * 0.26
			shake_off = Vector3(
				_rng.randf_range(-sh, sh),
				_rng.randf_range(-sh, sh),
				0.0
			)
			_shake_trauma = maxf(0.0, _shake_trauma - delta * 2.4)

		_cam.look_at(global_position + _cam_look_target + shake_off, Vector3.UP)


# ==============================================================================
# 3D COMBAT ANIMATION SEQUENCES
# ==============================================================================
func play_kitty_strike(level: int, on_hit: Callable) -> void:
	if _kitty_root == null or _dog_root == null:
		on_hit.call()
		return

	# 1. Anticipation crouch (squash!)
	_cam_target_pos = CAM_BASE_POS + Vector3(0.45, -0.10, -0.85 - float(level) * 0.32)
	_cam_target_fov = CAM_BASE_FOV - float(level) * 2.2
	_cam_look_target = Vector3(0.65, 1.08, 0.0)

	var tw_prep := create_tween()
	tw_prep.tween_property(_kitty_root, "scale", Vector3(1.18, 0.78, 1.0), 0.10).set_trans(Tween.TRANS_QUAD)
	tw_prep.parallel().tween_property(_kitty_root, "position:x", KITTY_HOME.x - 0.35, 0.10)
	await tw_prep.finished

	# 2. High-energy leap/dash across the 3D arena!
	_kitty_moving = true
	if _kitty_sp and _tex_kitty_walk:
		_kitty_sp.texture = _tex_kitty_walk

	var jump_h := 0.85 + float(level) * 0.40
	var strike_x := DOG_HOME.x - 1.15
	var tw_dash := create_tween()
	tw_dash.tween_property(_kitty_root, "position:x", strike_x, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw_dash.parallel().tween_property(_kitty_root, "scale", Vector3(0.88, 1.18, 1.0), 0.12)
	tw_dash.parallel().tween_property(_kitty_root, "position:y", jump_h, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_dash.tween_property(_kitty_root, "position:y", 0.0, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw_dash.finished

	# 3. Impact! Hit burst + Camera Shake + Dog knockback recoil!
	_dog_flash = 1.0
	add_shake(0.38 + float(level) * 0.18)
	_spawn_hit_burst(DOG_HOME + Vector3(-0.2, 1.05, 0.15), Color(1.0, 0.90, 0.45))
	on_hit.call()

	var tw_hit := create_tween()
	tw_hit.tween_property(_kitty_root, "scale", Vector3(1.22, 0.80, 1.0), 0.07)
	tw_hit.parallel().tween_property(_dog_root, "position:x", DOG_HOME.x + 0.55 + float(level) * 0.15, 0.07).set_trans(Tween.TRANS_QUAD)
	tw_hit.parallel().tween_property(_dog_root, "scale", Vector3(0.80, 1.22, 1.0), 0.07)
	tw_hit.tween_property(_dog_root, "position:x", DOG_HOME.x, 0.16).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw_hit.parallel().tween_property(_dog_root, "scale", Vector3.ONE, 0.16)
	tw_hit.parallel().tween_property(_kitty_root, "scale", Vector3.ONE, 0.12)
	await tw_hit.finished

	# 4. Agile hop back to home stance
	_cam_target_pos = CAM_BASE_POS
	_cam_target_fov = CAM_BASE_FOV
	_cam_look_target = Vector3(0.0, 1.05, 0.0)

	var tw_back := create_tween()
	tw_back.tween_property(_kitty_root, "position:x", KITTY_HOME.x, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_back.parallel().tween_property(_kitty_root, "position:y", 0.65, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_back.tween_property(_kitty_root, "position:y", 0.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw_back.finished

	_kitty_moving = false
	if _kitty_sp and _tex_kitty_idle:
		_kitty_sp.texture = _tex_kitty_idle
	var tw_land := create_tween()
	tw_land.tween_property(_kitty_root, "scale", Vector3(1.12, 0.88, 1.0), 0.06)
	tw_land.tween_property(_kitty_root, "scale", Vector3.ONE, 0.10)
	await tw_land.finished


func play_kitty_buff(level: int, on_peak: Callable) -> void:
	if _kitty_root == null:
		on_peak.call()
		return

	_cam_target_pos = CAM_BASE_POS + Vector3(-0.95, 0.12, -1.55)
	_cam_target_fov = CAM_BASE_FOV - 4.0
	_cam_look_target = Vector3(-1.35, 1.20, 0.0)

	var tw_up := create_tween()
	tw_up.tween_property(_kitty_root, "scale", Vector3(1.22, 0.76, 1.0), 0.10)
	tw_up.tween_property(_kitty_root, "position:y", 0.95 + float(level) * 0.18, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_up.parallel().tween_property(_kitty_root, "scale", Vector3(0.86, 1.24, 1.0), 0.14)
	await tw_up.finished

	_spawn_hit_burst(KITTY_HOME + Vector3(0.0, 1.0, 0.1), Color(1.0, 0.86, 0.30))
	on_peak.call()
	add_shake(0.22)

	var tw_down := create_tween()
	tw_down.tween_property(_kitty_root, "position:y", 0.0, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw_down.parallel().tween_property(_kitty_root, "scale", Vector3.ONE, 0.18)
	await tw_down.finished

	_cam_target_pos = CAM_BASE_POS
	_cam_target_fov = CAM_BASE_FOV
	_cam_look_target = Vector3(0.0, 1.05, 0.0)
	await get_tree().create_timer(0.14).timeout


func play_kitty_bleed(level: int, on_hit: Callable) -> void:
	if _kitty_root == null or _dog_root == null:
		on_hit.call()
		return

	_cam_target_pos = CAM_BASE_POS + Vector3(0.60, -0.08, -1.10)
	_cam_target_fov = CAM_BASE_FOV - 3.0
	_cam_look_target = Vector3(0.80, 1.05, 0.0)

	_kitty_moving = true
	if _kitty_sp and _tex_kitty_walk:
		_kitty_sp.texture = _tex_kitty_walk

	var tw_dash := create_tween()
	tw_dash.tween_property(_kitty_root, "position:x", DOG_HOME.x - 1.05, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw_dash.parallel().tween_property(_kitty_root, "scale", Vector3(1.24, 0.84, 1.0), 0.14)
	await tw_dash.finished

	_dog_flash = 1.0
	add_shake(0.32 + float(level) * 0.12)
	_spawn_hit_burst(DOG_HOME + Vector3(-0.15, 1.0, 0.15), Color(0.95, 0.22, 0.28))
	on_hit.call()

	var tw_recoil := create_tween()
	tw_recoil.tween_property(_dog_root, "position:x", DOG_HOME.x + 0.40, 0.07)
	tw_recoil.tween_property(_dog_root, "position:x", DOG_HOME.x, 0.14).set_trans(Tween.TRANS_ELASTIC)
	await tw_recoil.finished

	_cam_target_pos = CAM_BASE_POS
	_cam_target_fov = CAM_BASE_FOV
	_cam_look_target = Vector3(0.0, 1.05, 0.0)

	var tw_back := create_tween()
	tw_back.tween_property(_kitty_root, "position:x", KITTY_HOME.x, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_back.parallel().tween_property(_kitty_root, "scale", Vector3.ONE, 0.16)
	await tw_back.finished

	_kitty_moving = false
	if _kitty_sp and _tex_kitty_idle:
		_kitty_sp.texture = _tex_kitty_idle


func play_dog_bleed_tick() -> void:
	if _dog_root == null:
		return
	_dog_flash = 1.0
	add_shake(0.24)
	_spawn_hit_burst(DOG_HOME + Vector3(0.0, 1.05, 0.15), Color(0.92, 0.18, 0.24))
	var tw := create_tween()
	tw.tween_property(_dog_root, "scale", Vector3(0.86, 1.16, 1.0), 0.07)
	tw.tween_property(_dog_root, "position:x", DOG_HOME.x + 0.25, 0.06)
	tw.tween_property(_dog_root, "position:x", DOG_HOME.x - 0.15, 0.06)
	tw.tween_property(_dog_root, "position:x", DOG_HOME.x, 0.08)
	tw.parallel().tween_property(_dog_root, "scale", Vector3.ONE, 0.10)
	await tw.finished


func play_dog_attack(on_hit: Callable) -> void:
	if _kitty_root == null or _dog_root == null:
		on_hit.call()
		return

	_cam_target_pos = CAM_BASE_POS + Vector3(-0.55, -0.05, -1.05)
	_cam_target_fov = CAM_BASE_FOV - 2.5
	_cam_look_target = Vector3(-0.75, 1.05, 0.0)

	# Anticipation snarl
	var tw_snarl := create_tween()
	tw_snarl.tween_property(_dog_root, "scale", Vector3(1.18, 0.80, 1.0), 0.12)
	tw_snarl.parallel().tween_property(_dog_root, "position:x", DOG_HOME.x + 0.35, 0.12)
	await tw_snarl.finished

	# Fierce pounce across the 3D arena!
	var tw_pounce := create_tween()
	tw_pounce.tween_property(_dog_root, "position:x", KITTY_HOME.x + 1.15, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw_pounce.parallel().tween_property(_dog_root, "position:y", 0.95, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_pounce.parallel().tween_property(_dog_root, "scale", Vector3(0.90, 1.16, 1.0), 0.12)
	tw_pounce.tween_property(_dog_root, "position:y", 0.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw_pounce.finished

	_kitty_flash = 1.0
	add_shake(0.48)
	_spawn_hit_burst(KITTY_HOME + Vector3(0.15, 0.95, 0.15), Color(0.98, 0.36, 0.32))
	on_hit.call()

	var tw_kb := create_tween()
	tw_kb.tween_property(_kitty_root, "position:x", KITTY_HOME.x - 0.55, 0.08)
	tw_kb.parallel().tween_property(_kitty_root, "scale", Vector3(0.80, 1.18, 1.0), 0.08)
	tw_kb.tween_property(_kitty_root, "position:x", KITTY_HOME.x, 0.18).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw_kb.parallel().tween_property(_kitty_root, "scale", Vector3.ONE, 0.16)
	tw_kb.parallel().tween_property(_dog_root, "position:x", DOG_HOME.x, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_kb.parallel().tween_property(_dog_root, "scale", Vector3.ONE, 0.18)
	await tw_kb.finished

	_cam_target_pos = CAM_BASE_POS
	_cam_target_fov = CAM_BASE_FOV
	_cam_look_target = Vector3(0.0, 1.05, 0.0)


func play_victory_pose() -> void:
	_dog_alive = false
	set_status_vfx(false, false)
	_cam_target_pos = CAM_BASE_POS + Vector3(-1.10, 0.0, -2.0)
	_cam_target_fov = CAM_BASE_FOV - 5.0
	_cam_look_target = Vector3(-1.55, 1.15, 0.0)

	if _dog_root:
		var tw_d := create_tween()
		tw_d.tween_property(_dog_root, "position:x", DOG_HOME.x + 1.4, 0.28)
		tw_d.parallel().tween_property(_dog_root, "scale", Vector3(0.01, 0.01, 0.01), 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw_d.tween_callback(func() -> void:
			_dog_root.visible = false
		)

	if _kitty_root:
		_spawn_hit_burst(KITTY_HOME + Vector3(0.0, 1.2, 0.1), Color(1.0, 0.88, 0.32))
		var tw_k := create_tween()
		tw_k.tween_property(_kitty_root, "position:y", 0.90, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_k.tween_property(_kitty_root, "position:y", 0.0, 0.16).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw_k.tween_property(_kitty_root, "position:y", 0.75, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_k.tween_property(_kitty_root, "position:y", 0.0, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		await tw_k.finished


func play_defeat_pose() -> void:
	set_status_vfx(false, false)
	_cam_target_pos = CAM_BASE_POS + Vector3(0.0, 0.35, 1.2)
	if _kitty_root:
		var tw := create_tween()
		tw.tween_property(_kitty_root, "scale", Vector3(1.18, 0.72, 1.0), 0.25).set_trans(Tween.TRANS_QUAD)
		await tw.finished
