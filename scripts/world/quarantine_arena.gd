extends Node3D
## Red & black survival-horror quarantine yard arena with procedural concrete textures,
## hazard-trimmed jersey barriers, corner beacon stanchions, and exact ±30.0 bounds.
## Optimized for smooth GL Compatibility frame pacing with many zombies active.

var _flicker_lights: Array[OmniLight3D] = []
var _flicker_time: float = 0.0
var _extract_root: Node3D
var _extract_ring: MeshInstance3D
var _extract_label: Label3D

func _ready() -> void:
	_setup_environment()
	_build_floor_and_bounds()
	_build_cover_blocks()
	_build_lights()
	_build_extract_marker()
	GameEventBus.extract_zone_updated.connect(_on_extract_zone_updated)

func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.020, 0.016, 0.018)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.15, 0.12, 0.13)
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_light_color = Color(0.045, 0.028, 0.030)
	env.fog_density = 0.026
	env.tonemap_mode = Environment.TONE_MAPPER_ACES

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

func _make_concrete_material(base_col: Color, tile_uv: Vector3) -> StandardMaterial3D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4097
	for y in range(64):
		for x in range(64):
			var seam: float = -0.06 if (x == 0 or y == 0 or x == 63 or y == 63) else 0.0
			var grain: float = rng.randf_range(-0.04, 0.04)
			var v: float = clampf(1.0 + seam + grain, 0.72, 1.12)
			img.set_pixel(x, y, Color(base_col.r * v, base_col.g * v, base_col.b * v, 1.0))
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.uv1_scale = tile_uv
	mat.roughness = 0.88
	mat.metallic = 0.08
	return mat

func _build_floor_and_bounds() -> void:
	var floor_mat := _make_concrete_material(Color(0.095, 0.088, 0.092), Vector3(16, 16, 1))
	_add_static_box_mat(Vector3(0, -0.5, 0), Vector3(64, 1, 64), floor_mat)

	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.26, 0.10, 0.11)
	for i in range(-3, 4):
		var pos: float = float(i) * 8.0
		var mx := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(60, 0.015, 0.08)
		mx.mesh = bx
		mx.position = Vector3(0, 0.008, pos)
		mx.material_override = line_mat
		add_child(mx)

		var mz := MeshInstance3D.new()
		var bz := BoxMesh.new()
		bz.size = Vector3(0.08, 0.015, 60)
		mz.mesh = bz
		mz.position = Vector3(pos, 0.008, 0)
		mz.material_override = line_mat
		add_child(mz)

	# Perimeter walls: inner faces sit exactly at ±30.0 to match ZServer-Engine ARENA_HALF_EXTENT.
	var wall_mat := _make_concrete_material(Color(0.072, 0.064, 0.068), Vector3(12, 2, 1))
	_add_static_box_mat(Vector3(0, 2.5, -30.75), Vector3(63, 5, 1.5), wall_mat)
	_add_static_box_mat(Vector3(0, 2.5, 30.75), Vector3(63, 5, 1.5), wall_mat)
	_add_static_box_mat(Vector3(-30.75, 2.5, 0), Vector3(1.5, 5, 63), wall_mat)
	_add_static_box_mat(Vector3(30.75, 2.5, 0), Vector3(1.5, 5, 63), wall_mat)

	# Crimson perimeter hazard stripe along wall bases
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(0.58, 0.11, 0.12)
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color(0.68, 0.12, 0.14)
	stripe_mat.emission_energy_multiplier = 0.45
	for spec in [
		[Vector3(0, 0.35, -29.96), Vector3(60, 0.18, 0.06)],
		[Vector3(0, 0.35, 29.96), Vector3(60, 0.18, 0.06)],
		[Vector3(-29.96, 0.35, 0), Vector3(0.06, 0.18, 60)],
		[Vector3(29.96, 0.35, 0), Vector3(0.06, 0.18, 60)],
	]:
		var s := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = spec[1]
		s.mesh = sb
		s.position = spec[0]
		s.material_override = stripe_mat
		add_child(s)

