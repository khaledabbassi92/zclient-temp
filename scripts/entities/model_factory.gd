class_name ModelFactory
extends RefCounted
## Procedural multi-part 3D rigs, weapons, props, and AnimationPlayer clips.
## Also checks res://assets/models/... first so dropping in real .glb files from
## Blender/Mixamo/Sketchfab overrides these placeholders with zero code changes.

static var _glb_cache: Dictionary = {} # res_path -> PackedScene or null
static var _zombie_lib_cache: Dictionary = {} # key -> AnimationLibrary
static var _optimized_mats: Dictionary = {} # material instance_id -> true

static func try_load_glb(res_path: String) -> Node3D:
	var packed: PackedScene = null
	if _glb_cache.has(res_path):
		packed = _glb_cache[res_path] as PackedScene
	else:
		if ResourceLoader.exists(res_path):
			var res: Resource = load(res_path)
			if res is PackedScene:
				packed = res as PackedScene
		_glb_cache[res_path] = packed
	if packed == null:
		return null
	var inst: Node = packed.instantiate()
	if inst is Node3D:
		return inst as Node3D
	if inst != null:
		inst.queue_free()
	return null

static func _optimize_entity_glb(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m: Mesh = mi.mesh
		if m != null:
			for si in range(m.get_surface_count()):
				var mat: Material = mi.get_surface_override_material(si)
				if mat == null:
					mat = m.surface_get_material(si)
				if mat is BaseMaterial3D:
					var mid: int = mat.get_instance_id()
					if not _optimized_mats.has(mid):
						_optimized_mats[mid] = true
						(mat as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_BACK
	for ch in node.get_children():
		_optimize_entity_glb(ch)

static func find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var found: AnimationPlayer = find_animation_player(ch)
		if found != null:
			return found
	return null

# --- First-Person Weapon Viewmodels ---

static func build_weapon_viewmodel(weapon_id: String) -> Dictionary:
	var glb_path: String = "res://assets/models/weapons/%s.glb" % weapon_id.to_lower()
	var custom: Node3D = try_load_glb(glb_path)
	if custom != null:
		return {
			"root": custom,
			"anim_player": find_animation_player(custom),
			"slide": null,
			"muzzle_local": Vector3(0.0, 0.04, -0.52),
			"is_custom": true,
		}

	var root := Node3D.new()
	root.name = "Weapon_" + weapon_id
	var gun_dark := _make_mat(Color(0.08, 0.085, 0.095), 0.65, 0.40)
	var gun_mid := _make_mat(Color(0.16, 0.165, 0.18), 0.55, 0.46)
	var gun_polymer := _make_mat(Color(0.055, 0.052, 0.056), 0.10, 0.78)
	var gun_steel := _make_mat(Color(0.32, 0.33, 0.36), 0.85, 0.30)
	var red_optic := _make_emissive_mat(Color(0.95, 0.14, 0.16), Color(1.0, 0.18, 0.16), 2.2)
	var slide_node: Node3D = null
	var muzzle_local := Vector3(0.0, 0.03, -0.45)

	match weapon_id:
		"M9_SIDEARM":
			_add_box(root, Vector3(0.0, -0.055, 0.06), Vector3(0.036, 0.115, 0.052), gun_polymer, Vector3(-0.22, 0, 0))
			_add_box(root, Vector3(0.0, -0.008, -0.025), Vector3(0.038, 0.034, 0.19), gun_dark)
			_add_box(root, Vector3(0.0, -0.032, -0.015), Vector3(0.016, 0.026, 0.075), gun_polymer)
			slide_node = Node3D.new()
			slide_node.name = "Slide"
			root.add_child(slide_node)
			_add_box(slide_node, Vector3(0.0, 0.022, -0.025), Vector3(0.042, 0.038, 0.21), gun_steel)
			_add_box(slide_node, Vector3(0.0, 0.046, 0.065), Vector3(0.022, 0.010, 0.014), gun_dark)
			_add_box(slide_node, Vector3(0.0, 0.046, -0.115), Vector3(0.008, 0.012, 0.012), red_optic)
			_add_box(root, Vector3(0.0, -0.022, -0.135), Vector3(0.018, 0.018, 0.05), red_optic)
			muzzle_local = Vector3(0.0, 0.022, -0.22)
		"M24_MARKSMAN":
			_add_box(root, Vector3(0.0, -0.035, 0.18), Vector3(0.048, 0.085, 0.30), gun_polymer, Vector3(-0.08, 0, 0))
			_add_box(root, Vector3(0.0, -0.018, -0.10), Vector3(0.052, 0.064, 0.36), gun_mid)
			_add_box(root, Vector3(0.0, 0.018, -0.44), Vector3(0.022, 0.022, 0.50), gun_dark)
			_add_box(root, Vector3(0.0, -0.065, -0.08), Vector3(0.034, 0.095, 0.085), gun_polymer)
			# Bolt handle
			_add_box(root, Vector3(0.036, 0.016, 0.01), Vector3(0.036, 0.012, 0.012), gun_steel)
			# Telescopic scope
			_add_box(root, Vector3(0.0, 0.042, -0.08), Vector3(0.022, 0.028, 0.022), gun_dark)
			_add_box(root, Vector3(0.0, 0.042, -0.22), Vector3(0.022, 0.028, 0.022), gun_dark)
			_add_cyl(root, Vector3(0.0, 0.068, -0.16), 0.024, 0.28, gun_dark, Vector3(PI * 0.5, 0, 0))
			_add_cyl(root, Vector3(0.0, 0.068, -0.30), 0.030, 0.05, gun_steel, Vector3(PI * 0.5, 0, 0))
			_add_box(root, Vector3(0.0, 0.068, -0.326), Vector3(0.016, 0.016, 0.008), red_optic)
			muzzle_local = Vector3(0.0, 0.018, -0.74)
		"FRAG_LAUNCHER":
			_add_box(root, Vector3(0.0, -0.035, 0.16), Vector3(0.056, 0.095, 0.24), gun_polymer)
			_add_box(root, Vector3(0.0, -0.075, 0.04), Vector3(0.040, 0.11, 0.056), gun_polymer, Vector3(-0.22, 0, 0))
			# Rotating grenade drum
			_add_cyl(root, Vector3(0.0, 0.0, -0.08), 0.068, 0.16, gun_mid, Vector3(PI * 0.5, 0, 0))
			_add_cyl(root, Vector3(0.0, 0.012, -0.29), 0.036, 0.28, gun_dark, Vector3(PI * 0.5, 0, 0))
			_add_cyl(root, Vector3(0.0, 0.012, -0.43), 0.042, 0.04, gun_steel, Vector3(PI * 0.5, 0, 0))
			_add_box(root, Vector3(0.0, -0.062, -0.24), Vector3(0.032, 0.085, 0.038), gun_polymer)
			_add_box(root, Vector3(0.0, 0.074, -0.06), Vector3(0.034, 0.022, 0.08), red_optic)
			muzzle_local = Vector3(0.0, 0.012, -0.50)
		"COMBAT_KNIFE":
			var hilt := _make_mat(Color(0.10, 0.07, 0.07), 0.15, 0.85)
			var blade_mat := _make_mat(Color(0.46, 0.48, 0.52), 0.92, 0.24)
			_add_box(root, Vector3(0.0, -0.02, 0.08), Vector3(0.028, 0.038, 0.15), hilt, Vector3(0.35, 0, 0))
			_add_box(root, Vector3(0.0, 0.018, 0.015), Vector3(0.036, 0.095, 0.018), gun_dark, Vector3(0.35, 0, 0))
			_add_box(root, Vector3(0.0, 0.075, -0.10), Vector3(0.010, 0.044, 0.26), blade_mat, Vector3(0.35, 0, 0))
			_add_box(root, Vector3(0.0, 0.056, -0.10), Vector3(0.012, 0.008, 0.24), red_optic, Vector3(0.35, 0, 0))
			muzzle_local = Vector3(0.0, 0.06, -0.25)
		_: # MK18_CARBINE
			_add_box(root, Vector3(0.0, -0.022, 0.19), Vector3(0.044, 0.092, 0.20), gun_polymer)
			_add_box(root, Vector3(0.0, -0.075, 0.05), Vector3(0.036, 0.105, 0.048), gun_polymer, Vector3(-0.24, 0, 0))
			_add_box(root, Vector3(0.0, -0.004, -0.02), Vector3(0.054, 0.068, 0.24), gun_mid)
			_add_box(root, Vector3(0.0, -0.078, -0.07), Vector3(0.034, 0.125, 0.068), gun_dark, Vector3(0.14, 0, 0))
			_add_box(root, Vector3(0.0, 0.004, -0.24), Vector3(0.046, 0.052, 0.22), gun_dark)
			_add_cyl(root, Vector3(0.0, 0.006, -0.42), 0.018, 0.20, gun_steel, Vector3(PI * 0.5, 0, 0))
			# Holosight
			_add_box(root, Vector3(0.0, 0.048, -0.02), Vector3(0.042, 0.038, 0.068), gun_dark)
			_add_box(root, Vector3(0.0, 0.054, -0.022), Vector3(0.012, 0.012, 0.006), red_optic)
			# Foregrip
			_add_box(root, Vector3(0.0, -0.054, -0.24), Vector3(0.028, 0.072, 0.032), gun_polymer)
			muzzle_local = Vector3(0.0, 0.006, -0.56)

	return {
		"root": root,
		"anim_player": null,
		"slide": slide_node,
		"muzzle_local": muzzle_local,
		"is_custom": false,
	}

# --- Articulated Zombie Rigs + AnimationPlayer ---

static func build_zombie_rig(archetype_id: String) -> Dictionary:
	var aid_l: String = archetype_id.to_lower()
	var custom: Node3D = try_load_glb("res://assets/models/zombies/%s_v2.glb" % aid_l)
	if custom == null:
		custom = try_load_glb("res://assets/models/zombies/%s_rigged.glb" % aid_l)
	if custom == null:
		custom = try_load_glb("res://assets/models/zombies/%s.glb" % aid_l)
	if custom != null:
		_optimize_entity_glb(custom)
		return {
			"root": custom,
			"anim_player": find_animation_player(custom),
			"body_mat": null,
			"is_custom": true,
		}

	var spec: Dictionary = ZServerCatalog.get_archetype_visual(archetype_id)
	var total_h: float = float(spec.get("height", 1.80))
	var base_r: float = float(spec.get("radius", 0.42))
	var accent: Color = spec.get("color", Color(0.75, 0.18, 0.18))
	var s: float = clampf(total_h / 1.80, 0.82, 1.65)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = accent.darkened(0.56)
	body_mat.roughness = 0.78
	body_mat.emission_enabled = true
	body_mat.emission = accent.darkened(0.28)
	body_mat.emission_energy_multiplier = 0.30

	var dark_mat := _make_mat(Color(0.09, 0.08, 0.085), 0.15, 0.86)
	var head_mat := _make_mat(Color(0.68, 0.62, 0.58).lerp(accent, 0.18), 0.08, 0.72)
	var eye_mat := _make_emissive_mat(accent.lightened(0.35), accent.lightened(0.25), 2.2)

	var root := Node3D.new()
	root.name = "Rig_" + archetype_id

	var hips := Node3D.new()
	hips.name = "Hips"
	hips.position = Vector3(0.0, 0.90 * s, 0.0)
	root.add_child(hips)

	var w_scale: float = clampf(base_r / 0.42, 0.85, 1.48)
	# Legs
	var leg_l := Node3D.new()
	leg_l.name = "LegL"
	leg_l.position = Vector3(-0.14 * w_scale, 0.0, 0.0)
	hips.add_child(leg_l)
	_add_box(leg_l, Vector3(0.0, -0.44 * s, 0.0), Vector3(0.16 * w_scale, 0.86 * s, 0.17 * w_scale), dark_mat)

	var leg_r := Node3D.new()
	leg_r.name = "LegR"
	leg_r.position = Vector3(0.14 * w_scale, 0.0, 0.0)
	hips.add_child(leg_r)
	_add_box(leg_r, Vector3(0.0, -0.44 * s, 0.0), Vector3(0.16 * w_scale, 0.86 * s, 0.17 * w_scale), dark_mat)

	# Torso
	var torso := Node3D.new()
	torso.name = "Torso"
	torso.position = Vector3(0.0, 0.04 * s, 0.0)
	hips.add_child(torso)
	_add_box(torso, Vector3(0.0, 0.28 * s, 0.0), Vector3(0.46 * w_scale, 0.56 * s, 0.27 * w_scale), body_mat)

	# Archetype silhouette props
	if archetype_id == "BULWARK":
		var armor := _make_mat(Color(0.22, 0.14, 0.14), 0.65, 0.42)
		_add_box(torso, Vector3(0.0, 0.34 * s, -0.16 * w_scale), Vector3(0.54 * w_scale, 0.38 * s, 0.10 * w_scale), armor)
		_add_box(torso, Vector3(-0.34 * w_scale, 0.48 * s, 0.0), Vector3(0.20 * w_scale, 0.20 * s, 0.28 * w_scale), armor)
		_add_box(torso, Vector3(0.34 * w_scale, 0.48 * s, 0.0), Vector3(0.20 * w_scale, 0.20 * s, 0.28 * w_scale), armor)
	elif archetype_id == "BILE_CASTER":
		var sac := _make_emissive_mat(Color(0.08, 0.72, 0.46), Color(0.08, 0.90, 0.52), 1.65)
		_add_sphere(torso, Vector3(-0.18 * w_scale, 0.42 * s, 0.18 * w_scale), 0.16 * s, sac)
		_add_sphere(torso, Vector3(0.16 * w_scale, 0.30 * s, 0.20 * w_scale), 0.14 * s, sac)
	elif archetype_id == "SYNAPSE_NODE":
		var halo := _make_emissive_mat(Color(0.68, 0.32, 0.98), Color(0.72, 0.36, 1.0), 2.0)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.28 * s
		tm.outer_radius = 0.33 * s
		ring.mesh = tm
		ring.position = Vector3(0.0, 0.78 * s, 0.08 * s)
		ring.rotation = Vector3(PI * 0.42, 0.0, 0.0)
		ring.material_override = halo
		torso.add_child(ring)
	elif archetype_id == "APEX_STRAIN":
		var spike := _make_emissive_mat(Color(0.85, 0.12, 0.14), Color(0.96, 0.16, 0.18), 1.35)
		for zoff in [-0.08, 0.06, 0.18]:
			_add_box(torso, Vector3(-0.12 * w_scale, 0.54 * s, zoff * s), Vector3(0.08 * s, 0.24 * s, 0.08 * s), spike, Vector3(-0.35, 0, 0.15))
			_add_box(torso, Vector3(0.12 * w_scale, 0.54 * s, zoff * s), Vector3(0.08 * s, 0.24 * s, 0.08 * s), spike, Vector3(-0.35, 0, -0.15))

	# Head + glowing eyes
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 0.62 * s, -0.04 * s)
	torso.add_child(head)
	_add_sphere(head, Vector3(0.0, 0.14 * s, 0.0), 0.18 * clampf(w_scale, 0.9, 1.25), head_mat)
	_add_box(head, Vector3(-0.06 * s, 0.16 * s, -0.15 * w_scale), Vector3(0.048 * s, 0.032 * s, 0.03 * s), eye_mat)
	_add_box(head, Vector3(0.06 * s, 0.16 * s, -0.15 * w_scale), Vector3(0.048 * s, 0.032 * s, 0.03 * s), eye_mat)

	# Arms
	var arm_len: float = 0.72 * s if archetype_id == "STALKER" else 0.62 * s
	var arm_l := Node3D.new()
	arm_l.name = "ArmL"
	arm_l.position = Vector3(-0.31 * w_scale, 0.48 * s, 0.0)
	torso.add_child(arm_l)
	_add_box(arm_l, Vector3(0.0, -arm_len * 0.48, -0.08 * s), Vector3(0.13 * w_scale, arm_len, 0.13 * w_scale), body_mat)

	var arm_r := Node3D.new()
	arm_r.name = "ArmR"
	arm_r.position = Vector3(0.31 * w_scale, 0.48 * s, 0.0)
	torso.add_child(arm_r)
	_add_box(arm_r, Vector3(0.0, -arm_len * 0.48, -0.08 * s), Vector3(0.13 * w_scale, arm_len, 0.13 * w_scale), body_mat)

	var ap := _build_zombie_animations(hips.position.y, archetype_id == "STALKER")
	root.add_child(ap)
	ap.root_node = NodePath("..")

	return {
		"root": root,
		"anim_player": ap,
		"body_mat": body_mat,
		"is_custom": false,
	}

# --- Articulated Remote Operator Rig + AnimationPlayer ---

static func build_operator_rig() -> Dictionary:
	var custom: Node3D = try_load_glb("res://assets/models/player/operator.glb")
	if custom != null:
		return {
			"root": custom,
			"anim_player": find_animation_player(custom),
			"body_mat": null,
			"is_custom": true,
		}

	var root := Node3D.new()
	root.name = "Rig_Operator"

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.20, 0.56, 0.78)
	body_mat.roughness = 0.52
	body_mat.emission_enabled = true
	body_mat.emission = Color(0.10, 0.36, 0.54)
	body_mat.emission_energy_multiplier = 0.24

	var armor_mat := _make_mat(Color(0.08, 0.09, 0.11), 0.48, 0.52)
	var visor_mat := _make_emissive_mat(Color(0.75, 0.94, 1.0), Color(0.45, 0.85, 1.0), 1.6)
	var gun_mat := _make_mat(Color(0.07, 0.075, 0.085), 0.65, 0.38)

	var hips := Node3D.new()
	hips.name = "Hips"
	hips.position = Vector3(0.0, 0.90, 0.0)
	root.add_child(hips)

	var leg_l := Node3D.new()
	leg_l.name = "LegL"
	leg_l.position = Vector3(-0.14, 0.0, 0.0)
	hips.add_child(leg_l)
	_add_box(leg_l, Vector3(0.0, -0.44, 0.0), Vector3(0.16, 0.86, 0.17), armor_mat)

	var leg_r := Node3D.new()
	leg_r.name = "LegR"
	leg_r.position = Vector3(0.14, 0.0, 0.0)
	hips.add_child(leg_r)
	_add_box(leg_r, Vector3(0.0, -0.44, 0.0), Vector3(0.16, 0.86, 0.17), armor_mat)

	var torso := Node3D.new()
	torso.name = "Torso"
	torso.position = Vector3(0.0, 0.04, 0.0)
	hips.add_child(torso)
	_add_box(torso, Vector3(0.0, 0.28, 0.0), Vector3(0.46, 0.56, 0.28), body_mat)
	_add_box(torso, Vector3(0.0, 0.30, -0.15), Vector3(0.38, 0.34, 0.08), armor_mat)
	_add_box(torso, Vector3(0.0, 0.32, 0.20), Vector3(0.32, 0.38, 0.16), armor_mat) # backpack

	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 0.62, 0.0)
	torso.add_child(head)
	_add_sphere(head, Vector3(0.0, 0.14, 0.0), 0.19, armor_mat)
	_add_box(head, Vector3(0.0, 0.14, -0.16), Vector3(0.26, 0.09, 0.08), visor_mat)

	var arm_l := Node3D.new()
	arm_l.name = "ArmL"
	arm_l.position = Vector3(-0.30, 0.44, -0.06)
	torso.add_child(arm_l)
	_add_box(arm_l, Vector3(0.08, -0.08, -0.22), Vector3(0.12, 0.12, 0.48), body_mat)

	var arm_r := Node3D.new()
	arm_r.name = "ArmR"
	arm_r.position = Vector3(0.30, 0.44, -0.06)
	torso.add_child(arm_r)
	_add_box(arm_r, Vector3(-0.04, -0.08, -0.22), Vector3(0.12, 0.12, 0.48), body_mat)
	# Held carbine prop
	_add_box(arm_r, Vector3(-0.08, -0.06, -0.44), Vector3(0.06, 0.09, 0.56), gun_mat)

	var ap := _build_operator_animations()
	root.add_child(ap)
	ap.root_node = NodePath("..")

	return {
		"root": root,
		"anim_player": ap,
		"body_mat": body_mat,
		"is_custom": false,
	}

