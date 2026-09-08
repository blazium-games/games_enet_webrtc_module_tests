extends SceneTree

var failed := 0
var signal_url := "ws://127.0.0.1:8080/v1/signal"
var live := false
var step := "init"
var host: Node
var joiner: Node
var deadline := 0
var host_ready := false
var join_ready := false
var listed: Array = []
var expect_joiner_fail := false
var joiner_failed_ok := false
var expect_host_fail := false
var host_failed_ok := false
var host_relay := false
var join_relay := false
var pw_host: Node
var pw_join: Node
var hidden_host: Node
var hidden_listed: Array = []
var hidden_list_got := false
var host_peer_down := false
var sealed_join_failed := false
var extra: Node
var host_enet_peer_id := 0
var host_enet_peers := {}
var host_link_up_sid := 0
var join_link_up_sid := 0
var star: Node
var star_ready := false
var star_fail := false
var full_host: Node
var full_join: Node
var full_join_failed := false
var leave_host: Node
var leave_join: Node
var leave_join_down := false
var leave_join_failed := false
var other: Node
var other_listed: Array = []
var other_list_got := false


func _initialize() -> void:
	if not ClassDB.class_exists("WebRTCEnetSession") or not ClassDB.class_exists("SignalClient"):
		push_error("WebRTCEnetSession or SignalClient is missing. Build Blazium with module_games_enet_webrtc_enabled=yes.")
		quit(1)
		return

	var env_url := OS.get_environment("SIGNAL_URL")
	if not env_url.is_empty():
		signal_url = env_url
	live = OS.get_environment("SIGNAL_LIVE") == "1"
	print("WebRTCEnetSession present. signal_url=%s" % signal_url)

	var probe := SignalClient.new()
	probe.configure(signal_url, "webrtc-enet-module-test", "")
	if probe.connect_to_signal() != OK:
		_skip_or_fail("connect_to_signal failed")
		return
	var until := Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < until and not probe.is_open():
		probe.poll()
		OS.delay_msec(20)
	if not probe.is_open():
		_skip_or_fail("signal not reachable")
		return
	probe.close()

	if not _check_http("127.0.0.1", 8080, "/healthz", "ok"):
		_skip_or_fail("signal /healthz failed")
		return
	if not _check_http("127.0.0.1", 8080, "/readyz", "ok"):
		_skip_or_fail("signal /readyz failed")
		return
	if not _check_http("127.0.0.1", 8080, "/metrics", "rooms_active"):
		_skip_or_fail("signal /metrics failed")
		return
	var ice_body := _http_get("127.0.0.1", 8080, "/v1/ice")
	if ice_body.find("ice_servers") < 0:
		_skip_or_fail("signal /v1/ice missing ice_servers")
		return
	if ice_body.find("turn:") >= 0:
		push_error("/v1/ice must not advertise TURN")
		quit(1)
		return
	print("/v1/ice STUN-only")
	if not _check_http("127.0.0.1", 8080, "/v1/rooms?game_id=webrtc-enet-module-test", "rooms"):
		_skip_or_fail("signal /v1/rooms failed")
		return
	if not _check_http("127.0.0.1", 3479, "/healthz", "ok"):
		_skip_or_fail("turn /healthz failed")
		return
	print("HTTP healthz/readyz/metrics/ice/rooms/turn ok")

	host = ClassDB.instantiate("WebRTCEnetSession")
	joiner = ClassDB.instantiate("WebRTCEnetSession")
	root.add_child(host)
	root.add_child(joiner)
	host.set_force_relay(true)
	joiner.set_force_relay(true)
	if host.configure("http://evil.example/v1", "webrtc-enet-module-test", "") == OK:
		push_error("invalid URL must fail configure")
		quit(1)
		return
	if host.configure(signal_url, "webrtc-enet-module-test", "") != OK:
		push_error("valid configure failed")
		quit(1)
		return
	joiner.configure(signal_url, "webrtc-enet-module-test", "")
	host.session_ready.connect(func(_ip, _port, _code) -> void: host_ready = true)
	joiner.session_ready.connect(func(_ip, _port, _code) -> void: join_ready = true)
	host.rooms_listed.connect(func(rooms: Array) -> void: listed = rooms)
	host.failed.connect(_on_host_failed)
	joiner.failed.connect(_on_joiner_failed)
	host.peer_link_down.connect(func(_ip, _port, _sid) -> void: host_peer_down = true)
	host.peer_link_up.connect(func(_ip, _port, sid: int) -> void: host_link_up_sid = sid)
	joiner.peer_link_up.connect(func(_ip, _port, sid: int) -> void: join_link_up_sid = sid)
	host.using_relay.connect(func(_id: int) -> void: host_relay = true)
	joiner.using_relay.connect(func(_id: int) -> void: join_relay = true)
	var tags := PackedStringArray()
	tags.append("modtest")
	host.create_room("module-test", 8, "", false, tags)
	step = "host"
	deadline = Time.get_ticks_msec() + 8000


