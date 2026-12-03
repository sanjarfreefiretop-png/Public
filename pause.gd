extends CanvasLayer
## Меню паузы (работает, пока игра остановлена).

const UI := preload("res://ui.gd")
const Net := preload("res://net.gd")
const Settings := preload("res://settings.gd")

var game: Node
var root: Control

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var box := UI.column(root, Color(0, 0, 0, 0.8))
	UI.label(box, "PAUSED", 48)
	UI.button(box, "Resume", toggle)
	UI.button(box, "Restart night", func() -> void:
		toggle()
		game.again(Settings.night))
	UI.button(box, "Main menu", func() -> void:
		get_tree().paused = false
		Net.online = false
		get_tree().change_scene_to_file("res://menu.tscn"))
	root.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE and not game.over:
		toggle()

func toggle() -> void:
	root.visible = not root.visible
	get_tree().paused = root.visible and not Net.online
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if root.visible else Input.MOUSE_MODE_CAPTURED
