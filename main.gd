extends Node3D
## «Ночь под кроватью: Хоррор наоборот» — уровень, фазы, ловушки, 18+ расчленение монстра детьми.

const Player := preload("res://player.gd")
const Enemy := preload("res://enemy.gd")
const Sfx := preload("res://sfx.gd")
const Horror := preload("res://horror.gd")
const Settings := preload("res://settings.gd")
const UI := preload("res://ui.gd")
const Pause := preload("res://pause.gd")
const Net := preload("res://net.gd")
const Avatar := preload("res://avatar.gd")
const Models := preload("res://models.gd")

const CELL := 3.0
const DARK_TIME := 15.0
const SWITCH_COOLDOWN := 25.0

const MAP := [
	"#####################",
	"#P....#.....#......S#",
	"#.###.#.###.#.####..#",
	"#.#S....#K..V....#..#",
	"#.#.###.#.#####.T#.##",
	"#...#...#.....#..G..#",
	"###.#.####.#..####..#",
	"#...V....#OOO.....#.#",
	"#.#####T.#OOO.###.#.#",
	"#.....#..#OOO.#H..V.#",
	"#.###.#.......#.###.#",
	"#..B#...###G###.....#",
	"#.#.###.#S....T.##K.#",
	"#S#.....#..#..D.....#",
	"#####################",
]

var dark := false
var over := false
var dark_left := 0.0
var cooldown := 0.0
var night_left := 0.0
var night: Dictionary = {}
var elapsed := 0.0
var bed_pos := Vector3.ZERO
var energy := 100.0
var player: CharacterBody3D
var sfx: Node
var horror: Node
var kids: Array = []
var avatars: Dictionary = {}
var pause_menu: CanvasLayer
var send_t := 0.0
var total_kids := 0
var grid := AStarGrid2D.new()
var free_cells: Array[Vector2i] = []
var lamps: Array[OmniLight3D] = []
var switches: Array = []
var guards: Array = []
var traps: Array = []
var dolls: Array = []
var decals: Array[MeshInstance3D] = []
var env: Environment
var hud: CanvasLayer
var info: Label
var hint: Label
var bar: ProgressBar
var flash: ColorRect
var end_panel: Control
var msg := ""
var msg_t := 0.0
var screen_shake := 0.0

