extends Control

@export var player_path: NodePath
@export var world_half_size: float = 30.0

var is_full_map_open: bool = false
var has_waypoint: bool = false
var waypoint_world: Vector2 = Vector2.ZERO
var player_facing: Vector2 = Vector2(0, 1)
var _last_player_pos: Vector2 = Vector2.ZERO
var _pulse_time: float = 0.0
var _mini_hovered: bool = false

const MINI_SIZE := Vector2(168, 168)
const MINI_MARGIN := Vector2(18, 18)
const MINI_VIEW_RADIUS := 12.5

const FULL_SIZE := Vector2(540, 540)

const CLIFF_RECT := Rect2(-16.5, -7.25, 9.0, 7.5)
const STAIRS_RECT := Rect2(-11.0, 0.25, 2.4, 2.45)
const TOWER_RECT := Rect2(-4.3, -6.95, 2.6, 3.8)
const HALL_RECT := Rect2(-1.8, -7.2, 4.8, 4.0)
const ENTRY_RECT := Rect2(-0.95, -3.4, 2.3, 1.5)
const MARKET_RECT := Rect2(-1.4, 18.8, 4.0, 2.2)
const BRIDGE_RECT := Rect2(9.3, -1.7, 4.4, 2.2)
const PIER_RECT := Rect2(7.0, 4.6, 4.0, 1.6)
const SHRINE_POS := Vector2(19.5, -14.2)

const POND_POS := Vector2(11.5, 6.2)
const POND_RADIUS := 4.35
const CREEK_LINE := [Vector2(11.5, -30.0), Vector2(11.5, 5.5)]
const SOIL_PLOTS := [Vector2(-4.6, 3.8), Vector2(-2.4, 3.8)]
const FENCE_LINE := [Vector2(-6.2, -9.6), Vector2(8.9, -9.6)]

const ROAD_SEGMENTS := [
	[Vector2(0.2, -2.1), Vector2(0.2, 0.6)],
	[Vector2(-2.8, 0.7), Vector2(-6.6, 1.8)],
	[Vector2(-6.6, 1.8), Vector2(-9.8, 2.4)],
	[Vector2(3.6, 0.5), Vector2(9.3, -0.6)],
	[Vector2(5.8, 0.2), Vector2(7.3, 5.4)],
	[Vector2(13.7, -0.6), Vector2(18.2, -5.2)],
	[Vector2(18.2, -5.2), Vector2(19.5, -14.2)],
	[Vector2(14.6, -0.8), Vector2(17.8, 3.8)],
	[Vector2(0.4, 2.0), Vector2(-0.6, 8.2)],
	[Vector2(-0.6, 8.2), Vector2(0.6, 17.6)],
]

var green_trees: PackedVector2Array = PackedVector2Array()
var sakura_trees: PackedVector2Array = PackedVector2Array()
var autumn_trees: PackedVector2Array = PackedVector2Array()
var npc_points: PackedVector2Array = PackedVector2Array()
var enemy_nodes: Array[Node3D] = []
var _player: Node3D = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_resolve_world_nodes()


func _resolve_world_nodes() -> void:
	if not player_path.is_empty():
		_player = get_node_or_null(player_path) as Node3D
	if _player == null and get_tree().current_scene:
		_player = get_tree().current_scene.find_child("Player3D", true, false) as Node3D

	green_trees.clear()
	sakura_trees.clear()
	autumn_trees.clear()
	npc_points.clear()
	enemy_nodes.clear()
	var root := get_tree().current_scene
	if root:
		for child in root.get_children():
			if child is Node3D:
				var p: Vector3 = (child as Node3D).global_position
				if child.name.begins_with("Pine3D_") or child.name.begins_with("Oak3D_") \
					or child.name.begins_with("Birch3D_") or child.name.begins_with("Cypress3D_") \
					or child.name.begins_with("Apple3D_"):
					green_trees.append(Vector2(p.x, p.z))
				elif child.name.begins_with("Sakura3D_"):
					sakura_trees.append(Vector2(p.x, p.z))
				elif child.name.begins_with("Autumn3D_"):
					autumn_trees.append(Vector2(p.x, p.z))
				elif child.name.begins_with("NPC_"):
					npc_points.append(Vector2(p.x, p.z))
				elif child.name.begins_with("BadDog_"):
					enemy_nodes.append(child as Node3D)


