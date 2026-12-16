extends Node3D

const OUTDOOR_DOOR_TRIGGER := Vector3(0.2, 0.0, -1.52)
const OUTDOOR_EXIT_SPAWN := Vector3(0.2, 0.05, -0.30)
const INDOOR_SPAWN := Vector3(90.0, 0.05, 2.75)
const INDOOR_EXIT_TRIGGER := Vector3(90.0, 0.0, 3.85)

const HOUSE_AABB_MIN := Vector3(-4.55, 0.25, -7.35)
const HOUSE_AABB_MAX := Vector3(3.55, 5.65, -3.15)
const POND_CENTER := Vector3(11.5, 0.016, 6.2)

var is_indoors: bool = false
var is_transitioning: bool = false
var bells_collected: int = 0
var total_bells: int = 4

var _door_cooldown: float = 0.6
var _house_transp: float = 0.0
var _time: float = 0.0

var _player: CharacterBody3D = null
var _camera: Camera3D = null
var _trees: Array[Dictionary] = []
var _house_geoms: Array[GeometryInstance3D] = []
var _kois: Array[Dictionary] = []
var _butterflies: Array[Dictionary] = []
var _npcs: Array[Dictionary] = []
var _dogs: Array[Dictionary] = []
var _bells: Array[Dictionary] = []
var _nearest_npc_idx: int = -1
var _nearest_dog_idx: int = -1
var _active_dog_idx: int = -1

var _iris_rect: ColorRect = null
var _iris_mat: ShaderMaterial = null
var _map_ui: Control = null
var _dialogue_ui: Control = null
var _battle_ui: Control = null
var _battle_arena: Node3D = null
var _world_env: WorldEnvironment = null
var _hearth_light: OmniLight3D = null
var _campfire_light: OmniLight3D = null
var _hero_sparkles: GPUParticles3D = null

var _amb_wind: AudioStreamPlayer = null
var _sfx_door: AudioStreamPlayer = null
var _sfx_bell: AudioStreamPlayer = null
var _spatial_players: Array[AudioStreamPlayer3D] = []


func _ready() -> void:
	_player = get_node_or_null("Player3D") as CharacterBody3D
	if _player:
		_camera = _player.get_node_or_null("Camera3D") as Camera3D

	_world_env = get_node_or_null("WorldEnvironment") as WorldEnvironment
	_map_ui = get_node_or_null("HUD/MapUI") as Control
	_dialogue_ui = get_node_or_null("HUD/DialogueUI") as Control
	if _dialogue_ui:
		_dialogue_ui.connect("dialogue_finished", _on_dialogue_finished)

	_battle_ui = get_node_or_null("HUD/BattleUI") as Control
	_battle_arena = get_node_or_null("BattleArena3D") as Node3D
	if _battle_ui:
		_battle_ui.connect("battle_ended", _on_battle_ended)
		if _battle_arena and _battle_ui.has_method("set_arena"):
			_battle_ui.call("set_arena", _battle_arena)

	_iris_rect = get_node_or_null("HUD/IrisTransition") as ColorRect
	if _iris_rect:
		_iris_mat = _iris_rect.material as ShaderMaterial
		if _iris_mat:
			_iris_mat.set_shader_parameter("radius", 1.45)

	_hearth_light = get_node_or_null("CottageInterior/HearthLight") as OmniLight3D
	_campfire_light = get_node_or_null("CliffCampfire/FireLight") as OmniLight3D
	_hero_sparkles = get_node_or_null("HeroSparkles") as GPUParticles3D

	# Collect trees (Pine, Oak, Sakura) for per-instance see-through occlusion
	for child in get_children():
		if child is Node3D and (
			child.name.begins_with("Pine3D_")
			or child.name.begins_with("Oak3D_")
			or child.name.begins_with("Sakura3D_")
			or child.name.begins_with("Birch3D_")
			or child.name.begins_with("Cypress3D_")
			or child.name.begins_with("Autumn3D_")
			or child.name.begins_with("Apple3D_")
		):
			var sp := child.get_node_or_null("Sprite3D") as Sprite3D
			if sp:
				_trees.append({"node": child as Node3D, "sprite": sp, "alpha": 1.0})

		elif child is Sprite3D and child.name.begins_with("KoiFish_"):
			var idx := _kois.size()
			_kois.append({
				"sprite": child as Sprite3D,
				"radius_x": 1.15 + float(idx % 3) * 0.65,
				"radius_z": 0.95 + float((idx + 1) % 3) * 0.55,
				"speed": (0.42 + float(idx) * 0.08) * (1.0 if idx % 2 == 0 else -1.0),
				"phase": float(idx) * 1.57,
			})

		elif child is Sprite3D and child.name.begins_with("Butterfly_"):
			var bpos := (child as Sprite3D).global_position
			_butterflies.append({
				"sprite": child as Sprite3D,
				"home": bpos,
				"phase": float(_butterflies.size()) * 1.13,
				"speed": 1.4 + float(_butterflies.size() % 4) * 0.25,
			})

		elif child is Sprite3D and child.name.begins_with("GoldenBell_"):
			var gpos := (child as Sprite3D).global_position
			_bells.append({
				"sprite": child as Sprite3D,
				"base_pos": gpos,
				"collected": false,
				"phase": float(_bells.size()) * 1.3,
			})

	total_bells = _bells.size()

	# Collect House3D meshes & sprites
	var house := get_node_or_null("House3D")
	if house:
		for hchild in house.get_children():
			if hchild is GeometryInstance3D:
				_house_geoms.append(hchild as GeometryInstance3D)

	_setup_npcs()
	_setup_dogs()
	_setup_audio()


