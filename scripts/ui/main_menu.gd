extends Control
## Survival-horror main menu for the single global ZSERVER instance.
## Keeps existing navigation, authentication, registration, settings, controls,
## and underlying ZServerClient discovery hooks intact for future expansion.

enum MenuTab { PLAY, SERVERS, SETTINGS, CONTROLS }
enum SettingsCategory { AUDIO, DISPLAY, CONTROLS, GAMEPLAY }

const MIN_PASSWORD_LEN: int = 8
const GLOBAL_SERVER_NAME: String = "ZSERVER"
const AUDIO_BUSES: Array[String] = ["Master", "HorrorAmbience", "Heartbeat", "Weapons", "DiegeticSFX", "Comms"]

const COL_BG := Color(0.024, 0.026, 0.030, 1.0)
const COL_SURFACE := Color(0.044, 0.047, 0.054, 0.88)
const COL_SURFACE_ACTIVE := Color(0.095, 0.100, 0.112, 0.96)
const COL_BORDER := Color(0.18, 0.19, 0.21, 0.85)
const COL_BORDER_SUBTLE := Color(0.13, 0.14, 0.16, 0.65)
const COL_TEXT := Color(0.87, 0.86, 0.83, 1.0)
const COL_TEXT_MUTED := Color(0.56, 0.57, 0.59, 1.0)
const COL_TEXT_DIM := Color(0.40, 0.41, 0.44, 1.0)
const COL_DANGER := Color(0.76, 0.19, 0.17, 1.0)
const COL_DANGER_SOFT := Color(0.82, 0.34, 0.32, 1.0)
const COL_ONLINE := Color(0.42, 0.68, 0.52, 1.0)

var _mode_register: bool = false
var _active_tab: MenuTab = MenuTab.PLAY
var _active_settings_cat: SettingsCategory = SettingsCategory.AUDIO
var _tab_buttons: Dictionary = {}
var _tab_panels: Dictionary = {}
var _settings_cat_buttons: Dictionary = {}
var _settings_cat_panels: Dictionary = {}

# Shared status & server state (single global ZSERVER, extensible via servers_listed)
var _server_online: bool = false
var _server_checking: bool = false
var _server_players: int = 0
var _server_max_players: int = 0
var _server_wave: int = 0
var _server_id: String = ""
var _server_ping_ms: int = -1
var _server_error: String = ""
var _health_req_started_ms: int = 0
var _crt_overlay: ColorRect = null

# Sidebar status controls
var _health_label: Label
var _health_dot: ColorRect

# Play tab controls
var _user_input: LineEdit
var _pass_input: LineEdit
var _status_label: Label
var _deploy_btn: Button
var _mode_btn: Button
var _play_server_line: Label
var _play_reconnect_btn: Button

# Single-server tab controls (kept modular so a multi-server list can plug in later)
var _srv_state_label: Label
var _srv_state_dot: ColorRect
var _srv_players_label: Label
var _srv_ping_label: Label
var _srv_error_label: Label
var _srv_connect_btn: Button
var _srv_reconnect_btn: Button

# Settings tab controls
var _url_input: LineEdit
var _fov_slider: HSlider
var _fov_val_label: Label
var _sens_slider: HSlider
var _sens_val_label: Label
var _drift_slider: HSlider
var _drift_val_label: Label
var _blend_slider: HSlider
var _blend_val_label: Label
var _crt_toggle: CheckButton
var _bus_sliders: Dictionary = {}
var _settings_status: Label

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	_switch_tab(MenuTab.PLAY)
	_switch_settings_category(SettingsCategory.AUDIO)
	GameEventBus.health_checked.connect(_on_health_checked)
	GameEventBus.servers_listed.connect(_on_servers_listed)
	GameEventBus.rtt_updated.connect(_on_rtt_updated)
	GameEventBus.auth_failed.connect(_on_auth_failed)
	GameEventBus.connection_state_changed.connect(_on_conn_state)
	GameEventBus.auth_succeeded.connect(_on_auth_succeeded)
	_refresh_server_status()

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Restrained hairline top edge (red kept subtle, not a banner)
	var top_rule := ColorRect.new()
	top_rule.color = Color(COL_DANGER.r, COL_DANGER.g, COL_DANGER.b, 0.45)
	top_rule.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_rule.custom_minimum_size = Vector2(0, 1)
	add_child(top_rule)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 38)
	add_child(margin)

	var root_row := HBoxContainer.new()
	root_row.add_theme_constant_override("separation", 56)
	root_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(root_row)

	root_row.add_child(_build_sidebar())

	var content_col := VBoxContainer.new()
	content_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_row.add_child(content_col)

	var content_pad := MarginContainer.new()
	content_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_pad.add_theme_constant_override("margin_top", 6)
	content_col.add_child(content_pad)

	_tab_panels[MenuTab.PLAY] = _build_play_tab()
	_tab_panels[MenuTab.SERVERS] = _build_servers_tab()
	_tab_panels[MenuTab.SETTINGS] = _build_settings_tab()
	_tab_panels[MenuTab.CONTROLS] = _build_controls_tab()

	for panel in _tab_panels.values():
		content_pad.add_child(panel)

	# CRT film-grain overlay (toggled live via Display settings)
	_crt_overlay = ColorRect.new()
	_crt_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crt_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var smat := ShaderMaterial.new()
	smat.shader = load("res://shaders/horror_crt.gdshader")
	_crt_overlay.material = smat
	_crt_overlay.visible = AppConfig.enable_crt_overlay
	add_child(_crt_overlay)

