extends CanvasLayer
## Compact survival-horror radio log and command prompt.
## Designed to stay quiet and unframed during exploration while providing
## crisp, unsettling comms during outbreaks, Hive Mind events, and commands.
##
## Controls:
##   T          - Open radio message input
##   /          - Open command input
##   Tab        - Cycle live server autocomplete suggestions
##   Up / Down  - Cycle sent message / command history (30 entries)
##   PgUp/PgDn  - Scroll log while open
##   Esc        - Close input

enum ChannelFilter { ALL, CHAT, ALERTS, CMD }

const MAX_HISTORY: int = 30
const MAX_ENTRIES: int = 160
const IDLE_FADE_SECS: float = 9.5
const IDLE_QUIET_ALPHA: float = 0.16
const IDLE_ACTIVE_ALPHA: float = 0.90

# Survival-horror palette (restrained bone/ash + crimson reserved for Hive/errors)
const COL_TEXT_BONE := Color(0.84, 0.82, 0.78, 0.94)
const COL_TEXT_DIM := Color(0.49, 0.50, 0.53, 0.85)
const COL_TEXT_ACTIVE := Color(0.92, 0.90, 0.86, 1.0)
const COL_BG_OPEN := Color(0.022, 0.024, 0.029, 0.76)
const COL_BORDER_OPEN := Color(0.24, 0.24, 0.26, 0.78)
const COL_BORDER_GLITCH := Color(0.68, 0.17, 0.15, 0.88)
const COL_INPUT_BG := Color(0.030, 0.032, 0.038, 0.95)
const COL_HAIRLINE := Color(0.84, 0.82, 0.78, 0.10)

const HEX_TIME := "#595b61"
const HEX_SYSTEM := "#73757c"
const HEX_TAG := "#9e988c"
const HEX_STAFF := "#c94742"
const HEX_SENDER := "#e6e2d8"
const HEX_MSG := "#d1cec6"
const HEX_BROADCAST := "#c78d6e"
const HEX_HIVE := "#d44c47"
const HEX_HIVE_WARN := "#b8746a"
const HEX_CMD_OK := "#7da68b"
const HEX_CMD_DRY := "#b5a07a"
const HEX_ERROR := "#d65652"

var is_open: bool = false

var _root: Control
var _frame_panel: PanelContainer
var _frame_style: StyleBoxFlat
var _header_row: HBoxContainer
var _channel_buttons: Dictionary = {}
var _log: RichTextLabel
var _suggest_label: Label
var _input_row: HBoxContainer
var _mode_label: Label
var _input: LineEdit
var _hairline_top: ColorRect

var _entries: Array[Dictionary] = []
var _active_filter: ChannelFilter = ChannelFilter.ALL
var _unread: Dictionary = {
	ChannelFilter.CHAT: 0,
	ChannelFilter.ALERTS: 0,
	ChannelFilter.CMD: 0,
}

var _history: Array[String] = []
var _history_idx: int = -1
var _suggestions: Array[String] = []
var _suggest_idx: int = -1
var _suggest_prefix: String = ""
var _applying_completion: bool = false

var _idle_timer: float = 0.0
var _glitch_timer: float = 0.0
var _flicker_phase: float = 0.0
var _base_pos: Vector2 = Vector2(28, -296)