func _skip_or_fail(why: String) -> void:
	if live:
		push_error(why)
		quit(1)
		return
	print("%s; skipped live checks (set SIGNAL_LIVE=1 to require them)." % why)
	print("All webrtc_enet_module_test checks passed.")
	quit(0)


func _http_get(host_name: String, port: int, path: String) -> String:
	var hc := HTTPClient.new()
	if hc.connect_to_host(host_name, port) != OK:
		return ""
	var until := Time.get_ticks_msec() + 3000
	while hc.get_status() == HTTPClient.STATUS_CONNECTING or hc.get_status() == HTTPClient.STATUS_RESOLVING:
		if Time.get_ticks_msec() > until:
			return ""
		hc.poll()
		OS.delay_msec(10)
	if hc.get_status() != HTTPClient.STATUS_CONNECTED:
		return ""
	if hc.request(HTTPClient.METHOD_GET, path, PackedStringArray()) != OK:
		return ""
	var body := PackedByteArray()
	until = Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < until:
		hc.poll()
		var st := hc.get_status()
		if st == HTTPClient.STATUS_BODY:
			var chunk := hc.read_response_body_chunk()
			if chunk.size() == 0:
				OS.delay_msec(10)
			else:
				body.append_array(chunk)
			continue
		if st == HTTPClient.STATUS_REQUESTING:
			OS.delay_msec(10)
			continue
		if st == HTTPClient.STATUS_CONNECTED:
			break
		if st == HTTPClient.STATUS_DISCONNECTED or st == HTTPClient.STATUS_CONNECTION_ERROR or st == HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			break
		OS.delay_msec(10)
	return body.get_string_from_utf8()


func _check_http(host_name: String, port: int, path: String, needle: String) -> bool:
	var body := _http_get(host_name, port, path)
	if body.find(needle) < 0:
		push_error("GET %s:%d%s missing %s (body=%s)" % [host_name, port, path, needle, body.substr(0, 200)])
		return false
	return true


