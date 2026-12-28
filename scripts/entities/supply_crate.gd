class_name SupplyCrateEntity
extends Node3D
## Detailed 3D supply crate synced from ZServer-Engine WorldSnapshot.supply_crates.
## Auto-loads res://assets/models/props/supply_crate.glb when present.
## Uses no physics picking so nearby crates never interfere with mouse look.

var crate_id: int = -1
var tier: int = 1

var _beacon: OmniLight3D
var _beacon_mesh: MeshInstance3D
var _seam_mat: StandardMaterial3D
var _label: Label3D
var _pulse_time: float = 0.0

func _ready() -> void:
	_build_visual()

func _build_visual() -> void:
	var custom: Node3D = ModelFactory.try_load_glb("res://assets/models/props/supply_crate.glb")
	if custom != null:
		add_child(custom)
	else:
		var shell_mat := StandardMaterial3D.new()
		shell_mat.albedo_color = Color(0.11, 0.09, 0.09)
		shell_mat.metallic = 0.42
		shell_mat.roughness = 0.54

		var frame_mat := StandardMaterial3D.new()
		frame_mat.albedo_color = Color(0.22, 0.21, 0.22)
		frame_mat.metallic = 0.72
		frame_mat.roughness = 0.36

		var body := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.16, 0.68, 0.84)
		body.mesh = box
		body.position = Vector3(0.0, 0.34, 0.0)
		body.material_override = shell_mat
		add_child(body)

		# Reinforced lid
		var lid := MeshInstance3D.new()
		var lbox := BoxMesh.new()
		lbox.size = Vector3(1.22, 0.14, 0.90)
		lid.mesh = lbox
		lid.position = Vector3(0.0, 0.66, 0.0)
		lid.material_override = shell_mat
		add_child(lid)

		# Corner steel bumpers
		for sx in [-0.57, 0.57]:
			for sz in [-0.41, 0.41]:
				var post := MeshInstance3D.new()
				var pbox := BoxMesh.new()
				pbox.size = Vector3(0.09, 0.76, 0.09)
				post.mesh = pbox
				post.position = Vector3(sx, 0.38, sz)
				post.material_override = frame_mat
				add_child(post)

		# Glowing seam & latches
		_seam_mat = StandardMaterial3D.new()
		_seam_mat.albedo_color = Color(0.88, 0.18, 0.18)
		_seam_mat.emission_enabled = true
		_seam_mat.emission = Color(0.95, 0.24, 0.18)
		_seam_mat.emission_energy_multiplier = 1.25

		var trim := MeshInstance3D.new()
		var tbox := BoxMesh.new()
		tbox.size = Vector3(1.20, 0.055, 0.88)
		trim.mesh = tbox
		trim.position = Vector3(0.0, 0.58, 0.0)
		trim.material_override = _seam_mat
		add_child(trim)

		for lx in [-0.32, 0.32]:
			var latch := MeshInstance3D.new()
			var lf := BoxMesh.new()
			lf.size = Vector3(0.10, 0.18, 0.05)
			latch.mesh = lf
			latch.position = Vector3(lx, 0.56, 0.45)
			latch.material_override = frame_mat
			add_child(latch)

	_beacon_mesh = MeshInstance3D.new()
	var orb := SphereMesh.new()
	orb.radius = 0.11
	orb.height = 0.22
	_beacon_mesh.mesh = orb
	_beacon_mesh.position = Vector3(0.0, 0.92, 0.0)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(1.0, 0.76, 0.34)
	bmat.emission_enabled = true
	bmat.emission = Color(1.0, 0.62, 0.22)
	bmat.emission_energy_multiplier = 2.0
	_beacon_mesh.material_override = bmat
	add_child(_beacon_mesh)

	_beacon = OmniLight3D.new()
	_beacon.position = Vector3(0.0, 1.18, 0.0)
	_beacon.light_color = Color(1.0, 0.64, 0.24)
	_beacon.light_energy = 1.8
	_beacon.omni_range = 8.5
	add_child(_beacon)

	_label = Label3D.new()
	_label.position = Vector3(0.0, 1.42, 0.0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 24
	_label.outline_size = 2
	_label.pixel_size = 0.0045
	_label.modulate = Color(1.0, 0.84, 0.56)
	add_child(_label)

func apply_snapshot(c: Dictionary) -> void:
	crate_id = int(c.get("crate_id", -1))
	tier = int(c.get("tier", 1))
	var pos_dict: Variant = c.get("position", {})
	if pos_dict is Dictionary:
		global_position = Vector3(
			float(pos_dict.get("x", 0.0)),
			float(pos_dict.get("y", 0.0)),
			float(pos_dict.get("z", 0.0))
		)
	if _label != null:
		_label.text = "CRATE #%d · T%d" % [crate_id, tier]

func _process(delta: float) -> void:
	_pulse_time += delta
	var pulse: float = 0.65 + 0.35 * sin(_pulse_time * 4.2)
	if _beacon != null:
		_beacon.light_energy = 1.1 + pulse * 1.4
	if _beacon_mesh != null:
		_beacon_mesh.position.y = 0.92 + sin(_pulse_time * 2.8) * 0.06
	if _seam_mat != null:
		_seam_mat.emission_energy_multiplier = 0.8 + pulse * 0.9