func _ready() -> void:
	_build_ui()
	GameEventBus.chat_received.connect(_on_chat)
	GameEventBus.announcement_received.connect(_on_announcement)
	GameEventBus.hive_alert_received.connect(_on_hive_alert)
	GameEventBus.command_result_received.connect(_on_command_result)
	GameEventBus.autocomplete_received.connect(_on_autocomplete)
	GameEventBus.server_error_received.connect(_on_error)
	_push_entry(
		ChannelFilter.CMD,
		"[color=%s]Comms link open. T to transmit · / for commands · Tab cycles completion.[/color]" % HEX_SYSTEM,
		false
	)

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	# Positioned cleanly above bottom-left HP readout (no overlap)
	_root.position = _base_pos
	_root.size = Vector2(456, 212)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_frame_style = StyleBoxFlat.new()
	_frame_style.bg_color = Color(COL_BG_OPEN.r, COL_BG_OPEN.g, COL_BG_OPEN.b, 0.0)
	_frame_style.border_color = Color(COL_BORDER_OPEN.r, COL_BORDER_OPEN.g, COL_BORDER_OPEN.b, 0.0)
	_frame_style.set_border_width_all(1)
	_frame_style.set_corner_radius_all(2)
	_frame_style.content_margin_left = 10
	_frame_style.content_margin_right = 10
	_frame_style.content_margin_top = 8
	_frame_style.content_margin_bottom = 8

	_frame_panel = PanelContainer.new()
	_frame_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_panel.add_theme_stylebox_override("panel", _frame_style)
	_root.add_child(_frame_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_panel.add_child(col)

	# Quiet header shown only while open: server frequency label + channel filters
	_header_row = HBoxContainer.new()
	_header_row.visible = false
	_header_row.add_theme_constant_override("separation", 10)
	col.add_child(_header_row)

	var freq_lbl := Label.new()
	freq_lbl.text = "COMMS"
	freq_lbl.add_theme_font_size_override("font_size", 10)
	freq_lbl.modulate = Color(0.54, 0.54, 0.57, 0.9)
	freq_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_row.add_child(freq_lbl)

	for item in [
		[ChannelFilter.ALL, "All"],
		[ChannelFilter.CHAT, "Radio"],
		[ChannelFilter.ALERTS, "Hive"],
		[ChannelFilter.CMD, "Cmd"],
	]:
		var ch_id: ChannelFilter = item[0]
		var btn := Button.new()
		btn.text = item[1]
		btn.flat = true
		btn.add_theme_font_size_override("font_size", 11)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(func(): _set_filter(ch_id))
		_channel_buttons[ch_id] = [btn, String(item[1])]
		_header_row.add_child(btn)

	_hairline_top = ColorRect.new()
	_hairline_top.visible = false
	_hairline_top.color = COL_HAIRLINE
	_hairline_top.custom_minimum_size = Vector2(0, 1)
	col.add_child(_hairline_top)

	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.scroll_active = false
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_font_size_override("normal_font_size", 12)
	_log.add_theme_color_override("default_color", COL_TEXT_BONE)
	_log.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_log.add_theme_constant_override("shadow_offset_x", 0)
	_log.add_theme_constant_override("shadow_offset_y", 1)
	_log.add_theme_constant_override("line_separation", 2)
	col.add_child(_log)

	_suggest_label = Label.new()
	_suggest_label.visible = false
	_suggest_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_suggest_label.add_theme_font_size_override("font_size", 11)
	_suggest_label.modulate = Color(0.76, 0.72, 0.62, 0.95)
	col.add_child(_suggest_label)

	_input_row = HBoxContainer.new()
	_input_row.visible = false
	_input_row.add_theme_constant_override("separation", 6)
	col.add_child(_input_row)

	_mode_label = Label.new()
	_mode_label.text = "RADIO ›"
	_mode_label.custom_minimum_size = Vector2(54, 0)
	_mode_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mode_label.add_theme_font_size_override("font_size", 10)
	_mode_label.modulate = COL_TEXT_DIM
	_input_row.add_child(_mode_label)

	_input = LineEdit.new()
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input.custom_minimum_size = Vector2(0, 28)
	_input.placeholder_text = "Transmit or /command"
	var in_style := StyleBoxFlat.new()
	in_style.bg_color = COL_INPUT_BG
	in_style.border_color = COL_BORDER_OPEN
	in_style.set_border_width_all(1)
	in_style.set_corner_radius_all(2)
	in_style.content_margin_left = 8
	in_style.content_margin_right = 8
	_input.add_theme_stylebox_override("normal", in_style)
	_input.add_theme_stylebox_override("focus", in_style)
	_input.add_theme_color_override("font_color", COL_TEXT_ACTIVE)
	_input.add_theme_color_override("font_placeholder_color", Color(0.42, 0.43, 0.46, 0.9))
	_input.add_theme_font_size_override("font_size", 12)
	_input.text_submitted.connect(_on_submit)
	_input.text_changed.connect(_on_input_changed)
	_input.gui_input.connect(_on_input_key)
	_input_row.add_child(_input)

	_update_channel_styles()

func _process(delta: float) -> void:
	_flicker_phase += delta

	# Brief radio interference jitter on Hive Mind alerts / errors
	if _glitch_timer > 0.0:
		_glitch_timer = maxf(0.0, _glitch_timer - delta)
		var strength: float = clampf(_glitch_timer / 0.85, 0.0, 1.0)
		var jitter_x: float = sin(_flicker_phase * 58.0) * 2.5 * strength
		_root.position = Vector2(_base_pos.x + jitter_x, _base_pos.y)
		var flicker: float = 0.78 + 0.22 * sin(_flicker_phase * 43.0)
		_root.modulate.a = clampf(maxf(_root.modulate.a, 0.94) * flicker, 0.0, 1.0)
		_frame_style.border_color = COL_BORDER_OPEN.lerp(COL_BORDER_GLITCH, strength * 0.85)
		if is_open:
			_frame_style.bg_color.a = lerpf(_frame_style.bg_color.a, COL_BG_OPEN.a, minf(1.0, delta * 12.0))
		else:
			_frame_style.bg_color.a = lerpf(_frame_style.bg_color.a, 0.34 * strength, minf(1.0, delta * 12.0))
		return
	else:
		_root.position = _base_pos

	if is_open:
		_root.modulate.a = lerpf(_root.modulate.a, 1.0, minf(1.0, delta * 14.0))
		_frame_style.bg_color.a = lerpf(_frame_style.bg_color.a, COL_BG_OPEN.a, minf(1.0, delta * 12.0))
		_frame_style.border_color = _frame_style.border_color.lerp(COL_BORDER_OPEN, minf(1.0, delta * 10.0))
		return

	_idle_timer = maxf(0.0, _idle_timer - delta)
	var target_alpha: float = IDLE_ACTIVE_ALPHA if _idle_timer > 0.0 else IDLE_QUIET_ALPHA
	_root.modulate.a = lerpf(_root.modulate.a, target_alpha, minf(1.0, delta * 2.8))
	_frame_style.bg_color.a = lerpf(_frame_style.bg_color.a, 0.0, minf(1.0, delta * 5.0))
	_frame_style.border_color.a = lerpf(_frame_style.border_color.a, 0.0, minf(1.0, delta * 6.0))

func _unhandled_input(event: InputEvent) -> void:
	if is_open:
		return
	var hud := get_parent().get_node_or_null("GameHUD")
	if hud != null and hud.has_method("is_pause_open") and bool(hud.call("is_pause_open")):
		return
	if event.is_action_pressed("chat_open"):
		_open_chat("")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("command_open"):
		_open_chat("/")
		get_viewport().set_input_as_handled()

func _open_chat(prefill: String) -> void:
	is_open = true
	_idle_timer = IDLE_FADE_SECS
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_header_row.visible = true
	_hairline_top.visible = true
	_input_row.visible = true
	_log.scroll_active = true
	_clear_suggestions()
	_input.text = prefill
	_update_mode_indicator(prefill)
	_input.caret_column = prefill.length()
	_input.grab_focus()
	_unread[_active_filter] = 0
	_update_channel_styles()
	GameEventBus.chat_focus_changed.emit(true)

func _close_chat() -> void:
	is_open = false
	_idle_timer = IDLE_FADE_SECS
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_row.visible = false
	_hairline_top.visible = false
	_input_row.visible = false
	_log.scroll_active = false
	_clear_suggestions()
	_input.release_focus()
	GameEventBus.chat_focus_changed.emit(false)

func _set_filter(ch: ChannelFilter) -> void:
	_active_filter = ch
	if ch == ChannelFilter.ALL:
		_unread[ChannelFilter.CHAT] = 0
		_unread[ChannelFilter.ALERTS] = 0
		_unread[ChannelFilter.CMD] = 0
	else:
		_unread[ch] = 0
	_update_channel_styles()
	_rebuild_log()
	if is_open:
		_input.grab_focus()

func _update_channel_styles() -> void:
	for key in _channel_buttons.keys():
		var pair: Array = _channel_buttons[key]
		var btn: Button = pair[0]
		var base_label: String = pair[1]
		var count: int = int(_unread.get(key, 0)) if key != ChannelFilter.ALL else 0
		btn.text = "%s %d" % [base_label, count] if count > 0 else base_label
		if key == _active_filter:
			btn.modulate = COL_TEXT_ACTIVE
		elif key == ChannelFilter.ALERTS and count > 0:
			btn.modulate = Color(0.84, 0.34, 0.32, 0.98)
		else:
			btn.modulate = COL_TEXT_DIM

func _on_input_changed(new_text: String) -> void:
	_update_mode_indicator(new_text)
	if not _applying_completion:
		_clear_suggestions()

func _update_mode_indicator(txt: String) -> void:
	if txt.begins_with("/"):
		_mode_label.text = "CMD ›"
		_mode_label.modulate = Color(0.76, 0.72, 0.62, 0.92)
	else:
		_mode_label.text = "RADIO ›"
		_mode_label.modulate = COL_TEXT_DIM

func _clear_suggestions() -> void:
	_suggestions.clear()
	_suggest_idx = -1
	_suggest_prefix = ""
	_suggest_label.visible = false
	_suggest_label.text = ""

func _on_input_key(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	match event.keycode:
		KEY_ESCAPE:
			_close_chat()
			get_viewport().set_input_as_handled()
		KEY_TAB:
			var txt: String = _input.text
			if txt.begins_with("/"):
				# Repeated Tab cycles through existing suggestions for the same prefix
				if not _suggestions.is_empty() and (_suggest_prefix == txt or _suggestions.has(txt)):
					_suggest_idx = (_suggest_idx + 1) % _suggestions.size()
					_apply_completion(_suggestions[_suggest_idx])
				else:
					_suggest_prefix = txt
					ZServerClient.request_autocomplete(txt)
			get_viewport().set_input_as_handled()
		KEY_UP:
			if not _history.is_empty():
				_history_idx = clampi(_history_idx + 1, 0, _history.size() - 1)
				_input.text = _history[_history_idx]
				_input.caret_column = _input.text.length()
				_update_mode_indicator(_input.text)
			get_viewport().set_input_as_handled()
		KEY_DOWN:
			if _history_idx > 0:
				_history_idx -= 1
				_input.text = _history[_history_idx]
				_input.caret_column = _input.text.length()
			else:
				_history_idx = -1
				_input.text = ""
			_update_mode_indicator(_input.text)
			get_viewport().set_input_as_handled()
		KEY_PAGEUP:
			_scroll_log(-90.0)
			get_viewport().set_input_as_handled()
		KEY_PAGEDOWN:
			_scroll_log(90.0)
			get_viewport().set_input_as_handled()

func _scroll_log(delta_y: float) -> void:
	var bar := _log.get_v_scroll_bar()
	if bar != null:
		bar.value = clampf(bar.value + delta_y, bar.min_value, bar.max_value)

func _apply_completion(value: String) -> void:
	_applying_completion = true
	_input.text = value
	_input.caret_column = value.length()
	_applying_completion = false
	_update_mode_indicator(value)
	_render_suggestions()

func _render_suggestions() -> void:
	if _suggestions.is_empty():
		_suggest_label.visible = false
		return
	var preview: Array[String] = []
	var limit: int = mini(6, _suggestions.size())
	for i in range(limit):
		var s: String = _suggestions[i]
		preview.append("[%s]" % s if i == _suggest_idx else s)
	if _suggestions.size() > limit:
		preview.append("+%d" % (_suggestions.size() - limit))
	_suggest_label.text = "  ·  ".join(preview)
	_suggest_label.visible = true

func _on_submit(raw: String) -> void:
	var txt: String = raw.strip_edges()
	if not txt.is_empty():
		if _history.is_empty() or _history[0] != txt:
			_history.push_front(txt)
			if _history.size() > MAX_HISTORY:
				_history.pop_back()
		_history_idx = -1
		ZServerClient.send_chat(txt)
	_close_chat()

func _on_autocomplete(suggestions: Array) -> void:
	_suggestions.clear()
	for s in suggestions:
		var item: String = String(s).strip_edges()
		if item != "":
			_suggestions.append(item)
	_suggest_idx = -1
	if _suggestions.is_empty():
		_suggest_label.visible = false
		return
	if _suggestions.size() == 1:
		_suggest_idx = 0
		_apply_completion(_suggestions[0])
		_suggest_label.visible = false
	else:
		_suggest_idx = 0
		_apply_completion(_suggestions[0])

static func _esc(text: String) -> String:
	return text.replace("[", "[lb]")

static func _stamp() -> String:
	var t: Dictionary = Time.get_time_dict_from_system()
	return "[color=%s]%02d:%02d[/color] " % [HEX_TIME, int(t.get("hour", 0)), int(t.get("minute", 0))]

func _on_chat(sender: String, primary_tag: Variant, staff_tag: Variant, msg: String) -> void:
	var tags: String = ""
	if staff_tag != null and String(staff_tag) != "":
		tags += "[color=%s][lb]%s][/color] " % [HEX_STAFF, _esc(String(staff_tag))]
	if primary_tag != null and String(primary_tag) != "":
		tags += "[color=%s][lb]%s][/color] " % [HEX_TAG, _esc(String(primary_tag))]
	_push_entry(
		ChannelFilter.CHAT,
		"%s%s[color=%s][b]%s[/b][/color]  [color=%s]%s[/color]" % [
			_stamp(),
			tags,
			HEX_SENDER,
			_esc(sender),
			HEX_MSG,
			_esc(msg),
		],
		false
	)

func _on_announcement(actor: String, msg: String) -> void:
	_glitch_timer = maxf(_glitch_timer, 0.45)
	_push_entry(
		ChannelFilter.ALERTS,
		"%s[color=%s][b]%s[/b]  %s[/color]" % [_stamp(), HEX_BROADCAST, _esc(actor), _esc(msg)],
		true
	)

func _on_hive_alert(wave: int, event_name: Variant, warnings: Array) -> void:
	_glitch_timer = 0.85
	if event_name != null and String(event_name) != "":
		_push_entry(
			ChannelFilter.ALERTS,
			"%s[color=%s][b]HIVE · Wave %d[/b]  %s[/color]" % [_stamp(), HEX_HIVE, wave, _esc(String(event_name))],
			true
		)
	for w in warnings:
		var line: String = String(w).strip_edges()
		if line != "":
			_push_entry(
				ChannelFilter.ALERTS,
				"%s[color=%s]%s[/color]" % [_stamp(), HEX_HIVE_WARN, _esc(line)],
				true
			)

func _on_command_result(output: Dictionary) -> void:
	var ok: bool = bool(output.get("ok", true))
	var dry: bool = bool(output.get("dry_run", false))
	var col: String = HEX_CMD_DRY if dry else (HEX_CMD_OK if ok else HEX_ERROR)
	if not ok:
		_glitch_timer = maxf(_glitch_timer, 0.30)
	for line in output.get("lines", []):
		_push_entry(ChannelFilter.CMD, "%s[color=%s]%s[/color]" % [_stamp(), col, _esc(String(line))], not ok)

func _on_error(msg: String) -> void:
	_glitch_timer = maxf(_glitch_timer, 0.42)
	_push_entry(ChannelFilter.CMD, "%s[color=%s]Error · %s[/color]" % [_stamp(), HEX_ERROR, _esc(msg)], true)

func _push_entry(channel: ChannelFilter, bbcode: String, urgent: bool) -> void:
	_entries.append({"ch": channel, "bbcode": bbcode})
	if _entries.size() > MAX_ENTRIES:
		_entries.pop_front()
	_idle_timer = IDLE_FADE_SECS * (1.25 if urgent else 1.0)
	if _active_filter == ChannelFilter.ALL or _active_filter == channel:
		_log.append_text(bbcode + "\n")
	else:
		_unread[channel] = int(_unread.get(channel, 0)) + 1
		_update_channel_styles()

func _rebuild_log() -> void:
	_log.clear()
	for entry in _entries:
		if _active_filter == ChannelFilter.ALL or _active_filter == entry["ch"]:
			_log.append_text(String(entry["bbcode"]) + "\n")