func _build_sidebar() -> Control:
	var rail := VBoxContainer.new()
	rail.custom_minimum_size = Vector2(236, 0)
	rail.add_theme_constant_override("separation", 8)

	var title := Label.new()
	title.text = "AEGIS QUARANTINE"
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = COL_TEXT
	rail.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Outbreak Client"
	subtitle.add_theme_font_size_override("font_size", 12)
	subtitle.modulate = COL_TEXT_DIM
	rail.add_child(subtitle)

	var gap_a := Control.new()
	gap_a.custom_minimum_size = Vector2(0, 18)
	rail.add_child(gap_a)

	# Minimal single-server status readout (unboxed hairline separation)
	rail.add_child(_make_hairline())
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 9)
	status_row.custom_minimum_size = Vector2(0, 32)
	rail.add_child(status_row)

	_health_dot = ColorRect.new()
	_health_dot.custom_minimum_size = Vector2(6, 6)
	_health_dot.color = COL_TEXT_MUTED
	_health_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_health_dot)

	_health_label = Label.new()
	_health_label.text = "%s · Checking" % GLOBAL_SERVER_NAME
	_health_label.add_theme_font_size_override("font_size", 12)
	_health_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_health_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_health_label.modulate = COL_TEXT_MUTED
	status_row.add_child(_health_label)
	rail.add_child(_make_hairline())

	var gap_b := Control.new()
	gap_b.custom_minimum_size = Vector2(0, 18)
	rail.add_child(gap_b)

	var nav_items: Array = [
		[MenuTab.PLAY, "Play"],
		[MenuTab.SERVERS, "Server"],
		[MenuTab.SETTINGS, "Settings"],
		[MenuTab.CONTROLS, "Controls"],
	]
	for item in nav_items:
		var tab_id: MenuTab = item[0]
		var btn := Button.new()
		btn.text = item[1]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 40)
		btn.pressed.connect(func(): _switch_tab(tab_id))
		_tab_buttons[tab_id] = btn
		rail.add_child(btn)

	var flex := Control.new()
	flex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(flex)

	if OS.get_name() != "Web":
		rail.add_child(_make_hairline())
		var quit_btn := Button.new()
		quit_btn.text = "Quit"
		quit_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		quit_btn.custom_minimum_size = Vector2(0, 38)
		quit_btn.add_theme_stylebox_override("normal", _make_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 2, 10))
		quit_btn.add_theme_stylebox_override("hover", _make_style(Color(0.24, 0.08, 0.08, 0.55), Color(0, 0, 0, 0), 2, 10))
		quit_btn.modulate = COL_TEXT_MUTED
		quit_btn.pressed.connect(func(): get_tree().quit())
		rail.add_child(quit_btn)

	return rail