# --- Procedural Animation Builders ---

static func _build_zombie_animations(hips_y: float, crouched: bool) -> AnimationPlayer:
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	var cache_key: String = "%.3f|%s" % [hips_y, str(crouched)]
	if _zombie_lib_cache.has(cache_key):
		ap.add_animation_library(&"", _zombie_lib_cache[cache_key] as AnimationLibrary)
		return ap
	var lib := AnimationLibrary.new()
	var hunch: float = -0.28 if crouched else -0.14

	# idle
	var idle := Animation.new()
	idle.length = 1.6
	idle.loop_mode = Animation.LOOP_LINEAR
	_track_vec3(idle, "Hips/Torso:rotation", [0.0, 0.8, 1.6], [Vector3(hunch, -0.05, 0), Vector3(hunch - 0.06, 0.05, 0), Vector3(hunch, -0.05, 0)])
	_track_vec3(idle, "Hips/Torso/ArmL:rotation", [0.0, 0.8, 1.6], [Vector3(1.15, 0, 0.10), Vector3(1.26, 0, 0.12), Vector3(1.15, 0, 0.10)])
	_track_vec3(idle, "Hips/Torso/ArmR:rotation", [0.0, 0.8, 1.6], [Vector3(1.10, 0, -0.10), Vector3(1.20, 0, -0.12), Vector3(1.10, 0, -0.10)])
	lib.add_animation(&"idle", idle)

	# walk
	var walk := Animation.new()
	walk.length = 0.90
	walk.loop_mode = Animation.LOOP_LINEAR
	_track_vec3(walk, "Hips/LegL:rotation", [0.0, 0.45, 0.90], [Vector3(0.45, 0, 0), Vector3(-0.45, 0, 0), Vector3(0.45, 0, 0)])
	_track_vec3(walk, "Hips/LegR:rotation", [0.0, 0.45, 0.90], [Vector3(-0.45, 0, 0), Vector3(0.45, 0, 0), Vector3(-0.45, 0, 0)])
	_track_vec3(walk, "Hips/Torso:rotation", [0.0, 0.45, 0.90], [Vector3(hunch - 0.08, 0.08, 0.05), Vector3(hunch - 0.04, -0.08, -0.05), Vector3(hunch - 0.08, 0.08, 0.05)])
	_track_vec3(walk, "Hips/Torso/ArmL:rotation", [0.0, 0.45, 0.90], [Vector3(1.30, 0, 0.08), Vector3(1.50, 0, 0.12), Vector3(1.30, 0, 0.08)])
	_track_vec3(walk, "Hips/Torso/ArmR:rotation", [0.0, 0.45, 0.90], [Vector3(1.48, 0, -0.12), Vector3(1.28, 0, -0.08), Vector3(1.48, 0, -0.12)])
	lib.add_animation(&"walk", walk)

	# run
	var run := Animation.new()
	run.length = 0.56
	run.loop_mode = Animation.LOOP_LINEAR
	_track_vec3(run, "Hips/LegL:rotation", [0.0, 0.28, 0.56], [Vector3(0.82, 0, 0), Vector3(-0.82, 0, 0), Vector3(0.82, 0, 0)])
	_track_vec3(run, "Hips/LegR:rotation", [0.0, 0.28, 0.56], [Vector3(-0.82, 0, 0), Vector3(0.82, 0, 0), Vector3(-0.82, 0, 0)])
	_track_vec3(run, "Hips/Torso:rotation", [0.0, 0.28, 0.56], [Vector3(hunch - 0.24, 0.12, 0.06), Vector3(hunch - 0.18, -0.12, -0.06), Vector3(hunch - 0.24, 0.12, 0.06)])
	_track_vec3(run, "Hips/Torso/ArmL:rotation", [0.0, 0.28, 0.56], [Vector3(1.58, 0, 0.14), Vector3(1.25, 0, 0.08), Vector3(1.58, 0, 0.14)])
	_track_vec3(run, "Hips/Torso/ArmR:rotation", [0.0, 0.28, 0.56], [Vector3(1.25, 0, -0.08), Vector3(1.58, 0, -0.14), Vector3(1.25, 0, -0.08)])
	lib.add_animation(&"run", run)

	# attack
	var atk := Animation.new()
	atk.length = 0.42
	atk.loop_mode = Animation.LOOP_NONE
	_track_vec3(atk, "Hips/Torso:rotation", [0.0, 0.14, 0.26, 0.42], [Vector3(hunch, 0, 0), Vector3(0.18, -0.15, 0), Vector3(-0.42, 0.18, 0), Vector3(hunch, 0, 0)])
	_track_vec3(atk, "Hips/Torso/ArmR:rotation", [0.0, 0.14, 0.26, 0.42], [Vector3(1.2, 0, -0.1), Vector3(2.5, 0, -0.25), Vector3(0.55, 0.25, 0.05), Vector3(1.2, 0, -0.1)])
	_track_vec3(atk, "Hips/Torso/ArmL:rotation", [0.0, 0.14, 0.26, 0.42], [Vector3(1.2, 0, 0.1), Vector3(2.2, 0, 0.25), Vector3(0.70, -0.20, -0.05), Vector3(1.2, 0, 0.1)])
	lib.add_animation(&"attack", atk)

	# hit
	var hit := Animation.new()
	hit.length = 0.22
	hit.loop_mode = Animation.LOOP_NONE
	_track_vec3(hit, "Hips/Torso:rotation", [0.0, 0.06, 0.22], [Vector3(hunch, 0, 0), Vector3(0.28, 0.10, -0.08), Vector3(hunch, 0, 0)])
	lib.add_animation(&"hit", hit)

	# death
	var death := Animation.new()
	death.length = 0.40
	death.loop_mode = Animation.LOOP_NONE
	_track_vec3(death, "Hips:position", [0.0, 0.40], [Vector3(0.0, hips_y, 0.0), Vector3(0.0, 0.18, 0.0)])
	_track_vec3(death, "Hips:rotation", [0.0, 0.40], [Vector3.ZERO, Vector3(-PI * 0.48, 0.12, 0.08)])
	lib.add_animation(&"death", death)

	_zombie_lib_cache[cache_key] = lib
	ap.add_animation_library(&"", lib)
	return ap

