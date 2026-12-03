extends Node
## Атмосфера взрослого ужаса: туннельное зрение, хроматическая аберрация, фантомы, ложные звуки за спиной.

const Models := preload("res://models.gd")
const Settings := preload("res://settings.gd")

const VIGNETTE := """
shader_type canvas_item;
uniform float fear = 0.0;
uniform float bleed = 0.0;
void fragment() {
	vec2 uv = UV;
	float d = distance(uv, vec2(0.5));
	float pulse = 0.04 * sin(TIME * (3.5 + fear * 9.0)) * fear;
	float edge = smoothstep(0.32 - fear * 0.18 + pulse, 0.72, d);
	float grain = fract(sin(dot(uv * (TIME * 1.7 + 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	float scan = sin(uv.y * 280.0 + TIME * 12.0) * 0.025 * fear;
	vec3 base_col = mix(vec3(0.03, 0.01, 0.04), vec3(0.38, 0.0, 0.02), clamp(bleed + fear * 0.45, 0.0, 1.0));
	float alpha = clamp(edge * (0.72 + fear * 0.28) + grain * (0.06 + fear * 0.12) + scan, 0.0, 0.94);
	COLOR = vec4(base_col + grain * 0.08, alpha);
}
"""

var game: Node
var screen: ShaderMaterial
var beat_t := 1.0
var whisper_t := 11.0
var vision_t := 18.0
var phantom_sound_t := 14.0
var flicker_t := 7.0
var flicker_left := 0.0
var vision: Node3D
var vision_head: Node3D
var vision_life := 0.0
var vision_seen_t := 0.0

func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = VIGNETTE
	screen = ShaderMaterial.new()
	screen.shader = shader
	rect.material = screen
	layer.add_child(rect)

func _process(delta: float) -> void:
	if game.over:
		return
	var nearest := 30.0
	for k in game.kids:
		nearest = minf(nearest, k.global_position.distance_to(game.player.global_position))
	var dist_fear := clampf(1.0 - nearest / 13.0, 0.0, 1.0)
	var energy_fear := clampf(1.0 - game.energy / 100.0, 0.0, 1.0)
	var limb_fear := 0.45 if game.player.has_any_limb_lost() else 0.0
	var fear := clampf(maxf(dist_fear, energy_fear) + limb_fear * 0.5, 0.0, 1.0)

	game.player.panic_level = lerpf(game.player.panic_level, fear, delta * 3.5)
	screen.set_shader_parameter("fear", game.player.panic_level)
	screen.set_shader_parameter("bleed", 0.65 if game.player.has_any_limb_lost() else 0.0)

	beat_t -= delta
	if beat_t <= 0.0:
		beat_t = lerpf(1.25, 0.34, game.player.panic_level)
		game.sfx.play("heart", lerpf(-15.0, 3.0, game.player.panic_level))

	whisper_t -= delta
	if whisper_t <= 0.0:
		whisper_t = randf_range(9.0, 18.0)
		game.sfx.play("whisper", -5.0)
		game.sfx.say(["Don't look behind you", "We brought the scissors", "Your limbs are ours", "It hurts in the light", "Run, little monster"].pick_random(), 1.65, 0.68)

	phantom_sound_t -= delta
	if phantom_sound_t <= 0.0 and Settings.scares:
		phantom_sound_t = randf_range(12.0, 24.0)
		var back_pos: Vector3 = game.player.global_position + game.player.global_transform.basis.z * 1.4
		game.sfx.play_at_pos(back_pos, "breath", 2.0)
		get_tree().create_timer(0.45).timeout.connect(func() -> void:
			if is_instance_valid(game) and not game.over:
				game.sfx.play_at_pos(back_pos, "step", -4.0))

	flicker_t -= delta
	if flicker_t <= 0.0 and Settings.scares:
		flicker_t = randf_range(4.5, 12.0)
		flicker_left = randf_range(0.35, 1.4)
		game.sfx.play("click", -12.0)
	if flicker_left > 0.0:
		flicker_left -= delta
		var on := randf() > 0.5 and flicker_left > 0.0
		for l in game.lamps:
			l.visible = not game.dark and (on or flicker_left <= 0.0)

	vision_t -= delta
	if vision_t <= 0.0 and Settings.scares:
		vision_t = randf_range(18.0, 32.0)
		_show_vision()

	if is_instance_valid(vision):
		vision_life -= delta
		if is_instance_valid(vision_head):
			vision_head.rotation.z = sin(Time.get_ticks_msec() * 0.015) * 0.35
		var to_v := vision.global_position - game.player.global_position
		var forward := -game.player.global_transform.basis.z
		if forward.angle_to(to_v) < 0.38:
			vision_seen_t += delta
			if fmod(vision_seen_t, 0.14) < 0.07:
				vision.global_position += (to_v.normalized() + Vector3.DOWN * 0.4) * delta * 4.5
		if vision_life <= 0.0 or vision_seen_t > 1.35 or to_v.length() < 3.0:
			vision.queue_free()
			vision = null
			flicker_left = 0.65
			game.sfx.play("breath", 1.0)

func _show_vision() -> void:
	if is_instance_valid(vision):
		return
	var forward: Vector3 = -game.player.global_transform.basis.z
	for i in 45:
		var p: Vector3 = game.random_cell()
		var to: Vector3 = p - game.player.global_position
		if to.length() > 6.5 and to.length() < 17.0 and forward.angle_to(to) < 0.55 and game.clear_line(p + Vector3(0, 1.6, 0), game.player.eye()):
			vision = Node3D.new()
			vision.position = p
			vision.look_at(game.player.global_position, Vector3.UP)
			game.add_child(vision)
			var black := Models.mat(Color(0.01, 0.0, 0.02), 1.0)
			Models.capsule(vision, 0.19, 2.1, Vector3(0, 1.05, 0), black)
			for side in [-1.0, 1.0]:
				Models.capsule(vision, 0.045, 1.25, Vector3(side * 0.26, 0.95, 0), black, Vector3(0, 0, side * 0.12))
			vision_head = Models.joint(vision, Vector3(0, 2.25, 0))
			Models.sphere(vision_head, 0.22, Vector3.ZERO, black, Vector3(0.85, 1.25, 0.9))
			for x in [-0.075, 0.075]:
				Models.sphere(vision_head, 0.026, Vector3(x, 0.04, -0.2), Models.mat(Color.WHITE, 0.2, Color(0.9, 0.95, 1.0)))
			vision_life = 3.2
			vision_seen_t = 0.0
			game.sfx.play("whisper", 1.0)
			return