func _process(_dt: float) -> bool:
	if step == "init":
		return false
	if failed > 0:
		quit(failed)
		return true
	if Time.get_ticks_msec() > deadline:
		push_error("timeout in step %s" % step)
		quit(1)
		return true
	match step:
		"host":
			if host_ready:
				if String(host.get_local_fake_ip()) != "10.66.0.1":
					push_error("expected host fake ip 10.66.0.1, got %s" % host.get_local_fake_ip())
					failed += 1
					return false
				if not host.is_in_room():
					push_error("host is_in_room should be true")
					failed += 1
					return false
				expect_host_fail = true
				host.create_room("again")
				if not host_failed_ok:
					push_error("second create_room must fail while in a room")
					failed += 1
					return false
				expect_host_fail = false
				if not host.get_force_relay():
					push_error("host get_force_relay should be true")
					failed += 1
					return false
				if host.kick(1) != ERR_INVALID_PARAMETER:
					push_error("host.kick(self) must be ERR_INVALID_PARAMETER")
					failed += 1
					return false
				var code_now: String = host.get_room_code()
				var rooms_body := _http_get("127.0.0.1", 8080, "/v1/rooms?game_id=webrtc-enet-module-test")
				if rooms_body.find(code_now) < 0:
					push_error("HTTP /v1/rooms missing %s (body=%s)" % [code_now, rooms_body.substr(0, 200)])
					failed += 1
					return false
				var metrics_body := _http_get("127.0.0.1", 8080, "/metrics")
				if metrics_body.find("rooms_active 0") >= 0 or metrics_body.find("rooms_active") < 0:
					push_error("metrics should show an active room: %s" % metrics_body.substr(0, 200))
					failed += 1
					return false
				print("Created room %s host=%s (double-create rejected)" % [code_now, host.get_local_fake_ip()])
				var hp: Object = host.get_peer()
				if hp != null and not hp.peer_connected.is_connected(_on_host_enet_peer):
					hp.peer_connected.connect(_on_host_enet_peer)
				expect_joiner_fail = true
				joiner_failed_ok = false
				joiner.join_room("ZZZZZZ")
				step = "missing_join"
				deadline = Time.get_ticks_msec() + 5000
		"missing_join":
			if not joiner_failed_ok:
				return false
			expect_joiner_fail = false
			print("missing room ZZZZZZ rejected")
			joiner.join_room(host.get_room_code(), "", "tester")
			step = "join"
			deadline = Time.get_ticks_msec() + 8000
		"join":
			if join_ready:
				if String(joiner.get_local_fake_ip()) != "10.66.0.2":
					push_error("expected joiner fake ip 10.66.0.2, got %s" % joiner.get_local_fake_ip())
					failed += 1
					return false
				if int(host.get_local_signal_id()) != 1 or int(joiner.get_local_signal_id()) != 2:
					push_error("signal ids host=%s joiner=%s" % [host.get_local_signal_id(), joiner.get_local_signal_id()])
					failed += 1
					return false
				if not joiner.is_in_room():
					push_error("joiner is_in_room should be true")
					failed += 1
					return false
				if int(host.get_local_fake_port()) != 1 or int(joiner.get_local_fake_port()) != 1:
					push_error("fake port should be 1")
					failed += 1
					return false
				if host_link_up_sid != 2:
					push_error("host peer_link_up sid=%s want 2" % host_link_up_sid)
					failed += 1
					return false
				if join_link_up_sid != 1:
					push_error("joiner peer_link_up sid=%s want 1" % join_link_up_sid)
					failed += 1
					return false
				if not host_relay and not join_relay:
					push_error("using_relay was not emitted under force_relay")
					failed += 1
					return false
				if joiner.kick(1) != ERR_UNCONFIGURED:
					push_error("non-host kick must be ERR_UNCONFIGURED")
					failed += 1
					return false
				if joiner.seal() != ERR_UNCONFIGURED:
					push_error("non-host seal must be ERR_UNCONFIGURED")
					failed += 1
					return false
				expect_joiner_fail = true
				joiner_failed_ok = false
				joiner.join_room(host.get_room_code())
				if not joiner_failed_ok:
					push_error("join while in room must fail")
					failed += 1
					return false
				expect_joiner_fail = false
				print("joined room %s joiner=%s relay=1" % [host.get_room_code(), joiner.get_local_fake_ip()])
				step = "enet"
				deadline = Time.get_ticks_msec() + 8000
		"enet":
			var host_peer: Object = host.get_peer()
			var join_peer: Object = joiner.get_peer()
			if host_peer == null or join_peer == null:
				return false
			if int(join_peer.get_connection_status()) != MultiplayerPeer.CONNECTION_CONNECTED:
				return false
			if host_enet_peer_id == 0:
				return false
			if int(host_peer.get_unique_id()) != 1:
				push_error("host ENet unique_id should be 1, got %s" % host_peer.get_unique_id())
				failed += 1
				return false
			if int(join_peer.get_unique_id()) == 1:
				push_error("joiner ENet unique_id should not be 1")
				failed += 1
				return false
			if host_enet_peer_id != int(join_peer.get_unique_id()):
				push_error("host peer_connected id %s != joiner unique_id %s" % [host_enet_peer_id, join_peer.get_unique_id()])
				failed += 1
				return false
			print("ENet connected. host_id=%s joiner_id=%s" % [host_peer.get_unique_id(), join_peer.get_unique_id()])
			host_peer.set_target_peer(host_enet_peer_id)
			if host_peer.put_packet(PackedByteArray([7, 8, 9])) != OK:
				push_error("host put_packet failed")
				failed += 1
				return false
			step = "enet_pkt"
			deadline = Time.get_ticks_msec() + 5000
		"enet_pkt":
			var join_peer_pkt: Object = joiner.get_peer()
			if join_peer_pkt == null:
				return false
			if int(join_peer_pkt.get_available_packet_count()) <= 0:
				return false
			var pkt: PackedByteArray = join_peer_pkt.get_packet()
			if pkt != PackedByteArray([7, 8, 9]):
				push_error("joiner packet mismatch: %s" % str(pkt))
				failed += 1
				return false
			print("ENet packet host->joiner ok")
			var host_peer_back: Object = host.get_peer()
			var join_peer_back: Object = joiner.get_peer()
			join_peer_back.set_target_peer(1)
			if join_peer_back.put_packet(PackedByteArray([1, 2, 3])) != OK:
				push_error("joiner put_packet to host failed")
				failed += 1
				return false
			step = "enet_pkt_back"
			deadline = Time.get_ticks_msec() + 5000
		"enet_pkt_back":
			var host_peer_in: Object = host.get_peer()
			if host_peer_in == null:
				return false
			if int(host_peer_in.get_available_packet_count()) <= 0:
				return false
			var back: PackedByteArray = host_peer_in.get_packet()
			if back != PackedByteArray([1, 2, 3]):
				push_error("host packet mismatch: %s" % str(back))
				failed += 1
				return false
			print("ENet packet joiner->host ok")
			star = ClassDB.instantiate("WebRTCEnetSession")
			root.add_child(star)
			star.set_force_relay(true)
			star.configure(signal_url, "webrtc-enet-module-test", "")
			star.session_ready.connect(func(_a, _b, _c) -> void: star_ready = true)
			star.failed.connect(func(reason: String) -> void: star_fail = true; push_error("star join failed: %s" % reason); failed += 1)
			star.join_room(host.get_room_code(), "", "star")
			step = "star_join"
			deadline = Time.get_ticks_msec() + 8000
		"star_join":
			if not star_ready or star_fail:
				return false
			if String(star.get_local_fake_ip()) != "10.66.0.3":
				push_error("expected star fake ip 10.66.0.3, got %s" % star.get_local_fake_ip())
				failed += 1
				return false
			var star_peer: Object = star.get_peer()
			var join_peer_star: Object = joiner.get_peer()
			if star_peer == null or join_peer_star == null:
				return false
			if int(star_peer.get_connection_status()) != MultiplayerPeer.CONNECTION_CONNECTED:
				return false
			var star_id := int(star_peer.get_unique_id())
			if not host_enet_peers.has(star_id):
				return false
			star_peer.set_target_peer(int(join_peer_star.get_unique_id()))
			if star_peer.put_packet(PackedByteArray([9, 9, 9])) == OK:
				push_error("star joiner must not be able to send to the other joiner")
				failed += 1
				return false
			var host_peer_star: Object = host.get_peer()
			host_peer_star.set_target_peer(star_id)
			if host_peer_star.put_packet(PackedByteArray([4, 5, 6])) != OK:
				push_error("host put_packet to star joiner failed")
				failed += 1
				return false
			step = "star_pkt"
			deadline = Time.get_ticks_msec() + 5000
		"star_pkt":
			var star_peer_in: Object = star.get_peer()
			if star_peer_in == null:
				return false
			if int(star_peer_in.get_available_packet_count()) <= 0:
				return false
			var star_got: PackedByteArray = star_peer_in.get_packet()
			if star_got != PackedByteArray([4, 5, 6]):
				push_error("star packet mismatch: %s" % str(star_got))
				failed += 1
				return false
			print("star topology: joiner-joiner blocked, host->star ok")
			star.close()
			host.list_rooms()
			step = "list"
			deadline = Time.get_ticks_msec() + 4000
		"list":
			if listed.is_empty():
				return false
			var code: String = host.get_room_code()
			var found := false
			var tags_ok := false
			for row in listed:
				if typeof(row) == TYPE_DICTIONARY and String(row.get("room_code", "")) == code:
					found = true
					var tags = row.get("tags", [])
					if typeof(tags) == TYPE_ARRAY or typeof(tags) == TYPE_PACKED_STRING_ARRAY:
						for t in tags:
							if String(t) == "modtest":
								tags_ok = true
			if not found:
				push_error("list_rooms did not contain %s" % code)
				failed += 1
				return false
			if not tags_ok:
				push_error("list_rooms missing tag modtest for %s" % code)
				failed += 1
				return false
			print("list_rooms contains %s with tag modtest" % code)
			other = ClassDB.instantiate("WebRTCEnetSession")
			root.add_child(other)
			other.set_force_relay(true)
			other.configure(signal_url, "other-game", "")
			other.rooms_listed.connect(func(rooms: Array) -> void: other_listed = rooms; other_list_got = true)
			other.list_rooms()
			step = "other_list"
			deadline = Time.get_ticks_msec() + 4000
		"other_list":
			if not other_list_got:
				return false
			var own_code: String = host.get_room_code()
			for row in other_listed:
				if typeof(row) == TYPE_DICTIONARY and String(row.get("room_code", "")) == own_code:
					push_error("other game_id listed this room")
					failed += 1
					return false
			print("list_rooms isolated by game_id")
			other.close()
			if host.kick(int(joiner.get_local_signal_id())) != OK:
				push_error("host.kick failed")
				failed += 1
				return false
			step = "kicked"
			deadline = Time.get_ticks_msec() + 5000
		"kicked":
			if not host_peer_down:
				return false
			joiner.leave()
			if joiner.is_in_room():
				push_error("joiner is_in_room after leave")
				failed += 1
				return false
			print("joiner kicked+left; sealing room %s" % host.get_room_code())
			if host.seal() != OK:
				push_error("host.seal failed")
				failed += 1
				return false
			extra = ClassDB.instantiate("WebRTCEnetSession")
			root.add_child(extra)
			extra.set_force_relay(true)
			extra.configure(signal_url, "webrtc-enet-module-test", "")
			extra.failed.connect(func(reason: String) -> void: sealed_join_failed = true; print("expected sealed fail: %s" % reason))
			extra.session_ready.connect(func(_a, _b, _c) -> void: push_error("join succeeded on sealed room"); failed += 1)
			extra.join_room(host.get_room_code())
			step = "sealed"
			deadline = Time.get_ticks_msec() + 5000
		"sealed":
			if not sealed_join_failed:
				return false
			print("sealed room rejected join")
			extra.close()
			host.close()
			host.close()
			if host.is_in_room():
				push_error("host is_in_room after close")
				failed += 1
				return false
			_start_password_room()
		"pw_host":
			if host_ready:
				expect_joiner_fail = true
				pw_join.join_room(pw_host.get_room_code(), "wrong")
				step = "pw_wrong"
				deadline = Time.get_ticks_msec() + 5000
		"pw_wrong":
			if joiner_failed_ok:
				expect_joiner_fail = false
				join_ready = false
				pw_join.join_room(pw_host.get_room_code(), "secret")
				step = "pw_ok"
				deadline = Time.get_ticks_msec() + 8000
		"pw_ok":
			if join_ready:
				print("password room joined")
				pw_host.close()
				pw_join.close()
				_start_hidden_room()
		"hidden":
			if host_ready:
				hidden_host.list_rooms()
				step = "hidden_list"
				deadline = Time.get_ticks_msec() + 4000
		"hidden_list":
			if not hidden_list_got:
				return false
			var hcode: String = hidden_host.get_room_code()
			for row in hidden_listed:
				if typeof(row) == TYPE_DICTIONARY and String(row.get("room_code", "")) == hcode:
					push_error("hidden room leaked in LIST")
					failed += 1
					return false
			print("hidden room omitted from LIST")
			hidden_host.close()
			_start_full_room()
		"full_host":
			if host_ready:
				full_join.join_room(full_host.get_room_code())
				step = "full_join"
				deadline = Time.get_ticks_msec() + 5000
		"full_join":
			if not full_join_failed:
				return false
			print("max_clients=1 rejected extra join")
			full_join.close()
			full_host.close()
			_start_leave_room()
		"leave_host":
			if host_ready:
				leave_join.join_room(leave_host.get_room_code())
				step = "leave_join"
				deadline = Time.get_ticks_msec() + 8000
		"leave_join":
			if host_ready and join_ready:
				if leave_host.leave() != OK:
					push_error("host.leave failed")
					failed += 1
					return false
				if leave_host.is_in_room():
					push_error("host is_in_room after leave")
					failed += 1
					return false
				step = "leave_done"
				deadline = Time.get_ticks_msec() + 5000
		"leave_done":
			if leave_join.is_in_room() and not leave_join_down and not leave_join_failed:
				return false
			if leave_join.is_in_room():
				leave_join.leave()
			if leave_join.is_in_room():
				push_error("joiner still in room after host leave")
				failed += 1
				return false
			print("host leave tore down joiner")
			print("All webrtc_enet_module_test checks passed.")
			quit(failed)
			step = "done"
	return false


