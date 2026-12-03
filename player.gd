extends CharacterBody3D
## Теневое существо (монстр): ходьба, бег, присед, обзор, коготь и 18+ расчленение детьми.

const SENS := 0.0025
const Settings := preload("res://settings.gd")
const Models := preload("res://models.gd")

var game: Node
var cam: Camera3D
var claw: Node3D
var shape: CollisionShape3D
var capsule: CapsuleShape3D
var crouching := false
var bob := 0.0
var shake := 0.0
var scare_cd := 0.0
var step_t := 0.0
var lunge := 0.0
var alive := true
var third := false
var pid := 1
var model: Node3D
var parts: Dictionary = {}

var severed := {"arm_l": false, "arm_r": false, "leg_l": false, "leg_r": false, "head": false}
var bleed_t := 0.0
var panic_level := 0.0

func eye() -> Vector3:
	var h := 0.55 if is_crawling() else (0.65 if crouching else 1.5)
	return global_position + Vector3(0, h, 0)

func is_crawling() -> bool:
	return severed["leg_l"] or severed["leg_r"]

func has_any_limb_lost() -> bool:
	return severed["arm_l"] or severed["arm_r"] or severed["leg_l"] or severed["leg_r"]

func sever_limb(limb_key: String, attacker_pos: Vector3) -> bool:
	if not alive or severed.get(limb_key, true):
		return false
	severed[limb_key] = true
	if parts.has(limb_key) and is_instance_valid(parts[limb_key]):
		parts[limb_key].visible = false
	if parts.has("stumps") and parts["stumps"].has(limb_key) and is_instance_valid(parts["stumps"][limb_key]):
		parts["stumps"][limb_key].visible = true
	if limb_key == "arm_r" and is_instance_valid(claw):
		claw.visible = false

	if not third:
		third = true
		get_tree().create_timer(1.6).timeout.connect(func() -> void:
			if alive:
				third = false)

	var hit_origin := global_position + Vector3(0, 1.0, 0)
	var away := (global_position - attacker_pos).normalized()
	if away.length() < 0.1:
		away = Vector3.BACK
	game.flash.color = Color(0.75, 0.0, 0.03, 0.65)
	game.shake_screen(0.95)
	game.sfx.play("crack", 1.5)
	game.sfx.play("tear", 1.0)
	game.sfx.play("squish", 1.5)
	game.sfx.play("growl", 1.0)

	_spawn_severed_chunk(hit_origin, away)
	_spawn_blood_spray(hit_origin, 45)
	game.spawn_blood_decal(global_position, randf_range(0.65, 1.15))

	var names := {
		"arm_l": "LEFT ARM SEVERED!",
		"arm_r": "RIGHT CLAW SEVERED!",
		"leg_l": "LEFT LEG SEVERED! You are crawling!",
		"leg_r": "RIGHT LEG SEVERED! You are crawling!",
		"head": "DECAPITATED!"
	}
	game.message(names.get(limb_key, "LIMB SEVERED!"), 4.0)
	return true

func _spawn_severed_chunk(origin: Vector3, away: Vector3) -> void:
	var chunk := Node3D.new()
	chunk.position = origin + Vector3(randf_range(-0.2, 0.2), 0.1, randf_range(-0.2, 0.2))
	game.add_child(chunk)
	var flesh := Models.mat(Color(0.08, 0.02, 0.1), 0.7)
	var gore := Models.mat(Color(0.58, 0.01, 0.03), 0.2, Color(0.25, 0.0, 0.0))
	Models.capsule(chunk, 0.075, 0.55, Vector3.ZERO, flesh, Vector3(0.4, 0.2, 0.8))
	Models.sphere(chunk, 0.08, Vector3(0, 0.28, 0), gore)

	var dir := (away + Vector3(randf_range(-0.6, 0.6), randf_range(0.5, 1.2), randf_range(-0.6, 0.6))).normalized()
	var end_pos := origin + dir * randf_range(1.6, 3.2)
	end_pos.y = 0.09
	var tw := chunk.create_tween().set_parallel()
	tw.tween_property(chunk, "position", end_pos, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(chunk, "rotation", Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)), 0.75)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(game):
			game.spawn_blood_decal(chunk.global_position, 0.55))
	tw.chain().tween_interval(14.0)
	tw.chain().tween_callback(chunk.queue_free)

