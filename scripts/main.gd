extends Control

@onready var status: Label = $Margin/VBox/Status
@onready var room_edit: LineEdit = $Margin/VBox/RoomRow/RoomCode
@onready var url_edit: LineEdit = $Margin/VBox/UrlRow/Url

var session: Node


func _ready() -> void:
	$Margin/VBox/Buttons/Host.pressed.connect(_on_host)
	$Margin/VBox/Buttons/Join.pressed.connect(_on_join)
	$Margin/VBox/Buttons/List.pressed.connect(_on_list)
	$Margin/VBox/Buttons/Leave.pressed.connect(_on_leave)
	url_edit.text = "ws://127.0.0.1:8080/v1/signal"
	if not ClassDB.class_exists("WebRTCEnetSession"):
		status.text = "WebRTCEnetSession missing. Build with module_games_enet_webrtc_enabled=yes."
		return
	session = ClassDB.instantiate("WebRTCEnetSession")
	add_child(session)
	session.set_force_relay(true)
	session.session_ready.connect(_on_ready)
	session.failed.connect(func(reason: String) -> void: status.text = "Failed: %s" % reason)
	session.rooms_listed.connect(func(rooms: Array) -> void: status.text = "Rooms: %s" % str(rooms))
	session.using_relay.connect(func(id: int) -> void: status.text += "\nrelay peer %d" % id)
	status.text = "Ready. Start blazium-signal, then Host or Join."
	var args := OS.get_cmdline_user_args()
	if args.has("--host-and-quit"):
		_on_host()


func _on_host() -> void:
	session.configure(url_edit.text, "webrtc-enet-module-test", "")
	session.create_room("interactive", 8)


func _on_join() -> void:
	session.configure(url_edit.text, "webrtc-enet-module-test", "")
	session.join_room(room_edit.text)


func _on_list() -> void:
	session.configure(url_edit.text, "webrtc-enet-module-test", "")
	session.list_rooms()


func _on_leave() -> void:
	session.close()
	status.text = "Closed."


func _on_ready(fake_ip: String, fake_port: int, code: String) -> void:
	room_edit.text = code
	var peer: Object = session.get_peer()
	if peer:
		multiplayer.multiplayer_peer = peer
	status.text = "session_ready ip=%s port=%d room=%s" % [fake_ip, fake_port, code]
	if OS.get_cmdline_user_args().has("--host-and-quit"):
		print("ROOM_CODE=%s" % code)
		get_tree().quit()
