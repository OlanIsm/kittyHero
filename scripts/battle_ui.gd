extends Control

signal battle_ended(player_won: bool)

enum Phase { INACTIVE, DEALING, PLAYER_PICK, EXECUTING, ENEMY_TURN, RESULT }

var phase: Phase = Phase.INACTIVE
var is_active: bool = false
var _arena: Node3D = null

# Combat Stats
var player_max_hp: int = 120
var player_hp: int = 120
var player_buff_pct: float = 0.0   # 0.30, 0.50, 0.80
var player_buff_turns: int = 0

var enemy_name: String = "Anjing Liar"
var enemy_max_hp: int = 150
var enemy_hp: int = 150
var enemy_atk: int = 20
var enemy_bleed_dmg: int = 0
var enemy_bleed_turns: int = 0

# 7DS: Grand Cross Card Hand (5 cards), 3-Move Queue, & Round Snapshot for Reset
var hand: Array[Dictionary] = []
var action_queue: Array[Dictionary] = []
var _round_start_hand_snapshot: Array[Dictionary] = []
var active_slot: int = -1
var hovered_card_idx: int = -1
var _reset_hovered: bool = false
var _round_num: int = 1

# Drag-to-Move Card State (Moving left/right costs 1 Move!)
var _press_idx: int = -1
var _press_start_pos: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _drag_pos: Vector2 = Vector2.ZERO
var _drag_vel_x: float = 0.0
var _drag_target_idx: int = -1

# Pop-up Flying Cards (from Hand -> Action Queue Slot!)
var _flying_cards: Array[Dictionary] = []
var _pending_exec_timer: float = -1.0

# 2D Overlay VFX & Popups (synced to 3D BattleArena3D!)
var _time: float = 0.0
var _slash_vfx_timer: float = 0.0
var _slash_vfx_color: Color = Color(1.0, 0.92, 0.58)
var _slash_vfx_pos: Vector2 = Vector2.ZERO
var _banner_text: String = ""
var _banner_color: Color = Color(0.96, 0.80, 0.30)
var _popups: Array[Dictionary] = []

# Textures & Audio
var _icon_strike: Texture2D = null
var _icon_buff: Texture2D = null
var _icon_bleed: Texture2D = null

var _sfx_merge: AudioStreamPlayer = null
var _sfx_slash: AudioStreamPlayer = null
var _sfx_buff: AudioStreamPlayer = null
var _sfx_dog: AudioStreamPlayer = null
var _sfx_win: AudioStreamPlayer = null
var _rng := RandomNumberGenerator.new()

const CARD_TYPES := ["strike", "buff", "bleed"]
const STRIKE_DMG := [20, 30, 50]
const BUFF_PCT := [0.30, 0.50, 0.80]
const BUFF_TURNS := [2, 2, 3]
const BLEED_HIT := [10, 15, 25]
const BLEED_DOT := [8, 14, 22]
const BLEED_TURNS := [2, 2, 3]

const CARD_W := 116.0
const CARD_H := 154.0
const CARD_GAP := 14.0


func _ready() -> void:
	_rng.randomize()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_icon_strike = _safe_load("res://assets/world/card_icon_strike.png")
	_icon_buff = _safe_load("res://assets/world/card_icon_buff.png")
	_icon_bleed = _safe_load("res://assets/world/card_icon_bleed.png")

	_sfx_merge = _make_sfx("res://assets/audio/sfx_card_merge.wav", -5.0)
	_sfx_slash = _make_sfx("res://assets/audio/sfx_slash.wav", -5.0)
	_sfx_buff = _make_sfx("res://assets/audio/sfx_buff.wav", -5.5)
	_sfx_dog = _make_sfx("res://assets/audio/sfx_dog_hit.wav", -5.5)
	_sfx_win = _make_sfx("res://assets/audio/sfx_bell_pickup.wav", -4.5)


func _exit_tree() -> void:
	for p in [_sfx_merge, _sfx_slash, _sfx_buff, _sfx_dog, _sfx_win]:
		if is_instance_valid(p):
			p.stop()
			p.stream = null


func set_arena(arena_node: Node3D) -> void:
	_arena = arena_node