func _build_cover_blocks() -> void:
	var barrier_mat := _make_concrete_material(Color(0.16, 0.14, 0.15), Vector3(2, 1, 1))
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.52, 0.13, 0.14)
	trim_mat.roughness = 0.72

	var positions: Array[Vector3] = [
		Vector3(-9, 1.0, -8),
		Vector3(10, 1.0, -7),
		Vector3(-12, 1.0, 9),
		Vector3(11, 1.0, 10),
		Vector3(0, 0.75, -16),
		Vector3(0, 0.75, 15),
	]
	for p in positions:
		var h: float = p.y * 2.0
		_add_static_box_mat(p, Vector3(4.2, h, 1.3), barrier_mat)
		# Top cap & warning stripe (visual only)
		var cap := MeshInstance3D.new()
		var cbox := BoxMesh.new()
		cbox.size = Vector3(4.32, 0.14, 1.42)
		cap.mesh = cbox
		cap.position = Vector3(p.x, h + 0.02, p.z)
		cap.material_override = trim_mat
		add_child(cap)

func _build_lights() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -32, 0)
	sun.light_color = Color(0.78, 0.72, 0.74)
	sun.light_energy = 0.58
	sun.shadow_enabled = false
	add_child(sun)

	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.12, 0.11, 0.12)
	pole_mat.metallic = 0.7
	pole_mat.roughness = 0.45

	var beacons: Array[Vector3] = [
		Vector3(-14, 4.8, -14),
		Vector3(14, 4.8, -14),
		Vector3(-14, 4.8, 14),
		Vector3(14, 4.8, 14),
		Vector3(0, 5.2, 0),
	]
	for i in range(beacons.size()):
		var bpos: Vector3 = beacons[i]
		var l := OmniLight3D.new()
		l.position = bpos
		l.light_color = Color(0.95, 0.14, 0.16) if i < 4 else Color(0.88, 0.80, 0.76)
		l.light_energy = 2.0 if i < 4 else 1.5
		l.omni_range = 13.5
		l.shadow_enabled = false
		add_child(l)
		_flicker_lights.append(l)

		# Industrial lamp head mesh
		var head := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.20
		s.height = 0.28
		head.mesh = s
		head.position = bpos + Vector3(0, 0.12, 0)
		var lm := StandardMaterial3D.new()
		lm.albedo_color = l.light_color
		lm.emission_enabled = true
		lm.emission = l.light_color
		lm.emission_energy_multiplier = 2.2
		head.material_override = lm
		add_child(head)

		# Corner light mast (visual only so it won't interfere with arena movement)
		if i < 4:
			var mast := MeshInstance3D.new()
			var mc := CylinderMesh.new()
			mc.top_radius = 0.08
			mc.bottom_radius = 0.11
			mc.height = bpos.y
			mc.radial_segments = 8
			mast.mesh = mc
			mast.position = Vector3(bpos.x, bpos.y * 0.5, bpos.z)
			mast.material_override = pole_mat
			add_child(mast)

func _build_extract_marker() -> void:
	_extract_root = Node3D.new()
	_extract_root.name = "ExtractZoneMarker"
	_extract_root.visible = false
	add_child(_extract_root)

	_extract_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.96
	torus.outer_radius = 1.02
	_extract_ring.mesh = torus
	_extract_ring.position = Vector3(0.0, 0.06, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.85, 0.56, 0.72)
	mat.emission_enabled = true
	mat.emission = Color(0.20, 0.88, 0.52)
	mat.emission_energy_multiplier = 1.35
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_extract_ring.material_override = mat
	_extract_root.add_child(_extract_ring)

	_extract_label = Label3D.new()
	_extract_label.position = Vector3(0.0, 2.8, 0.0)
	_extract_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_extract_label.font_size = 26
	_extract_label.outline_size = 3
	_extract_label.pixel_size = 0.005
	_extract_label.modulate = Color(0.55, 0.96, 0.74)
	_extract_label.text = "EXTRACT ZONE (/extract)"
	_extract_root.add_child(_extract_label)

func _on_extract_zone_updated(zone_pos: Vector3, radius: float, active: bool) -> void:
	if _extract_root == null:
		return
	_extract_root.visible = active
	_extract_root.position = Vector3(zone_pos.x, 0.0, zone_pos.z)
	if _extract_ring != null:
		var r: float = maxf(1.5, radius)
		_extract_ring.scale = Vector3(r, 1.0, r)

func _process(delta: float) -> void:
	_flicker_time += delta
	for i in range(_flicker_lights.size()):
		var l: OmniLight3D = _flicker_lights[i]
		if i == 0 or i == 3:
			var wave: float = sin(_flicker_time * (5.2 + i * 2.1)) * cos(_flicker_time * 13.7)
			l.light_energy = 0.45 if wave > 0.78 else 2.0
		elif i == 4:
			l.light_energy = 1.4 + sin(_flicker_time * 2.1) * 0.12

func _add_static_box_mat(center: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
