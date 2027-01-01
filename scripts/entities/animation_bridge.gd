class_name AnimationBridge
extends Node
## Simple, state-driven animation controller using Godot's native AnimationPlayer
## crossfading. Avoids manual advance() stepping and hard stop() pops.
## Priority: death > action (attack / hit / fire) > locomotion (idle / walk / run).

signal locomotion_updated(speed: float, grounded: bool, sprinting: bool)
signal action_triggered(action_name: String)

const LOOP_CLIPS: Array[String] = ["idle", "walk", "run"]
const ONE_SHOT_CLIPS: Array[String] = ["attack", "hit", "death", "fire"]

var _visual_root: Node3D = null
var _accent_material: StandardMaterial3D = null
var _anim_player: AnimationPlayer = null
var _base_color: Color = Color.WHITE
var _flash_timer: float = 0.0
var _rallied: bool = false
var _dead: bool = false

var _clip_cache: Dictionary = {} # lowercase name -> exact clip name
var _loco_clip: String = "idle"
var _loco_speed: float = 1.0
var _action_clip: String = ""
var _action_timer: float = 0.0
var _hit_cooldown: float = 0.0

func setup(visual_root: Node3D, accent_material: StandardMaterial3D = null, anim_player: AnimationPlayer = null) -> void:
	_visual_root = visual_root
	_accent_material = accent_material
	_anim_player = anim_player if anim_player != null else (ModelFactory.find_animation_player(visual_root) if visual_root != null else null)
	_clip_cache.clear()
	if _accent_material != null:
		_base_color = _accent_material.albedo_color
	_dead = false
	_loco_clip = "idle"
	_loco_speed = 1.0
	_action_clip = ""
	_action_timer = 0.0
	_hit_cooldown = 0.0
	_flash_timer = 0.0

	if _anim_player != null:
		_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		_anim_player.active = true
		for raw in _anim_player.get_animation_list():
			var clip_name: String = String(raw)
			var low: String = clip_name.to_lower()
			_clip_cache[low] = clip_name
			var anim_res: Animation = _anim_player.get_animation(clip_name)
			if anim_res != null:
				if low in LOOP_CLIPS:
					anim_res.loop_mode = Animation.LOOP_LINEAR
				elif low in ONE_SHOT_CLIPS:
					anim_res.loop_mode = Animation.LOOP_NONE
		_play_loco(0.0)

func set_lod(dist: float, behind_camera: bool) -> void:
	if _anim_player != null:
		# Only pause skeletons far behind the camera; keep visible rigs silky smooth.
		_anim_player.active = not (behind_camera and dist > 18.0)

func _process(delta: float) -> void:
	if _hit_cooldown > 0.0:
		_hit_cooldown -= delta

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _accent_material != null:
			_accent_material.albedo_color = _base_color
			_accent_material.emission_energy_multiplier = 1.15 if _rallied else 0.30

	if _dead:
		return

	if _action_timer > 0.0:
		_action_timer -= delta
		if _action_timer <= 0.0:
			_action_clip = ""
			_play_loco(0.14)
	elif _anim_player != null and _anim_player.active:
		# Safety net: keep looping locomotion alive if anything interrupted playback.
		var resolved: String = _resolve_clip(_loco_clip)
		if resolved != "" and (not _anim_player.is_playing() or _anim_player.current_animation != resolved):
			_play_loco(0.14)

func set_locomotion(speed: float, grounded: bool, sprinting: bool, anim_speed_scale: float = 1.0) -> void:
	locomotion_updated.emit(speed, grounded, sprinting)
	if _dead:
		return
	var next_clip: String = "idle"
	if speed > 0.25:
		next_clip = "run" if sprinting else "walk"
	var clamped_scale: float = clampf(anim_speed_scale, 0.55, 2.0)
	var changed: bool = (next_clip != _loco_clip)
	_loco_clip = next_clip
	_loco_speed = clamped_scale
	if _action_timer <= 0.0:
		if changed:
			_play_loco(0.14)
		elif _anim_player != null and _anim_player.is_playing():
			_anim_player.speed_scale = _loco_speed

func trigger_fire(weapon_id: String) -> void:
	if not _dead:
		_play_action("fire", 0.18, 0.05)
	action_triggered.emit("fire:" + weapon_id)

