extends Control

signal dialogue_finished

var is_open: bool = false
var _speaker_name: String = ""
var _speaker_color: Color = Color(0.86, 0.33, 0.29)
var _voice_pitch: float = 1.0
var _lines: PackedStringArray = PackedStringArray()
var _line_idx: int = 0
var _visible_chars: float = 0.0
var _last_blip_char: int = -1
var _anim_time: float = 0.0
var _open_scale: float = 0.0

# Auto-hiding Golden Bell collectible toast (only pops in briefly on pickup, keeping HUD 100% clean!)
var _bell_icon: Texture2D = null
var _bell_count: int = 0
var _bell_total: int = 4
var _toast_timer: float = 0.0
var _toast_slide: float = 0.0

var _blip_player: AudioStreamPlayer = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://assets/world/golden_bell.png"):
		_bell_icon = load("res://assets/world/golden_bell.png")

	_blip_player = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://assets/audio/sfx_talk_blip.wav"):
		_blip_player.stream = load("res://assets/audio/sfx_talk_blip.wav")
	_blip_player.volume_db = -8.5
	add_child(_blip_player)


func start_dialogue(speaker: String, lines: PackedStringArray, badge_col: Color, voice_pitch: float = 1.0) -> void:
	if lines.is_empty():
		return
	_speaker_name = speaker
	_lines = lines
	_speaker_color = badge_col
	_voice_pitch = voice_pitch
	_line_idx = 0
	_visible_chars = 0.0
	_last_blip_char = -1
	is_open = true
	_open_scale = 0.75
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()


func show_bell_toast(current_bells: int, total_bells: int) -> void:
	_bell_count = current_bells
	_bell_total = total_bells
	_toast_timer = 3.4


func advance_or_complete() -> void:
	if not is_open:
		return
	var cur_text := _lines[_line_idx]
	if int(_visible_chars) < cur_text.length():
		_visible_chars = float(cur_text.length())
		queue_redraw()
		return

	_line_idx += 1
	if _line_idx >= _lines.size():
		is_open = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		dialogue_finished.emit()
	else:
		_visible_chars = 0.0
		_last_blip_char = -1
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if is_open and event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			advance_or_complete()
			accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		var k := ke.keycode if ke.keycode != 0 else ke.physical_keycode
		if k in [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			advance_or_complete()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_anim_time += delta
	var needs_draw := false

	if is_open:
		_open_scale = lerpf(_open_scale, 1.0, 1.0 - exp(-16.0 * delta))
		var cur_text := _lines[_line_idx]
		if int(_visible_chars) < cur_text.length():
			_visible_chars = minf(float(cur_text.length()), _visible_chars + delta * 42.0)
			var ci := int(_visible_chars)
			if ci > _last_blip_char and ci % 2 == 1:
				_last_blip_char = ci
				var ch := cur_text.substr(ci - 1, 1)
				if ch != " " and ch != "." and ch != ",":
					if _blip_player and _blip_player.stream:
						_blip_player.pitch_scale = _voice_pitch * _rng.randf_range(0.94, 1.08)
						_blip_player.play()
		needs_draw = true

	if _toast_timer > 0.0:
		_toast_timer -= delta
		_toast_slide = lerpf(_toast_slide, 1.0, 1.0 - exp(-12.0 * delta))
		needs_draw = true
	elif _toast_slide > 0.005:
		_toast_slide = lerpf(_toast_slide, 0.0, 1.0 - exp(-10.0 * delta))
		needs_draw = true
	else:
		_toast_slide = 0.0

	if needs_draw:
		queue_redraw()


func _draw() -> void:
	if _toast_slide > 0.01:
		_draw_bell_toast()
	if is_open:
		_draw_speech_bubble()


func _draw_bell_toast() -> void:
	var ink := Color(0.14, 0.11, 0.14, 0.98)
	var y_off := lerpf(-64.0, 18.0, _toast_slide)
	var box := Rect2(Vector2(20.0, y_off), Vector2(118.0, 44.0))
	draw_rect(Rect2(box.position + Vector2(3, 4), box.size), Color(0.06, 0.05, 0.08, 0.32), true)
	draw_rect(box, Color(0.98, 0.94, 0.85, 0.97), true)
	draw_rect(box, ink, false, 3.0)
	if _bell_icon:
		draw_texture_rect(_bell_icon, Rect2(box.position + Vector2(8, 5), Vector2(34, 34)), false)
	var font := ThemeDB.fallback_font
	draw_string(font, box.position + Vector2(50, 29), "%d / %d" % [_bell_count, _bell_total],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ink)


func _draw_speech_bubble() -> void:
	var vp := get_viewport_rect().size
	var ink := Color(0.14, 0.11, 0.14, 1.0)
	var font := ThemeDB.fallback_font

	var bw := minf(600.0, vp.x - 48.0)
	var bh := 126.0
	var center := Vector2(vp.x * 0.5, vp.y - bh * 0.5 - 28.0)
	var sz := Vector2(bw, bh) * _open_scale
	var box := Rect2(center - sz * 0.5, sz)

	# Warm drop shadow + cream parchment card + espresso ink border
	draw_rect(Rect2(box.position + Vector2(4, 6), box.size), Color(0.07, 0.05, 0.09, 0.36), true)
	draw_rect(box, Color(0.98, 0.95, 0.87, 0.98), true)
	draw_rect(box.grow(-4.0), Color(0.89, 0.82, 0.68, 0.55), false, 2.0)
	draw_rect(box, ink, false, 3.5)

	# Speaker name pill badge on top-left edge
	var name_w := maxf(116.0, float(_speaker_name.length()) * 9.5 + 28.0)
	var badge := Rect2(box.position + Vector2(18, -16), Vector2(name_w, 30))
	draw_rect(Rect2(badge.position + Vector2(2, 3), badge.size), Color(0.07, 0.05, 0.09, 0.28), true)
	draw_rect(badge, _speaker_color, true)
	draw_rect(badge, ink, false, 2.8)
	draw_string(font, badge.position + Vector2(14, 21), _speaker_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.98, 0.94))

	# Typewriter wrapped dialogue text
	var full_line := _lines[_line_idx]
	var shown := full_line.substr(0, int(_visible_chars))
	draw_multiline_string(
		font,
		box.position + Vector2(24, 44),
		shown,
		HORIZONTAL_ALIGNMENT_LEFT,
		box.size.x - 48.0,
		17,
		3,
		Color(0.18, 0.14, 0.18)
	)

	# Cute bouncing next-arrow triangle at bottom-right (zero button prompt clutter!)
	if int(_visible_chars) >= full_line.length():
		var bob := sin(_anim_time * 7.0) * 3.0
		var ac := box.end - Vector2(24, 18 - bob)
		var tri := PackedVector2Array([
			ac + Vector2(-7, -5),
			ac + Vector2(7, -5),
			ac + Vector2(0, 5),
		])
		draw_colored_polygon(tri, _speaker_color)