func _setup_npcs() -> void:
	var defs := [
		{
			"node_name": "NPC_Mochi",
			"speaker": "Kakek Mochi",
			"color": Color(0.32, 0.58, 0.42),
			"pitch": 0.82,
			"fps": 2.4,
			"id": "mochi",
		},
		{
			"node_name": "NPC_Nori",
			"speaker": "Bibi Nori",
			"color": Color(0.86, 0.34, 0.30),
			"pitch": 1.20,
			"fps": 2.8,
			"id": "nori",
		},
		{
			"node_name": "NPC_Kuro",
			"speaker": "Kuro",
			"color": Color(0.36, 0.46, 0.66),
			"pitch": 0.96,
			"fps": 2.1,
			"id": "kuro",
		},
		{
			"node_name": "CatShrineStatue",
			"speaker": "Patung Kucing Kuno",
			"color": Color(0.52, 0.50, 0.62),
			"pitch": 1.35,
			"fps": 0.0,
			"id": "statue",
		},
	]
	for d in defs:
		var n := get_node_or_null(String(d["node_name"])) as Node3D
		if n == null:
			continue
		var sp := n.get_node_or_null("Sprite3D") as Sprite3D
		var ind := n.get_node_or_null("SpeechIndicator") as Sprite3D
		if ind:
			ind.scale = Vector3.ZERO
		_npcs.append({
			"node": n,
			"sprite": sp,
			"indicator": ind,
			"ind_scale": 0.0,
			"speaker": d["speaker"],
			"color": d["color"],
			"pitch": d["pitch"],
			"fps": d["fps"],
			"id": d["id"],
			"phase": float(_npcs.size()) * 0.9,
		})