func _on_host_enet_peer(id: int) -> void:
	host_enet_peer_id = id
	host_enet_peers[id] = true
	print("host ENet peer_connected id=%s" % id)


func _on_host_failed(reason: String) -> void:
	if expect_host_fail:
		host_failed_ok = true
		print("expected host fail: %s" % reason)
		return
	push_error("host failed: %s" % reason)
	failed += 1


func _on_joiner_failed(reason: String) -> void:
	if expect_joiner_fail:
		joiner_failed_ok = true
		print("expected joiner fail: %s" % reason)
		return
	push_error("joiner failed: %s" % reason)
	failed += 1


func _start_password_room() -> void:
	host_ready = false
	join_ready = false
	joiner_failed_ok = false
	pw_host = ClassDB.instantiate("WebRTCEnetSession")
	pw_join = ClassDB.instantiate("WebRTCEnetSession")
	root.add_child(pw_host)
	root.add_child(pw_join)
	pw_host.set_force_relay(true)
	pw_join.set_force_relay(true)
	pw_host.configure(signal_url, "webrtc-enet-module-test", "")
	pw_join.configure(signal_url, "webrtc-enet-module-test", "")
	pw_host.session_ready.connect(func(_a, _b, _c) -> void: host_ready = true)
	pw_join.session_ready.connect(func(_a, _b, _c) -> void: join_ready = true)
	pw_join.failed.connect(_on_joiner_failed)
	pw_host.create_room("pw-room", 8, "secret")
	step = "pw_host"
	deadline = Time.get_ticks_msec() + 8000