func _ready() -> void:
	randomize()
	Settings.load_once()
	night = Settings.NIGHTS[Settings.night]
	night_left = night.time
	sfx = Sfx.new()
	add_child(sfx)
	_build_environment()
	_build_level()
	_build_hud()
	horror = Horror.new()
	horror.game = self
	add_child(horror)
	var pause := Pause.new()
	pause.game = self
	add_child(pause)
	pause_menu = pause
	if Net.online:
		player.pid = multiplayer.get_unique_id()
		multiplayer.peer_disconnected.connect(_on_left)
		multiplayer.server_disconnected.connect(_on_host_lost)
	message(night.title + ". You have 15 seconds before they start looking", 7.0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_setup_mobile_controls_if_needed()

func mat(color: Color, glow: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	if glow != Color.BLACK:
		m.emission_enabled = true
		m.emission = glow
	return m

func _mesh(parent: Node, mesh: Mesh, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi

func box(parent: Node, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(parent, b, pos, m)

func ball(parent: Node, radius: float, pos: Vector3, m: Material) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 12
	s.rings = 6
	return _mesh(parent, s, pos, m)

func solid(size: Vector3, pos: Vector3, m: Material, layer: int = 1) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.collision_layer = layer
	var cs := CollisionShape3D.new()
	var shp := BoxShape3D.new()
	shp.size = size
	cs.shape = shp
	sb.add_child(cs)
	box(sb, size, Vector3.ZERO, m)
	add_child(sb)
	return sb

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.005, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.fog_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_intensity = 2.8
	env.glow_enabled = true
	env.fog_light_color = Color(0.08, 0.04, 0.14)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_apply_light()

func _apply_light() -> void:
	env.ambient_light_color = Color(0.22, 0.24, 0.55) if dark else Color(0.5, 0.4, 0.45)
	env.ambient_light_energy = 0.06 if dark else 0.15
	env.fog_density = 0.095 if dark else 0.038
	for l in lamps:
		l.visible = not dark

func cell_pos(c: Vector2i) -> Vector3:
	return Vector3(c.x * CELL, 0.0, c.y * CELL)

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))

func char_at(p: Vector3) -> String:
	var c := cell_of(p)
	if c.y < 0 or c.y >= MAP.size() or c.x < 0 or c.x >= MAP[0].length():
		return "#"
	return MAP[c.y][c.x]

func _build_level() -> void:
	var w: int = MAP[0].length()
	var h: int = MAP.size()
	grid.region = Rect2i(0, 0, w, h)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	var pastel := [Color(0.95, 0.72, 0.8), Color(0.72, 0.85, 0.97), Color(0.76, 0.94, 0.8), Color(0.98, 0.91, 0.7)]
	var walls: Array = []
	for c in pastel:
		walls.append(Models.textured(c.darkened(0.16), 0.08, 3.0, Vector3(0.6, 0.6, 0.6)))
	var center := Vector3((w - 1) * CELL / 2.0, 0.0, (h - 1) * CELL / 2.0)
	solid(Vector3(w * CELL, 0.2, h * CELL), center + Vector3(0, -0.1, 0), Models.textured(Color(0.42, 0.27, 0.18), 0.04, 2.0, Vector3(0.15, 1.2, 1), 0.55))
	box(self, Vector3(w * CELL, 0.2, h * CELL), center + Vector3(0, 3.1, 0), Models.textured(Color(0.55, 0.52, 0.58), 0.2, 3.0, Vector3(0.5, 0.5, 0.5)))
	var spawns: Array = []
	for y in h:
		for x in w:
			var ch: String = MAP[y][x]
			var c := Vector2i(x, y)
			var p := cell_pos(c)
			if ch == "#":
				grid.set_point_solid(c, true)
				solid(Vector3(CELL, 3.0, CELL), p + Vector3(0, 1.5, 0), walls[(x / 4 + y / 3) % 4])
				continue
			if ch == "V":
				grid.set_point_solid(c, true)
				solid(Vector3(CELL, 2.0, CELL), p + Vector3(0, 2.0, 0), mat(Color(0.35, 0.35, 0.42)))
				continue
			free_cells.append(c)
			if x % 3 == 1 and y % 2 == 1:
				var l := OmniLight3D.new()
				l.position = p + Vector3(0, 2.7, 0)
				l.light_color = Color(1.0, 0.9, 0.78)
				l.light_energy = 0.6
				l.omni_range = 7.5
				l.shadow_enabled = true
				add_child(l)
				lamps.append(l)
				box(l, Vector3(0.8, 0.08, 0.8), Vector3(0, 0.27, 0), mat(Color.WHITE, Color(1.0, 0.9, 0.75)))
			match ch:
				"P":
					player = Player.new()
					player.game = self
					player.position = p
					player.rotation.y = -PI / 2.0
					add_child(player)
					bed_pos = p
					_build_bed(p)
				"K", "H", "B":
					spawns.append([ch, p])
				"O":
					for i in 45:
						var col: Color = pastel[i % 4]
						Models.sphere(self, 0.17, p + Vector3(randf_range(-1.4, 1.4), randf_range(0.1, 0.25), randf_range(-1.4, 1.4)), Models.mat(col.darkened(0.3), 0.2))
				"T":
					for i in 5:
						Models.block(self, p + Vector3(randf_range(-0.8, 0.8), 0.13, randf_range(-0.8, 0.8)), Color.from_hsv(i / 5.0, 0.75, 0.75), "ABCDE"[i])
					traps.append({"pos": p, "cd": 0.0})
				"S":
					var led: MeshInstance3D = Models.switch_box(self, p)
					switches.append({"pos": p, "led": led})
				"G":
					var g := solid(Vector3(CELL, 1.8, 0.9), p + Vector3(0, 0.9, 0), mat(Color(0.65, 0.42, 0.25)), 16)
					if MAP[y][x - 1] != "#" and MAP[y][x + 1] != "#":
						g.rotation.y = PI / 2.0
					g.get_child(1).visible = false
					Models.teddy(g)
					var cushion: StandardMaterial3D = Models.textured(Color(0.3, 0.4, 0.65), 0.2, 4.0, Vector3(3, 3, 3))
					for sx in [-1.15, 1.15]:
						for i in 3:
							Models.capsule(g, 0.29, 0.75, Vector3(sx, -0.62 + i * 0.52, 0), cushion, Vector3(0, 0, PI / 2.0))
					guards.append({"body": g, "pos": p, "cd": 0.0})
				"D":
					var d := Node3D.new()
					d.position = p
					add_child(d)
					Models.doll(d)
					var s := SpotLight3D.new()
					s.position = Vector3(0, 1.2, -0.35)
					s.light_color = Color(1.0, 0.4, 0.6)
					s.light_energy = 6.0
					s.spot_range = 10.0
					s.spot_angle = 18.0
					s.shadow_enabled = true
					d.add_child(s)
					dolls.append({"node": d, "light": s, "cd": 0.0})
	for sp in spawns:
		var e := Enemy.new()
		e.game = self
		e.kind = sp[0]
		e.position = sp[1]
		e.idx = kids.size()
		add_child(e)
		kids.append(e)
	total_kids = kids.size()

func _build_bed(p: Vector3) -> void:
	var wood: StandardMaterial3D = Models.textured(Color(0.3, 0.17, 0.09), 0.05, 3.0, Vector3(1, 6, 1), 0.5)
	var sheet: StandardMaterial3D = Models.textured(Color(0.5, 0.52, 0.65), 0.1, 3.0, Vector3(2, 2, 2))
	for x in [-1.15, 1.15]:
		for z in [-1.0, 1.0]:
			box(self, Vector3(0.16, 1.1, 0.16), p + Vector3(x, 0.55, z), wood)
	box(self, Vector3(2.5, 0.12, 2.2), p + Vector3(0, 1.0, 0), wood)
	box(self, Vector3(2.4, 0.25, 2.1), p + Vector3(0, 1.18, 0), sheet)
	box(self, Vector3(0.12, 0.9, 2.2), p + Vector3(-1.28, 1.45, 0), wood)
	Models.capsule(self, 0.17, 1.3, p + Vector3(-0.9, 1.42, 0), Models.mat(Color(0.85, 0.83, 0.8)), Vector3(PI / 2.0, 0, 0))
	var glow := OmniLight3D.new()
	glow.position = p + Vector3(0, 0.8, 0)
	glow.light_color = Color(0.5, 0.2, 0.8)
	glow.light_energy = 0.5
	glow.omni_range = 3.0
	add_child(glow)

func under_bed(who: Node3D = null) -> bool:
	if who == null:
		who = player
	return who.crouching and who.global_position.distance_to(bed_pos) < 1.3

func _label(pos: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	hud.add_child(l)
	return l

func _full_rect(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(r)
	return r

func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	flash = _full_rect(Color(1.0, 0.9, 0.6, 0.0))
	info = _label(Vector2(24, 18), 22)
	bar = ProgressBar.new()
	bar.position = Vector2(24, 110)
	bar.size = Vector2(300, 24)
	bar.show_percentage = false
	bar.modulate = Color(0.75, 0.5, 1.0)
	hud.add_child(bar)
	hint = _label(Vector2(24, 150), 20)
	_label(Vector2(24, 680), 16).text = "WASD move · Shift run · C crouch · E switch · F scare · V view · Esc menu"
	_label(Vector2(634, 345), 22).text = "+"
	end_panel = Control.new()
	end_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(end_panel)
	end_panel.visible = false

func spawn_blood_decal(pos: Vector3, radius: float) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius * 1.12
	cyl.height = 0.015
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.38, 0.0, 0.015)
	m.roughness = 0.12
	m.metallic = 0.15
	var mi := _mesh(self, cyl, Vector3(pos.x, 0.008, pos.z), m)
	decals.append(mi)
	if decals.size() > 75:
		var old := decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()

func is_host() -> bool:
	return not Net.online or multiplayer.is_server()

func paused_menu() -> bool:
	return pause_menu != null and pause_menu.root.visible

func targets() -> Array:
	var list: Array = []
	if player.alive:
		list.append(player)
	for a in avatars.values():
		if a.alive:
			list.append(a)
	return list

func drain_target(who: Node3D, amount: float) -> void:
	if who == player:
		drain(amount)
	else:
		remote_drain.rpc_id(who.pid, amount)

func dismember_target(who: Node3D, attacker_pos: Vector3) -> void:
	if who == player:
		_apply_local_dismember(attacker_pos)
	elif who.alive:
		remote_dismember.rpc_id(who.pid, attacker_pos)

func _apply_local_dismember(attacker_pos: Vector3) -> void:
	if not player.alive or over:
		return
	var order := ["arm_l", "leg_l", "arm_r", "leg_r"]
	for limb in order:
		if not player.severed[limb]:
			player.sever_limb(limb, attacker_pos)
			drain(22.0)
			return
	die("The children dismembered your monster body!")

func catch_target(who: Node3D, reason: String) -> void:
	if who == player:
		die(reason)
	elif who.alive:
		who.alive = false
		who.caught = true
		remote_die.rpc_id(who.pid, reason)

func die(reason: String) -> void:
	if not player.alive or over:
		return
	player.die()
	sfx.play("jump", -2.0)
	if not Net.online:
		finish(false, reason)
		return
	message(reason + " Watch your friends.", 6.0)
	if is_host():
		_check_team()
	else:
		report_death.rpc_id(1)

func _check_team() -> void:
	if targets().is_empty():
		finish(false, "The whole team was dismembered")

func request_scare() -> void:
	if is_host():
		scare_around(player)
	else:
		ask_scare.rpc_id(1)

func share_scared(idx: int) -> void:
	if Net.online:
		kid_scared.rpc(idx)

func _kid(idx: int) -> Node:
	for k in kids:
		if k.idx == idx:
			return k
	return null

func _avatar(id: int) -> Node3D:
	if not avatars.has(id):
		var a := Avatar.new()
		a.pid = id
		a.position = bed_pos
		add_child(a)
		avatars[id] = a
	return avatars[id]

func _on_left(id: int) -> void:
	if avatars.has(id):
		avatars[id].queue_free()
		avatars.erase(id)
	if is_host():
		_check_team()

func _on_host_lost() -> void:
	Net.online = false
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")

func _sync(delta: float) -> void:
	send_t -= delta
	if not Net.online or send_t > 0.0:
		return
	send_t = 0.05
	pose.rpc(player.global_position, player.rotation.y, player.crouching, player.alive)
	if is_host():
		var list: Array = []
		for k in kids:
			list.append([k.idx, k.global_position, k.rotation.y, int(k.state)])
		var doll_list: Array = []
		for d in dolls:
			doll_list.append([d.node.global_position, d.node.rotation.y])
		world.rpc(list, doll_list, night_left, dark_left, cooldown, elapsed)

@rpc("any_peer", "unreliable_ordered")
func pose(pos: Vector3, yaw: float, crouch: bool, living: bool) -> void:
	var a: Avatar = _avatar(multiplayer.get_remote_sender_id())
	a.pose(pos, yaw, crouch)
	if a.alive and not living and not a.caught:
		a.burst()
		sfx.play("squish", 0.0)
		sfx.play("jump", -4.0)
	a.alive = living and not a.caught
	a.visible = a.alive

@rpc("authority", "unreliable_ordered")
func world(list: Array, doll_list: Array, n_left: float, d_left: float, cd: float, el: float) -> void:
	night_left = n_left
	dark_left = d_left
	cooldown = cd
	elapsed = el
	for item in list:
		var k := _kid(item[0])
		if k:
			k.puppet(item[1], item[2], item[3])
	for i in mini(doll_list.size(), dolls.size()):
		dolls[i].node.global_position = doll_list[i][0]
		dolls[i].node.rotation.y = doll_list[i][1]

@rpc("authority", "reliable")
func remote_dark(value: bool) -> void:
	set_dark(value)

@rpc("authority", "unreliable")
func remote_drain(amount: float) -> void:
	drain(amount)

@rpc("authority", "reliable")
func remote_dismember(attacker_pos: Vector3) -> void:
	_apply_local_dismember(attacker_pos)

@rpc("authority", "reliable")
func remote_die(reason: String) -> void:
	die(reason)

@rpc("any_peer", "reliable")
func report_death() -> void:
	if is_host():
		var a := _avatar(multiplayer.get_remote_sender_id())
		a.alive = false
		a.caught = true
		_check_team()

@rpc("any_peer", "reliable")
func ask_scare() -> void:
	var a := _avatar(multiplayer.get_remote_sender_id())
	if is_host() and dark and a.alive:
		scare_around(a)

@rpc("any_peer", "reliable")
func ask_scare_kid(idx: int) -> void:
	if is_host():
		var k := _kid(idx)
		if k:
			k.get_scared()

@rpc("any_peer", "reliable")
func ask_switch() -> void:
	if is_host() and not dark and cooldown <= 0.0:
		set_dark(true)

@rpc("any_peer", "unreliable")
func ask_noise(pos: Vector3, radius: float) -> void:
	if is_host():
		noise(pos, radius)

@rpc("authority", "reliable")
func kid_scared(idx: int) -> void:
	var k := _kid(idx)
	if k:
		sfx.play_at(k, "scream", 4.0)

@rpc("authority", "reliable")
func kid_gone(idx: int) -> void:
	var k := _kid(idx)
	if k:
		kids.erase(k)
		k.queue_free()
		message("A child ran away! Left: %d" % kids.size())

@rpc("authority", "reliable")
func remote_finish(win: bool, reason: String) -> void:
	_end(win, reason)

@rpc("authority", "call_local", "reliable")
func restart(n: int) -> void:
	Settings.night = n
	get_tree().paused = false
	get_tree().reload_current_scene()

func again(n: int) -> void:
	if not Net.online:
		restart(n)
	elif is_host():
		restart.rpc(n)
	else:
		message("Only the host can restart")

func shake_screen(amount: float) -> void:
	screen_shake = maxf(screen_shake, amount)

func message(text: String, time: float = 2.5) -> void:
	msg = text
	msg_t = time

func clear_line(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1 | 16)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	var a := cell_of(from)
	var b := cell_of(to)
	if not grid.is_in_boundsv(a) or not grid.is_in_boundsv(b):
		return result
	if grid.is_point_solid(a) or grid.is_point_solid(b):
		return result
	for c in grid.get_id_path(a, b):
		result.append(cell_pos(c))
	if result.size() > 1 and from.distance_to(result[1]) <= CELL:
		result.remove_at(0)
	return result

func random_cell() -> Vector3:
	return cell_pos(free_cells.pick_random())

func flee_path(from: Vector3) -> PackedVector3Array:
	var best := from
	var score := -1.0
	for i in 6:
		var p := random_cell()
		var d := p.distance_to(player.global_position)
		if d > score:
			score = d
			best = p
	return find_path(from, best)

func noise(pos: Vector3, radius: float) -> void:
	if dark:
		return
	if not is_host():
		ask_noise.rpc_id(1, pos, radius)
		return
	for k in kids:
		k.hear(pos, radius)

func drain(amount: float) -> void:
	if dark or over or not player.alive:
		return
	energy = maxf(energy - amount * night.drain, 0.0)
	flash.color = Color(0.55, 0.0, 0.02, 0.2)
	if energy <= 0.0:
		die("Your shadow body collapsed from blood and light loss.")

func use_switch() -> void:
	for s in switches:
		if player.global_position.distance_to(s.pos) < 2.2:
			if dark:
				message("The lights are already off")
			elif cooldown > 0.0:
				message("Switch recharging: %d s" % ceili(cooldown))
			elif is_host():
				set_dark(true)
			else:
				ask_switch.rpc_id(1)
			return
	message("No switch nearby")

func set_dark(value: bool) -> void:
	dark = value
	if Net.online and is_host():
		remote_dark.rpc(value)
	if dark:
		dark_left = DARK_TIME
		message("DARKNESS! Now you are the hunter")
	else:
		cooldown = SWITCH_COOLDOWN
		message("The lights are back. Hide before they cut you!")
	_apply_light()
	sfx.play("click", 0.0)
	player.shake = 0.35
	for k in kids:
		k.set_dark(dark)
	for g in guards:
		g.body.collision_layer = 0 if dark else 16
		g.body.scale.y = 0.35 if dark else 1.0
		g.body.position.y = 0.32 if dark else 0.9

func scare_around(who: Node3D) -> void:
	var count := 0
	for k in kids:
		if k.state == Enemy.State.FLEE:
			continue
		if k.global_position.distance_to(who.global_position) < 4.5 and clear_line(k.global_position + Vector3(0, 0.8, 0), who.eye()):
			k.get_scared()
			count += 1
	if count == 0 and who == player:
		message("Nobody nearby...")

func remove_kid(kid: Node) -> void:
	if Net.online:
		kid_gone.rpc(kid.idx)
	kids.erase(kid)
	kid.queue_free()
	message("A child ran away! Left: %d" % kids.size())
	if kids.is_empty():
		finish(true, "You scared all the children away!")

func alert_others(source: Node3D) -> void:
	for k in kids:
		if k != source:
			k.hear(source.target.global_position, 18.0)

func cell_near(from: Vector3) -> Vector3:
	var options: Array[Vector3] = []
	for c in free_cells:
		if cell_pos(c).distance_to(from) < 7.0:
			options.append(cell_pos(c))
	return options.pick_random() if not options.is_empty() else random_cell()

func path_to_switch(from: Vector3) -> PackedVector3Array:
	var best := PackedVector3Array()
	for s in switches:
		var p := find_path(from, s.pos)
		if not p.is_empty() and (best.is_empty() or p.size() < best.size()):
			best = p
	return best

func near_switch(pos: Vector3) -> bool:
	for s in switches:
		if pos.distance_to(s.pos) < 1.0:
			return true
	return false

func stalk(d: Dictionary, delta: float) -> void:
	var node: Node3D = d.node
	if not night.doll or elapsed < 30.0:
		return
	var prey: Node3D = null
	var best := INF
	for who in targets():
		var to: Vector3 = node.global_position - who.global_position
		var facing: Vector3 = -who.global_transform.basis.z
		if facing.angle_to(to) < 0.9 and clear_line(node.global_position + Vector3(0, 1.1, 0), who.eye()):
			return
		if not under_bed(who) and to.length() < best:
			best = to.length()
			prey = who
	if prey == null:
		return
	var path := find_path(node.global_position, prey.global_position)
	if path.is_empty():
		return
	var goal := prey.global_position
	if node.global_position.distance_to(goal) > CELL:
		goal = path[0]
	node.global_position = node.global_position.move_toward(Vector3(goal.x, 0, goal.z), 1.45 * delta)
	if node.global_position.distance_to(prey.global_position) < 0.95:
		dismember_target(prey, node.global_position)

func bubbles(pos: Vector3) -> void:
	for i in 6:
		var m := mat(Color(0.7, 0.9, 1.0, 0.4), Color(0.2, 0.35, 0.45))
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var b := ball(self, randf_range(0.07, 0.16), pos + Vector3(0, 1.2, 0), m)
		var t := b.create_tween()
		t.tween_property(b, "position", b.position + Vector3(randf_range(-1, 1), randf_range(0.5, 1.4), randf_range(-1, 1)), 2.0)
		t.tween_callback(b.queue_free)

func finish(win: bool, reason: String) -> void:
	if over or not is_host():
		return
	if Net.online:
		remote_finish.rpc(win, reason)
	_end(win, reason)

func _end(win: bool, reason: String) -> void:
	if over:
		return
	over = true
	if not win:
		await get_tree().create_timer(2.4).timeout
	_show_end(win, reason)

func _show_end(win: bool, reason: String) -> void:
	if win:
		Settings.unlocked = maxi(Settings.unlocked, mini(Settings.night + 1, 3))
		Settings.save()
	end_panel.visible = true
	var column := UI.column(end_panel, Color(0.03, 0.01, 0.06, 0.92))
	var title := "DISMEMBERED"
	if win:
		title = "YOU SURVIVED EVERY NIGHT" if Settings.night == 3 else "DAWN"
	UI.label(column, title, 52, Color(0.8, 0.08, 0.12))
	UI.label(column, "%s
Children scared: %d of %d
Time: %d s" % [reason, total_kids - kids.size(), total_kids, int(elapsed)], 24)
	if win and Settings.night < 3:
		UI.button(column, "Next night", func() -> void: again(Settings.night + 1))
	UI.button(column, "Retry", func() -> void: again(Settings.night))
	UI.button(column, "Main menu", func() -> void: get_tree().change_scene_to_file("res://menu.tscn"))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R:
			again(Settings.night)
	elif event is InputEventMouseButton and event.pressed and not over and not paused_menu():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	if over:
		return
	_sync(delta)
	if is_host():
		night_left -= delta
		elapsed += delta
		if night_left <= 0.0:
			finish(true, "The night is over. You survived")
			return
		if dark:
			dark_left -= delta
			if dark_left <= 0.0:
				set_dark(false)
		else:
			cooldown = maxf(cooldown - delta, 0.0)
	if dark and player.alive:
		energy = minf(energy + 8.0 * delta, 100.0)
	for t in traps:
		t.cd = maxf(t.cd - delta, 0.0)
		if t.cd == 0.0 and not player.crouching and player.global_position.distance_to(t.pos) < 1.2:
			t.cd = 6.0
			sfx.play("squeak", 0.0)
			noise(t.pos, 20.0)
			message("A toy squeaked!")
	for g in guards:
		g.cd = maxf(g.cd - delta, 0.0)
		if not dark and g.cd == 0.0 and player.global_position.distance_to(g.pos) < 3.2:
			g.cd = 5.0
			sfx.play("squeak", -3.0)
			noise(g.pos, 18.0)
			message("The plush guard is noisy. In the dark it lets you pass")
	for d in dolls:
		var node: Node3D = d.node
		d.light.visible = not dark
		d.cd = maxf(d.cd - delta, 0.0)
		if dark:
			continue
		if is_host():
			stalk(d, delta)
			var look: Vector3 = player.global_position - node.global_position
			node.rotation.y = lerp_angle(node.rotation.y, atan2(-look.x, -look.z) + sin(Time.get_ticks_msec() / 900.0) * 0.4, delta * 1.5)
		var to: Vector3 = player.global_position - node.global_position
		if not under_bed() and to.length() < 10.0 and (-node.global_transform.basis.z).angle_to(to) < deg_to_rad(18.0) and clear_line(node.global_position + Vector3(0, 1.2, 0), player.eye()):
			drain(9.0 * delta)
			if d.cd == 0.0:
				d.cd = 3.0
				sfx.play("squeak", -6.0)
				noise(player.global_position, 25.0)
	for s in switches:
		var color := Color.GREEN
		if dark:
			color = Color.BLUE
		elif cooldown > 0.0:
			color = Color.RED
		s.led.material_override.albedo_color = color
		s.led.material_override.emission = color

func _process(delta: float) -> void:
	flash.color.a = maxf(flash.color.a - delta * 0.85, 0.0)
	if screen_shake > 0.0:
		screen_shake = maxf(screen_shake - delta, 0.0)
		var cam := get_viewport().get_camera_3d()
		if cam:
			cam.h_offset = randf_range(-0.45, 0.45) * screen_shake
			cam.v_offset = randf_range(-0.45, 0.45) * screen_shake
	msg_t -= delta
	var phase := "DARK %d s" % ceili(dark_left) if dark else "LIGHT"
	var board := "ready" if cooldown <= 0.0 else "%d s" % ceili(cooldown)
	var limbs_lost := 0
	for k in ["arm_l", "arm_r", "leg_l", "leg_r"]:
		if player.severed[k]:
			limbs_lost += 1
	var body_status := "INTACT" if limbs_lost == 0 else ("CRIPPLED (%d/4 lost)" % limbs_lost)
	info.text = "Phase: %s    Switch: %s    Body: %s
Until dawn: %d:%02d    Children: %d of %d
Shadow energy: %d" % [phase, board, body_status, int(night_left) / 60, int(night_left) % 60, kids.size(), total_kids, ceili(energy)]
	bar.value = energy
	hint.text = msg if msg_t > 0.0 else ""

func _setup_mobile_controls_if_needed() -> void:
	if not (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios") or DisplayServer.is_touchscreen_available()):
		return
	var canvas := CanvasLayer.new()
	canvas.name = "MobileHUD"
	add_child(canvas)

	var make_btn := func(label_text: String, pos: Vector2, sz: Vector2, cb: Callable) -> Button:
		var b := Button.new()
		b.text = label_text
		b.position = pos
		b.size = sz
		b.modulate = Color(1, 1, 1, 0.82)
		b.pressed.connect(cb)
		canvas.add_child(b)
		return b

	var vp := get_viewport().get_visible_rect().size
	var base_y := vp.y - 165.0
	make_btn.call("↑", Vector2(95, base_y - 65), Vector2(68, 60), func(): Input.action_press("move_forward"))
	make_btn.call("↓", Vector2(95, base_y + 65), Vector2(68, 60), func(): Input.action_press("move_backward"))
	make_btn.call("←", Vector2(20, base_y), Vector2(68, 60), func(): Input.action_press("move_left"))
	make_btn.call("→", Vector2(170, base_y), Vector2(68, 60), func(): Input.action_press("move_right"))

	make_btn.call("СВЕТ [E]", Vector2(vp.x - 240, base_y - 65), Vector2(105, 55), func(): use_switch())
	make_btn.call("ПУГАТЬ [F]", Vector2(vp.x - 125, base_y - 65), Vector2(108, 55), func():
		if player and player.has_method("scare"):
			player.scare())
	make_btn.call("БЕГ", Vector2(vp.x - 240, base_y), Vector2(105, 55), func(): Input.action_press("sprint"))
	make_btn.call("ПРИСЕД", Vector2(vp.x - 125, base_y), Vector2(108, 55), func():
		if player and "crouching" in player:
			player.crouching = not player.crouching)
