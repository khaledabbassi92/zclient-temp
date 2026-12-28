extends Node3D
## Pooled remote operator using an articulated procedural rig (or drop-in
## res://assets/models/player/operator.glb) driven by ZServer-Engine snapshots.

var _target_pos: Vector3 = Vector3.ZERO
var _target_aim: Vector3 = Vector3.FORWARD
var _initialized: bool = false
var _last_pos: Vector3 = Vector3.ZERO
var _last_snap_ms: int = 0
var _smooth_speed: float = 0.0
var _last_fire_ms: int = -1

var _visual_mount: Node3D
var _body_mat: StandardMaterial3D = null
var _name_label: Label3D
var _anim_bridge: AnimationBridge

func _ready() -> void:
	_build_operator()

func _build_operator() -> void:
	_visual_mount = Node3D.new()
	_visual_mount.name = "VisualMount"
	add_child(_visual_mount)

	var built: Dictionary = ModelFactory.build_operator_rig()
	var rig: Node3D = built["root"] as Node3D
	_body_mat = built["body_mat"] as StandardMaterial3D
	_visual_mount.add_child(rig)

	_name_label = Label3D.new()
	_name_label.position = Vector3(0, 2.15, 0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 34
	_name_label.outline_size = 8
	_name_label.modulate = Color(0.92, 0.95, 1.0)
	add_child(_name_label)

	_anim_bridge = AnimationBridge.new()
	_anim_bridge.name = "AnimationBridge"
	add_child(_anim_bridge)
	_anim_bridge.setup(rig, _body_mat, built["anim_player"] as AnimationPlayer)

func apply_snapshot(p: Dictionary, blend_factor: float) -> void:
	var now_ms: int = Time.get_ticks_msec()
	var pos_dict: Variant = p.get("position", {})
	if pos_dict is Dictionary:
		_target_pos = Vector3(float(pos_dict.get("x", 0.0)), float(pos_dict.get("y", 0.0)), float(pos_dict.get("z", 0.0)))
	var aim_dict: Variant = p.get("aim_dir", {})
	if aim_dict is Dictionary:
		_target_aim = Vector3(float(aim_dict.get("x", 0.0)), 0.0, float(aim_dict.get("z", -1.0))).normalized()

	var uname: String = String(p.get("username", "operator"))
	var hp: int = int(round(float(p.get("hp", 100.0))))
	var alive: bool = bool(p.get("alive", true))
	_name_label.text = "%s  %dHP" % [uname, hp] if alive else "%s  DOWN" % uname
	if _body_mat != null:
		_body_mat.albedo_color = Color(0.20, 0.56, 0.78) if alive else Color(0.32, 0.34, 0.38)

	if not _initialized:
		global_position = _target_pos
		_last_pos = _target_pos
		_last_snap_ms = now_ms
		_initialized = true
	else:
		var dt: float = maxf(0.016, float(now_ms - _last_snap_ms) / 1000.0)
		var horiz := Vector3(_target_pos.x - _last_pos.x, 0.0, _target_pos.z - _last_pos.z)
		_smooth_speed = lerpf(_smooth_speed, horiz.length() / dt, 0.35)
		_last_pos = _target_pos
		_last_snap_ms = now_ms
		if blend_factor <= 0.001:
			global_position = _target_pos
		else:
			global_position = global_position.lerp(_target_pos, clampf(blend_factor, 0.0, 1.0))

	if is_inside_tree() and _target_aim.length_squared() > 0.01:
		look_at(global_position + _target_aim, Vector3.UP)

	_anim_bridge.set_alive(alive)
	_anim_bridge.set_locomotion(_smooth_speed, true, _smooth_speed > 6.2)

	var fire_ms: int = int(p.get("last_fire_ms", 0))
	if _last_fire_ms >= 0 and fire_ms > _last_fire_ms and alive:
		_anim_bridge.trigger_fire(String(p.get("equipped_weapon", "MK18_CARBINE")))
	_last_fire_ms = fire_ms