func _setup_dogs() -> void:
	var defs := [
		{"node_name": "BadDog_0", "title": "Anjing Liar", "hp": 140, "atk": 18},
		{"node_name": "BadDog_1", "title": "Anjing Hutan", "hp": 170, "atk": 22},
		{"node_name": "BadDog_2", "title": "Bos Anjing Galak", "hp": 200, "atk": 25},
	]
	for d in defs:
		var n := get_node_or_null(String(d["node_name"])) as Node3D
		if n == null:
			continue
		var sp := n.get_node_or_null("Sprite3D") as Sprite3D
		var ind := n.get_node_or_null("CombatIndicator") as Sprite3D
		if ind:
			ind.scale = Vector3.ZERO
		_dogs.append({
			"node": n,
			"sprite": sp,
			"indicator": ind,
			"ind_scale": 0.0,
			"title": d["title"],
			"hp": d["hp"],
			"atk": d["atk"],
			"defeated": false,
			"phase": float(_dogs.size()) * 1.15,
		})


func _load_looping_wav(path: String) -> AudioStreamWAV:
	if not ResourceLoader.exists(path):
		return null
	var orig := load(path) as AudioStreamWAV
	if orig == null:
		return null
	var wav := orig.duplicate() as AudioStreamWAV
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	var bytes_per_frame := 2 * (2 if wav.stereo else 1)
	if wav.format == AudioStreamWAV.FORMAT_8_BITS:
		bytes_per_frame = 1 * (2 if wav.stereo else 1)
	if bytes_per_frame > 0:
		wav.loop_end = int(wav.data.size() / bytes_per_frame)
	return wav


func _setup_audio() -> void:
	# 1. Global cozy wind, rustling trees & distant birdsong
	_amb_wind = AudioStreamPlayer.new()
	_amb_wind.stream = _load_looping_wav("res://assets/audio/ambience_wind_trees.wav")
	_amb_wind.volume_db = -10.5
	add_child(_amb_wind)
	if _amb_wind.stream:
		_amb_wind.play()

	# 2. 3D Spatial Water Ambience at Koi Pond & Creek Footbridge
	var water_wav := _load_looping_wav("res://assets/audio/ambience_water_stream.wav")
	if water_wav:
		for wpos in [Vector3(11.2, 0.4, 5.8), Vector3(11.5, 0.4, -2.5)]:
			var wp := AudioStreamPlayer3D.new()
			wp.stream = water_wav
			wp.unit_size = 5.5
			wp.max_distance = 22.0
			wp.volume_db = -5.0
			wp.position = wpos
			add_child(wp)
			wp.play()
			_spatial_players.append(wp)

	# 3. 3D Spatial Fire Crackle at Cliff Campfire & Cottage Hearth
	var fire_wav := _load_looping_wav("res://assets/audio/ambience_fire_crackle.wav")
	if fire_wav:
		for fpos in [Vector3(-12.4, 1.9, -2.6), Vector3(90.0, 1.0, -3.2)]:
			var fp := AudioStreamPlayer3D.new()
			fp.stream = fire_wav
			fp.unit_size = 3.8
			fp.max_distance = 13.0
			fp.volume_db = -6.0
			fp.position = fpos
			add_child(fp)
			fp.play()
			_spatial_players.append(fp)

	# 4. One-shot Door & Golden Bell Chimes
	_sfx_door = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://assets/audio/sfx_door_transition.wav"):
		_sfx_door.stream = load("res://assets/audio/sfx_door_transition.wav")
	_sfx_door.volume_db = -6.5
	add_child(_sfx_door)

	_sfx_bell = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://assets/audio/sfx_bell_pickup.wav"):
		_sfx_bell.stream = load("res://assets/audio/sfx_bell_pickup.wav")
	_sfx_bell.volume_db = -4.5
	add_child(_sfx_bell)


func _exit_tree() -> void:
	for sp in _spatial_players:
		if is_instance_valid(sp):
			sp.stop()
			sp.stream = null
	for p in [_amb_wind, _sfx_door, _sfx_bell]:
		if is_instance_valid(p):
			p.stop()
			p.stream = null


