class_name AnimationBridge
extends Node
## Unified animation adapter for both procedural rigs and imported .glb models.
## Plays embedded AnimationPlayer clips by name (idle, walk, run, attack, fire, hit, death)
## and cleanly falls back to material flash/squash feedback if no AnimationPlayer exists.

signal locomotion_updated(speed: float, grounded: bool, sprinting: bool)
signal action_triggered(action_name: String)

var _visual_root: Node3D = null
var _accent_material: StandardMaterial3D = null
var _anim_player: AnimationPlayer = null
var _base_color: Color = Color.WHITE
var _flash_timer: float = 0.0
var _rallied: bool = false
var _current_loco: String = ""
var _one_shot_timer: float = 0.0
var _dead: bool = false
var _clip_cache: Dictionary = {} # lowercase name -> exact animation name
var _anim_accum: float = 0.0
var _anim_interval: float = 0.0
var _is_behind: bool = false
var _dist: float = 0.0

func setup(visual_root: Node3D, accent_material: StandardMaterial3D = null, anim_player: AnimationPlayer = null) -> void:
	_visual_root = visual_root
	_accent_material = accent_material
	_anim_player = anim_player if anim_player != null else (ModelFactory.find_animation_player(visual_root) if visual_root != null else null)
	_clip_cache.clear()
	if _accent_material != null:
		_base_color = _accent_material.albedo_color
	_current_loco = ""
	_dead = false
	_one_shot_timer = 0.0
	_anim_accum = 0.0
	_anim_interval = 0.0
	_is_behind = false
	_dist = 0.0
	if _anim_player != null:
		_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for raw in _anim_player.get_animation_list():
			var name_s: String = String(raw)
			var low: String = name_s.to_lower()
			_clip_cache[low] = name_s
			var anim_res: Animation = _anim_player.get_animation(name_s)
			if anim_res != null:
				if low in ["idle", "walk", "run"]:
					anim_res.loop_mode = Animation.LOOP_LINEAR
				elif low in ["attack", "hit", "death", "fire"]:
					anim_res.loop_mode = Animation.LOOP_NONE
		_play_clip("idle")
		_current_loco = "idle"
		_anim_player.advance(0.0)

func set_lod(dist: float, behind_camera: bool) -> void:
	_dist = dist
	_is_behind = behind_camera
	if behind_camera and dist > 6.0:
		_anim_interval = 0.30
	elif dist <= 13.0:
		_anim_interval = 0.0
	elif dist <= 24.0:
		_anim_interval = 0.066 # ~15 fps
	else:
		_anim_interval = 0.16 # ~6 fps

func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _accent_material != null:
			_accent_material.albedo_color = _base_color
			_accent_material.emission_energy_multiplier = 1.15 if _rallied else 0.30
	if _one_shot_timer > 0.0:
		_one_shot_timer -= delta
		if _one_shot_timer <= 0.0 and not _dead and _current_loco != "":
			_play_clip(_current_loco)
	if _anim_player != null and _anim_player.is_playing():
		_anim_accum += delta
		var step: float = _anim_interval
		if _one_shot_timer > 0.0 and _dist <= 20.0:
			step = 0.0
		if step <= 0.001 or _anim_accum >= step:
			var adv: float = minf(_anim_accum, 0.35)
			_anim_accum = 0.0
			_anim_player.advance(adv)

func set_locomotion(speed: float, grounded: bool, sprinting: bool) -> void:
	locomotion_updated.emit(speed, grounded, sprinting)
	if _dead:
		return
	var next_clip: String = "idle"
	if speed > 0.25:
		next_clip = "run" if sprinting else "walk"
	if next_clip != _current_loco:
		_current_loco = next_clip
		if _one_shot_timer <= 0.0:
			_play_clip(next_clip)
	elif _one_shot_timer <= 0.0 and _anim_player != null and not _anim_player.is_playing():
		_play_clip(next_clip)

func trigger_fire(weapon_id: String) -> void:
	if not _dead:
		_play_one_shot("fire", 0.18)
	action_triggered.emit("fire:" + weapon_id)

func trigger_hit(headshot: bool) -> void:
	_flash_timer = 0.11
	if _accent_material != null:
		_accent_material.albedo_color = Color(1.0, 0.92, 0.72) if headshot else Color(1.0, 0.45, 0.45)
		_accent_material.emission_energy_multiplier = 1.8
	if _anim_player != null and not _dead and _has_clip("hit"):
		_play_one_shot("hit", 0.24, 0.24)
	elif _visual_root != null and not _dead:
		var tw := create_tween()
		tw.tween_property(_visual_root, "scale", Vector3(1.08, 0.94, 1.08), 0.05)
		tw.tween_property(_visual_root, "scale", Vector3.ONE, 0.09)
	action_triggered.emit("headshot" if headshot else "hit")

func trigger_attack(duration_override: float = -1.0) -> void:
	if not _dead:
		_play_one_shot("attack", 0.42, duration_override)
	action_triggered.emit("attack")

func trigger_death() -> void:
	if _dead:
		return
	_dead = true
	if _anim_player != null and _has_clip("death"):
		_play_clip("death")
		_anim_player.advance(0.0)
	elif _visual_root != null:
		var tw := create_tween()
		tw.tween_property(_visual_root, "scale", Vector3(1.1, 0.2, 1.1), 0.18)
	action_triggered.emit("death")

func set_alive(alive: bool) -> void:
	if alive and _dead:
		_dead = false
		_one_shot_timer = 0.0
		if _visual_root != null:
			_visual_root.scale = Vector3.ONE
		_current_loco = "idle"
		_play_clip("idle")
		if _anim_player != null:
			_anim_player.advance(0.0)
	elif not alive and not _dead:
		trigger_death()

func cancel_one_shot() -> void:
	if _one_shot_timer > 0.0:
		_one_shot_timer = 0.0
		if not _dead and _current_loco != "":
			_play_clip(_current_loco)

func pause_for_pool() -> void:
	_dead = false
	_current_loco = ""
	_one_shot_timer = 0.0
	_anim_accum = 0.0
	if _anim_player != null:
		_anim_player.stop()

func set_rallied(active: bool) -> void:
	_rallied = active
	if _accent_material != null and _flash_timer <= 0.0:
		_accent_material.emission_energy_multiplier = 1.15 if active else 0.30

func _play_one_shot(clip_name: String, fallback_dur: float, duration_override: float = -1.0) -> void:
	var resolved: String = _resolve_clip(clip_name)
	if resolved == "" or _anim_player == null:
		return
	_anim_player.stop()
	_anim_player.play(resolved)
	_anim_accum = 0.0
	_anim_player.advance(0.0)
	var anim: Animation = _anim_player.get_animation(resolved)
	if duration_override > 0.05:
		_one_shot_timer = duration_override
	else:
		_one_shot_timer = anim.length if anim != null and anim.length > 0.05 else fallback_dur

func _play_clip(clip_name: String) -> void:
	var resolved: String = _resolve_clip(clip_name)
	if resolved == "" or _anim_player == null:
		return
	if _anim_player.current_animation != resolved or not _anim_player.is_playing():
		_anim_player.play(resolved)
		_anim_accum = 0.0
		if not _is_behind or _dist <= 6.0:
			_anim_player.advance(0.0)

func _has_clip(clip_name: String) -> bool:
	return _resolve_clip(clip_name) != ""

func _resolve_clip(clip_name: String) -> String:
	return String(_clip_cache.get(clip_name.to_lower(), ""))
