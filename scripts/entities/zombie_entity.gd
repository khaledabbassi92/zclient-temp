extends Node3D
## Pooled infected entity using articulated procedural rigs (or drop-in .glb models
## from res://assets/models/zombies/<archetype>.glb) driven by ZServer-Engine snapshots.
## Hitbox Area3Ds explicitly disable input_ray_pickable and monitoring so
## nearby zombies can never intercept mouse events or cause picking stalls.

var entity_id: int = -1
var archetype_id: String = ""

static var _shared_rally_mat: StandardMaterial3D = null
static var _shared_rally_mesh: TorusMesh = null
static var _shape_cache: Dictionary = {}

const RUN_ENTER_SPEED: float = 2.0
const RUN_EXIT_SPEED: float = 1.6

var _visual_mount: Node3D
var _rig_node: Node3D = null
var _rally_ring: MeshInstance3D
var _hp_label: Label3D
var _body_mat: StandardMaterial3D = null
var _hitbox_body: Area3D
var _hitbox_head: Area3D
var _anim_bridge: AnimationBridge
var _initialized: bool = false
var _last_hp_int: int = -1
var _last_max_hp_int: int = -1
var _last_pos: Vector3 = Vector3.ZERO
var _last_attack_ms: int = -1
var _last_attack_seq: int = -1
var _last_ai_state: String = ""
var _last_snap_ms: int = 0
var _smooth_speed: float = 0.0
var _rallied: bool = false
var _is_running: bool = false

func _ready() -> void:
	_build_nodes()

func _build_nodes() -> void:
	_visual_mount = Node3D.new()
	_visual_mount.name = "VisualMount"
	add_child(_visual_mount)

	if _shared_rally_mesh == null:
		_shared_rally_mesh = TorusMesh.new()
		_shared_rally_mesh.inner_radius = 0.58
		_shared_rally_mesh.outer_radius = 0.72

	if _shared_rally_mat == null:
		_shared_rally_mat = StandardMaterial3D.new()
		_shared_rally_mat.albedo_color = Color(0.85, 0.14, 0.18)
		_shared_rally_mat.emission_enabled = true
		_shared_rally_mat.emission = Color(0.90, 0.16, 0.20)
		_shared_rally_mat.emission_energy_multiplier = 1.4

	_rally_ring = MeshInstance3D.new()
	_rally_ring.mesh = _shared_rally_mesh
	_rally_ring.position = Vector3(0, 0.08, 0)
	_rally_ring.visible = false
	_rally_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rally_ring.material_override = _shared_rally_mat
	add_child(_rally_ring)

	# input_ray_pickable=false & monitoring=false keeps hit raycasts fast and mouse-safe.
	# Layer 2 isolates hitboxes from LocalPlayer move_and_slide (layer 1).
	_hitbox_body = Area3D.new()
	_hitbox_body.name = "HitboxBody"
	_hitbox_body.collision_layer = 2
	_hitbox_body.collision_mask = 0
	_hitbox_body.input_ray_pickable = false
	_hitbox_body.monitoring = false
	_hitbox_body.monitorable = true
	_hitbox_body.set_meta("hit_zone", "body")
	add_child(_hitbox_body)

	_hitbox_head = Area3D.new()
	_hitbox_head.name = "HitboxHead"
	_hitbox_head.collision_layer = 2
	_hitbox_head.collision_mask = 0
	_hitbox_head.input_ray_pickable = false
	_hitbox_head.monitoring = false
	_hitbox_head.monitorable = true
	_hitbox_head.set_meta("hit_zone", "head")
	add_child(_hitbox_head)

	_hp_label = Label3D.new()
	_hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_label.font_size = 24
	_hp_label.outline_size = 2
	_hp_label.pixel_size = 0.0045
	_hp_label.shaded = false
	_hp_label.double_sided = false
	add_child(_hp_label)

	_anim_bridge = AnimationBridge.new()
	_anim_bridge.name = "AnimationBridge"
	add_child(_anim_bridge)