func _unhandled_input(event: InputEvent) -> void:
	var battle_on := bool(_battle_ui and _battle_ui.get("is_active"))
	if is_transitioning or battle_on or (_dialogue_ui and _dialogue_ui.get("is_open")):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		var k := ke.keycode if ke.keycode != 0 else ke.physical_keycode
		if k in [KEY_E, KEY_ENTER, KEY_KP_ENTER]:
			if _nearest_dog_idx >= 0:
				_start_dog_battle(_nearest_dog_idx)
				get_viewport().set_input_as_handled()
			elif _nearest_npc_idx >= 0:
				_interact_with_npc(_npcs[_nearest_npc_idx])
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_time += delta
	if _door_cooldown > 0.0:
		_door_cooldown -= delta

	# Flickering hearth & campfire lights
	if _hearth_light:
		_hearth_light.light_energy = 1.85 + sin(_time * 7.5) * 0.16 + cos(_time * 13.0) * 0.09
	if _campfire_light:
		_campfire_light.light_energy = 1.45 + sin(_time * 8.2 + 1.0) * 0.18 + cos(_time * 14.0) * 0.10

	if _player == null or _camera == null:
		return

	if _hero_sparkles and _hero_sparkles.emitting:
		_hero_sparkles.global_position = _player.global_position + Vector3(0.0, 0.7, 0.0)

	var battle_on := bool(_battle_ui and _battle_ui.get("is_active"))
	if not battle_on:
		_animate_pond_and_wildlife()
		_update_npcs_and_bells(delta)
		_update_dogs(delta)

		if not is_indoors:
			_update_see_through_occlusion(delta)

	var dlg_open := bool(_dialogue_ui and _dialogue_ui.get("is_open"))
	if not is_transitioning and not dlg_open and not battle_on and _door_cooldown <= 0.0:
		_check_door_portals()


func _animate_pond_and_wildlife() -> void:
	# Swimming Calico Koi Fish gliding smoothly under the translucent pond!
	for k in _kois:
		var sp: Sprite3D = k["sprite"]
		var spd: float = k["speed"]
		var ph: float = k["phase"]
		var rx: float = k["radius_x"]
		var rz: float = k["radius_z"]
		var ang := _time * spd + ph
		var nx := POND_CENTER.x + cos(ang) * rx + sin(ang * 2.0) * 0.25
		var nz := POND_CENTER.z + sin(ang) * rz
		var vx := -sin(ang) * rx * spd + cos(ang * 2.0) * 0.5 * spd
		var vz := cos(ang) * rz * spd
		sp.global_position = Vector3(nx, POND_CENTER.y, nz)
		# Keep flat horizontal (-90 deg X) while yawing smoothly along swim heading!
		var yaw := atan2(-vz, vx)
		sp.rotation = Vector3(-PI * 0.5, yaw, 0.0)

	# Fluttering 3D Butterflies hovering over flowers & shrine
	for b in _butterflies:
		var bsp: Sprite3D = b["sprite"]
		var home: Vector3 = b["home"]
		var ph: float = b["phase"]
		var spd: float = b["speed"]
		var t := _time * spd + ph
		bsp.global_position = home + Vector3(
			sin(t) * 0.85,
			sin(t * 2.3) * 0.22,
			cos(t * 0.8) * 0.75
		)
		var flap := 0.55 + 0.45 * absf(sin(_time * 13.0 + ph))
		bsp.scale = Vector3(flap, 1.0, 1.0)


