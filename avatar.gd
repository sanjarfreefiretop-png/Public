extends Node3D
## Тень друга по сети.
const Models := preload("res://models.gd")
var pid := 0
var alive := true
var caught := false
var crouching := false
var shape_root: Node3D

static func shadow(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var dark := Models.mat(Color(0.05, 0.02, 0.09), 1.0, Color(0.12, 0.03, 0.22))
	var eye := Models.mat(Color.WHITE, 0.5, Color(0.8, 0.5, 1.0))
	Models.capsule(root, 0.28, 1.2, Vector3(0, 0.75, 0), dark)
	Models.sphere(root, 0.25, Vector3(0, 1.45, 0), dark)
	for side in [-1.0, 1.0]:
		Models.sphere(root, 0.045, Vector3(side * 0.09, 1.49, -0.22), eye)
		Models.capsule(root, 0.07, 0.8, Vector3(side * 0.37, 0.8, 0), dark, Vector3(0, 0, side * 0.3))
		Models.cylinder(root, 0.0, 0.07, 0.3, Vector3(side * 0.15, 1.75, 0), dark, Vector3(0, 0, -side * 0.4))
	return root

func _ready() -> void:
	shape_root = shadow(self)

func eye() -> Vector3:
	return global_position + Vector3(0, 0.65 if crouching else 1.5, 0)

func pose(pos: Vector3, yaw: float, crouch: bool) -> void:
	global_position = pos
	rotation.y = yaw
	crouching = crouch
	shape_root.scale.y = 0.5 if crouch else 1.0

## Дети расчленяют тень удалённого игрока.
func burst() -> void:
	visible = false
	var origin: Vector3 = global_position + Vector3(0, 1.0, 0)
	var parent := get_parent()
	if parent == null:
		return
	for i in 50:
		var b := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = randf_range(0.03, 0.08)
		s.height = s.radius * 2.0
		b.mesh = s
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.45, 0.0, 0.02)
		bm.emission_enabled = true
		bm.emission = Color(0.25, 0.0, 0.0)
		b.material_override = bm
		b.position = origin + Vector3(
			randf_range(-0.3, 0.3), randf_range(-0.3, 0.6), randf_range(-0.3, 0.3))
		parent.add_child(b)
		var dir := Vector3(
			randf_range(-1, 1), randf_range(0.3, 1.5), randf_range(-1, 1)).normalized()
		var t := b.create_tween().set_parallel()
		t.tween_property(b, "position",
			origin + dir * randf_range(1.0, 3.0) + Vector3(0, -1.2, 0), 1.4)
		t.tween_property(b, "scale", Vector3(0.2, 0.2, 0.2), 1.4)
		t.chain().tween_callback(b.queue_free)
	for i in 6:
		var o := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.radius = randf_range(0.08, 0.14)
		c.height = randf_range(0.25, 0.45)
		o.mesh = c
		var om := StandardMaterial3D.new()
		om.albedo_color = Color(0.5, 0.05, 0.08)
		om.emission_enabled = true
		om.emission = Color(0.2, 0.0, 0.02)
		o.material_override = om
		o.position = origin + Vector3(
			randf_range(-0.2, 0.2), randf_range(0.0, 0.5), randf_range(-0.2, 0.2))
		o.rotation = Vector3(
			randf_range(0, TAU), randf_range(0, TAU), randf_range(0, TAU))
		parent.add_child(o)
		var dir2 := Vector3(
			randf_range(-1, 1), randf_range(0.2, 1.0), randf_range(-1, 1)).normalized()
		var t2 := o.create_tween().set_parallel()
		t2.tween_property(o, "position",
			origin + dir2 * randf_range(0.8, 2.2) + Vector3(0, -0.9, 0), 1.2)
		t2.tween_property(o, "rotation",
			o.rotation + Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3)), 1.2)
		t2.tween_property(o, "scale", Vector3(0.4, 0.4, 0.4), 1.2)
		t2.chain().tween_callback(o.queue_free)
	for i in 40:
		var m: StandardMaterial3D = Models.mat(Color(0.05, 0.01, 0.1), 1.0, Color.BLACK)
		var p: MeshInstance3D = Models.sphere(parent, randf_range(0.06, 0.18),
			origin + Vector3(
				randf_range(-0.5, 0.5), randf_range(-0.3, 0.8), randf_range(-0.5, 0.5)), m)
		var t3 := p.create_tween().set_parallel()
		t3.tween_property(p, "position",
			p.position + Vector3(
				randf_range(-2, 2), randf_range(-0.5, 1.5), randf_range(-2, 2)), 2.0)
		t3.tween_property(p, "scale", Vector3.ZERO, 2.2)
		t3.chain().tween_callback(p.queue_free)