func _safe_load(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _make_sfx(path: String, vol: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	if ResourceLoader.exists(path):
		p.stream = load(path)
	p.volume_db = vol
	add_child(p)
	return p


func start_battle(dog_title: String, dog_hp: int, dog_atk: int) -> void:
	enemy_name = dog_title
	enemy_max_hp = dog_hp
	enemy_hp = dog_hp
	enemy_atk = dog_atk
	enemy_bleed_dmg = 0
	enemy_bleed_turns = 0

	player_max_hp = 120
	player_hp = 120
	player_buff_pct = 0.0
	player_buff_turns = 0

	hand.clear()
	action_queue.clear()
	_round_start_hand_snapshot.clear()
	_flying_cards.clear()
	_popups.clear()
	active_slot = -1
	hovered_card_idx = -1
	_press_idx = -1
	_is_dragging = false
	_drag_target_idx = -1
	_pending_exec_timer = -1.0
	_round_num = 1
	_banner_text = ""
	_slash_vfx_timer = 0.0

	if _arena and _arena.has_method("activate_arena"):
		_arena.call("activate_arena")

	is_active = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	phase = Phase.DEALING

	_deal_round_hand_animated(false)
	queue_redraw()


func close_battle() -> void:
	is_active = false
	visible = false
	phase = Phase.INACTIVE
	_pending_exec_timer = -1.0
	_is_dragging = false
	_press_idx = -1
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _arena and _arena.has_method("deactivate_arena"):
		_arena.call("deactivate_arena")


# ==============================================================================
# 7DS: GRAND CROSS LEFT-TO-RIGHT DEAL & AUTO-MERGE ENGINE
# ==============================================================================
func _make_card(ctype: String, lvl: int, spawn_pos: Vector2, deal_delay: float = 0.0) -> Dictionary:
	return {
		"type": ctype,
		"level": lvl,
		"flash": 0.0,
		"vis_pos": spawn_pos,
		"vis_scale": 0.72 if deal_delay >= 0.0 else 1.0,
		"vis_rot": -0.14 if deal_delay >= 0.0 else 0.0,
		"deal_delay": deal_delay,
		"pop_bump": 0.0,
	}


func _make_random_card(spawn_pos: Vector2, deal_delay: float) -> Dictionary:
	var ctype: String = CARD_TYPES[_rng.randi_range(0, CARD_TYPES.size() - 1)]
	return _make_card(ctype, 1, spawn_pos, deal_delay)


func _deal_round_hand_animated(play_sfx_on_first_merge: bool = true) -> void:
	phase = Phase.DEALING
	_pending_exec_timer = -1.0
	var vp := get_viewport_rect().size
	var safety := 0
	var first_pass := true

	while safety < 24 and is_active:
		safety += 1
		var added := 0
		var y_base := vp.y - CARD_H - 22.0
		while hand.size() < 5:
			var spawn := Vector2(-150.0 - float(added) * 58.0, y_base + 14.0)
			hand.append(_make_random_card(spawn, float(added) * 0.075))
			added += 1

		if added > 0:
			var wait_t := 0.24 + float(added) * 0.075
			await get_tree().create_timer(wait_t).timeout
			if not is_active:
				return

		# Check adjacent identical same-level cards (< 3) and merge!
		var did_merge := _merge_adjacent_pass()
		if did_merge:
			if (play_sfx_on_first_merge or not first_pass) and _sfx_merge and _sfx_merge.stream:
				_sfx_merge.play()
			first_pass = false
			await get_tree().create_timer(0.32).timeout
			if not is_active:
				return
		else:
			break

	if not is_active:
		return

	# Save exact snapshot of start-of-round hand for the Reset/Rewind button!
	_save_round_snapshot()
	phase = Phase.PLAYER_PICK
	queue_redraw()


func _save_round_snapshot() -> void:
	_round_start_hand_snapshot.clear()
	for c in hand:
		_round_start_hand_snapshot.append({
			"type": String(c["type"]),
			"level": int(c["level"]),
		})


func _reset_round_moves() -> void:
	if phase != Phase.PLAYER_PICK or action_queue.is_empty():
		return
	_pending_exec_timer = -1.0
	_is_dragging = false
	_press_idx = -1
	_drag_target_idx = -1
	_flying_cards.clear()
	action_queue.clear()

	var vp := get_viewport_rect().size
	var slot_origin := _get_action_slot_rect(0, vp).get_center()
	hand.clear()
	for i in range(_round_start_hand_snapshot.size()):
		var snap := _round_start_hand_snapshot[i]
		var c := _make_card(String(snap["type"]), int(snap["level"]), slot_origin + Vector2(float(i - 2) * 32.0, 20.0), 0.0)
		c["vis_scale"] = 0.78
		c["vis_rot"] = 0.0
		c["flash"] = 0.45
		hand.append(c)

	if _sfx_merge and _sfx_merge.stream:
		_sfx_merge.pitch_scale = 0.85
		_sfx_merge.play()
	_spawn_popup(Vector2(vp.x * 0.5, vp.y * 0.22), "RESET ROUND!", Color(0.96, 0.86, 0.48))
	queue_redraw()


func _merge_adjacent_pass() -> bool:
	var i := 0
	while i < hand.size() - 1:
		var a := hand[i]
		var b := hand[i + 1]
		if a["type"] == b["type"] and int(a["level"]) == int(b["level"]) and int(a["level"]) < 3:
			var new_lvl: int = int(a["level"]) + 1
			a["level"] = new_lvl
			a["flash"] = 1.0
			a["pop_bump"] = 0.34
			hand.remove_at(i + 1)
			var vp := get_viewport_rect().size
			var card_r := _get_hand_target_rect(i, max(hand.size(), 1), vp)
			var stars := "★★" if new_lvl == 2 else "★★★"
			_spawn_popup(card_r.get_center() + Vector2(0, -48), "UPGRADE %s" % stars, Color(1.0, 0.88, 0.32))
			return true
		i += 1
	return false


func _merge_in_hand_after_action() -> void:
	var merged_any := false
	while _merge_adjacent_pass():
		merged_any = true
	if merged_any and _sfx_merge and _sfx_merge.stream:
		_sfx_merge.pitch_scale = 1.05
		_sfx_merge.play()


func _pick_card(idx: int) -> void:
	if phase != Phase.PLAYER_PICK or idx < 0 or idx >= hand.size() or action_queue.size() >= 3:
		return
	var vp := get_viewport_rect().size
	var card := hand[idx]
	var from_pos: Vector2 = card.get("vis_pos", _get_hand_target_rect(idx, hand.size(), vp).position)
	hand.remove_at(idx)

	var slot_idx := action_queue.size()
	var queued_card := {
		"type": String(card["type"]),
		"level": int(card["level"]),
		"flash": 0.9,
		"arrived": false,
	}
	action_queue.append(queued_card)

	# Pop-up flying animation from Hand -> Action Slot!
	var to_rect := _get_action_slot_rect(slot_idx, vp)
	_flying_cards.append({
		"card": queued_card,
		"slot_idx": slot_idx,
		"start_pos": from_pos,
		"end_pos": to_rect.position,
		"t": 0.0,
		"duration": 0.28,
	})

	if _sfx_slash and _sfx_slash.stream:
		_sfx_slash.pitch_scale = 1.45
		_sfx_slash.play()

	# Remaining cards slide together & auto-merge if matching!
	_merge_in_hand_after_action()

	if action_queue.size() >= 3 or hand.is_empty():
		# Short 0.55s grace window so the player can still hit RESET if they misclicked!
		_pending_exec_timer = 0.55
	queue_redraw()


func _move_card_in_hand(from_idx: int, to_idx: int) -> void:
	if phase != Phase.PLAYER_PICK or action_queue.size() >= 3:
		return
	if from_idx < 0 or from_idx >= hand.size() or to_idx < 0 or to_idx >= hand.size() or from_idx == to_idx:
		return

	var vp := get_viewport_rect().size
	var moved := hand[from_idx]
	moved["pop_bump"] = 0.24
	moved["flash"] = 0.55
	hand.remove_at(from_idx)
	hand.insert(to_idx, moved)

	# Consumes 1 Move (shown as a crisp "GESER" badge in the action queue!)
	var slot_idx := action_queue.size()
	var move_token := {
		"type": "move",
		"level": 1,
		"flash": 0.85,
		"arrived": false,
	}
	action_queue.append(move_token)

	var to_rect := _get_action_slot_rect(slot_idx, vp)
	_flying_cards.append({
		"card": move_token,
		"slot_idx": slot_idx,
		"start_pos": _drag_pos - Vector2(CARD_W * 0.5, CARD_H * 0.5),
		"end_pos": to_rect.position,
		"t": 0.0,
		"duration": 0.26,
	})

	_spawn_popup(moved["vis_pos"] + Vector2(CARD_W * 0.5, -24.0), "GESER!", Color(0.68, 0.90, 1.0))

	# Check if moving placed matching cards next to each other -> AUTO UPGRADE!
	_merge_in_hand_after_action()

	if action_queue.size() >= 3:
		_pending_exec_timer = 0.55
	queue_redraw()


# ==============================================================================
# TURN EXECUTION (DRIVING REAL 3D ANIMATIONS IN BattleArena3D!)
# ==============================================================================
func _execute_player_turn() -> void:
	phase = Phase.EXECUTING
	hovered_card_idx = -1
	_is_dragging = false
	_press_idx = -1
	_pending_exec_timer = -1.0
	_flying_cards.clear()
	for q in action_queue:
		q["arrived"] = true
	_run_turn_sequence()


func _get_kitty_anchor() -> Vector2:
	if _arena and _arena.has_method("get_kitty_screen_pos"):
		return _arena.call("get_kitty_screen_pos") as Vector2
	var vp := get_viewport_rect().size
	return Vector2(vp.x * 0.28, vp.y * 0.52)


func _get_dog_anchor() -> Vector2:
	if _arena and _arena.has_method("get_dog_screen_pos"):
		return _arena.call("get_dog_screen_pos") as Vector2
	var vp := get_viewport_rect().size
	return Vector2(vp.x * 0.72, vp.y * 0.52)


func _sync_arena_status_vfx() -> void:
	if _arena and _arena.has_method("set_status_vfx"):
		_arena.call("set_status_vfx", player_buff_turns > 0, enemy_bleed_turns > 0)


func _run_turn_sequence() -> void:
	for i in range(action_queue.size()):
		if not is_active:
			return
		active_slot = i
		var card := action_queue[i]
		var ctype: String = String(card["type"])
		var lvl: int = int(card["level"])

		if ctype == "move":
			# Card move was already performed in hand; brief highlight & continue!
			await get_tree().create_timer(0.16).timeout
			continue

		if ctype == "strike":
			var base_dmg: int = STRIKE_DMG[lvl - 1]
			var final_dmg := int(round(float(base_dmg) * (1.0 + player_buff_pct)))
			var on_hit := func() -> void:
				enemy_hp = max(0, enemy_hp - final_dmg)
				_slash_vfx_timer = 0.24
				_slash_vfx_color = Color(1.0, 0.92, 0.52)
				_slash_vfx_pos = _get_dog_anchor()
				if _sfx_slash and _sfx_slash.stream:
					_sfx_slash.pitch_scale = _rng.randf_range(0.92, 1.08)
					_sfx_slash.play()
				_spawn_popup(_get_dog_anchor() + Vector2(-90, -108), "-%d" % final_dmg, Color(1.0, 0.92, 0.52))

			if _arena and _arena.has_method("play_kitty_strike"):
				await _arena.call("play_kitty_strike", lvl, on_hit)
			else:
				on_hit.call()
				await get_tree().create_timer(0.35).timeout

		elif ctype == "buff":
			var pct: float = BUFF_PCT[lvl - 1]
			var turns: int = BUFF_TURNS[lvl - 1]
			var on_peak := func() -> void:
				player_buff_pct = maxf(player_buff_pct, pct)
				player_buff_turns = max(player_buff_turns, turns)
				_sync_arena_status_vfx()
				if _sfx_buff and _sfx_buff.stream:
					_sfx_buff.play()
				_spawn_popup(_get_kitty_anchor() + Vector2(-90, -112), "+%d%% DMG!" % int(round(pct * 100.0)), Color(1.0, 0.86, 0.32))

			if _arena and _arena.has_method("play_kitty_buff"):
				await _arena.call("play_kitty_buff", lvl, on_peak)
			else:
				on_peak.call()
				await get_tree().create_timer(0.35).timeout

		elif ctype == "bleed":
			var hit_dmg := int(round(float(BLEED_HIT[lvl - 1]) * (1.0 + player_buff_pct)))
			var dot: int = BLEED_DOT[lvl - 1]
			var turns: int = BLEED_TURNS[lvl - 1]
			var on_hit := func() -> void:
				enemy_hp = max(0, enemy_hp - hit_dmg)
				enemy_bleed_dmg = max(enemy_bleed_dmg, dot)
				enemy_bleed_turns = max(enemy_bleed_turns, turns)
				_sync_arena_status_vfx()
				_slash_vfx_timer = 0.24
				_slash_vfx_color = Color(0.96, 0.28, 0.34)
				_slash_vfx_pos = _get_dog_anchor()
				if _sfx_slash and _sfx_slash.stream:
					_sfx_slash.pitch_scale = 1.18
					_sfx_slash.play()
				_spawn_popup(_get_dog_anchor() + Vector2(-90, -108), "-%d  BLEED!" % hit_dmg, Color(0.96, 0.30, 0.34))

			if _arena and _arena.has_method("play_kitty_bleed"):
				await _arena.call("play_kitty_bleed", lvl, on_hit)
			else:
				on_hit.call()
				await get_tree().create_timer(0.35).timeout

		if enemy_hp <= 0:
			await _finish_battle(true)
			return

	active_slot = -1
	action_queue.clear()

	# Enemy Bleed Tick before Bad Dog attacks!
	if enemy_bleed_turns > 0 and enemy_hp > 0:
		await get_tree().create_timer(0.20).timeout
		var tick_dmg := enemy_bleed_dmg
		enemy_hp = max(0, enemy_hp - tick_dmg)
		enemy_bleed_turns -= 1
		if enemy_bleed_turns <= 0:
			enemy_bleed_dmg = 0
		_sync_arena_status_vfx()
		if _sfx_slash and _sfx_slash.stream:
			_sfx_slash.pitch_scale = 1.28
			_sfx_slash.play()
		_spawn_popup(_get_dog_anchor() + Vector2(-90, -110), "-%d BLEED" % tick_dmg, Color(0.95, 0.25, 0.30))
		if _arena and _arena.has_method("play_dog_bleed_tick"):
			await _arena.call("play_dog_bleed_tick")
		if enemy_hp <= 0:
			await _finish_battle(true)
			return

	# Enemy Turn: Bad Dog 3D Pounce!
	phase = Phase.ENEMY_TURN
	await get_tree().create_timer(0.26).timeout
	var dmg := enemy_atk + _rng.randi_range(-2, 4)
	var on_dog_hit := func() -> void:
		player_hp = max(0, player_hp - dmg)
		if _sfx_dog and _sfx_dog.stream:
			_sfx_dog.play()
		_spawn_popup(_get_kitty_anchor() + Vector2(-90, -105), "-%d" % dmg, Color(0.98, 0.36, 0.32))

	if _arena and _arena.has_method("play_dog_attack"):
		await _arena.call("play_dog_attack", on_dog_hit)
	else:
		on_dog_hit.call()
		await get_tree().create_timer(0.35).timeout

	if player_hp <= 0:
		await _finish_battle(false)
		return

	# Tick down Kitty's ATK buff duration
	if player_buff_turns > 0:
		player_buff_turns -= 1
		if player_buff_turns <= 0:
			player_buff_pct = 0.0
	_sync_arena_status_vfx()

	# Next Round: Animated left-to-right refill to 5 cards & auto-merge!
	_round_num += 1
	_deal_round_hand_animated(true)


func _finish_battle(won: bool) -> void:
	phase = Phase.RESULT
	if won:
		_banner_text = "MENANG!"
		_banner_color = Color(0.98, 0.82, 0.30)
		if _sfx_win and _sfx_win.stream:
			_sfx_win.play()
		if _arena and _arena.has_method("play_victory_pose"):
			await _arena.call("play_victory_pose")
	else:
		_banner_text = "MUNDUR..."
		_banner_color = Color(0.90, 0.34, 0.32)
		if _arena and _arena.has_method("play_defeat_pose"):
			await _arena.call("play_defeat_pose")
	queue_redraw()
	await get_tree().create_timer(0.95).timeout
	battle_ended.emit(won)


func _spawn_popup(pos: Vector2, txt: String, col: Color) -> void:
	_popups.append({"pos": pos, "text": txt, "color": col, "life": 1.0})


# ==============================================================================
# LAYOUT, UPDATE, & INPUT (DRAG-MOVE + CLICK POP-UP + RESET)
# ==============================================================================
func _get_hand_target_rect(idx: int, total: int, vp: Vector2) -> Rect2:
	var row_w: float = float(total) * CARD_W + float(maxi(0, total - 1)) * CARD_GAP
	var start_x: float = (vp.x - row_w) * 0.5
	var y: float = vp.y - CARD_H - 22.0
	if idx == hovered_card_idx and phase == Phase.PLAYER_PICK and not _is_dragging:
		y -= 18.0
	return Rect2(Vector2(start_x + float(idx) * (CARD_W + CARD_GAP), y), Vector2(CARD_W, CARD_H))


func _get_action_slot_rect(slot_idx: int, vp: Vector2) -> Rect2:
	var sw := 76.0
	var sh := 88.0
	var gap := 16.0
	var total_w := 3.0 * sw + 2.0 * gap
	var sx := (vp.x - total_w) * 0.5
	var sy := 18.0
	return Rect2(Vector2(sx + float(slot_idx) * (sw + gap), sy), Vector2(sw, sh))


func _get_reset_btn_rect(vp: Vector2) -> Rect2:
	var last_slot := _get_action_slot_rect(2, vp)
	return Rect2(Vector2(last_slot.end.x + 18.0, last_slot.position.y + 22.0), Vector2(96.0, 44.0))


func _process(delta: float) -> void:
	if not is_active:
		return
	_time += delta
	_slash_vfx_timer = maxf(0.0, _slash_vfx_timer - delta)

	# Pending auto-execute countdown after 3rd move (can still press RESET!)
	if _pending_exec_timer > 0.0:
		_pending_exec_timer -= delta
		if _pending_exec_timer <= 0.0 and phase == Phase.PLAYER_PICK and action_queue.size() >= 3:
			_execute_player_turn()

	# Smoothly animate each card in hand (deal-from-left, slide-on-drag, pop-on-merge!)
	var vp := get_viewport_rect().size
	var total := hand.size()
	for i in range(total):
		var c := hand[i]
		if float(c["flash"]) > 0.0:
			c["flash"] = maxf(0.0, float(c["flash"]) - delta * 2.4)
		if float(c["pop_bump"]) > 0.0:
			c["pop_bump"] = maxf(0.0, float(c["pop_bump"]) - delta * 2.6)

		var d_delay: float = float(c.get("deal_delay", 0.0))
		if d_delay > 0.0:
			c["deal_delay"] = maxf(0.0, d_delay - delta)
			continue

		if _is_dragging and i == _press_idx:
			var tgt := _drag_pos - Vector2(CARD_W * 0.5, CARD_H * 0.5 + 16.0)
			c["vis_pos"] = (c["vis_pos"] as Vector2).lerp(tgt, 1.0 - exp(-26.0 * delta))
			c["vis_scale"] = lerpf(float(c["vis_scale"]), 1.12, 1.0 - exp(-18.0 * delta))
			c["vis_rot"] = lerpf(float(c["vis_rot"]), clampf(_drag_vel_x * 0.0007, -0.22, 0.22), 1.0 - exp(-16.0 * delta))
		else:
			# Determine visual slot index (shifting cards smoothly aside while dragging!)
			var vis_idx := i
			if _is_dragging and _press_idx >= 0 and _drag_target_idx >= 0:
				if _press_idx < _drag_target_idx and i > _press_idx and i <= _drag_target_idx:
					vis_idx = i - 1
				elif _press_idx > _drag_target_idx and i >= _drag_target_idx and i < _press_idx:
					vis_idx = i + 1

			var target_r := _get_hand_target_rect(vis_idx, total, vp)
			var cur_p: Vector2 = c["vis_pos"]
			var new_p := cur_p.lerp(target_r.position, 1.0 - exp(-14.5 * delta))
			c["vis_pos"] = new_p
			var tgt_sc := 1.06 if (i == hovered_card_idx and phase == Phase.PLAYER_PICK and not _is_dragging) else 1.0
			tgt_sc += float(c["pop_bump"])
			c["vis_scale"] = lerpf(float(c["vis_scale"]), tgt_sc, 1.0 - exp(-16.0 * delta))
			c["vis_rot"] = lerpf(float(c["vis_rot"]), 0.0, 1.0 - exp(-14.0 * delta))

	_drag_vel_x = lerpf(_drag_vel_x, 0.0, 1.0 - exp(-12.0 * delta))

	# Update pop-up flying cards (Hand -> Action Queue Slot!)
	var keep_fly: Array[Dictionary] = []
	for f in _flying_cards:
		f["t"] = float(f["t"]) + delta / float(f["duration"])
		if float(f["t"]) >= 1.0:
			var qcard: Dictionary = f["card"]
			qcard["arrived"] = true
			qcard["flash"] = 0.8
		else:
			keep_fly.append(f)
	_flying_cards = keep_fly

	# Update floating popups
	var keep_pop: Array[Dictionary] = []
	for p in _popups:
		p["life"] = float(p["life"]) - delta * 1.1
		p["pos"] = (p["pos"] as Vector2) + Vector2(0, -48.0 * delta)
		if float(p["life"]) > 0.0:
			keep_pop.append(p)
	_popups = keep_pop
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not is_active:
		return
	var vp := get_viewport_rect().size

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_reset_hovered = (phase == Phase.PLAYER_PICK and not action_queue.is_empty() and _get_reset_btn_rect(vp).has_point(mm.position))

		if _press_idx >= 0 and phase == Phase.PLAYER_PICK:
			if not _is_dragging and mm.position.distance_to(_press_start_pos) >= 14.0:
				_is_dragging = true
			if _is_dragging:
				_drag_vel_x = mm.relative.x / maxf(get_process_delta_time(), 0.008)
				_drag_pos = mm.position
				# Calculate target slot index based on horizontal cursor position
				var total := hand.size()
				var row_w: float = float(total) * CARD_W + float(maxi(0, total - 1)) * CARD_GAP
				var start_x: float = (vp.x - row_w) * 0.5
				var rel_x := mm.position.x - start_x
				_drag_target_idx = clampi(int(floor(rel_x / (CARD_W + CARD_GAP))), 0, maxi(0, total - 1))
				mouse_default_cursor_shape = Control.CURSOR_DRAG
				return

		hovered_card_idx = -1
		if phase == Phase.PLAYER_PICK and action_queue.size() < 3:
			for i in range(hand.size()):
				var r := Rect2(hand[i]["vis_pos"] as Vector2, Vector2(CARD_W, CARD_H))
				if r.has_point(mm.position):
					hovered_card_idx = i
					break
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (hovered_card_idx >= 0 or _reset_hovered) else Control.CURSOR_ARROW

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if phase == Phase.PLAYER_PICK and not action_queue.is_empty() and _get_reset_btn_rect(vp).has_point(mb.position):
					_reset_round_moves()
					accept_event()
					return
				if phase == Phase.PLAYER_PICK and action_queue.size() < 3:
					for i in range(hand.size()):
						var r := Rect2(hand[i]["vis_pos"] as Vector2, Vector2(CARD_W, CARD_H))
						if r.has_point(mb.position):
							_press_idx = i
							_press_start_pos = mb.position
							_drag_pos = mb.position
							_drag_target_idx = i
							_is_dragging = false
							accept_event()
							return
			else:
				# Mouse Released!
				if _press_idx >= 0 and phase == Phase.PLAYER_PICK:
					var src := _press_idx
					var was_drag := _is_dragging
					var dst := _drag_target_idx
					_press_idx = -1
					_is_dragging = false
					_drag_target_idx = -1
					if was_drag:
						if dst >= 0 and dst != src:
							_move_card_in_hand(src, dst)
					else:
						_pick_card(src)
					accept_event()
					return


func _unhandled_input(event: InputEvent) -> void:
	if not is_active:
		return
	if phase == Phase.PLAYER_PICK and event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		var k := ke.keycode if ke.keycode != 0 else ke.physical_keycode
		if k in [KEY_R, KEY_BACKSPACE] and not action_queue.is_empty():
			_reset_round_moves()
			get_viewport().set_input_as_handled()
			return
		var idx := k - KEY_1
		if idx >= 0 and idx < hand.size() and action_queue.size() < 3:
			_pick_card(idx)
			get_viewport().set_input_as_handled()


# ==============================================================================
# TRANSPARENT 2D OVERLAY RENDERING (ON TOP OF 3D BattleArena3D!)
# ==============================================================================
func _draw() -> void:
	if not is_active:
		return
	var vp := get_viewport_rect().size
	var ink := Color(0.14, 0.11, 0.14, 1.0)
	var font := ThemeDB.fallback_font

	# 1. Subtle Translucent Hand Tray at Bottom (leaving 3D Forest Arena 100% visible!)
	var tray_y := vp.y - 194.0
	draw_rect(Rect2(0, tray_y, vp.x, 194.0), Color(0.12, 0.10, 0.14, 0.56), true)
	draw_line(Vector2(0, tray_y), Vector2(vp.x, tray_y), Color(0.95, 0.88, 0.74, 0.85), 3.0)

	# 2. Stylized 2D Claw Slash Arc over 3D Impact Point
	if _slash_vfx_timer > 0.0:
		var t_s := _slash_vfx_timer / 0.24
		for oi in [-26.0, 0.0, 26.0]:
			draw_line(
				_slash_vfx_pos + Vector2(-62 + oi, -56 + oi * 0.5),
				_slash_vfx_pos + Vector2(58 + oi, 30 + oi * 0.5),
				Color(_slash_vfx_color.r, _slash_vfx_color.g, _slash_vfx_color.b, t_s),
				8.0 * t_s
			)

	# 3. 3D-Anchored Fighter HP Bars & Status Badges
	var kpos := _get_kitty_anchor()
	var dpos := _get_dog_anchor()

	_draw_hp_bar(Vector2(kpos.x - 95, kpos.y - 148), 190.0, "Kitty Hero", player_hp, player_max_hp, Color(0.38, 0.78, 0.44))
	if player_buff_turns > 0:
		_draw_status_pill(Vector2(kpos.x - 95, kpos.y - 178),
			"ATK +%d%% (%dT)" % [int(round(player_buff_pct * 100.0)), player_buff_turns], Color(0.95, 0.72, 0.22))

	_draw_hp_bar(Vector2(dpos.x - 95, dpos.y - 148), 190.0, enemy_name, enemy_hp, enemy_max_hp, Color(0.86, 0.30, 0.28))
	if enemy_bleed_turns > 0:
		_draw_status_pill(Vector2(dpos.x - 95, dpos.y - 178),
			"BLEED -%d (%dT)" % [enemy_bleed_dmg, enemy_bleed_turns], Color(0.84, 0.20, 0.26))

	# 4. Top-Center 3 Action Queue Slots + Round Reset Button!
	_draw_action_slots(vp)
	_draw_reset_button(vp)

	# 5. Drop-Slot Preview Highlight while dragging a card left/right
	if _is_dragging and _drag_target_idx >= 0:
		var prev_r := _get_hand_target_rect(_drag_target_idx, hand.size(), vp)
		draw_rect(prev_r, Color(1.0, 0.92, 0.48, 0.24), true)
		draw_rect(prev_r, Color(1.0, 0.92, 0.48, 0.90), false, 3.0)

	# 6. Bottom 5-Card Hand (draw non-dragged cards first, dragged card on top!)
	for i in range(hand.size()):
		if _is_dragging and i == _press_idx:
			continue
		_draw_hand_card_animated(i, hand[i])
	if _is_dragging and _press_idx >= 0 and _press_idx < hand.size():
		_draw_hand_card_animated(_press_idx, hand[_press_idx])

	# 7. Pop-up Flying Cards (arcing from Hand -> Action Slot!)
	for f in _flying_cards:
		var t := clampf(float(f["t"]), 0.0, 1.0)
		var ease_t := 1.0 - pow(1.0 - t, 3.0)
		var sp: Vector2 = f["start_pos"]
		var ep: Vector2 = f["end_pos"]
		var pos := sp.lerp(ep, ease_t)
		# Parabolic pop-up lift!
		pos.y -= sin(t * PI) * 85.0
		var sc := lerpf(1.18, 0.66, ease_t) + sin(t * PI) * 0.14
		var sz := Vector2(CARD_W, CARD_H) * sc
		var r := Rect2(pos + (Vector2(CARD_W, CARD_H) - sz) * 0.5, sz)
		_draw_card(r, f["card"], true, t > 0.55)

	# 8. Floating Damage & Upgrade Popups
	for p in _popups:
		var col: Color = p["color"]
		var a := clampf(float(p["life"]), 0.0, 1.0)
		var pos: Vector2 = p["pos"]
		var txt: String = p["text"]
		draw_string(font, pos + Vector2(2, 2), txt, HORIZONTAL_ALIGNMENT_CENTER, 180.0, 22, Color(0.10, 0.08, 0.10, a))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 180.0, 22, Color(col.r, col.g, col.b, a))

	# 9. Victory / Defeat Center Banner
	if not _banner_text.is_empty():
		var br := Rect2(vp.x * 0.5 - 160, vp.y * 0.36 - 38, 320, 76)
		draw_rect(Rect2(br.position + Vector2(4, 6), br.size), Color(0, 0, 0, 0.45), true)
		draw_rect(br, _banner_color, true)
		draw_rect(br, ink, false, 4.0)
		draw_string(font, br.position + Vector2(0, 48), _banner_text, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 30, ink)


func _draw_hand_card_animated(idx: int, card: Dictionary) -> void:
	var vis_p: Vector2 = card["vis_pos"]
	var sc: float = float(card["vis_scale"])
	var rot: float = float(card["vis_rot"])
	var sz := Vector2(CARD_W, CARD_H)
	var center := vis_p + sz * 0.5

	draw_set_transform(center, rot, Vector2(sc, sc))
	var local_r := Rect2(-sz * 0.5, sz)
	var is_hl := (idx == hovered_card_idx and phase == Phase.PLAYER_PICK and not _is_dragging) or (_is_dragging and idx == _press_idx)
	_draw_card(local_r, card, is_hl, false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_hp_bar(pos: Vector2, width: float, title: String, hp: int, max_hp: int, fill_col: Color) -> void:
	var ink := Color(0.14, 0.11, 0.14, 1.0)
	var font := ThemeDB.fallback_font
	var r := Rect2(pos, Vector2(width, 22.0))
	draw_string(font, pos + Vector2(3, -5), "%s  %d/%d" % [title, hp, max_hp], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
	draw_string(font, pos + Vector2(2, -6), "%s  %d/%d" % [title, hp, max_hp], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.99, 0.97, 0.92))
	draw_rect(r, Color(0.16, 0.14, 0.18, 0.92), true)
	var pct := clampf(float(hp) / maxf(float(max_hp), 1.0), 0.0, 1.0)
	if pct > 0.0:
		draw_rect(Rect2(r.position + Vector2(2, 2), Vector2((r.size.x - 4) * pct, r.size.y - 4)), fill_col, true)
	draw_rect(r, ink, false, 2.6)


func _draw_status_pill(pos: Vector2, txt: String, bg: Color) -> void:
	var ink := Color(0.14, 0.11, 0.14, 1.0)
	var font := ThemeDB.fallback_font
	var r := Rect2(pos, Vector2(maxf(120.0, txt.length() * 8.2 + 16.0), 22.0))
	draw_rect(r, bg, true)
	draw_rect(r, ink, false, 2.0)
	draw_string(font, r.position + Vector2(8, 16), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


func _draw_action_slots(vp: Vector2) -> void:
	var ink := Color(0.14, 0.11, 0.14, 1.0)
	for i in range(3):
		var r := _get_action_slot_rect(i, vp)
		var is_cur := (i == active_slot)
		draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.35), true)
		if i < action_queue.size() and bool(action_queue[i].get("arrived", true)):
			_draw_card(r, action_queue[i], is_cur, true)
		else:
			draw_rect(r, Color(0.18, 0.16, 0.22, 0.72), true)
			draw_rect(r, Color(0.95, 0.88, 0.72, 0.75) if i == action_queue.size() else ink, false, 2.5)


func _draw_reset_button(vp: Vector2) -> void:
	if phase != Phase.PLAYER_PICK or action_queue.is_empty():
		return
	var ink := Color(0.14, 0.11, 0.14, 1.0)
	var font := ThemeDB.fallback_font
	var r := _get_reset_btn_rect(vp)
	var bg := Color(0.96, 0.42, 0.36) if _reset_hovered else Color(0.86, 0.32, 0.28)
	draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.36), true)
	draw_rect(r, bg, true)
	draw_rect(r, ink, false, 2.8)
	draw_string(font, r.position + Vector2(0, 28), "↺ RESET", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, Color.WHITE)


