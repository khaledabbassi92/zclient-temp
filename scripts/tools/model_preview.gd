extends Node3D
## Offline Model Lab scene for inspecting zombie .glb models and cycling through
## idle, walk, run, attack, hit, and death animations without connecting to ZServer.

const ARCHETYPES: Array[String] = [
	"BILE_CASTER",
	"DRONE",
	"STALKER",
	"BULWARK",
	"SYNAPSE_NODE",
	"APEX_STRAIN",
]
const CLIP_ORDER: Array[String] = ["idle", "walk", "run", "attack", "hit", "death"]
const LOOP_HOLD_SEC: float = 2.6
const ONE_SHOT_PAD_SEC: float = 0.55

# Red & Black horror palette (matches MainMenu)
const COL_BG := Color(0.030, 0.025, 0.028, 1.0)
const COL_PANEL := Color(0.042, 0.028, 0.032, 0.95)
const COL_SURFACE := Color(0.068, 0.042, 0.046, 0.96)
const COL_SURFACE_HI := Color(0.13, 0.052, 0.058, 0.98)
const COL_BORDER := Color(0.32, 0.11, 0.12, 0.92)
const COL_BORDER_DIM := Color(0.20, 0.075, 0.085, 0.78)
const COL_RED := Color(0.78, 0.12, 0.14, 1.0)
const COL_RED_BRIGHT := Color(0.94, 0.19, 0.21, 1.0)
const COL_RED_TEXT := Color(0.95, 0.34, 0.34, 1.0)
const COL_TEXT := Color(0.93, 0.91, 0.88, 1.0)
const COL_MUTED := Color(0.62, 0.58, 0.56, 1.0)

var _mount: Node3D
var _cam: Camera3D
var _orbit_yaw: float = 0.52 # slightly angled 3/4 front view (facing -Z)
var _orbit_pitch: float = -0.18
var _orbit_dist: float = 3.8
var _orbit_target := Vector3(0.0, 0.95, 0.0)
var _dragging: bool = false

var _current_archetype: String = "BILE_CASTER"
var _rig_root: Node3D = null
var _anim_player: AnimationPlayer = null
var _clip_cache: Dictionary = {} # lowercase -> exact name
var _current_clip: String = ""
var _cycle_idx: int = 0
var _auto_cycle: bool = true
var _slow_mo: bool = false
var _clip_elapsed: float = 0.0
var _clip_hold: float = LOOP_HOLD_SEC
var _is_custom_glb: bool = false

# UI refs
var _panel_rect: Control
var _arch_buttons: Dictionary = {}
var _clip_buttons: Dictionary = {}
var _info_label: Label
var _clip_label: Label
var _time_label: Label
var _progress_bar: ProgressBar
var _cycle_btn: Button
var _speed_btn: Button

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var vp := get_viewport()
	if vp != null:
		vp.physics_object_picking = false
	_build_stage()
	_build_ui()
	_spawn_archetype(_current_archetype)

func _build_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = COL_BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.60, 0.64)
	env.ambient_light_energy = 0.65
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Studio lighting so textures and limb silhouettes read clearly
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.95, 0.90)
	key.light_energy = 1.45
	key.shadow_enabled = false
	key.rotation = Vector3(-0.62, 0.55, 0.0)
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.68, 0.78, 0.96)
	fill.light_energy = 0.68
	fill.shadow_enabled = false
	fill.rotation = Vector3(-0.35, -2.35, 0.0)
	add_child(fill)

	var rim := OmniLight3D.new()
	rim.light_color = Color(0.95, 0.28, 0.28)
	rim.light_energy = 1.15
	rim.omni_range = 8.0
	rim.shadow_enabled = false
	rim.position = Vector3(0.0, 2.2, 2.4)
	add_child(rim)

	# Floor plane (Y = 0)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(18.0, 18.0)
	floor_mi.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.075, 0.068, 0.072)
	floor_mat.roughness = 0.92
	floor_mi.material_override = floor_mat
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)

	# Subtle ground crosshairs so grounding and scale are unmistakable
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.24, 0.14, 0.15)
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for offset in [-2.0, -1.0, 0.0, 1.0, 2.0]:
		_add_strip(Vector3(offset, 0.003, 0.0), Vector3(0.015, 0.004, 6.0), line_mat)
		_add_strip(Vector3(0.0, 0.003, offset), Vector3(6.0, 0.004, 0.015), line_mat)

	# Crimson Y = 0 grounding ring
	var ring_mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.62
	tm.outer_radius = 0.66
	ring_mi.mesh = tm
	ring_mi.position = Vector3(0.0, 0.01, 0.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = COL_RED
	ring_mat.emission_enabled = true
	ring_mat.emission = COL_RED_BRIGHT
	ring_mat.emission_energy_multiplier = 0.85
	ring_mi.material_override = ring_mat
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring_mi)

	# Forward arrow pointing -Z (Godot forward direction)
	var arrow_mat := StandardMaterial3D.new()
	arrow_mat.albedo_color = Color(0.95, 0.28, 0.24)
	arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add_strip(Vector3(0.0, 0.012, -0.95), Vector3(0.05, 0.01, 0.60), arrow_mat)
	var cone_mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.11
	cm.height = 0.24
	cm.radial_segments = 8
	cone_mi.mesh = cm
	cone_mi.position = Vector3(0.0, 0.012, -1.32)
	cone_mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	cone_mi.material_override = arrow_mat
	cone_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cone_mi)

	_mount = Node3D.new()
	_mount.name = "PreviewMount"
	add_child(_mount)

	_cam = Camera3D.new()
	_cam.fov = 52.0
	_cam.near = 0.05
	_cam.far = 60.0
	add_child(_cam)
	_update_camera()