func _build_play_tab() -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)

	col.add_child(_make_heading("Enter Quarantine", "Sign in or register an account to connect to %s." % GLOBAL_SERVER_NAME))
	col.add_child(_make_hairline())

	var form := VBoxContainer.new()
	form.custom_minimum_size = Vector2(400, 0)
	form.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	form.add_theme_constant_override("separation", 10)
	col.add_child(form)

	form.add_child(_make_caption("Username"))
	_user_input = LineEdit.new()
	_user_input.placeholder_text = "operator_01"
	_user_input.custom_minimum_size = Vector2(400, 40)
	_style_input(_user_input)
	form.add_child(_user_input)

	var pgap := Control.new()
	pgap.custom_minimum_size = Vector2(0, 2)
	form.add_child(pgap)

	form.add_child(_make_caption("Passphrase"))
	_pass_input = LineEdit.new()
	_pass_input.secret = true
	_pass_input.placeholder_text = "Minimum %d characters" % MIN_PASSWORD_LEN
	_pass_input.custom_minimum_size = Vector2(400, 40)
	_style_input(_pass_input)
	_pass_input.text_submitted.connect(func(_t): _on_deploy_pressed())
	form.add_child(_pass_input)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.modulate = COL_DANGER_SOFT
	_status_label.custom_minimum_size = Vector2(0, 18)
	form.add_child(_status_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	_deploy_btn = Button.new()
	_deploy_btn.text = "Sign In"
	_deploy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deploy_btn.custom_minimum_size = Vector2(0, 42)
	_deploy_btn.add_theme_stylebox_override("normal", _make_style(Color(0.58, 0.14, 0.13, 0.94), Color(0.76, 0.22, 0.20, 0.9), 2, 14))
	_deploy_btn.add_theme_stylebox_override("hover", _make_style(Color(0.70, 0.17, 0.16, 1.0), Color(0.86, 0.28, 0.25, 1.0), 2, 14))
	_deploy_btn.add_theme_stylebox_override("disabled", _make_style(Color(0.16, 0.10, 0.10, 0.7), COL_BORDER, 2, 14))
	_deploy_btn.pressed.connect(_on_deploy_pressed)
	btn_row.add_child(_deploy_btn)

	_mode_btn = Button.new()
	_mode_btn.text = "Create Account"
	_mode_btn.custom_minimum_size = Vector2(148, 42)
	_style_secondary_btn(_mode_btn)
	_mode_btn.pressed.connect(_toggle_mode)
	btn_row.add_child(_mode_btn)
	form.add_child(btn_row)

	var bottom_gap := Control.new()
	bottom_gap.custom_minimum_size = Vector2(0, 18)
	col.add_child(bottom_gap)
	col.add_child(_make_hairline())

	var srv_strip := HBoxContainer.new()
	srv_strip.add_theme_constant_override("separation", 16)
	col.add_child(srv_strip)

	_play_server_line = Label.new()
	_play_server_line.text = "%s  ·  Checking..." % GLOBAL_SERVER_NAME
	_play_server_line.add_theme_font_size_override("font_size", 12)
	_play_server_line.modulate = COL_TEXT_MUTED
	_play_server_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	srv_strip.add_child(_play_server_line)

	_play_reconnect_btn = Button.new()
	_play_reconnect_btn.text = "Reconnect"
	_play_reconnect_btn.custom_minimum_size = Vector2(104, 32)
	_style_ghost_btn(_play_reconnect_btn)
	_play_reconnect_btn.pressed.connect(_refresh_server_status)
	srv_strip.add_child(_play_reconnect_btn)

	return col

func _build_servers_tab() -> Control:
	## Single global server view for the current development phase.
	## Replace the single entry row with a dynamic list when multi-server launches.
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 16)

	col.add_child(_make_heading("Server", "Single global instance active during development."))
	col.add_child(_make_hairline())

	var entry := _make_panel(COL_SURFACE, COL_BORDER, 22)
	entry.custom_minimum_size = Vector2(0, 0)
	col.add_child(entry)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	entry.add_child(v)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	v.add_child(header_row)

	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.add_theme_constant_override("separation", 4)
	header_row.add_child(name_col)

	var srv_name := Label.new()
	srv_name.text = GLOBAL_SERVER_NAME
	srv_name.add_theme_font_size_override("font_size", 20)
	srv_name.modulate = COL_TEXT
	name_col.add_child(srv_name)

	var state_row := HBoxContainer.new()
	state_row.add_theme_constant_override("separation", 8)
	name_col.add_child(state_row)

	_srv_state_dot = ColorRect.new()
	_srv_state_dot.custom_minimum_size = Vector2(7, 7)
	_srv_state_dot.color = COL_TEXT_MUTED
	_srv_state_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	state_row.add_child(_srv_state_dot)

	_srv_state_label = Label.new()
	_srv_state_label.text = "Checking"
	_srv_state_label.add_theme_font_size_override("font_size", 13)
	_srv_state_label.modulate = COL_TEXT_MUTED
	state_row.add_child(_srv_state_label)

	var action_col := HBoxContainer.new()
	action_col.add_theme_constant_override("separation", 8)
	action_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(action_col)

	_srv_reconnect_btn = Button.new()
	_srv_reconnect_btn.text = "Reconnect"
	_srv_reconnect_btn.custom_minimum_size = Vector2(114, 38)
	_style_secondary_btn(_srv_reconnect_btn)
	_srv_reconnect_btn.pressed.connect(_refresh_server_status)
	action_col.add_child(_srv_reconnect_btn)

	_srv_connect_btn = Button.new()
	_srv_connect_btn.text = "Connect"
	_srv_connect_btn.custom_minimum_size = Vector2(114, 38)
	_srv_connect_btn.add_theme_stylebox_override("normal", _make_style(Color(0.58, 0.14, 0.13, 0.94), Color(0.76, 0.22, 0.20, 0.9), 2, 12))
	_srv_connect_btn.add_theme_stylebox_override("hover", _make_style(Color(0.70, 0.17, 0.16, 1.0), Color(0.86, 0.28, 0.25, 1.0), 2, 12))
	_srv_connect_btn.pressed.connect(func():
		if _server_online:
			_switch_tab(MenuTab.PLAY)
		else:
			_refresh_server_status()
	)
	action_col.add_child(_srv_connect_btn)

	v.add_child(_make_hairline())

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 44)
	v.add_child(stats_row)

	_srv_players_label = _add_stat_pair(stats_row, "Players", "—")
	_srv_ping_label = _add_stat_pair(stats_row, "Ping", "—")

	_srv_error_label = Label.new()
	_srv_error_label.visible = false
	_srv_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_srv_error_label.add_theme_font_size_override("font_size", 12)
	_srv_error_label.modulate = COL_DANGER_SOFT
	col.add_child(_srv_error_label)

	return col