func _update_npcs_and_bells(delta: float) -> void:
	var ppos := _player.global_position
	var dlg_open := bool(_dialogue_ui and _dialogue_ui.get("is_open"))

	# 1. Animate NPC frames + find nearest interactable NPC within 2.75m
	_nearest_npc_idx = -1
	var best_d := 2.75
	for i in range(_npcs.size()):
		var npc := _npcs[i]
		var sp: Sprite3D = npc["sprite"]
		var fps: float = npc["fps"]
		if sp and fps > 0.0 and sp.hframes > 1:
			sp.frame = int((_time + float(npc["phase"])) * fps) % sp.hframes

		var nnode: Node3D = npc["node"]
		var d := ppos.distance_to(nnode.global_position)
		if not is_indoors and not dlg_open and not is_transitioning and d < best_d:
			best_d = d
			_nearest_npc_idx = i

	for i in range(_npcs.size()):
		var npc := _npcs[i]
		var ind: Sprite3D = npc["indicator"]
		if ind == null:
			continue
		var target_sc := 1.0 if i == _nearest_npc_idx else 0.0
		var cur_sc: float = lerpf(float(npc["ind_scale"]), target_sc, 1.0 - exp(-14.0 * delta))
		npc["ind_scale"] = cur_sc
		ind.scale = Vector3.ONE * cur_sc
		ind.position.y = 2.15 + sin(_time * 4.5) * 0.09

	# 2. Bobbing & Collecting Golden Cat Bells!
	for bell in _bells:
		if bool(bell["collected"]):
			continue
		var bsp: Sprite3D = bell["sprite"]
		var base_p: Vector3 = bell["base_pos"]
		var ph: float = bell["phase"]
		bsp.global_position = base_p + Vector3(0.0, sin(_time * 3.0 + ph) * 0.12, 0.0)
		if ppos.distance_to(bsp.global_position) < 1.15:
			bell["collected"] = true
			bells_collected += 1
			if _sfx_bell and _sfx_bell.stream:
				_sfx_bell.play()
			if _dialogue_ui and _dialogue_ui.has_method("show_bell_toast"):
				_dialogue_ui.call("show_bell_toast", bells_collected, total_bells)
			var tw := create_tween()
			tw.tween_property(bsp, "scale", Vector3.ONE * 1.65, 0.14).set_trans(Tween.TRANS_BACK)
			tw.parallel().tween_property(bsp, "position:y", bsp.position.y + 0.65, 0.30)
			tw.tween_property(bsp, "scale", Vector3.ZERO, 0.18)
			tw.tween_callback(bsp.queue_free)
			if bells_collected >= total_bells and _hero_sparkles:
				_hero_sparkles.emitting = true


func _interact_with_npc(npc: Dictionary) -> void:
	if _dialogue_ui == null:
		return
	var nid := String(npc["id"])
	var lines := PackedStringArray()
	var all_done := bells_collected >= total_bells

	if nid == "mochi":
		if all_done:
			lines.append("Meow!! Kamu berhasil nemuin keempat Lonceng Emas penjaga lembah, Kitty Hero!")
			lines.append("Lihat tuh, sekarang langkah kakimu ditemani kilau cahaya emas. Kakek bangga banget sama kamu~")
		else:
			lines.append("Meow~ Angin sore di dermaga kolam koi ini sejuk banget ya, Kitty.")
			lines.append("Ngomong-ngomong, ada %d dari %d Lonceng Emas kakek yang masih hilang di penjuru lembah..." % [total_bells - bells_collected, total_bells])
			lines.append("Coba jelajahi Api Unggun Tebing Barat, Kuil Kucing di seberang jembatan, Taman Sakura, dan dalam rumahmu ya!")
	elif nid == "nori":
		if all_done:
			lines.append("Wah, empat Lonceng Emasnya udah kumpul semua!! Harum kue ikan taiyaki langsung makin manis~")
			lines.append("Makan taiyaki hangat sepuasnya gratis khusus buat pahlawan kecil desa kita!")
		else:
			lines.append("Selamat datang di Kedai Taiyaki Bibi Nori! Kue ikan panggang hangat baru aja matang nih~")
			lines.append("Kalau kamu jalan ke Timur nyebrang jembatan sungai, ada Kuil Kucing Kuno sama pohon Sakura tempat piknik lho!")
	elif nid == "kuro":
		lines.append("Suara air sungai sama kelopak sakura yang jatuh di sini bikin ngantuk ya...")
		if not all_done:
			lines.append("Eh, tadi aku lihat kilau Lonceng Emas di dekat patung kucing batu di belakang gerbang Torii merah itu.")
		else:
			lines.append("Wah... kilau emas di kakimu hangat banget. Roh penjaga kuil pasti senang lihatnya.")
	else:
		lines.append("(Patung batu kucing kuno itu tersenyum teduh berbalut lumut hijau.)")
		lines.append("(Angin sepoi-sepoi membawa suara gemericik sungai dan bisikan damai dari hutan pinus...)")

	_player.set("input_locked", true)
	_player.set("dialogue_focus_active", true)
	_player.set("dialogue_focus_point", (npc["node"] as Node3D).global_position)
	_dialogue_ui.call("start_dialogue", String(npc["speaker"]), lines, npc["color"], float(npc["pitch"]))


