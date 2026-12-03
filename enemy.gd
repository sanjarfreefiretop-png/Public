extends Node3D
## Дети: патруль -> расследование шума -> погоня -> расчленение монстра (18+) -> паника.

enum State { PATROL, INVESTIGATE, CHASE, PANIC, FLEE }

const Models := preload("res://models.gd")

var game: Node
var kind := "K"
var state: State = State.PATROL
var path: PackedVector3Array = PackedVector3Array()
var lamp: SpotLight3D
var body: Node3D
var limbs: Dictionary = {}
var memory := 0.0
var repath := 0.0
var flee_t := 0.0
var bubble_t := 5.0
var anim := 0.0
var voice_t := 4.0
var search := 0
var last_seen := Vector3.ZERO
var brave := false
var idx := 0
var target: Node3D
var chop_cd := 0.0
var twitch_t := 0.0

func _ready() -> void:
	body = Node3D.new()
	add_child(body)
	var colors := {"K": Color(1.0, 0.45, 0.2), "H": Color(0.2, 0.9, 0.4), "B": Color(0.25, 0.65, 1.0)}
	var c: Color = colors[kind]
	var s := 0.75 if kind == "H" else 1.0
	body.scale = Vector3(s, s, s)
	var hair := {"K": Color(0.25, 0.13, 0.05), "H": Color(0.75, 0.55, 0.2), "B": Color(0.08, 0.06, 0.05)}
	limbs = Models.child(body, c.darkened(0.2), hair[kind], kind)
	lamp = SpotLight3D.new()
	lamp.position = Vector3(0.25, 1.0, -0.3)
	lamp.light_color = Color(1.0, 0.95, 0.7)
	lamp.light_energy = 4.2
	lamp.spot_range = 11.5
	lamp.spot_angle = 28.0
	lamp.shadow_enabled = true
	add_child(lamp)

func sees(who: Node3D) -> bool:
	if game.under_bed(who) or game.elapsed < 15.0:
		return false
	var to: Vector3 = who.global_position - global_position
	var dist := to.length()
	if dist > 11.5:
		return false
	var forward := -global_transform.basis.z
	if dist > 1.8 and forward.angle_to(to) > deg_to_rad(34.0):
		return false
	return game.clear_line(global_position + Vector3(0, 1.2, 0), who.eye())

func pick_target() -> Node3D:
	var best: Node3D = null
	var score := INF
	for who in game.targets():
		var d: float = global_position.distance_to(who.global_position)
		if not sees(who):
			d += 100.0
		if d < score:
			score = d
			best = who
	return best

func puppet(pos: Vector3, yaw: float, new_state: int) -> void:
	var moved := global_position.distance_to(pos)
	global_position = pos
	rotation.y = yaw
	state = new_state as State
	anim += moved * 4.0
	var swing := sin(anim) * 0.7
	var scared := state == State.PANIC or state == State.FLEE
	limbs.legs[0].rotation.x = swing
	limbs.legs[1].rotation.x = -swing
	limbs.arms[0].rotation.x = 2.7 if scared else -swing
	limbs.arms[1].rotation.x = 2.7 if scared else 1.2
	lamp.visible = not scared

func hear(pos: Vector3, radius: float) -> void:
	if game.dark or state == State.CHASE or state == State.FLEE:
		return
	if global_position.distance_to(pos) <= radius:
		state = State.INVESTIGATE
		path = game.find_path(global_position, pos)

func set_dark(dark: bool) -> void:
	if state == State.FLEE:
		return
	state = State.PANIC if dark else State.PATROL
	path = PackedVector3Array()
	search = 0
	brave = dark and kind == "K" and randf() < 0.65
	if brave:
		path = game.path_to_switch(global_position)

func get_scared() -> void:
	if game.is_host():
		game.share_scared(idx)
	else:
		game.ask_scare_kid.rpc_id(1, idx)
	state = State.FLEE
	flee_t = 2.5
	path = game.flee_path(global_position)
	lamp.visible = false
	game.sfx.play_at(self, "scream", 4.0)
	game.sfx.play_at(self, "cry", 2.0)

func _chop_target(who: Node3D) -> void:
	chop_cd = 1.45
	var tw := create_tween()
	tw.tween_property(limbs.arms[0], "rotation:x", 2.3, 0.12)
	tw.tween_property(limbs.arms[0], "rotation:x", -0.8, 0.14)
	game.sfx.play_at(self, "giggle", 5.0)
	game.sfx.say(["Cut it off!", "Chop, chop!", "Hold still!", "Take its legs!"].pick_random(), 1.95, 1.15)
	game.dismember_target(who, global_position)

