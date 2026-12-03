extends RefCounted
## Процедурные модели и материалы. Внешние файлы не нужны.

static func mat(color: Color, rough: float = 0.8, glow: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if glow != Color.BLACK:
		m.emission_enabled = true
		m.emission = glow
	return m

static func textured(color: Color, freq: float, bump: float, tiling: Vector3, rough: float = 0.95) -> StandardMaterial3D:
	var m := mat(color, rough)
	var noise := FastNoiseLite.new()
	noise.frequency = freq
	var normal := NoiseTexture2D.new()
	normal.noise = noise
	normal.seamless = true
	normal.as_normal_map = true
	normal.bump_strength = bump
	var shade := NoiseTexture2D.new()
	shade.noise = noise
	shade.seamless = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.75, 0.75, 0.75))
	ramp.set_color(1, Color.WHITE)
	shade.color_ramp = ramp
	m.albedo_texture = shade
	m.normal_enabled = true
	m.normal_texture = normal
	m.uv1_triplanar = true
	m.uv1_scale = tiling
	return m

static func add(parent: Node, mesh: Mesh, pos: Vector3, m: Material, scl: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func sphere(parent: Node, r: float, pos: Vector3, m: Material, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 24
	s.rings = 12
	return add(parent, s, pos, m, scl)

static func capsule(parent: Node, r: float, h: float, pos: Vector3, m: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return add(parent, c, pos, m, Vector3.ONE, rot)

static func cylinder(parent: Node, top: float, bottom: float, h: float, pos: Vector3, m: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	return add(parent, c, pos, m, Vector3.ONE, rot)

static func joint(parent: Node, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n

static func eyes(parent: Node, y: float, z: float, dx: float, iris: Color) -> void:
	for side in [-1.0, 1.0]:
		sphere(parent, 0.038, Vector3(side * dx, y, z), mat(Color(0.95, 0.95, 0.93), 0.2))
		sphere(parent, 0.021, Vector3(side * dx, y, z - 0.027), mat(iris, 0.1))
		sphere(parent, 0.011, Vector3(side * dx, y, z - 0.043), mat(Color.BLACK, 0.05))

static func monster(body: Node3D) -> Dictionary:
	var flesh := textured(Color(0.06, 0.02, 0.09), 0.35, 6.0, Vector3(4, 4, 4), 0.75)
	var rib_mat := mat(Color(0.65, 0.58, 0.52), 0.4, Color(0.1, 0.02, 0.02))
	var eye_mat := mat(Color(1.0, 0.85, 0.9), 0.2, Color(0.95, 0.2, 0.35))
	var claw_mat := mat(Color(0.15, 0.02, 0.04), 0.25, Color(0.25, 0.0, 0.02))
	var gore_mat := mat(Color(0.55, 0.01, 0.03), 0.2, Color(0.3, 0.0, 0.0))

	var torso := joint(body, Vector3(0, 0.95, 0))
	capsule(torso, 0.26, 0.95, Vector3.ZERO, flesh)
	for i in 4:
		var ry := 0.22 - i * 0.12
		for side in [-1.0, 1.0]:
			capsule(torso, 0.022, 0.28, Vector3(side * 0.18, ry, -0.14), rib_mat, Vector3(0.2, side * 0.4, side * 1.1))

	var head := joint(body, Vector3(0, 1.55, -0.05))
	sphere(head, 0.23, Vector3.ZERO, flesh, Vector3(0.92, 1.12, 1.05))
	for side in [-1.0, 1.0]:
		sphere(head, 0.042, Vector3(side * 0.085, 0.03, -0.21), eye_mat)
		cylinder(head, 0.0, 0.065, 0.34, Vector3(side * 0.15, 0.26, 0.02), flesh, Vector3(-0.2, 0, -side * 0.45))
	capsule(head, 0.045, 0.16, Vector3(0, -0.09, -0.19), gore_mat, Vector3(0, 0, PI / 2.0))

	var parts := {
		"torso": torso,
		"head": head,
		"arm_l": null,
		"arm_r": null,
		"leg_l": null,
		"leg_r": null,
		"stumps": {}
	}

	var arm_keys := ["arm_l", "arm_r"]
	var sides := [-1.0, 1.0]
	for idx in 2:
		var side: float = sides[idx]
		var key: String = arm_keys[idx]
		var arm := joint(body, Vector3(side * 0.33, 1.32, 0))
		capsule(arm, 0.065, 0.48, Vector3(0, -0.22, 0), flesh, Vector3(0, 0, side * 0.12))
		capsule(arm, 0.05, 0.46, Vector3(side * 0.04, -0.62, -0.06), flesh, Vector3(0.25, 0, 0))
		for c in 3:
			cylinder(arm, 0.0, 0.016, 0.22, Vector3(side * 0.04 + (c - 1) * 0.03, -0.88, -0.16), claw_mat, Vector3(0.6, 0, 0))
		parts[key] = arm
		var stump := sphere(body, 0.085, Vector3(side * 0.31, 1.32, 0), gore_mat)
		stump.visible = false
		parts["stumps"][key] = stump

	var leg_keys := ["leg_l", "leg_r"]
	for idx in 2:
		var side: float = sides[idx]
		var key: String = leg_keys[idx]
		var leg := joint(body, Vector3(side * 0.15, 0.55, 0))
		capsule(leg, 0.085, 0.52, Vector3(0, -0.25, 0), flesh)
		capsule(leg, 0.065, 0.28, Vector3(0, -0.52, -0.06), flesh, Vector3(PI / 2.0, 0, 0))
		parts[key] = leg
		var stump := sphere(body, 0.095, Vector3(side * 0.15, 0.55, 0), gore_mat)
		stump.visible = false
		parts["stumps"][key] = stump

	var head_stump := cylinder(body, 0.11, 0.13, 0.14, Vector3(0, 1.42, -0.02), gore_mat)
	head_stump.visible = false
	parts["stumps"]["head"] = head_stump
	return parts

static func child(body: Node3D, shirt: Color, hair: Color, kind: String = "K") -> Dictionary:
	var cloth := textured(shirt, 0.25, 2.0, Vector3(3, 3, 3))
	var jeans := textured(Color(0.16, 0.22, 0.4), 0.3, 3.0, Vector3(4, 4, 4))
	var skin := mat(Color(0.93, 0.72, 0.6), 0.65)
	var hair_m := textured(hair, 0.15, 8.0, Vector3(5, 1.5, 5), 0.7)
	var shoe := mat(Color(0.85, 0.85, 0.88), 0.5)
	capsule(body, 0.2, 0.62, Vector3(0, 0.84, 0), cloth)
	capsule(body, 0.18, 0.4, Vector3(0, 0.58, 0), jeans, Vector3(0, 0, PI / 2.0))
	cylinder(body, 0.065, 0.075, 0.12, Vector3(0, 1.17, 0), skin)
	var head := joint(body, Vector3(0, 1.36, 0))
	sphere(head, 0.2, Vector3.ZERO, skin, Vector3(0.95, 1.08, 0.97))
	sphere(head, 0.21, Vector3(0, 0.065, 0.035), hair_m, Vector3(1.03, 0.95, 1.02))
	for i in 5:
		sphere(head, 0.065, Vector3(-0.12 + i * 0.06, 0.155, -0.135), hair_m, Vector3(1, 0.7, 0.8))
	eyes(head, 0.015, -0.17, 0.072, Color(0.12, 0.18, 0.28))
	sphere(head, 0.027, Vector3(0, -0.04, -0.195), skin)
	capsule(head, 0.014, 0.11, Vector3(0, -0.095, -0.178), mat(Color(0.45, 0.05, 0.08)), Vector3(0, 0, PI / 2.0))
	for side in [-1.0, 1.0]:
		sphere(head, 0.045, Vector3(side * 0.19, 0, 0), skin, Vector3(0.5, 1, 0.8))
	var limbs := {"arms": [], "legs": [], "head": head}
	for side in [-1.0, 1.0]:
		var arm := joint(body, Vector3(side * 0.25, 1.05, 0))
		capsule(arm, 0.065, 0.28, Vector3(0, -0.11, 0), cloth)
		capsule(arm, 0.047, 0.28, Vector3(0, -0.32, 0), skin)
		sphere(arm, 0.057, Vector3(0, -0.47, 0), skin)
		limbs.arms.append(arm)
		var leg := joint(body, Vector3(side * 0.11, 0.57, 0))
		capsule(leg, 0.085, 0.52, Vector3(0, -0.24, 0), jeans)
		capsule(leg, 0.075, 0.24, Vector3(0, -0.52, -0.05), shoe, Vector3(PI / 2.0, 0, 0))
		limbs.legs.append(leg)
	var torch: Node3D = limbs.arms[1]
	cylinder(torch, 0.035, 0.035, 0.2, Vector3(0, -0.51, -0.04), mat(Color(0.12, 0.12, 0.13), 0.3))
	cylinder(torch, 0.058, 0.04, 0.07, Vector3(0, -0.64, -0.04), mat(Color(0.5, 0.5, 0.52), 0.2))

	var left_hand: Node3D = limbs.arms[0]
	var steel := mat(Color(0.78, 0.8, 0.84), 0.18)
	steel.metallic = 0.85
	var blood_edge := mat(Color(0.55, 0.02, 0.04), 0.2, Color(0.25, 0.0, 0.0))
	var handle := mat(Color(0.18, 0.04, 0.04), 0.6)
	if kind == "K":
		var b_handle := BoxMesh.new()
		b_handle.size = Vector3(0.03, 0.14, 0.04)
		add(left_hand, b_handle, Vector3(0, -0.48, -0.05), handle, Vector3.ONE, Vector3(PI / 2.0, 0, 0))
		var b_blade := BoxMesh.new()
		b_blade.size = Vector3(0.012, 0.34, 0.085)
		add(left_hand, b_blade, Vector3(0, -0.48, -0.26), steel, Vector3.ONE, Vector3(PI / 2.0, 0, 0))
		var b_blood := BoxMesh.new()
		b_blood.size = Vector3(0.014, 0.32, 0.025)
		add(left_hand, b_blood, Vector3(0, -0.51, -0.26), blood_edge, Vector3.ONE, Vector3(PI / 2.0, 0, 0))
	elif kind == "H":
		for blade_s in [-1.0, 1.0]:
			var sc := BoxMesh.new()
			sc.size = Vector3(0.01, 0.28, 0.03)
			add(left_hand, sc, Vector3(blade_s * 0.012, -0.48, -0.22), steel, Vector3.ONE, Vector3(PI / 2.0, blade_s * 0.14, 0))
	else:
		cylinder(left_hand, 0.004, 0.022, 0.32, Vector3(0, -0.48, -0.22), steel, Vector3(PI / 2.0, 0, 0))
		cylinder(left_hand, 0.005, 0.018, 0.14, Vector3(0, -0.48, -0.31), blood_edge, Vector3(PI / 2.0, 0, 0))
	return limbs

static func teddy(parent: Node3D) -> void:
	var fur := textured(Color(0.5, 0.3, 0.16), 0.35, 12.0, Vector3(4, 4, 4), 1.0)
	var pale := textured(Color(0.8, 0.64, 0.43), 0.35, 8.0, Vector3(4, 4, 4), 1.0)
	var black := mat(Color(0.02, 0.01, 0.01), 0.08)
	var ribbon := mat(Color(0.6, 0.03, 0.08), 0.35)
	sphere(parent, 0.55, Vector3(0, -0.2, 0), fur, Vector3(1.05, 1.1, 0.75))
	sphere(parent, 0.34, Vector3(0, -0.25, 0.28), pale, Vector3(1, 1.15, 0.5))
	sphere(parent, 0.4, Vector3(0, 0.62, 0), fur, Vector3(1.1, 1, 0.9))
	sphere(parent, 0.18, Vector3(0, 0.52, 0.31), pale, Vector3(1.15, 0.85, 0.9))
	sphere(parent, 0.065, Vector3(0, 0.58, 0.48), black, Vector3(1.3, 0.9, 0.8))
	for side in [-1.0, 1.0]:
		sphere(parent, 0.17, Vector3(side * 0.34, 0.95, 0), fur, Vector3(1, 1, 0.55))
		sphere(parent, 0.09, Vector3(side * 0.34, 0.95, 0.085), pale, Vector3(1, 1, 0.4))
		sphere(parent, 0.052, Vector3(side * 0.15, 0.73, 0.33), black)
		sphere(parent, 0.016, Vector3(side * 0.15, 0.73, 0.385), mat(Color.RED, 0.3, Color(1.0, 0.05, 0.0)))
		capsule(parent, 0.17, 0.75, Vector3(side * 0.68, -0.08, 0.08), fur, Vector3(0, 0, side * 0.75))
		capsule(parent, 0.22, 0.7, Vector3(side * 0.44, -0.67, 0.18), fur, Vector3(0, 0, side * 1.15))
		sphere(parent, 0.15, Vector3(side * 0.7, -0.77, 0.33), pale, Vector3(1, 1, 0.45))
		sphere(parent, 0.12, Vector3(side * 0.13, 0.26, 0.32), ribbon, Vector3(1.4, 0.75, 0.4))
	sphere(parent, 0.065, Vector3(0, 0.26, 0.36), ribbon)

static func doll(parent: Node3D) -> void:
	var dress := textured(Color(0.75, 0.25, 0.45), 0.2, 2.0, Vector3(4, 4, 4))
	var porcelain := mat(Color(0.96, 0.9, 0.86), 0.15)
	var lace := mat(Color(0.93, 0.9, 0.84), 0.9)
	var hair := textured(Color(0.35, 0.18, 0.07), 0.12, 8.0, Vector3(6, 2, 6), 0.6)
	cylinder(parent, 0.13, 0.4, 0.65, Vector3(0, 0.38, 0), dress)
	cylinder(parent, 0.405, 0.42, 0.06, Vector3(0, 0.07, 0), lace)
	capsule(parent, 0.14, 0.36, Vector3(0, 0.79, 0), dress)
	cylinder(parent, 0.11, 0.17, 0.05, Vector3(0, 0.94, 0), lace)
	sphere(parent, 0.22, Vector3(0, 1.17, 0), porcelain, Vector3(0.96, 1.05, 0.95))
	sphere(parent, 0.235, Vector3(0, 1.22, 0.05), hair)
	eyes(parent, 1.19, -0.19, 0.08, Color(0.1, 0.45, 0.7))
	sphere(parent, 0.025, Vector3(0, 1.08, -0.2), mat(Color(0.65, 0.05, 0.1), 0.2), Vector3(1.6, 0.7, 0.5))
	for side in [-1.0, 1.0]:
		sphere(parent, 0.035, Vector3(side * 0.12, 1.12, -0.17), mat(Color(0.95, 0.6, 0.6), 0.3), Vector3(1, 0.7, 0.3))
		for i in 4:
			sphere(parent, 0.085 - i * 0.008, Vector3(side * 0.23, 1.17 - i * 0.1, 0.02), hair)
		capsule(parent, 0.045, 0.42, Vector3(side * 0.22, 0.72, 0), porcelain, Vector3(0, 0, side * 0.4))

static func block(parent: Node3D, pos: Vector3, color: Color, letter: String) -> void:
	var root := joint(parent, pos)
	root.rotation.y = randf() * TAU
	var wood := textured(Color(0.85, 0.68, 0.45), 0.06, 2.0, Vector3(1, 7, 1), 0.6)
	var b := BoxMesh.new()
	b.size = Vector3(0.26, 0.26, 0.26)
	add(root, b, Vector3.ZERO, wood)
	for i in 4:
		var face := joint(root, Vector3.ZERO)
		face.rotation.y = i * PI / 2.0
		var panel := BoxMesh.new()
		panel.size = Vector3(0.2, 0.2, 0.006)
		add(face, panel, Vector3(0, 0, 0.131), mat(color, 0.45))
		var text := Label3D.new()
		text.text = letter
		text.font_size = 96
		text.pixel_size = 0.0018
		text.shaded = true
		text.position = Vector3(0, 0, 0.137)
		face.add_child(text)

static func switch_box(parent: Node3D, pos: Vector3) -> MeshInstance3D:
	var root := joint(parent, pos)
	var metal := textured(Color(0.35, 0.38, 0.4), 0.4, 1.5, Vector3(2, 2, 2), 0.4)
	metal.metallic = 0.7
	cylinder(root, 0.05, 0.05, 1.0, Vector3(0, 0.5, 0), metal)
	cylinder(root, 0.25, 0.28, 0.06, Vector3(0, 0.03, 0), metal)
	var b := BoxMesh.new()
	b.size = Vector3(0.5, 0.65, 0.22)
	add(root, b, Vector3(0, 1.25, 0), metal)
	for side in [-1.0, 1.0]:
		cylinder(root, 0.025, 0.025, 0.22, Vector3(0, 1.2, side * 0.17), mat(Color(0.7, 0.05, 0.03), 0.3), Vector3(side * 0.8, 0, 0))
	return sphere(root, 0.09, Vector3(0, 1.67, 0), mat(Color.GREEN, 0.2, Color.GREEN))