func _on_dialogue_finished() -> void:
	if _player:
		_player.set("input_locked", false)
		_player.set("dialogue_focus_active", false)


func _update_dogs(delta: float) -> void:
	var ppos := _player.global_position
	var dlg_open := bool(_dialogue_ui and _dialogue_ui.get("is_open"))
	_nearest_dog_idx = -1
	var best_d := 3.05

	for i in range(_dogs.size()):
		var dog := _dogs[i]
		if bool(dog["defeated"]):
			continue
		var dnode: Node3D = dog["node"]
		if not is_instance_valid(dnode):
			continue
		var sp: Sprite3D = dog["sprite"]
		if sp and sp.hframes > 1:
			sp.frame = int((_time + float(dog["phase"])) * 4.5) % sp.hframes
			sp.flip_h = ppos.x > dnode.global_position.x
		var d := ppos.distance_to(dnode.global_position)
		if not is_indoors and not dlg_open and not is_transitioning and d < best_d:
			best_d = d
			_nearest_dog_idx = i

	for i in range(_dogs.size()):
		var dog := _dogs[i]
		if bool(dog["defeated"]):
			continue
		var ind: Sprite3D = dog["indicator"]
		if ind == null or not is_instance_valid(ind):
			continue
		var target_sc := 1.0 if i == _nearest_dog_idx else 0.0
		var cur_sc: float = lerpf(float(dog["ind_scale"]), target_sc, 1.0 - exp(-14.0 * delta))
		dog["ind_scale"] = cur_sc
		ind.scale = Vector3.ONE * cur_sc
		ind.position.y = 2.08 + sin(_time * 6.0) * 0.10


func _start_dog_battle(dog_idx: int) -> void:
	if _battle_ui == null or dog_idx < 0 or dog_idx >= _dogs.size():
		return
	var dog := _dogs[dog_idx]
	if bool(dog["defeated"]):
		return

	_active_dog_idx = dog_idx
	is_transitioning = true
	_player.set("input_locked", true)
	if _sfx_door and _sfx_door.stream:
		_sfx_door.play()

	if _iris_mat and _iris_rect:
		var vp := get_viewport().get_visible_rect().size
		if vp.y > 1.0:
			_iris_mat.set_shader_parameter("aspect", vp.x / vp.y)
		_set_iris_radius(1.40)

	var tw := create_tween()
	if _iris_mat:
		tw.tween_method(_set_iris_radius, 1.40, 0.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.08)
	tw.tween_callback(func() -> void:
		if _map_ui:
			_map_ui.is_full_map_open = false
			_map_ui.visible = false
		if _amb_wind:
			_amb_wind.volume_db = -18.0
		_battle_ui.call("start_battle", String(dog["title"]), int(dog["hp"]), int(dog["atk"]))
	)
	tw.tween_interval(0.06)
	if _iris_mat:
		tw.tween_method(_set_iris_radius, 0.0, 1.45, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		is_transitioning = false
	)