static func _build_operator_animations() -> AnimationPlayer:
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	var lib := AnimationLibrary.new()

	var idle := Animation.new()
	idle.length = 1.8
	idle.loop_mode = Animation.LOOP_LINEAR
	_track_vec3(idle, "Hips/Torso:rotation", [0.0, 0.9, 1.8], [Vector3.ZERO, Vector3(-0.04, 0.02, 0), Vector3.ZERO])
	lib.add_animation(&"idle", idle)

	var walk := Animation.new()
	walk.length = 0.72
	walk.loop_mode = Animation.LOOP_LINEAR
	_track_vec3(walk, "Hips/LegL:rotation", [0.0, 0.36, 0.72], [Vector3(0.42, 0, 0), Vector3(-0.42, 0, 0), Vector3(0.42, 0, 0)])
	_track_vec3(walk, "Hips/LegR:rotation", [0.0, 0.36, 0.72], [Vector3(-0.42, 0, 0), Vector3(0.42, 0, 0), Vector3(-0.42, 0, 0)])
	lib.add_animation(&"walk", walk)

	var run := Animation.new()
	run.length = 0.50
	run.loop_mode = Animation.LOOP_LINEAR
	_track_vec3(run, "Hips/LegL:rotation", [0.0, 0.25, 0.50], [Vector3(0.75, 0, 0), Vector3(-0.75, 0, 0), Vector3(0.75, 0, 0)])
	_track_vec3(run, "Hips/LegR:rotation", [0.0, 0.25, 0.50], [Vector3(-0.75, 0, 0), Vector3(0.75, 0, 0), Vector3(-0.75, 0, 0)])
	_track_vec3(run, "Hips/Torso:rotation", [0.0, 0.25, 0.50], [Vector3(-0.14, 0.06, 0), Vector3(-0.10, -0.06, 0), Vector3(-0.14, 0.06, 0)])
	lib.add_animation(&"run", run)

	var fire := Animation.new()
	fire.length = 0.16
	fire.loop_mode = Animation.LOOP_NONE
	_track_vec3(fire, "Hips/Torso/ArmR:rotation", [0.0, 0.04, 0.16], [Vector3.ZERO, Vector3(0.18, 0, 0), Vector3.ZERO])
	_track_vec3(fire, "Hips/Torso/ArmL:rotation", [0.0, 0.04, 0.16], [Vector3.ZERO, Vector3(0.14, 0, 0), Vector3.ZERO])
	lib.add_animation(&"fire", fire)

	var death := Animation.new()
	death.length = 0.35
	death.loop_mode = Animation.LOOP_NONE
	_track_vec3(death, "Hips:position", [0.0, 0.35], [Vector3(0, 0.90, 0), Vector3(0, 0.18, 0)])
	_track_vec3(death, "Hips:rotation", [0.0, 0.35], [Vector3.ZERO, Vector3(-PI * 0.48, 0, 0.15)])
	lib.add_animation(&"death", death)

	ap.add_animation_library(&"", lib)
	return ap

static func _track_vec3(anim: Animation, path: String, times: Array, values: Array) -> void:
	var t: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t, NodePath(path))
	anim.value_track_set_update_mode(t, Animation.UPDATE_CONTINUOUS)
	for i in range(mini(times.size(), values.size())):
		anim.track_insert_key(t, float(times[i]), values[i])

# --- Geometry & Material Helpers ---

static func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _add_cyl(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _add_sphere(parent: Node3D, pos: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 8
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _make_mat(col: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = roughness
	return m

static func _make_emissive_mat(albedo: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = energy
	return m