func _process(delta: float) -> void:
	_pulse_time += delta
	if _player == null:
		_resolve_world_nodes()
	if _player:
		var cur := Vector2(_player.global_position.x, _player.global_position.z)
		var diff := cur - _last_player_pos
		if diff.length_squared() > 0.0004:
			player_facing = diff.normalized()
			_last_player_pos = cur
	queue_redraw()


func _get_mini_rect() -> Rect2:
	var vp := get_viewport_rect().size
	return Rect2(vp - MINI_SIZE - MINI_MARGIN, MINI_SIZE)


func _get_full_panel_rect() -> Rect2:
	var vp := get_viewport_rect().size
	var side := minf(FULL_SIZE.x, minf(vp.x - 48.0, vp.y - 48.0))
	var sz := Vector2(side, side)
	return Rect2((vp - sz) * 0.5, sz)


func _get_full_map_canvas(panel: Rect2) -> Rect2:
	return panel.grow(-14.0)


func _get_close_btn_rect(panel: Rect2) -> Rect2:
	return Rect2(panel.end.x - 22.0, panel.position.y - 10.0, 32.0, 32.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var over_mini := _get_mini_rect().has_point(mm.position)
		if over_mini != _mini_hovered:
			_mini_hovered = over_mini
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (over_mini or is_full_map_open) else Control.CURSOR_ARROW

	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if is_full_map_open:
			var panel := _get_full_panel_rect()
			var close_rect := _get_close_btn_rect(panel)
			var map_canvas := _get_full_map_canvas(panel)
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if close_rect.has_point(mb.position) or not panel.has_point(mb.position):
					is_full_map_open = false
					accept_event()
					return
				if map_canvas.has_point(mb.position):
					var uv := (mb.position - map_canvas.position) / map_canvas.size
					var wx := lerpf(-world_half_size, world_half_size, uv.x)
					var wz := lerpf(-world_half_size, world_half_size, uv.y)
					var clicked_world := Vector2(wx, wz)
					if has_waypoint and clicked_world.distance_to(waypoint_world) < 1.8:
						has_waypoint = false
					else:
						waypoint_world = clicked_world
						has_waypoint = true
					accept_event()
					return
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				if map_canvas.has_point(mb.position):
					has_waypoint = false
					accept_event()
					return
		else:
			if mb.button_index == MOUSE_BUTTON_LEFT and _get_mini_rect().has_point(mb.position):
				is_full_map_open = true
				accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_M or ke.physical_keycode == KEY_M:
			is_full_map_open = not is_full_map_open
			get_viewport().set_input_as_handled()
		elif (ke.keycode == KEY_ESCAPE or ke.physical_keycode == KEY_ESCAPE) and is_full_map_open:
			is_full_map_open = false
			get_viewport().set_input_as_handled()


func _draw() -> void:
	var ppos := Vector2.ZERO
	if _player:
		ppos = Vector2(_player.global_position.x, _player.global_position.z)

	_draw_minimap(ppos)
	if is_full_map_open:
		_draw_full_map_modal(ppos)


func _draw_handdrawn_box(r: Rect2, fill: Color, border: Color, border_w: float = 3.0) -> void:
	draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0.06, 0.07, 0.10, 0.35), true)
	draw_rect(r, fill, true)
	draw_rect(r, border, false, border_w)


func _draw_minimap(player_pos: Vector2) -> void:
	var outer := _get_mini_rect()
	var frame_col := Color(0.96, 0.92, 0.82, 0.96) if not _mini_hovered else Color(1.0, 0.97, 0.88, 1.0)
	var ink := Color(0.14, 0.11, 0.14, 1.0)

	_draw_handdrawn_box(outer, frame_col, ink, 3.0)
	var inner := outer.grow(-6.0)
	draw_rect(inner, Color(0.40, 0.75, 0.44, 1.0), true)

	var scale_px := (inner.size.x * 0.5) / MINI_VIEW_RADIUS
	var center_px := inner.get_center()

	_draw_map_contents_clipped(inner, player_pos, scale_px, center_px, false)
	draw_rect(inner, ink, false, 2.2)