func _build_settings_tab() -> Control:
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 14)

	root.add_child(_make_heading("Settings", "Saved locally and applied immediately."))

	# Category tabs: Audio / Display / Controls / Gameplay
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	root.add_child(tabs)

	var cats: Array = [
		[SettingsCategory.AUDIO, "Audio"],
		[SettingsCategory.DISPLAY, "Display"],
		[SettingsCategory.CONTROLS, "Controls"],
		[SettingsCategory.GAMEPLAY, "Gameplay"],
	]
	for entry in cats:
		var cat_id: SettingsCategory = entry[0]
		var btn := Button.new()
		btn.text = entry[1]
		btn.custom_minimum_size = Vector2(96, 34)
		btn.pressed.connect(func(): _switch_settings_category(cat_id))
		_settings_cat_buttons[cat_id] = btn
		tabs.add_child(btn)

	root.add_child(_make_hairline())

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	var stack := MarginContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)

	# --- Audio ---
	var audio_col := VBoxContainer.new()
	audio_col.add_theme_constant_override("separation", 12)
	for bus_name in AUDIO_BUSES:
		var bname: String = bus_name
		var cur_gain: float = float(AppConfig.bus_gains.get(bname, 0.8))
		var val_lbl_ref: Array = []
		var pair := _add_slider_row(audio_col, _format_bus_label(bname), 0.0, 1.0, 0.02, cur_gain, func(v):
			AppConfig.set_bus_gain(bname, v)
			if not val_lbl_ref.is_empty():
				val_lbl_ref[0].text = "%d%%" % int(round(v * 100.0))
		)
		val_lbl_ref.append(pair[1])
		pair[1].text = "%d%%" % int(round(cur_gain * 100.0))
		_bus_sliders[bname] = [pair[0], pair[1]]
	_settings_cat_panels[SettingsCategory.AUDIO] = audio_col
	stack.add_child(audio_col)

	# --- Display ---
	var disp_col := VBoxContainer.new()
	disp_col.add_theme_constant_override("separation", 14)
	var fov_pair := _add_slider_row(disp_col, "Field of View", 60.0, 110.0, 1.0, AppConfig.default_fov, func(v):
		AppConfig.default_fov = v
		_fov_val_label.text = "%d°" % int(round(v))
	)
	_fov_slider = fov_pair[0]
	_fov_val_label = fov_pair[1]
	_fov_val_label.text = "%d°" % int(round(AppConfig.default_fov))

	_crt_toggle = CheckButton.new()
	_crt_toggle.text = "Film Grain & CRT Overlay"
	_crt_toggle.button_pressed = AppConfig.enable_crt_overlay
	_crt_toggle.toggled.connect(func(enabled):
		AppConfig.enable_crt_overlay = enabled
		if _crt_overlay != null:
			_crt_overlay.visible = enabled
	)
	disp_col.add_child(_crt_toggle)
	_settings_cat_panels[SettingsCategory.DISPLAY] = disp_col
	stack.add_child(disp_col)

	# --- Controls ---
	var ctrl_col := VBoxContainer.new()
	ctrl_col.add_theme_constant_override("separation", 14)
	var sens_pair := _add_slider_row(ctrl_col, "Mouse Sensitivity", 0.0005, 0.006, 0.0001, AppConfig.mouse_sensitivity, func(v):
		AppConfig.mouse_sensitivity = v
		_sens_val_label.text = "%.4f" % v
	)
	_sens_slider = sens_pair[0]
	_sens_val_label = sens_pair[1]
	_sens_val_label.text = "%.4f" % AppConfig.mouse_sensitivity
	ctrl_col.add_child(_make_hairline())
	_populate_bindings(ctrl_col)
	_settings_cat_panels[SettingsCategory.CONTROLS] = ctrl_col
	stack.add_child(ctrl_col)

	# --- Gameplay ---
	var game_col := VBoxContainer.new()
	game_col.add_theme_constant_override("separation", 14)

	game_col.add_child(_make_caption("Server Address"))
	var url_row := HBoxContainer.new()
	url_row.add_theme_constant_override("separation", 8)
	_url_input = LineEdit.new()
	_url_input.text = AppConfig.server_http_url
	_url_input.placeholder_text = "http://127.0.0.1:8090"
	_url_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_url_input.custom_minimum_size = Vector2(0, 38)
	_style_input(_url_input)
	_url_input.text_submitted.connect(func(_t): _apply_endpoint_and_refresh(_url_input.text))
	url_row.add_child(_url_input)

	var apply_url_btn := Button.new()
	apply_url_btn.text = "Apply"
	apply_url_btn.custom_minimum_size = Vector2(92, 38)
	_style_secondary_btn(apply_url_btn)
	apply_url_btn.pressed.connect(func(): _apply_endpoint_and_refresh(_url_input.text))
	url_row.add_child(apply_url_btn)
	game_col.add_child(url_row)

	game_col.add_child(_make_hairline())
	game_col.add_child(_make_caption("Synchronization"))

	var drift_pair := _add_slider_row(game_col, "Drift Snap Threshold", 0.5, 8.0, 0.25, AppConfig.drift_snap_threshold, func(v):
		AppConfig.drift_snap_threshold = v
		_drift_val_label.text = "%.2f m" % v
	)
	_drift_slider = drift_pair[0]
	_drift_val_label = drift_pair[1]
	_drift_val_label.text = "%.2f m" % AppConfig.drift_snap_threshold

	var blend_pair := _add_slider_row(game_col, "Remote Blend Factor", 0.0, 0.6, 0.05, AppConfig.remote_blend_factor, func(v):
		AppConfig.remote_blend_factor = v
		_blend_val_label.text = "%.2f" % v
	)
	_blend_slider = blend_pair[0]
	_blend_val_label = blend_pair[1]
	_blend_val_label.text = "%.2f" % AppConfig.remote_blend_factor
	_settings_cat_panels[SettingsCategory.GAMEPLAY] = game_col
	stack.add_child(game_col)

	root.add_child(_make_hairline())

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	var save_btn := Button.new()
	save_btn.text = "Save Settings"
	save_btn.custom_minimum_size = Vector2(138, 38)
	_style_secondary_btn(save_btn)
	save_btn.pressed.connect(func():
		AppConfig.server_http_url = _clean_url(_url_input.text)
		AppConfig.server_ws_url = AppConfig.derive_ws_url(AppConfig.server_http_url)
		AppConfig.save_settings()
		_settings_status.text = "Saved."
		HorrorAudio.play_cue("cmd_ok", "Comms", -6.0, 0.02)
	)
	action_row.add_child(save_btn)

	var reset_btn := Button.new()
	reset_btn.text = "Reset Defaults"
	reset_btn.custom_minimum_size = Vector2(138, 38)
	_style_ghost_btn(reset_btn)
	reset_btn.pressed.connect(_reset_default_settings)
	action_row.add_child(reset_btn)

	_settings_status = Label.new()
	_settings_status.text = ""
	_settings_status.add_theme_font_size_override("font_size", 12)
	_settings_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_settings_status.modulate = COL_TEXT_MUTED
	action_row.add_child(_settings_status)
	root.add_child(action_row)

	return root