func _draw_card(r: Rect2, card: Dictionary, highlight: bool, compact: bool) -> void:
	var ink := Color(0.14, 0.11, 0.14, 1.0)
	var font := ThemeDB.fallback_font
	var ctype: String = String(card["type"])
	var lvl: int = int(card["level"])
	var flash: float = float(card.get("flash", 0.0))

	# Special compact token for "GESER" (1-Move Card Reorder!)
	if ctype == "move":
		draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.35), true)
		draw_rect(r, Color(0.45, 0.72, 0.88), true)
		draw_rect(r.grow(-4.0), Color(0.92, 0.96, 0.99), true)
		draw_rect(r, ink, false, 2.6)
		draw_string(font, r.position + Vector2(0, r.size.y * 0.48), "⇄", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, Color(0.20, 0.46, 0.68))
		draw_string(font, r.position + Vector2(0, r.size.y * 0.76), "GESER", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, ink)
		return

	# Tier frame color: Lv1 Bronze, Lv2 Silver, Lv3 Gold!
	var border_col := Color(0.72, 0.48, 0.28)
	if lvl == 2:
		border_col = Color(0.68, 0.80, 0.90)
	elif lvl >= 3:
		border_col = Color(0.98, 0.80, 0.26)

	var bg_col := Color(0.96, 0.90, 0.78)
	var accent := Color(0.86, 0.34, 0.28)
	var icon_tex := _icon_strike
	var title := "CAKAR"
	var stat_txt := "%d DMG" % STRIKE_DMG[lvl - 1]
	if ctype == "buff":
		accent = Color(0.90, 0.64, 0.18)
		icon_tex = _icon_buff
		title = "BUFF"
		stat_txt = "+%d%%" % int(round(BUFF_PCT[lvl - 1] * 100.0))
	elif ctype == "bleed":
		accent = Color(0.78, 0.20, 0.28)
		icon_tex = _icon_bleed
		title = "BLEED"
		stat_txt = "%d+%d/T" % [BLEED_HIT[lvl - 1], BLEED_DOT[lvl - 1]]

	# Shadow + Card Base + Tier Frame
	draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.38), true)
	draw_rect(r, border_col, true)
	draw_rect(r.grow(-5.0), bg_col, true)
	if highlight or flash > 0.05:
		draw_rect(r.grow(2.0), Color(1.0, 0.94, 0.56, 0.82 if highlight else flash), false, 3.5)
	draw_rect(r, ink, false, 2.8)

	# Stars header (★ / ★★ / ★★★)
	var stars := "★".repeat(lvl)
	var star_col := Color(0.98, 0.78, 0.20) if lvl >= 3 else (Color(0.32, 0.52, 0.72) if lvl == 2 else Color(0.58, 0.36, 0.18))
	draw_string(font, r.position + Vector2(0, 19 if compact else 22), stars, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12 if compact else 15, star_col)

	# Card Illustration Icon
	if icon_tex:
		var isz := 38.0 if compact else 68.0
		var ir := Rect2(Vector2(r.get_center().x - isz * 0.5, r.position.y + (24.0 if compact else 30.0)), Vector2(isz, isz))
		draw_texture_rect(icon_tex, ir, false)

	if not compact:
		var foot := Rect2(r.position.x + 8, r.end.y - 42, r.size.x - 16, 32)
		draw_rect(foot, accent, true)
		draw_rect(foot, ink, false, 2.0)
		draw_string(font, foot.position + Vector2(0, 14), title, HORIZONTAL_ALIGNMENT_CENTER, foot.size.x, 11, Color(1.0, 0.97, 0.90))
		draw_string(font, foot.position + Vector2(0, 27), stat_txt, HORIZONTAL_ALIGNMENT_CENTER, foot.size.x, 12, Color.WHITE)