func _draw_full_map_modal(player_pos: Vector2) -> void:
	var vp := get_viewport_rect()
	var ink := Color(0.14, 0.11, 0.14, 1.0)

	draw_rect(vp, Color(0.05, 0.07, 0.10, 0.58), true)

	var panel := _get_full_panel_rect()
	_draw_handdrawn_box(panel, Color(0.96, 0.92, 0.82, 0.99), ink, 4.0)

	var canvas := _get_full_map_canvas(panel)
	draw_rect(canvas, Color(0.40, 0.75, 0.44, 1.0), true)

	var scale_px := (canvas.size.x * 0.5) / world_half_size
	var center_px := canvas.get_center()
	_draw_map_contents_clipped(canvas, Vector2.ZERO, scale_px, center_px, true, player_pos)

	draw_rect(canvas, ink, false, 3.0)

	var close_r := _get_close_btn_rect(panel)
	draw_rect(Rect2(close_r.position + Vector2(2, 3), close_r.size), Color(0.05, 0.06, 0.08, 0.35), true)
	draw_rect(close_r, Color(0.86, 0.33, 0.29, 1.0), true)
	draw_rect(close_r, ink, false, 2.5)
	var c := close_r.get_center()
	draw_line(c + Vector2(-6, -6), c + Vector2(6, 6), Color.WHITE, 2.6)
	draw_line(c + Vector2(6, -6), c + Vector2(-6, 6), Color.WHITE, 2.6)


func _world_to_map(w: Vector2, cam_world: Vector2, scale_px: float, center_px: Vector2) -> Vector2:
	return center_px + (w - cam_world) * scale_px


func _clip_rect(r: Rect2, bounds: Rect2) -> Rect2:
	return r.intersection(bounds)


func _draw_clipped_segment(a: Vector2, b: Vector2, bounds: Rect2, col: Color, width: float) -> void:
	var inner := bounds.grow(-width * 0.5)
	for i in range(14):
		var t0 := float(i) / 14.0
		var t1 := float(i + 1) / 14.0
		var p0 := a.lerp(b, t0)
		var p1 := a.lerp(b, t1)
		if inner.has_point(p0) and inner.has_point(p1):
			draw_line(p0, p1, col, width)
			draw_circle(p0, width * 0.5, col)
			draw_circle(p1, width * 0.5, col)