func _build_controls_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	scroll.add_child(col)

	col.add_child(_make_heading("Controls", "Default key bindings registered by AppConfig."))
	col.add_child(_make_hairline())
	_populate_bindings(col)
	return scroll

func _populate_bindings(parent: VBoxContainer) -> void:
	var bindings: Array = [
		["Move", "W A S D  /  Arrows"],
		["Sprint", "Shift"],
		["Jump", "Space"],
		["Fire / Melee", "Left Mouse"],
		["Weapons", "1 M9  ·  2 MK18  ·  3 M24  ·  4 M320  ·  5 K-Bar"],
		["Radio Chat", "T"],
		["Command Prompt", "/"],
		["Autocomplete", "Tab"],
		["Chat History", "Up / Down"],
		["Pause Menu", "Esc"],
	]
	for entry in bindings:
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(0, 28)
		var act := Label.new()
		act.text = entry[0]
		act.custom_minimum_size = Vector2(200, 0)
		act.add_theme_font_size_override("font_size", 13)
		act.modulate = COL_TEXT
		row.add_child(act)
		var keys := Label.new()
		keys.text = entry[1]
		keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		keys.add_theme_font_size_override("font_size", 12)
		keys.modulate = COL_TEXT_MUTED
		row.add_child(keys)
		parent.add_child(row)
		parent.add_child(_make_hairline())