func _configure_archetype(aid: String) -> void:
	archetype_id = aid
	var spec: Dictionary = ZServerCatalog.get_archetype_visual(aid)
	var h: float = float(spec.get("height", 1.8))
	var r: float = float(spec.get("radius", 0.42))

	if _rig_node != null and is_instance_valid(_rig_node):
		_rig_node.queue_free()
		_rig_node = null

	var built: Dictionary = ModelFactory.build_zombie_rig(aid)
	_rig_node = built["root"] as Node3D
	_body_mat = built["body_mat"] as StandardMaterial3D
	_visual_mount.add_child(_rig_node)
	_anim_bridge.setup(_rig_node, _body_mat, built["anim_player"] as AnimationPlayer)

	var cached: Dictionary = _get_or_create_shapes(aid, h, r)
	var body_h: float = float(cached["body_h"])
	var head_y: float = float(cached["head_y"])

	_hp_label.position = Vector3(0, h + 0.34, 0)
	_rally_ring.scale = Vector3(r * 2.2, 1.0, r * 2.2)

	var bcol: CollisionShape3D
	if _hitbox_body.get_child_count() > 0 and _hitbox_body.get_child(0) is CollisionShape3D:
		bcol = _hitbox_body.get_child(0) as CollisionShape3D
	else:
		bcol = CollisionShape3D.new()
		_hitbox_body.add_child(bcol)
	bcol.shape = cached["body_shape"]
	bcol.position = Vector3(0, body_h * 0.5, 0)

	var hcol: CollisionShape3D
	if _hitbox_head.get_child_count() > 0 and _hitbox_head.get_child(0) is CollisionShape3D:
		hcol = _hitbox_head.get_child(0) as CollisionShape3D
	else:
		hcol = CollisionShape3D.new()
		_hitbox_head.add_child(hcol)
	hcol.shape = cached["head_shape"]
	hcol.position = Vector3(0, head_y, 0)

static func _get_or_create_shapes(aid: String, h: float, r: float) -> Dictionary:
	if _shape_cache.has(aid):
		return _shape_cache[aid]
	var body_h: float = maxf(0.8, h * 0.78)
	var head_r: float = clampf(r * 0.56, 0.22, 0.42)
	var head_y: float = body_h + head_r * 0.72

	var bshape := CapsuleShape3D.new()
	bshape.radius = r * 1.05
	bshape.height = body_h

	var hshape := SphereShape3D.new()
	hshape.radius = head_r * 1.2

	var entry: Dictionary = {
		"body_h": body_h,
		"head_y": head_y,
		"body_shape": bshape,
		"head_shape": hshape,
	}
	_shape_cache[aid] = entry
	return entry