func _process(delta: float) -> void:
	if game.over:
		return
	chop_cd = maxf(chop_cd - delta, 0.0)
	twitch_t -= delta
	if twitch_t <= 0.0:
		twitch_t = randf_range(0.15, 0.6)
		if state == State.CHASE:
			limbs.head.rotation.z = randf_range(-0.38, 0.38)
		else:
			limbs.head.rotation.z = 0.0

	voice_t -= delta
	if voice_t <= 0.0 and state != State.FLEE:
		voice_t = randf_range(4.5, 10.0)
		if state == State.PANIC:
			game.sfx.play_at(self, "cry")
		elif state == State.CHASE:
			game.sfx.play_at(self, "giggle", 4.5)
		else:
			game.sfx.play_at(self, ["song", "giggle"].pick_random())
	if not game.is_host():
		return
	target = pick_target()
	if target == null:
		return
	var speed := 1.95
	if kind == "H":
		speed = 2.85
	speed *= game.night.speed
	match state:
		State.FLEE:
			speed = 5.5
			flee_t -= delta
			if flee_t <= 0.0:
				game.remove_kid(self)
				return
		State.PANIC:
			speed = 2.4
			lamp.visible = randf() < 0.12
			if brave:
				speed = 3.1
				if path.is_empty():
					brave = false
					if game.near_switch(global_position):
						game.message("A child turned the lights on!")
						game.set_dark(false)
						return
			if path.is_empty():
				path = game.flee_path(global_position)
			if kind == "H" and global_position.distance_to(target.global_position) < 3.0:
				get_scared()
		_:
			lamp.visible = true
			if sees(target):
				if state != State.CHASE:
					game.sfx.play_at(self, "squeak", 4.0)
					game.sfx.say("Found the monster! Cut it up!", 1.9, 1.2)
					game.alert_others(self)
					repath = 0.0
				state = State.CHASE
				memory = 3.5
				last_seen = target.global_position
				game.drain_target(target, 12.0 * delta)
			if state == State.CHASE:
				speed = (4.4 if kind == "H" else 4.0) * game.night.speed
				memory -= delta
				repath -= delta
				if repath <= 0.0:
					repath = 0.3
					path = game.find_path(global_position, target.global_position)
				if memory <= 0.0:
					state = State.INVESTIGATE
					search = 3
					path = game.find_path(global_position, last_seen)
				var near := global_position.distance_to(target.global_position)
				if near < 1.25 and chop_cd <= 0.0 and game.clear_line(global_position + Vector3(0, 0.5, 0), target.global_position + Vector3(0, 0.5, 0)):
					_chop_target(target)
				elif path.is_empty() and near < 3.2 and game.char_at(target.global_position) != "V":
					path = PackedVector3Array([target.global_position])
			elif path.is_empty():
				state = State.PATROL
				path = game.find_path(global_position, game.random_cell())
	if kind == "B":
		bubble_t -= delta
		if bubble_t <= 0.0 and not game.dark and state != State.FLEE:
			bubble_t = 7.0
			if global_position.distance_to(game.player.global_position) < 14.0:
				game.sfx.play("squeak", -10.0)
			game.bubbles(global_position)
			game.noise(global_position, 15.0)
	if game.elapsed < 15.0 and not game.dark:
		return
	if not path.is_empty():
		var wp := path[0]
		wp.y = 0.0
		var diff := wp - global_position
		if diff.length() <= speed * delta:
			global_position = wp
			path.remove_at(0)
		else:
			global_position += diff.normalized() * speed * delta
			rotation.y = lerp_angle(rotation.y, atan2(-diff.x, -diff.z), delta * 9.5)
		anim += delta * speed * 4.2
		body.position.y = absf(sin(anim)) * 0.05
	elif state == State.INVESTIGATE:
		if search > 0:
			search -= 1
			path = game.find_path(global_position, game.cell_near(global_position))
		else:
			state = State.PATROL
	var swing := sin(anim) * 0.75 if not path.is_empty() else 0.0
	var scared := state == State.PANIC or state == State.FLEE
	limbs.legs[0].rotation.x = swing
	limbs.legs[1].rotation.x = -swing
	if chop_cd <= 1.1:
		limbs.arms[0].rotation.x = 2.7 + swing * 0.4 if scared else (-swing * 1.2 if state == State.CHASE else -swing)
	limbs.arms[1].rotation.x = 2.7 - swing * 0.4 if scared else 1.2
	limbs.head.rotation.y = sin(anim * 0.35) * 0.35
	body.rotation.z = sin(anim * 1.5) * 0.1 if scared else 0.0