func _switch_tab(tab: MenuTab) -> void:
	_active_tab = tab
	for key in _tab_panels.keys():
		_tab_panels[key].visible = (key == tab)
	for key in _tab_buttons.keys():
		var btn: Button = _tab_buttons[key]
		if key == tab:
			btn.add_theme_stylebox_override("normal", _make_style(COL_SURFACE_ACTIVE, Color(0, 0, 0, 0), 2, 12))
			btn.add_theme_stylebox_override("hover", _make_style(COL_SURFACE_ACTIVE, Color(0, 0, 0, 0), 2, 12))
			btn.modulate = COL_TEXT
		else:
			btn.add_theme_stylebox_override("normal", _make_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 2, 12))
			btn.add_theme_stylebox_override("hover", _make_style(Color(0.08, 0.085, 0.095, 0.7), Color(0, 0, 0, 0), 2, 12))
			btn.modulate = COL_TEXT_MUTED

func _switch_settings_category(cat: SettingsCategory) -> void:
	_active_settings_cat = cat
	for key in _settings_cat_panels.keys():
		_settings_cat_panels[key].visible = (key == cat)
	for key in _settings_cat_buttons.keys():
		var btn: Button = _settings_cat_buttons[key]
		if key == cat:
			btn.add_theme_stylebox_override("normal", _make_style(COL_SURFACE_ACTIVE, COL_BORDER, 2, 10))
			btn.add_theme_stylebox_override("hover", _make_style(COL_SURFACE_ACTIVE, COL_BORDER, 2, 10))
			btn.modulate = COL_TEXT
		else:
			btn.add_theme_stylebox_override("normal", _make_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 2, 10))
			btn.add_theme_stylebox_override("hover", _make_style(Color(0.08, 0.085, 0.095, 0.6), Color(0, 0, 0, 0), 2, 10))
			btn.modulate = COL_TEXT_MUTED

func _add_stat_pair(parent: HBoxContainer, caption: String, initial_val: String) -> Label:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var cap := Label.new()
	cap.text = caption
	cap.add_theme_font_size_override("font_size", 11)
	cap.modulate = COL_TEXT_DIM
	box.add_child(cap)
	var val := Label.new()
	val.text = initial_val
	val.add_theme_font_size_override("font_size", 16)
	val.modulate = COL_TEXT
	box.add_child(val)
	parent.add_child(box)
	return val

func _add_slider_row(parent: VBoxContainer, label_txt: String, min_v: float, max_v: float, step_v: float, initial_v: float, on_change: Callable) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.custom_minimum_size = Vector2(0, 30)
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(180, 0)
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = COL_TEXT
	row.add_child(lbl)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = initial_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(on_change)
	row.add_child(sl)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(72, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 12)
	val_lbl.modulate = COL_TEXT_MUTED
	row.add_child(val_lbl)

	parent.add_child(row)
	return [sl, val_lbl]

func _format_bus_label(bus_name: String) -> String:
	match bus_name:
		"HorrorAmbience": return "Ambience"
		"DiegeticSFX": return "Effects"
		_: return bus_name

func _reset_default_settings() -> void:
	AppConfig.default_fov = 78.0
	AppConfig.mouse_sensitivity = 0.0022
	AppConfig.drift_snap_threshold = 2.50
	AppConfig.remote_blend_factor = 0.00
	AppConfig.enable_crt_overlay = true
	var default_gains := {
		"Master": 0.85,
		"HorrorAmbience": 0.55,
		"Heartbeat": 0.72,
		"Weapons": 0.82,
		"DiegeticSFX": 0.78,
		"Comms": 0.65,
	}
	_fov_slider.value = AppConfig.default_fov
	_sens_slider.value = AppConfig.mouse_sensitivity
	_drift_slider.value = AppConfig.drift_snap_threshold
	_blend_slider.value = AppConfig.remote_blend_factor
	_crt_toggle.button_pressed = true
	for bname in default_gains.keys():
		var g: float = float(default_gains[bname])
		AppConfig.set_bus_gain(bname, g)
		if _bus_sliders.has(bname):
			_bus_sliders[bname][0].value = g
	AppConfig.save_settings()
	_settings_status.text = "Defaults restored."
	HorrorAudio.play_cue("cmd_ok", "Comms", -6.0, 0.02)