func _add_strip(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	# Bottom-left minimal hint
	var hint := Label.new()
	hint.text = "Drag to orbit  ·  Scroll to zoom  ·  R reset view  ·  Esc menu"
	hint.anchor_left = 0.0
	hint.anchor_right = 0.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 20.0
	hint.offset_bottom = -16.0
	hint.offset_top = -38.0
	hint.offset_right = 560.0
	hint.add_theme_font_size_override("font_size", 12)
	hint.modulate = COL_MUTED
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hint)

	# Right-side control panel
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -286.0
	panel.offset_right = 0.0
	panel.offset_top = 0.0
	panel.offset_bottom = 0.0
	panel.add_theme_stylebox_override("panel", _make_style(COL_PANEL, COL_BORDER, 0, 18, 20))
	layer.add_child(panel)
	_panel_rect = panel

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	col.add_child(hdr)

	var title := Label.new()
	title.text = "MODEL LAB"
	title.add_theme_font_size_override("font_size", 20)
	title.modulate = COL_RED_BRIGHT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var back_btn := Button.new()
	back_btn.text = "BACK"
	back_btn.custom_minimum_size = Vector2(72, 32)
	_style_secondary_btn(back_btn)
	back_btn.pressed.connect(_return_to_menu)
	hdr.add_child(back_btn)

	col.add_child(_make_hairline())

	# Archetype list
	col.add_child(_make_caption("ZOMBIE MODEL"))
	var arch_grid := GridContainer.new()
	arch_grid.columns = 2
	arch_grid.add_theme_constant_override("h_separation", 6)
	arch_grid.add_theme_constant_override("v_separation", 6)
	col.add_child(arch_grid)

	for aid in ARCHETYPES:
		var a_id: String = aid
		var btn := Button.new()
		btn.text = a_id.replace("_", " ")
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 32)
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(func(): _spawn_archetype(a_id))
		_arch_buttons[a_id] = btn
		arch_grid.add_child(btn)

	_info_label = Label.new()
	_info_label.text = ""
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.add_theme_font_size_override("font_size", 11)
	_info_label.modulate = COL_MUTED
	col.add_child(_info_label)

	col.add_child(_make_hairline())

	# Animation controls
	col.add_child(_make_caption("ANIMATIONS"))
	var clip_grid := GridContainer.new()
	clip_grid.columns = 2
	clip_grid.add_theme_constant_override("h_separation", 6)
	clip_grid.add_theme_constant_override("v_separation", 6)
	col.add_child(clip_grid)

	for cname in CLIP_ORDER:
		var c_id: String = cname
		var btn := Button.new()
		btn.text = c_id.to_upper()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 34)
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(func():
			_auto_cycle = false
			_play_clip(c_id)
			_refresh_toggles()
		)
		_clip_buttons[c_id] = btn
		clip_grid.add_child(btn)

	var opt_row := HBoxContainer.new()
	opt_row.add_theme_constant_override("separation", 6)
	col.add_child(opt_row)

	_cycle_btn = Button.new()
	_cycle_btn.text = "AUTO-CYCLE: ON"
	_cycle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cycle_btn.custom_minimum_size = Vector2(0, 34)
	_cycle_btn.add_theme_font_size_override("font_size", 11)
	_cycle_btn.pressed.connect(func():
		_auto_cycle = not _auto_cycle
		if _auto_cycle:
			_clip_elapsed = 0.0
		_refresh_toggles()
	)
	opt_row.add_child(_cycle_btn)

	_speed_btn = Button.new()
	_speed_btn.text = "1.0×"
	_speed_btn.custom_minimum_size = Vector2(62, 34)
	_speed_btn.add_theme_font_size_override("font_size", 11)
	_speed_btn.pressed.connect(func():
		_slow_mo = not _slow_mo
		if _anim_player != null:
			_anim_player.speed_scale = 0.5 if _slow_mo else 1.0
		_refresh_toggles()
	)
	opt_row.add_child(_speed_btn)

	var replay_btn := Button.new()
	replay_btn.text = "REPLAY CLIP"
	replay_btn.custom_minimum_size = Vector2(0, 34)
	_style_secondary_btn(replay_btn)
	replay_btn.pressed.connect(func():
		if _current_clip != "":
			_play_clip(_current_clip)
	)
	col.add_child(replay_btn)

	col.add_child(_make_hairline())

	# Current clip readout + progress bar
	var status_row := HBoxContainer.new()
	col.add_child(status_row)
	_clip_label = Label.new()
	_clip_label.text = "—"
	_clip_label.add_theme_font_size_override("font_size", 13)
	_clip_label.modulate = COL_TEXT
	_clip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_clip_label)

	_time_label = Label.new()
	_time_label.text = "0.00 / 0.00s"
	_time_label.add_theme_font_size_override("font_size", 11)
	_time_label.modulate = COL_RED_TEXT
	status_row.add_child(_time_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 1.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 8)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.10, 0.05, 0.055)
	var fg_sb := StyleBoxFlat.new()
	fg_sb.bg_color = COL_RED_BRIGHT
	_progress_bar.add_theme_stylebox_override("background", bg_sb)
	_progress_bar.add_theme_stylebox_override("fill", fg_sb)
	col.add_child(_progress_bar)

	_refresh_toggles()