func _spawn_blood_spray(origin: Vector3, count: int) -> void:
	for i in count:
		var blood := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = randf_range(0.025, 0.075)
		sp.height = sp.radius * 2.0
		blood.mesh = sp
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.55, 0.0, 0.02)
		bm.emission_enabled = true
		bm.emission = Color(0.28, 0.0, 0.0)
		bm.roughness = 0.18
		blood.material_override = bm
		blood.position = origin + Vector3(randf_range(-0.25, 0.25), randf_range(-0.2, 0.4), randf_range(-0.25, 0.25))
		game.add_child(blood)
		var dir := Vector3(randf_range(-1, 1), randf_range(0.2, 1.4), randf_range(-1, 1)).normalized()
		var target_p := origin + dir * randf_range(0.8, 2.8)
		target_p.y = 0.02
		var t := blood.create_tween().set_parallel()
		t.tween_property(blood, "position", target_p, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(blood, "scale", Vector3(0.2, 0.2, 0.2), 0.85)
		t.chain().tween_callback(blood.queue_free)

func _third_camera() -> void:
	var from := eye()
	var want: Vector3 = from + cam.global_transform.basis.z * 3.0 + Vector3(0, 0.45, 0)
	var q := PhysicsRayQueryParameters3D.create(from, want, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		want = from.lerp(hit.position, 0.85)
	cam.global_position = want

func die() -> void:
	alive = false
	third = true
	collision_layer = 0
	model.visible = false
	claw.visible = false
	cam.position.y = 1.6
	cam.rotation.x = -0.45
	_third_camera()
	game.flash.color = Color(0.8, 0.0, 0.03, 0.82)
	game.shake_screen(1.2)
	game.sfx.play("jump", 1.0)
	game.sfx.play("growl", 0.0)
	game.sfx.play("squish", 2.0)
	game.sfx.play("crack", 2.0)
	game.sfx.play("tear", 2.0)
	var origin: Vector3 = global_position + Vector3(0, 1.0, 0)
	game.spawn_blood_decal(global_position, 1.8)
	for i in 110:
		var blood := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = randf_range(0.03, 0.095)
		sphere.height = sphere.radius * 2.0
		blood.mesh = sphere
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.55, 0.0, 0.02)
		bm.emission_enabled = true
		bm.emission = Color(0.3, 0.0, 0.0)
		bm.roughness = 0.18
		blood.material_override = bm
		blood.position = origin + Vector3(
			randf_range(-0.35, 0.35), randf_range(-0.3, 0.65), randf_range(-0.35, 0.35))
		game.add_child(blood)
		var dir := Vector3(
			randf_range(-1, 1), randf_range(0.3, 1.6), randf_range(-1, 1)).normalized()
		var dist := randf_range(1.2, 4.0)
		var end_b := origin + dir * dist
		end_b.y = 0.02
		var t := blood.create_tween().set_parallel()
		t.tween_property(blood, "position", end_b, 1.3)			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(blood, "scale", Vector3(0.2, 0.2, 0.2), 1.3)
		t.chain().tween_callback(blood.queue_free)
	for i in 14:
		var organ := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = randf_range(0.07, 0.15)
		cap.height = randf_range(0.24, 0.55)
		organ.mesh = cap
		var om := StandardMaterial3D.new()
		om.albedo_color = Color(0.58, 0.04, 0.07) if i % 2 == 0 else Color(0.32, 0.01, 0.04)
		om.emission_enabled = true
		om.emission = Color(0.24, 0.0, 0.02)
		om.roughness = 0.3
		organ.material_override = om
		organ.position = origin + Vector3(
			randf_range(-0.25, 0.25), randf_range(0.0, 0.55), randf_range(-0.25, 0.25))
		organ.rotation = Vector3(
			randf_range(0, TAU), randf_range(0, TAU), randf_range(0, TAU))
		game.add_child(organ)
		var dir2 := Vector3(
			randf_range(-1, 1), randf_range(0.2, 1.1), randf_range(-1, 1)).normalized()
		var end_o := origin + dir2 * randf_range(0.9, 2.8)
		end_o.y = 0.08
		var t2 := organ.create_tween().set_parallel()
		t2.tween_property(organ, "position", end_o, 1.1)			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t2.tween_property(organ, "rotation",
			organ.rotation + Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4)), 1.1)
		t2.tween_property(organ, "scale", Vector3(0.45, 0.45, 0.45), 1.1)
		t2.chain().tween_interval(8.0)
		t2.chain().tween_callback(organ.queue_free)

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 16
	capsule = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	shape = CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)
	cam = Camera3D.new()
	cam.position.y = 1.5
	cam.fov = 75.0
	add_child(cam)
	cam.make_current()
	model = Node3D.new()
	add_child(model)
	parts = Models.monster(model)
	model.visible = false
	claw = Node3D.new()
	claw.position = Vector3(0.35, -0.3, -0.6)
	cam.add_child(claw)
	var dark: StandardMaterial3D = game.mat(Color(0.07, 0.03, 0.12), Color(0.18, 0.03, 0.22))
	game.box(claw, Vector3(0.16, 0.1, 0.3), Vector3.ZERO, dark)
	for i in 3:
		game.box(claw, Vector3(0.025, 0.025, 0.22), Vector3(-0.055 + i * 0.055, 0, -0.24), dark)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.55, 0.25, 0.85)
	glow.light_energy = 0.3
	glow.omni_range = 6.5
	cam.add_child(glow)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and alive:
		var sens := 0.0045 * (0.72 if panic_level > 0.6 else 1.0)
		rotate_y(-event.relative.x * sens)
		var pitch_node: Node3D = cam.get_parent() if cam and cam.get_parent() != self else self
		if pitch_node:
			pitch_node.rotation.x = clampf(pitch_node.rotation.x - event.relative.y * sens, deg_to_rad(-80.0), deg_to_rad(80.0))
	if game.over or game.paused_menu():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sluggish := lerpf(1.0, 0.65, panic_level)
		rotate_y(-event.relative.x * SENS * Settings.sens * sluggish)
		cam.rotation.x = clampf(cam.rotation.x - event.relative.y * SENS * Settings.sens * sluggish, -1.4, 1.4)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_V and alive:
			third = not third
		elif not alive:
			return
		elif event.physical_keycode == KEY_E:
			game.use_switch()
		elif event.physical_keycode == KEY_F:
			scare()

