extends Control
## Главное меню, выбор ночи, настройки, обучение.

const Settings := preload("res://settings.gd")
const UI := preload("res://ui.gd")
const Net := preload("res://net.gd")

var page: Control
var status: Label

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Settings.load_once()
	Net.online = false
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	multiplayer.peer_connected.connect(_count)
	multiplayer.peer_disconnected.connect(_count)
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_failed)
	show_main()

func new_page() -> VBoxContainer:
	if page:
		page.queue_free()
	page = Control.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(page)
	return UI.column(page, Color(0.03, 0.01, 0.06))

func show_main() -> void:
	var box := new_page()
	var title := UI.label(box, "NIGHT UNDER THE BED", 64, Color(0.8, 0.1, 0.15))
	UI.label(box, "Reverse horror", 26, Color(0.7, 0.6, 0.85))
	UI.button(box, "New game", func() -> void: start(1))
	if Settings.unlocked > 1:
		UI.button(box, "Continue: night %d" % Settings.unlocked, func() -> void: start(Settings.unlocked))
	UI.button(box, "Play with friends", show_network)
	UI.button(box, "Select night", show_nights)
	UI.button(box, "How to play", show_help)
	UI.button(box, "Settings", show_settings)
	UI.button(box, "Quit", func() -> void: get_tree().quit())
	var t := title.create_tween().set_loops()
	t.tween_property(title, "modulate:a", 0.45, 1.8)
	t.tween_property(title, "modulate:a", 1.0, 0.15)

func show_nights() -> void:
	var box := new_page()
	UI.label(box, "Select night", 40)
	for n in [1, 2, 3]:
		var b := UI.button(box, Settings.NIGHTS[n].title, start.bind(n))
		b.disabled = n > Settings.unlocked
	UI.button(box, "Back", show_main)

func show_help() -> void:
	var box := new_page()
	UI.label(box, "How to play", 40)
	UI.label(box, "You start under your bed. Crouch there and you are invisible.\nHide in the light. Press E at a switch box to bring the dark.\nIn the dark, get close to the children and press F.\nWin: scare them all away or survive until dawn.\n\nWASD move, Shift run, C crouch, E switch,\nF scare, Esc pause", 22)
	UI.button(box, "Back", show_main)

func show_settings() -> void:
	var box := new_page()
	UI.label(box, "Settings", 40)
	slider(box, "Volume", 0.0, 1.0, Settings.volume, func(v: float) -> void:
		Settings.volume = v
		Settings.apply())
	slider(box, "Mouse sensitivity", 0.3, 2.5, Settings.sens, func(v: float) -> void: Settings.sens = v)
	toggle(box, "Fullscreen", Settings.fullscreen, func(v: bool) -> void:
		Settings.fullscreen = v
		Settings.apply())
	toggle(box, "Jumpscares and flickering", Settings.scares, func(v: bool) -> void: Settings.scares = v)
	UI.button(box, "Save and back", func() -> void:
		Settings.save()
		show_main())

func slider(box: Node, text: String, low: float, high: float, value: float, changed: Callable) -> void:
	UI.label(box, text, 20)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(360, 24)
	s.value_changed.connect(changed)
	box.add_child(s)

func toggle(box: Node, text: String, value: bool, changed: Callable) -> void:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = value
	c.toggled.connect(changed)
	box.add_child(c)

func start(n: int) -> void:
	Settings.night = n
	var box := new_page()
	UI.label(box, Settings.NIGHTS[n].title, 44, Color(0.8, 0.1, 0.15))
	UI.label(box, Settings.NIGHTS[n].story, 24)
	UI.label(box, "The first load may take a few seconds.", 16, Color(0.6, 0.6, 0.6))
	UI.button(box, "Enter the room", func() -> void: get_tree().change_scene_to_file("res://main.tscn"))
	UI.button(box, "Back", show_main)

# ---------- игра с друзьями ----------

func show_network() -> void:
	var box := new_page()
	UI.label(box, "Play with friends (up to 4)", 36)
	UI.button(box, "Host a game", host)
	var ip := LineEdit.new()
	ip.placeholder_text = "Host IP address, e.g. 192.168.1.5"
	ip.custom_minimum_size = Vector2(360, 44)
	box.add_child(ip)
	UI.button(box, "Join", func() -> void: join(ip.text.strip_edges()))
	UI.button(box, "Back", func() -> void: get_tree().reload_current_scene())

func lobby(text: String) -> VBoxContainer:
	var box := new_page()
	status = UI.label(box, text, 24)
	return box

func host() -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(Net.PORT, Net.MAX_FRIENDS) != OK:
		var failed := lobby("Could not open port %d" % Net.PORT)
		UI.button(failed, "Back", func() -> void: get_tree().reload_current_scene())
		return
	multiplayer.multiplayer_peer = peer
	Net.online = true
	var addresses: Array[String] = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127."):
			addresses.append(a)
	var box := lobby("Friends connected: 0")
	UI.label(box, "Your IP: " + ", ".join(addresses), 20)
	for n in range(1, Settings.unlocked + 1):
		UI.button(box, "Start: " + Settings.NIGHTS[n].title, func() -> void: begin.rpc(n))
	UI.button(box, "Cancel", func() -> void: get_tree().reload_current_scene())

func _connected() -> void:
	status.text = "Connected. Waiting for the host to start..."

func _failed() -> void:
	status.text = "Connection failed"

func join(address: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	var ok := address != "" and peer.create_client(address, Net.PORT) == OK
	var box := lobby("Connecting..." if ok else "Enter a valid IP address")
	if ok:
		multiplayer.multiplayer_peer = peer
		Net.online = true
	UI.button(box, "Cancel", func() -> void: get_tree().reload_current_scene())

func _count(_id: int) -> void:
	if Net.online and multiplayer.is_server() and is_instance_valid(status):
		status.text = "Friends connected: %d" % multiplayer.get_peers().size()

@rpc("authority", "call_local", "reliable")
func begin(n: int) -> void:
	Settings.night = n
	# после старта новые игроки не принимаются
	if multiplayer.is_server():
		multiplayer.multiplayer_peer.refuse_new_connections = true
	get_tree().change_scene_to_file("res://main.tscn")