func _on_battle_ended(player_won: bool) -> void:
	is_transitioning = true
	if _iris_mat and _iris_rect:
		var vp := get_viewport().get_visible_rect().size
		if vp.y > 1.0:
			_iris_mat.set_shader_parameter("aspect", vp.x / vp.y)
		_iris_mat.set_shader_parameter("center", Vector2(0.5, 0.5))

	var tw := create_tween()
	if _iris_mat:
		tw.tween_method(_set_iris_radius_center, 1.40, 0.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.08)
	tw.tween_callback(func() -> void:
		if _battle_ui:
			_battle_ui.call("close_battle")
		if _camera:
			_camera.current = true
		if _map_ui:
			_map_ui.visible = true
		if _amb_wind:
			_amb_wind.volume_db = -10.5
		if player_won and _active_dog_idx >= 0 and _active_dog_idx < _dogs.size():
			var dog := _dogs[_active_dog_idx]
			dog["defeated"] = true
			var dnode: Node3D = dog["node"]
			if is_instance_valid(dnode):
				dnode.visible = false
				dnode.queue_free()
		elif not player_won and _player:
			_player.global_position = OUTDOOR_EXIT_SPAWN
			_player.velocity = Vector3.ZERO
			if _player.has_method("snap_camera_immediately"):
				_player.call("snap_camera_immediately")
		_active_dog_idx = -1
	)
	tw.tween_interval(0.08)
	if _iris_mat:
		tw.tween_method(_set_iris_radius, 0.0, 1.45, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_player.set("input_locked", false)
		is_transitioning = false
	)


func _set_iris_radius_center(val: float) -> void:
	if _iris_mat:
		_iris_mat.set_shader_parameter("radius", val)
		_iris_mat.set_shader_parameter("center", Vector2(0.5, 0.5))


func _update_see_through_occlusion(delta: float) -> void:
	var cam_pos := _camera.global_position
	var player_pos := _player.global_position
	var target_pos := player_pos + Vector3(0.0, 0.78, 0.0)
	var ray := target_pos - cam_pos
	var dz := ray.z

	for entry in _trees:
		var tnode: Node3D = entry["node"]
		var tpos := tnode.global_position
		var should_fade := false

		if tpos.z > player_pos.z + 0.15 and tpos.z < cam_pos.z - 0.5 and absf(dz) > 0.01:
			var s := (tpos.z - cam_pos.z) / dz
			if s > 0.05 and s < 1.02:
				var hit := cam_pos + ray * s
				var dx := absf(hit.x - tpos.x)
				var dy := hit.y - tpos.y
				if dy >= -0.1 and dy <= 5.85:
					var half_w := 1.95 if dy > 0.85 else 0.75
					if dx <= half_w:
						should_fade = true

		var target_a := 0.35 if should_fade else 1.0
		var cur_a: float = entry["alpha"]
		if absf(cur_a - target_a) > 0.002:
			cur_a = lerpf(cur_a, target_a, 1.0 - exp(-10.0 * delta))
			if cur_a > 0.992 and target_a == 1.0:
				cur_a = 1.0
			entry["alpha"] = cur_a
			var sp: Sprite3D = entry["sprite"]
			sp.set_instance_shader_parameter("occlude_alpha", cur_a)

	var house_blocks := false
	if player_pos.z < -3.25:
		house_blocks = _segment_intersects_aabb(cam_pos, target_pos, HOUSE_AABB_MIN, HOUSE_AABB_MAX)

	var target_ht := 0.64 if house_blocks else 0.0
	if absf(_house_transp - target_ht) > 0.002:
		_house_transp = lerpf(_house_transp, target_ht, 1.0 - exp(-10.0 * delta))
		if _house_transp < 0.008 and target_ht == 0.0:
			_house_transp = 0.0
		for g in _house_geoms:
			g.transparency = _house_transp