func apply_snapshot(z: Dictionary, blend_factor: float) -> void:
	entity_id = int(z.get("entity_id", -1))
	_hitbox_body.set_meta("entity_id", entity_id)
	_hitbox_head.set_meta("entity_id", entity_id)

	var aid: String = String(z.get("archetype_id", "DRONE"))
	if aid != archetype_id:
		_configure_archetype(aid)

	var has_facing_dir: bool = z.get("facing_dir") is Dictionary
	var now_ms: int = Time.get_ticks_msec()
	var pos_dict: Variant = z.get("position", {})
	if pos_dict is Dictionary:
		var target := Vector3(float(pos_dict.get("x", 0.0)), float(pos_dict.get("y", 0.0)), float(pos_dict.get("z", 0.0)))
		if not _initialized:
			global_position = target
			_last_pos = target
			_last_snap_ms = now_ms
			_initialized = true
		else:
			var dt: float = maxf(0.016, float(now_ms - _last_snap_ms) / 1000.0)
			var delta_pos: Vector3 = target - _last_pos
			var horiz := Vector3(delta_pos.x, 0.0, delta_pos.z)
			var inst_speed: float = horiz.length() / dt
			_smooth_speed = lerpf(_smooth_speed, inst_speed, 0.35)
			if not has_facing_dir and horiz.length_squared() > 0.0004 and _visual_mount != null:
				var target_yaw: float = atan2(-horiz.x, -horiz.z)
				_visual_mount.rotation.y = lerp_angle(_visual_mount.rotation.y, target_yaw, 0.32)
			_last_pos = target
			_last_snap_ms = now_ms
			if blend_factor <= 0.001:
				global_position = target
			else:
				global_position = global_position.lerp(target, clampf(blend_factor, 0.0, 1.0))

	if has_facing_dir and _visual_mount != null:
		var fd: Dictionary = z["facing_dir"]
		var fx: float = float(fd.get("x", 0.0))
		var fz: float = float(fd.get("z", 0.0))
		if (fx * fx + fz * fz) > 0.0004:
			var face_yaw: float = atan2(-fx, -fz)
			_visual_mount.rotation.y = lerp_angle(_visual_mount.rotation.y, face_yaw, 0.35)

	var rallied: bool = bool(z.get("rallied", false))
	_rallied = rallied

	var has_ai_state: bool = z.has("ai_state")
	var ai_state: String = String(z.get("ai_state", "")).to_lower()
	var is_moving: bool = bool(z.get("is_moving", _smooth_speed > 0.25))

	# Trigger attack clip from monotonic attack_seq (b322506) or fallback last_attack_ms
	var atk_dur_override: float = -1.0
	if z.has("attack_started_ms") and z.has("attack_anim_until_ms"):
		var started_ms: int = int(z.get("attack_started_ms", 0))
		var until_ms: int = int(z.get("attack_anim_until_ms", 0))
		if until_ms > started_ms:
			atk_dur_override = clampf(float(until_ms - started_ms) / 1000.0, 0.25, 1.2)

	if z.has("attack_seq"):
		var atk_seq: int = int(z.get("attack_seq", 0))
		if _last_attack_seq >= 0 and atk_seq != _last_attack_seq:
			_anim_bridge.trigger_attack(atk_dur_override)
		elif _last_attack_seq < 0 and ai_state == "attack":
			_anim_bridge.trigger_attack(atk_dur_override)
		_last_attack_seq = atk_seq
	else:
		var atk_ms: int = int(z.get("last_attack_ms", 0))
		if _last_attack_ms >= 0 and atk_ms > _last_attack_ms:
			_anim_bridge.trigger_attack(atk_dur_override)
		_last_attack_ms = atk_ms

	if has_ai_state:
		match ai_state:
			"attack":
				_is_running = false
				_smooth_speed = 0.0
				_anim_bridge.set_locomotion(0.0, true, false)
			"hit":
				_is_running = false
				_smooth_speed = 0.0
				_anim_bridge.set_locomotion(0.0, true, false)
				if _last_ai_state != "hit":
					_anim_bridge.trigger_hit(false)
			"move":
				if _last_ai_state == "attack" or _last_ai_state == "hit":
					_anim_bridge.cancel_one_shot()
				if _is_running:
					if _smooth_speed < RUN_EXIT_SPEED and not rallied:
						_is_running = false
				elif _smooth_speed >= RUN_ENTER_SPEED or rallied:
					_is_running = true
				_anim_bridge.set_locomotion(maxf(_smooth_speed, 0.5), true, _is_running)
			_:
				if is_moving and _smooth_speed > 0.25:
					_anim_bridge.set_locomotion(_smooth_speed, true, _is_running)
				else:
					_is_running = false
					_smooth_speed = 0.0
					_anim_bridge.set_locomotion(0.0, true, false)
		_last_ai_state = ai_state
	else:
		if _is_running:
			if _smooth_speed < RUN_EXIT_SPEED and not (rallied and _smooth_speed > 0.35):
				_is_running = false
		elif _smooth_speed >= RUN_ENTER_SPEED or (rallied and _smooth_speed > 0.35):
			_is_running = true
		_anim_bridge.set_locomotion(_smooth_speed, true, _is_running)

	var hp: float = float(z.get("hp", 0.0))
	var max_hp: float = maxf(1.0, float(z.get("max_hp", 1.0)))
	var hp_i: int = int(ceil(hp))
	var max_i: int = int(round(max_hp))

	_rally_ring.visible = rallied
	_anim_bridge.set_rallied(rallied)
	if hp_i != _last_hp_int or max_i != _last_max_hp_int:
		_last_hp_int = hp_i
		_last_max_hp_int = max_i
		_hp_label.text = "%d/%d" % [hp_i, max_i]
		_hp_label.modulate = Color(0.95, 0.24, 0.24) if hp < max_hp * 0.4 else Color(0.86, 0.84, 0.82)

func set_render_lod(dist: float, behind_camera: bool) -> void:
	if _hp_label != null:
		_hp_label.visible = (dist <= 22.0 and not behind_camera)
	if _rally_ring != null:
		_rally_ring.visible = (_rallied and dist <= 28.0)
	if _anim_bridge != null:
		_anim_bridge.set_lod(dist, behind_camera)

func reset_for_pool() -> void:
	entity_id = -1
	_initialized = false
	_last_hp_int = -1
	_last_max_hp_int = -1
	_last_attack_ms = -1
	_last_attack_seq = -1
	_last_ai_state = ""
	_last_snap_ms = 0
	_smooth_speed = 0.0
	_rallied = false
	_is_running = false
	if _hitbox_body != null:
		_hitbox_body.monitorable = false
		_hitbox_body.set_meta("entity_id", -1)
	if _hitbox_head != null:
		_hitbox_head.monitorable = false
		_hitbox_head.set_meta("entity_id", -1)
	if _rally_ring != null:
		_rally_ring.visible = false
	if _hp_label != null:
		_hp_label.visible = false
	if _anim_bridge != null:
		_anim_bridge.pause_for_pool()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED

func activate_from_pool(zid: int) -> void:
	name = "Zombie_%d" % zid
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	if _hitbox_body != null:
		_hitbox_body.monitorable = true
	if _hitbox_head != null:
		_hitbox_head.monitorable = true
	if _anim_bridge != null:
		_anim_bridge.set_alive(true)

func trigger_hit_feedback(headshot: bool, killed: bool) -> void:
	if killed:
		_anim_bridge.trigger_death()
	else:
		_anim_bridge.trigger_hit(headshot)