func _make_heading(title_txt: String, sub_txt: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var h := Label.new()
	h.text = title_txt
	h.add_theme_font_size_override("font_size", 24)
	h.modulate = COL_TEXT
	box.add_child(h)
	var sub := Label.new()
	sub.text = sub_txt
	sub.add_theme_font_size_override("font_size", 13)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.modulate = COL_TEXT_MUTED
	box.add_child(sub)
	return box

func _make_caption(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 12)
	l.modulate = COL_TEXT_MUTED
	return l

func _make_hairline() -> ColorRect:
	var r := ColorRect.new()
	r.color = COL_BORDER_SUBTLE
	r.custom_minimum_size = Vector2(0, 1)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r

func _make_style(bg: Color, border: Color, radius: int, pad: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1 if border.a > 0.01 else 0)
	style.set_corner_radius_all(radius)
	style.content_margin_left = pad
	style.content_margin_right = pad
	style.content_margin_top = mini(pad, 10)
	style.content_margin_bottom = mini(pad, 10)
	return style

func _make_panel(bg: Color, border: Color, pad: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_style(bg, border, 3, pad))
	return panel

func _style_input(le: LineEdit) -> void:
	le.add_theme_stylebox_override("normal", _make_style(Color(0.032, 0.035, 0.042, 0.96), COL_BORDER, 2, 12))
	le.add_theme_stylebox_override("focus", _make_style(Color(0.045, 0.048, 0.058, 1.0), Color(0.45, 0.46, 0.50, 0.95), 2, 12))
	le.add_theme_color_override("font_color", COL_TEXT)
	le.add_theme_color_override("font_placeholder_color", COL_TEXT_DIM)

func _style_secondary_btn(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _make_style(COL_SURFACE, COL_BORDER, 2, 12))
	btn.add_theme_stylebox_override("hover", _make_style(COL_SURFACE_ACTIVE, Color(0.32, 0.34, 0.38, 0.95), 2, 12))
	btn.modulate = COL_TEXT

func _style_ghost_btn(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _make_style(Color(0, 0, 0, 0), COL_BORDER_SUBTLE, 2, 10))
	btn.add_theme_stylebox_override("hover", _make_style(COL_SURFACE, COL_BORDER, 2, 10))
	btn.modulate = COL_TEXT_MUTED

func _toggle_mode() -> void:
	_mode_register = not _mode_register
	_deploy_btn.text = "Register" if _mode_register else "Sign In"
	_mode_btn.text = "Existing Account" if _mode_register else "Create Account"
	_status_label.text = ""

func _clean_url(raw_url: String) -> String:
	var clean: String = raw_url.strip_edges().trim_suffix("/")
	return "http://127.0.0.1:8090" if clean == "" else clean

func _apply_endpoint_and_refresh(raw_url: String) -> void:
	var clean: String = _clean_url(raw_url)
	AppConfig.server_http_url = clean
	AppConfig.server_ws_url = AppConfig.derive_ws_url(clean)
	if is_instance_valid(_url_input):
		_url_input.text = clean
	AppConfig.save_settings()
	_settings_status.text = "Server address updated."
	_refresh_server_status()

func _refresh_server_status() -> void:
	_server_checking = true
	_server_error = ""
	_health_req_started_ms = Time.get_ticks_msec()
	_render_server_status()
	ZServerClient.check_health()
	# Keep underlying directory fetch intact for future multi-server expansion
	# and to pick up max_players if reported by the server.
	ZServerClient.fetch_servers()

func _render_server_status() -> void:
	if _server_checking:
		_health_dot.color = COL_TEXT_MUTED
		_health_label.modulate = COL_TEXT_MUTED
		_health_label.text = "%s · Checking" % GLOBAL_SERVER_NAME
		_play_server_line.text = "%s  ·  Checking..." % GLOBAL_SERVER_NAME
		_srv_state_dot.color = COL_TEXT_MUTED
		_srv_state_label.text = "Checking"
		_srv_state_label.modulate = COL_TEXT_MUTED
		_srv_error_label.visible = false
		_srv_reconnect_btn.disabled = true
		_play_reconnect_btn.disabled = true
		return

	_srv_reconnect_btn.disabled = false
	_play_reconnect_btn.disabled = false

	var players_txt: String = "%d / %d" % [_server_players, _server_max_players] if _server_max_players > 0 else "%d" % _server_players
	var ping_txt: String = "%d ms" % _server_ping_ms if _server_ping_ms >= 0 else "—"

	if _server_online:
		_health_dot.color = COL_ONLINE
		_health_label.modulate = COL_TEXT
		_health_label.text = "%s · Online\n%s players" % [GLOBAL_SERVER_NAME, players_txt]

		var line_parts: Array[String] = [GLOBAL_SERVER_NAME, "Online", "%s players" % players_txt]
		if _server_ping_ms >= 0:
			line_parts.append(ping_txt)
		_play_server_line.text = "  ·  ".join(line_parts)
		_play_server_line.modulate = COL_TEXT_MUTED

		_srv_state_dot.color = COL_ONLINE
		_srv_state_label.text = "Online"
		_srv_state_label.modulate = COL_TEXT
		_srv_players_label.text = players_txt
		_srv_ping_label.text = ping_txt
		_srv_connect_btn.text = "Connect"
		_srv_error_label.visible = false
	else:
		_health_dot.color = COL_DANGER
		_health_label.modulate = COL_DANGER_SOFT
		_health_label.text = "%s · Offline" % GLOBAL_SERVER_NAME

		_play_server_line.text = "%s  ·  Offline — cannot reach %s" % [GLOBAL_SERVER_NAME, AppConfig.server_http_url]
		_play_server_line.modulate = COL_DANGER_SOFT

		_srv_state_dot.color = COL_DANGER
		_srv_state_label.text = "Offline"
		_srv_state_label.modulate = COL_DANGER_SOFT
		_srv_players_label.text = "—"
		_srv_ping_label.text = "—"
		_srv_connect_btn.text = "Retry"
		_srv_error_label.text = _server_error if _server_error != "" else "Unable to reach %s at %s. Verify the server is running and select Reconnect." % [GLOBAL_SERVER_NAME, AppConfig.server_http_url]
		_srv_error_label.visible = true

func _on_deploy_pressed() -> void:
	var u: String = _user_input.text.strip_edges()
	var p: String = _pass_input.text
	if u.is_empty():
		_status_label.text = "Enter a username."
		HorrorAudio.play_cue("cmd_err", "Comms", -6.0, 0.02)
		return
	if p.length() < MIN_PASSWORD_LEN:
		_status_label.text = "Passphrase must be at least %d characters." % MIN_PASSWORD_LEN
		HorrorAudio.play_cue("cmd_err", "Comms", -6.0, 0.02)
		return
	AppConfig.server_http_url = _clean_url(AppConfig.server_http_url)
	AppConfig.server_ws_url = AppConfig.derive_ws_url(AppConfig.server_http_url)
	AppConfig.save_settings()
	_deploy_btn.disabled = true
	_status_label.modulate = COL_TEXT_MUTED
	_status_label.text = "Connecting to %s..." % GLOBAL_SERVER_NAME
	HorrorAudio.play_cue("radio_static", "Comms", -9.0, 0.05)
	if _mode_register:
		ZServerClient.register_account(u, p)
	else:
		ZServerClient.login_account(u, p)

func _on_health_checked(ok: bool, info: Dictionary) -> void:
	_server_checking = false
	_server_online = ok
	if ok:
		_server_ping_ms = maxi(0, Time.get_ticks_msec() - _health_req_started_ms)
		_server_id = String(info.get("server_id", ""))
		_server_players = int(info.get("players", 0))
		_server_wave = int(info.get("wave", 0))
		_server_error = ""
		if _server_id != "":
			AppConfig.default_shard_id = _server_id
	else:
		_server_ping_ms = -1
		var code: int = int(info.get("code", 0))
		if code > 0:
			_server_error = "%s responded with HTTP %d at %s." % [GLOBAL_SERVER_NAME, code, AppConfig.server_http_url]
		else:
			_server_error = "Unable to reach %s at %s. Ensure the server is running and try again." % [GLOBAL_SERVER_NAME, AppConfig.server_http_url]
	_render_server_status()

func _on_servers_listed(servers: Array) -> void:
	# Single global server mode: read player cap only from the primary instance.
	# Multi-server discovery remains wired in ZServerClient for future expansion.
	if servers.is_empty():
		return
	var primary: Variant = servers[0]
	if primary is Dictionary:
		_server_max_players = int(primary.get("max_players", _server_max_players))
		if not _server_online:
			return
		if primary.has("current_players"):
			_server_players = int(primary.get("current_players", _server_players))
		_render_server_status()

func _on_rtt_updated(rtt_ms: int) -> void:
	_server_ping_ms = maxi(0, rtt_ms)
	if not _server_checking:
		_render_server_status()

func _on_conn_state(state_name: String, detail: String) -> void:
	_status_label.modulate = COL_TEXT_MUTED
	_status_label.text = "%s: %s" % [state_name.capitalize(), detail]

func _on_auth_failed(reason: String) -> void:
	_deploy_btn.disabled = false
	_status_label.modulate = COL_DANGER_SOFT
	_status_label.text = reason
	HorrorAudio.play_cue("cmd_err", "Comms", -5.0, 0.02)

func _on_auth_succeeded(_card: Dictionary, _server_id: String, _hz: int, _resumed: bool) -> void:
	HorrorAudio.play_cue("cmd_ok", "Comms", -5.0, 0.02)
	get_tree().change_scene_to_file("res://scenes/game_world.tscn")