func scare() -> void:
	if scare_cd > 0.0:
		return
	if severed["arm_l"] and severed["arm_r"]:
		game.message("Both claws were severed! You cannot attack!")
		return
	if not game.dark:
		game.message("You can only scare in the dark")
		return
	scare_cd = 2.0
	lunge = 0.35
	shake = 0.35
	game.sfx.play("growl", 1.0)
	game.request_scare()

func _physics_process(delta: float) -> void:
	if game.over or not alive:
		return
	scare_cd = maxf(scare_cd - delta, 0.0)

	if has_any_limb_lost():
		bleed_t -= delta
		if bleed_t <= 0.0:
			bleed_t = 0.55
			game.spawn_blood_decal(global_position, randf_range(0.28, 0.45))
			_spawn_blood_spray(global_position + Vector3(0, 0.55, 0), 4)
			game.drain(1.4)

	var want := Input.is_physical_key_pressed(KEY_C) or Input.is_physical_key_pressed(KEY_CTRL)
	var under_vent := false
	for off in [Vector3.ZERO, Vector3(0.4, 0, 0), Vector3(-0.4, 0, 0), Vector3(0, 0, 0.4), Vector3(0, 0, -0.4)]:
		if game.char_at(global_position + off) == "V":
			under_vent = true
	crouching = want or is_crawling() or (crouching and under_vent) or global_position.distance_to(game.bed_pos) < 1.3
	capsule.height = 0.65 if is_crawling() else (0.8 if crouching else 1.7)
	shape.position.y = capsule.height / 2.0
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		dir.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		dir.z += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		dir.x += 1.0
	if game.paused_menu():
		dir = Vector3.ZERO
	dir = (global_transform.basis * dir).normalized()
	var running := Input.is_physical_key_pressed(KEY_SHIFT) and not crouching and not is_crawling()
	var speed := 6.0 if running else 3.6
	if is_crawling():
		speed = 1.45
	elif crouching:
		speed = 2.0
	if game.dark:
		speed *= 1.35
	var in_pool: bool = game.char_at(global_position) == "O"
	if in_pool:
		speed *= 0.5
	velocity = dir * speed
	move_and_slide()
	global_position.y = 0.0
	var moving := get_real_velocity().length() > 0.5
	if moving:
		bob += delta * speed * 2.2
		step_t -= delta
		if step_t <= 0.0:
			step_t = 0.3 if running else 0.5
			if in_pool:
				game.sfx.play("balls")
				game.noise(global_position, 16.0)
			elif is_crawling():
				game.sfx.play("squish", -12.0)
			elif running:
				game.sfx.play("step")
				game.noise(global_position, 9.0)
			elif not crouching:
				game.sfx.play("step", -18.0)
	shake = maxf(shake - delta, 0.0)
	lunge = maxf(lunge - delta, 0.0)
	var base_y := 0.48 if is_crawling() else (0.65 if crouching else 1.5)
	var offset := sin(bob) * (0.07 if is_crawling() else 0.05) if moving else 0.0
	cam.position.y = lerpf(cam.position.y, base_y + offset, delta * 14.0)
	var target_tilt := 0.0
	if severed["leg_l"] and not severed["leg_r"]:
		target_tilt = -0.14
	elif severed["leg_r"] and not severed["leg_l"]:
		target_tilt = 0.14
	cam.rotation.z = lerpf(cam.rotation.z, target_tilt + sin(bob * 0.5) * 0.03 * panic_level, delta * 8.0)

	cam.h_offset = randf_range(-0.14, 0.14) * shake
	cam.v_offset = randf_range(-0.14, 0.14) * shake
	var fov := 75.0 + (9.0 if running and moving else 0.0) + lunge * 50.0 - panic_level * 17.0
	cam.fov = lerpf(cam.fov, fov, delta * 8.0)

	claw.position.z = -0.6 - sin(lunge / 0.35 * PI) * 0.45
	claw.position.y = -0.3 + offset * 0.5
	model.visible = third
	claw.visible = not third and not severed["arm_r"]

	if is_crawling():
		model.rotation.x = -1.25
		model.position.y = 0.25
	elif crouching:
		model.scale.y = 0.55
		model.rotation.x = 0.0
		model.position.y = 0.0
	else:
		model.scale.y = 1.0
		model.rotation.x = 0.0
		model.position.y = 0.0

	if third:
		_third_camera()
	else:
		cam.position.x = 0.0
		cam.position.z = 0.0