func _spawn_archetype(aid: String) -> void:
	_current_archetype = aid
	if _rig_root != null and is_instance_valid(_rig_root):
		_rig_root.queue_free()
		_rig_root = null
	_anim_player = null
	_clip_cache.clear()
	_current_clip = ""

	var built: Dictionary = ModelFactory.build_zombie_rig(aid)
	_rig_root = built["root"] as Node3D
	_anim_player = built["anim_player"] as AnimationPlayer
	_is_custom_glb = bool(built.get("is_custom", false))
	_mount.add_child(_rig_root)

	if _anim_player != null:
		_anim_player.speed_scale = 0.5 if _slow_mo else 1.0
		for raw in _anim_player.get_animation_list():
			var s: String = String(raw)
			_clip_cache[s.to_lower()] = s

	var spec: Dictionary = ZServerCatalog.get_archetype_visual(aid)
	var h: float = float(spec.get("height", 1.85))
	_orbit_target = Vector3(0.0, clampf(h * 0.52, 0.75, 1.35), 0.0)
	_update_camera()

	var src_txt: String = "Custom .glb" if _is_custom_glb else "Procedural fallback"
	var count: int = _clip_cache.size()
	if count == 0:
		_info_label.text = "%s · NO animations found (static mesh)." % src_txt
		_info_label.modulate = COL_RED_TEXT
	else:
		_info_label.text = "%s · %d clip%s found." % [src_txt, count, "" if count == 1 else "s"]
		_info_label.modulate = COL_MUTED

	_refresh_arch_buttons()

	if count > 0:
		_cycle_idx = 0
		var first_clip: String = _next_available_clip(0)
		if first_clip != "":
			_play_clip(first_clip)
	else:
		_clip_label.text = "NO CLIPS"
		_time_label.text = "—"
		_progress_bar.value = 0.0
		_refresh_clip_buttons()

func _next_available_clip(start_idx: int) -> String:
	for step in range(CLIP_ORDER.size()):
		var idx: int = (start_idx + step) % CLIP_ORDER.size()
		var cname: String = CLIP_ORDER[idx]
		if _clip_cache.has(cname):
			_cycle_idx = idx
			return cname
	for k in _clip_cache.keys():
		return String(k)
	return ""

func _play_clip(cname: String) -> void:
	if _anim_player == null:
		return
	var resolved: String = String(_clip_cache.get(cname.to_lower(), ""))
	if resolved == "":
		_clip_label.text = "%s (missing)" % cname.to_upper()
		return
	_current_clip = cname.to_lower()
	_clip_elapsed = 0.0
	var idx_in_order: int = CLIP_ORDER.find(_current_clip)
	if idx_in_order >= 0:
		_cycle_idx = idx_in_order

	var anim: Animation = _anim_player.get_animation(resolved)
	var dur: float = anim.length if anim != null else 1.0
	var is_loop: bool = _current_clip in ["idle", "walk", "run"]
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR if is_loop else Animation.LOOP_NONE
	_clip_hold = maxf(LOOP_HOLD_SEC, minf(dur, 3.6)) if is_loop else (dur + ONE_SHOT_PAD_SEC)

	_anim_player.stop()
	_anim_player.play(resolved)
	_anim_player.seek(0.0, true)
	_clip_label.text = _current_clip.to_upper()
	_refresh_clip_buttons()