func trigger_attack(duration_override: float = -1.0) -> void:
	if not _dead:
		var dur: float = duration_override if duration_override > 0.15 else 0.60
		_play_action("attack", dur, 0.08, true)
	action_triggered.emit("attack")

func trigger_hit(headshot: bool, force: bool = false) -> void:
	_flash_timer = 0.11
	if _accent_material != null:
		_accent_material.albedo_color = Color(1.0, 0.92, 0.72) if headshot else Color(1.0, 0.45, 0.45)
		_accent_material.emission_energy_multiplier = 1.8

	if not _dead:
		# Never interrupt an active attack swing, and throttle flinches under full-auto fire.
		var can_play_clip: bool = force or (_action_clip != "attack" and _hit_cooldown <= 0.0)
		if can_play_clip and _has_clip("hit"):
			_hit_cooldown = 0.35
			_play_action("hit", 0.22, 0.05, force)
		elif can_play_clip and _visual_root != null and _anim_player == null:
			var tw := create_tween()
			tw.tween_property(_visual_root, "scale", Vector3(1.08, 0.94, 1.08), 0.05)
			tw.tween_property(_visual_root, "scale", Vector3.ONE, 0.09)
	action_triggered.emit("headshot" if headshot else "hit")

func trigger_death() -> void:
	if _dead:
		return
	_dead = true
	_action_clip = ""
	_action_timer = 0.0
	if _anim_player != null:
		_anim_player.active = true
		var resolved: String = _resolve_clip("death")
		if resolved != "":
			_anim_player.play(resolved, 0.08, 1.0)
	elif _visual_root != null:
		var tw := create_tween()
		tw.tween_property(_visual_root, "scale", Vector3(1.1, 0.2, 1.1), 0.18)
	action_triggered.emit("death")

func cancel_action() -> void:
	if _action_timer > 0.0 or _action_clip != "":
		_action_timer = 0.0
		_action_clip = ""
		if not _dead:
			_play_loco(0.14)

func set_alive(alive: bool) -> void:
	if alive:
		if _anim_player != null:
			_anim_player.active = true
		if _dead:
			_dead = false
			_action_clip = ""
			_action_timer = 0.0
			_hit_cooldown = 0.0
			if _visual_root != null:
				_visual_root.scale = Vector3.ONE
			_loco_clip = "idle"
			_loco_speed = 1.0
			_play_loco(0.0)
	elif not _dead:
		trigger_death()

func pause_for_pool() -> void:
	_dead = false
	_loco_clip = "idle"
	_loco_speed = 1.0
	_action_clip = ""
	_action_timer = 0.0
	_hit_cooldown = 0.0
	_flash_timer = 0.0
	if _anim_player != null:
		_anim_player.active = false
		_anim_player.stop()

func set_rallied(active: bool) -> void:
	_rallied = active
	if _accent_material != null and _flash_timer <= 0.0:
		_accent_material.emission_energy_multiplier = 1.15 if active else 0.30

func _play_loco(blend: float) -> void:
	var resolved: String = _resolve_clip(_loco_clip)
	if resolved == "" or _anim_player == null:
		return
	_anim_player.speed_scale = _loco_speed
	if _anim_player.current_animation != resolved or not _anim_player.is_playing():
		_anim_player.play(resolved, blend)

func _play_action(clip_name: String, target_duration: float, blend: float, restart_same: bool = false) -> void:
	var resolved: String = _resolve_clip(clip_name)
	if resolved == "" or _anim_player == null:
		return
	var anim: Animation = _anim_player.get_animation(resolved)
	var clip_len: float = anim.length if (anim != null and anim.length > 0.05) else target_duration
	var play_speed: float = 1.0
	if target_duration > 0.05:
		play_speed = clampf(clip_len / target_duration, 0.75, 4.5)
	_action_clip = clip_name.to_lower()
	_action_timer = maxf(target_duration, 0.12)
	_anim_player.speed_scale = play_speed
	if restart_same and _anim_player.current_animation == resolved:
		_anim_player.seek(0.0, true)
		if not _anim_player.is_playing():
			_anim_player.play(resolved, 0.0)
	else:
		_anim_player.play(resolved, blend)

func _has_clip(clip_name: String) -> bool:
	return _resolve_clip(clip_name) != ""

func _resolve_clip(clip_name: String) -> String:
	return String(_clip_cache.get(clip_name.to_lower(), ""))