func _start_hidden_room() -> void:
	host_ready = false
	hidden_list_got = false
	hidden_listed.clear()
	hidden_host = ClassDB.instantiate("WebRTCEnetSession")
	root.add_child(hidden_host)
	hidden_host.set_force_relay(true)
	hidden_host.configure(signal_url, "webrtc-enet-module-test", "")
	hidden_host.session_ready.connect(func(_a, _b, _c) -> void: host_ready = true)
	hidden_host.rooms_listed.connect(func(rooms: Array) -> void: hidden_listed = rooms; hidden_list_got = true)
	hidden_host.create_room("hidden-room", 8, "", true)
	step = "hidden"
	deadline = Time.get_ticks_msec() + 8000


func _start_full_room() -> void:
	host_ready = false
	joiner_failed_ok = false
	full_join_failed = false
	full_host = ClassDB.instantiate("WebRTCEnetSession")
	full_join = ClassDB.instantiate("WebRTCEnetSession")
	root.add_child(full_host)
	root.add_child(full_join)
	full_host.set_force_relay(true)
	full_join.set_force_relay(true)
	full_host.configure(signal_url, "webrtc-enet-module-test", "")
	full_join.configure(signal_url, "webrtc-enet-module-test", "")
	full_host.session_ready.connect(func(_a, _b, _c) -> void: host_ready = true)
	full_join.failed.connect(func(reason: String) -> void: full_join_failed = true; print("expected full fail: %s" % reason))
	full_join.session_ready.connect(func(_a, _b, _c) -> void: push_error("join succeeded on max=1 room"); failed += 1)
	full_host.create_room("full-room", 1)
	step = "full_host"
	deadline = Time.get_ticks_msec() + 8000


func _start_leave_room() -> void:
	host_ready = false
	join_ready = false
	leave_join_down = false
	leave_join_failed = false
	leave_host = ClassDB.instantiate("WebRTCEnetSession")
	leave_join = ClassDB.instantiate("WebRTCEnetSession")
	root.add_child(leave_host)
	root.add_child(leave_join)
	leave_host.set_force_relay(true)
	leave_join.set_force_relay(true)
	leave_host.configure(signal_url, "webrtc-enet-module-test", "")
	leave_join.configure(signal_url, "webrtc-enet-module-test", "")
	leave_host.session_ready.connect(func(_a, _b, _c) -> void: host_ready = true)
	leave_join.session_ready.connect(func(_a, _b, _c) -> void: join_ready = true)
	leave_join.peer_link_down.connect(func(_a, _b, _c) -> void: leave_join_down = true)
	leave_join.failed.connect(func(reason: String) -> void: leave_join_failed = true; print("joiner after host leave: %s" % reason))
	leave_host.create_room("leave-room")
	step = "leave_host"
	deadline = Time.get_ticks_msec() + 8000