func _segment_intersects_aabb(p0: Vector3, p1: Vector3, bmin: Vector3, bmax: Vector3) -> bool:
	var d := p1 - p0
	var tmin := 0.0
	var tmax := 1.0
	for axis in range(3):
		if absf(d[axis]) < 0.00001:
			if p0[axis] < bmin[axis] or p0[axis] > bmax[axis]:
				return false
		else:
			var inv_d := 1.0 / d[axis]
			var t1 := (bmin[axis] - p0[axis]) * inv_d
			var t2 := (bmax[axis] - p0[axis]) * inv_d
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return false
	return true


func _check_door_portals() -> void:
	var p := _player.global_position
	if not is_indoors:
		var flat_d := Vector2(p.x - OUTDOOR_DOOR_TRIGGER.x, p.z - OUTDOOR_DOOR_TRIGGER.z).length()
		if flat_d < 0.65 and absf(p.y) < 0.5:
			_run_iris_portal(true)
	else:
		var flat_d := Vector2(p.x - INDOOR_EXIT_TRIGGER.x, p.z - INDOOR_EXIT_TRIGGER.z).length()
		if flat_d < 0.85:
			_run_iris_portal(false)


func _run_iris_portal(enter_house: bool) -> void:
	is_transitioning = true
	_player.set("input_locked", true)
	if _sfx_door and _sfx_door.stream:
		_sfx_door.play()

	if _iris_mat and _iris_rect:
		var vp := get_viewport().get_visible_rect().size
		if vp.y > 1.0:
			_iris_mat.set_shader_parameter("aspect", vp.x / vp.y)
		if _camera:
			var sp := _camera.unproject_position(_player.global_position + Vector3(0.0, 1.0, 0.0))
			var uv := Vector2(clampf(sp.x / maxf(vp.x, 1.0), 0.15, 0.85), clampf(sp.y / maxf(vp.y, 1.0), 0.15, 0.85))
			_iris_mat.set_shader_parameter("center", uv)

	var tw := create_tween()
	if _iris_mat:
		tw.tween_method(_set_iris_radius, 1.40, 0.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.12)
	tw.tween_callback(func() -> void:
		_apply_portal_switch(enter_house)
	)
	tw.tween_interval(0.08)
	if _iris_mat:
		tw.tween_method(_set_iris_radius, 0.0, 1.45, 0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_door_cooldown = 0.75
		_player.set("input_locked", false)
		is_transitioning = false
	)


func _set_iris_radius(val: float) -> void:
	if _iris_mat:
		_iris_mat.set_shader_parameter("radius", val)
		if _camera and _player:
			var vp := get_viewport().get_visible_rect().size
			var sp := _camera.unproject_position(_player.global_position + Vector3(0.0, 1.0, 0.0))
			var uv := Vector2(clampf(sp.x / maxf(vp.x, 1.0), 0.15, 0.85), clampf(sp.y / maxf(vp.y, 1.0), 0.15, 0.85))
			_iris_mat.set_shader_parameter("center", uv)


func _apply_portal_switch(enter_house: bool) -> void:
	is_indoors = enter_house
	_player.set("is_indoors_cam", enter_house)
	if enter_house:
		_player.global_position = INDOOR_SPAWN
		_player.velocity = Vector3.ZERO
		if _player.has_method("snap_camera_immediately"):
			_player.call("snap_camera_immediately")
		if _map_ui:
			_map_ui.is_full_map_open = false
			_map_ui.visible = false
		if _world_env and _world_env.environment:
			_world_env.environment.fog_enabled = false
		if _amb_wind:
			_amb_wind.volume_db = -21.0
	else:
		_player.global_position = OUTDOOR_EXIT_SPAWN
		_player.velocity = Vector3.ZERO
		if _player.has_method("snap_camera_immediately"):
			_player.call("snap_camera_immediately")
		if _map_ui:
			_map_ui.visible = true
		if _world_env and _world_env.environment:
			_world_env.environment.fog_enabled = true
		if _amb_wind:
			_amb_wind.volume_db = -10.5