func _process(delta: float) -> void:
	if _anim_player == null or _current_clip == "":
		return
	var resolved: String = String(_clip_cache.get(_current_clip, ""))
	if resolved == "":
		return
	var anim: Animation = _anim_player.get_animation(resolved)
	var dur: float = maxf(0.001, anim.length if anim != null else 1.0)
	var pos: float = _anim_player.current_animation_position if _anim_player.is_playing() else dur
	_time_label.text = "%.2f / %.2fs" % [minf(pos, dur), dur]
	_progress_bar.value = clampf(pos / dur, 0.0, 1.0)

	if _auto_cycle:
		_clip_elapsed += delta * (0.5 if _slow_mo else 1.0)
		if _clip_elapsed >= _clip_hold:
			var next_c: String = _next_available_clip((_cycle_idx + 1) % CLIP_ORDER.size())
			if next_c != "":
				_play_clip(next_c)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE:
			_return_to_menu()
			return
		elif ke.keycode == KEY_R:
			_orbit_yaw = 0.52
			_orbit_pitch = -0.18
			_orbit_dist = 3.8
			_update_camera()
			return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var over_panel: bool = _panel_rect != null and _panel_rect.get_global_rect().has_point(mb.position)
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and not over_panel:
			_orbit_dist = clampf(_orbit_dist - 0.35, 1.5, 9.0)
			_update_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and not over_panel:
			_orbit_dist = clampf(_orbit_dist + 0.35, 1.5, 9.0)
			_update_camera()
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if mb.pressed and not over_panel:
				_dragging = true
			elif not mb.pressed:
				_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_orbit_yaw -= mm.relative.x * 0.0085
		_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * 0.0065, -1.15, 0.35)
		_update_camera()

func _update_camera() -> void:
	if _cam == null:
		return
	# At yaw=0, camera sits in front of the zombie at -Z looking back toward +Z
	var cp: float = cos(_orbit_pitch)
	var offset := Vector3(
		-sin(_orbit_yaw) * cp * _orbit_dist,
		-sin(_orbit_pitch) * _orbit_dist,
		-cos(_orbit_yaw) * cp * _orbit_dist
	)
	_cam.global_position = _orbit_target + offset
	_cam.look_at(_orbit_target, Vector3.UP)

func _return_to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _refresh_arch_buttons() -> void:
	for aid in _arch_buttons.keys():
		var btn: Button = _arch_buttons[aid]
		if aid == _current_archetype:
			_style_primary_btn(btn)
		else:
			_style_secondary_btn(btn)

func _refresh_clip_buttons() -> void:
	for cname in _clip_buttons.keys():
		var btn: Button = _clip_buttons[cname]
		var exists: bool = _clip_cache.has(cname)
		btn.disabled = not exists
		if not exists:
			_style_secondary_btn(btn)
			btn.modulate = Color(0.45, 0.42, 0.42, 0.65)
		elif cname == _current_clip:
			_style_primary_btn(btn)
		else:
			_style_secondary_btn(btn)

func _refresh_toggles() -> void:
	if _cycle_btn != null:
		_cycle_btn.text = "AUTO-CYCLE: ON" if _auto_cycle else "AUTO-CYCLE: OFF"
		if _auto_cycle:
			_style_primary_btn(_cycle_btn)
		else:
			_style_secondary_btn(_cycle_btn)
	if _speed_btn != null:
		_speed_btn.text = "0.5×" if _slow_mo else "1.0×"
		if _slow_mo:
			_style_primary_btn(_speed_btn)
		else:
			_style_secondary_btn(_speed_btn)

func _make_caption(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 11)
	l.modulate = COL_MUTED
	return l

func _make_hairline() -> ColorRect:
	var r := ColorRect.new()
	r.color = COL_BORDER_DIM
	r.custom_minimum_size = Vector2(0, 1)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r

func _make_style(bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1 if border.a > 0.01 else 0)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s

func _style_primary_btn(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _make_style(COL_RED, COL_RED_BRIGHT, 2, 10, 6))
	btn.add_theme_stylebox_override("hover", _make_style(COL_RED_BRIGHT, COL_RED_BRIGHT, 2, 10, 6))
	btn.modulate = Color(1, 1, 1, 1)

func _style_secondary_btn(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _make_style(COL_SURFACE, COL_BORDER, 2, 10, 6))
	btn.add_theme_stylebox_override("hover", _make_style(COL_SURFACE_HI, COL_RED, 2, 10, 6))
	btn.modulate = COL_TEXT