func _draw_map_contents_clipped(bounds: Rect2, cam_world: Vector2, scale_px: float, center_px: Vector2, full_mode: bool, actual_player: Vector2 = Vector2.ZERO) -> void:
	var ink := Color(0.14, 0.11, 0.14, 0.95)
	var road_col := Color(0.87, 0.77, 0.55, 1.0)
	var lip_col := Color(0.18, 0.44, 0.28, 1.0)
	var water_col := Color(0.32, 0.73, 0.88, 1.0)
	var p_world := actual_player if full_mode else cam_world

	# 1. Winding Roads & Plazas (Cottage Courtyard, South Market Plaza, NE Shrine Circle)
	var rw := 2.15 * scale_px
	var plazas := [
		Rect2(Vector2(-3.8, -1.5), Vector2(8.0, 4.2)),
		Rect2(Vector2(-3.8, 15.0), Vector2(8.8, 5.2)),
	]
	for pl in plazas:
		var pr := _clip_rect(Rect2(_world_to_map(pl.position, cam_world, scale_px, center_px), pl.size * scale_px), bounds)
		if pr.size.x > 1.0 and pr.size.y > 1.0:
			draw_rect(pr.grow(1.5), lip_col, true)
	for seg in ROAD_SEGMENTS:
		_draw_clipped_segment(_world_to_map(seg[0], cam_world, scale_px, center_px), _world_to_map(seg[1], cam_world, scale_px, center_px), bounds, lip_col, rw + 3.0)

	for pl in plazas:
		var pr := _clip_rect(Rect2(_world_to_map(pl.position, cam_world, scale_px, center_px), pl.size * scale_px), bounds)
		if pr.size.x > 1.0 and pr.size.y > 1.0:
			draw_rect(pr, road_col, true)
	for seg in ROAD_SEGMENTS:
		_draw_clipped_segment(_world_to_map(seg[0], cam_world, scale_px, center_px), _world_to_map(seg[1], cam_world, scale_px, center_px), bounds, road_col, rw)

	var shr_c := _world_to_map(SHRINE_POS, cam_world, scale_px, center_px)
	var shr_r := 3.5 * scale_px
	if bounds.grow(-shr_r).has_point(shr_c):
		draw_circle(shr_c, shr_r + 1.5, lip_col)
		draw_circle(shr_c, shr_r, road_col)

	# 2. Flowing Creek & Koi Pond
	var ca := _world_to_map(CREEK_LINE[0], cam_world, scale_px, center_px)
	var cb := _world_to_map(CREEK_LINE[1], cam_world, scale_px, center_px)
	_draw_clipped_segment(ca, cb, bounds, ink, 2.7 * scale_px + 2.5)
	_draw_clipped_segment(ca, cb, bounds, water_col, 2.7 * scale_px)

	var pond_c := _world_to_map(POND_POS, cam_world, scale_px, center_px)
	var pond_r := POND_RADIUS * scale_px
	if bounds.grow(-pond_r).has_point(pond_c):
		draw_circle(pond_c, pond_r + 2.0, ink)
		draw_circle(pond_c, pond_r, water_col)
		draw_circle(pond_c - Vector2(pond_r * 0.25, pond_r * 0.25), pond_r * 0.35, Color(0.58, 0.88, 0.98, 0.65))
	elif bounds.has_point(pond_c):
		var cl_r := minf(pond_r, minf(minf(pond_c.x - bounds.position.x, bounds.end.x - pond_c.x), minf(pond_c.y - bounds.position.y, bounds.end.y - pond_c.y)))
		if cl_r > 2.0:
			draw_circle(pond_c, cl_r, water_col)

	# 3. Wooden Creek Footbridge & Koi Pond Pier
	for wrect in [BRIDGE_RECT, PIER_RECT]:
		var wr := _clip_rect(Rect2(_world_to_map(wrect.position, cam_world, scale_px, center_px), wrect.size * scale_px), bounds)
		if wr.size.x > 1.0 and wr.size.y > 1.0:
			draw_rect(wr, Color(0.76, 0.52, 0.30, 1.0), true)
			draw_rect(wr, ink, false, 1.6)

	# 4. Cliff Terrace + Stairs + Soil Plots
	for sp in SOIL_PLOTS:
		var cr := _clip_rect(Rect2(_world_to_map(sp - Vector2(1.0, 0.7), cam_world, scale_px, center_px), Vector2(2.0, 1.4) * scale_px), bounds)
		if cr.size.x > 1.0 and cr.size.y > 1.0:
			draw_rect(cr, Color(0.50, 0.34, 0.20, 1.0), true)
			draw_rect(cr, ink, false, 1.5)

	var cliff_r := _clip_rect(Rect2(_world_to_map(CLIFF_RECT.position, cam_world, scale_px, center_px), CLIFF_RECT.size * scale_px), bounds)
	if cliff_r.size.x > 1.0 and cliff_r.size.y > 1.0:
		draw_rect(cliff_r, Color(0.50, 0.80, 0.48, 1.0), true)
		draw_rect(cliff_r, Color(0.38, 0.35, 0.44, 1.0), false, 2.5)

	var st_r := _clip_rect(Rect2(_world_to_map(STAIRS_RECT.position, cam_world, scale_px, center_px), STAIRS_RECT.size * scale_px), bounds)
	if st_r.size.x > 1.0 and st_r.size.y > 1.0:
		draw_rect(st_r, Color(0.76, 0.56, 0.34, 1.0), true)
		draw_rect(st_r, ink, false, 1.5)

	# 5. Buildings: Multi-Wing Cottage, South Bakery Stall, NE Torii Gate Icon
	for hrect in [HALL_RECT, TOWER_RECT, ENTRY_RECT, MARKET_RECT]:
		var hm := _clip_rect(Rect2(_world_to_map(hrect.position, cam_world, scale_px, center_px), hrect.size * scale_px), bounds)
		if hm.size.x > 1.0 and hm.size.y > 1.0:
			draw_rect(hm, Color(0.86, 0.33, 0.29, 1.0), true)
			draw_rect(hm, ink, false, 2.0)

	if bounds.grow(-6.0).has_point(shr_c):
		draw_rect(Rect2(shr_c - Vector2(5, 5), Vector2(10, 10)), Color(0.86, 0.30, 0.27), true)
		draw_rect(Rect2(shr_c - Vector2(5, 5), Vector2(10, 10)), ink, false, 1.8)

	# 6. Forest Trees (Green Matcha Pines/Oaks + Blush-Pink Sakura Trees!)
	var tr := clampf(0.80 * scale_px, 2.8, 8.5)
	for tp in green_trees:
		var mp := _world_to_map(tp, cam_world, scale_px, center_px)
		if bounds.grow(-tr).has_point(mp):
			draw_circle(mp, tr + 1.2, ink)
			draw_circle(mp, tr, Color(0.22, 0.50, 0.28, 1.0))
			draw_circle(mp - Vector2(tr * 0.22, tr * 0.22), tr * 0.45, Color(0.42, 0.74, 0.42, 1.0))

	for sp in sakura_trees:
		var mp := _world_to_map(sp, cam_world, scale_px, center_px)
		if bounds.grow(-tr).has_point(mp):
			draw_circle(mp, tr + 1.2, ink)
			draw_circle(mp, tr, Color(0.92, 0.56, 0.68, 1.0))
			draw_circle(mp - Vector2(tr * 0.22, tr * 0.22), tr * 0.45, Color(0.99, 0.80, 0.86, 1.0))

	for ap in autumn_trees:
		var mp := _world_to_map(ap, cam_world, scale_px, center_px)
		if bounds.grow(-tr).has_point(mp):
			draw_circle(mp, tr + 1.2, ink)
			draw_circle(mp, tr, Color(0.88, 0.48, 0.24, 1.0))
			draw_circle(mp - Vector2(tr * 0.22, tr * 0.22), tr * 0.45, Color(0.98, 0.78, 0.34, 1.0))

	# 7. Friendly NPC Villager Dots (warm marigold dots!)
	for np in npc_points:
		var mp := _world_to_map(np, cam_world, scale_px, center_px)
		if bounds.grow(-5.0).has_point(mp):
			draw_circle(mp, 4.2, ink)
			draw_circle(mp, 2.8, Color(0.98, 0.80, 0.28, 1.0))

	# 7b. Living Bad Dogs in the Woods (pulsing coral-red dots!)
	for en in enemy_nodes:
		if not is_instance_valid(en) or not en.visible:
			continue
		var ep := Vector2(en.global_position.x, en.global_position.z)
		var mp := _world_to_map(ep, cam_world, scale_px, center_px)
		if bounds.grow(-6.0).has_point(mp):
			var er := 5.6 + sin(_pulse_time * 6.0) * 1.1
			draw_circle(mp, er, Color(0.92, 0.24, 0.22, 0.35))
			draw_circle(mp, 4.6, ink)
			draw_circle(mp, 3.1, Color(0.92, 0.26, 0.24, 1.0))

	# 8. Waypoint Pin
	if has_waypoint:
		var wp_px := _world_to_map(waypoint_world, cam_world, scale_px, center_px)
		var clamped_wp := Vector2(
			clampf(wp_px.x, bounds.position.x + 10, bounds.end.x - 10),
			clampf(wp_px.y, bounds.position.y + 10, bounds.end.y - 10)
		)
		draw_line(clamped_wp, clamped_wp + Vector2(0, -14), ink, 2.5)
		var flag := PackedVector2Array([
			clamped_wp + Vector2(0, -14),
			clamped_wp + Vector2(11, -10),
			clamped_wp + Vector2(0, -6)
		])
		draw_colored_polygon(flag, Color(0.96, 0.78, 0.20, 1.0))
		draw_circle(clamped_wp, 3.5, Color(0.92, 0.25, 0.20, 1.0))

	# 9. Live Cat Player Marker
	var pp := _world_to_map(p_world, cam_world, scale_px, center_px)
	if bounds.has_point(pp):
		var pulse := 9.0 + sin(_pulse_time * 5.0) * 2.5
		draw_circle(pp, pulse, Color(1.0, 0.96, 0.80, 0.34))
		var dir := player_facing.normalized()
		var perp := Vector2(-dir.y, dir.x)
		var tip := pp + dir * 11.0
		var tri := PackedVector2Array([tip, pp + perp * 4.5, pp - perp * 4.5])
		draw_colored_polygon(tri, Color(0.90, 0.24, 0.20, 1.0))
		var ear_l := PackedVector2Array([pp + Vector2(-6, -3), pp + Vector2(-7, -10), pp + Vector2(-1, -6)])
		var ear_r := PackedVector2Array([pp + Vector2(6, -3), pp + Vector2(7, -10), pp + Vector2(1, -6)])
		draw_colored_polygon(ear_l, ink)
		draw_colored_polygon(ear_r, ink)
		draw_circle(pp, 6.8, ink)
		draw_circle(pp, 5.0, Color.WHITE)
		draw_circle(pp + Vector2(0, 4.2), 2.5, Color(0.88, 0.22, 0.18, 1.0))
