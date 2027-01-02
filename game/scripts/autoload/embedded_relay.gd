class_name EmbeddedRelay
extends RefCounted

# Pure-GDScript in-process WebSocket Co-op & Proximity Voice Relay + UDP LAN Beacon.
# Protocol-identical to relay/server.mjs so Android phones and Desktop PCs can host
# Wi-Fi / Hotspot / Local co-op rooms directly with zero Node.js dependency.

const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const CALL_FREEZE_GRACE_SEC := 25.0
const BEACON_PORT := 37877
const BEACON_INTERVAL := 1.2

var _tcp: TCPServer = null
var _port: int = 0
var _lan_ip: String = ""
var _advertise_lan: bool = false
var _beacon_udp: PacketPeerUDP = null
var _beacon_timer: float = 0.0
var _broadcast_targets: Array[String] = []
var _clients: Array[Dictionary] = [] # {ws: WebSocketPeer, player_id: String, room_code: String}
var _rooms: Dictionary = {} # code -> {code, host_id, is_public, biome, members: Dictionary}
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


func is_running() -> bool:
	return _tcp != null and _tcp.is_listening()


func get_port() -> int:
	return _port


func get_lan_ip() -> String:
	return _lan_ip


static func _is_private_ipv4(ip: String) -> bool:
	if ip.begins_with("192.168.") or ip.begins_with("10."):
		return true
	if ip.begins_with("172."):
		var parts := ip.split(".")
		if parts.size() == 4 and parts[1].is_valid_int():
			var b := int(parts[1])
			return b >= 16 and b <= 31
	return false


static func detect_lan_ipv4() -> String:
	if OS.get_name() == "Android":
		var plugin := preload("res://scripts/autoload/android_device.gd").plugin_with(&"getLanIp")
		if plugin != null:
			var android_ip := str(plugin.call("getLanIp")).strip_edges()
			if android_ip.is_valid_ip_address() and _is_private_ipv4(android_ip):
				return android_ip
	var fallback := ""
	for raw in IP.get_local_addresses():
		var ip := str(raw).strip_edges()
		if not ip.is_valid_ip_address() or ip.contains(":") or ip.begins_with("127."):
			continue
		if not _is_private_ipv4(ip):
			continue
		# Prefer 192.168.x.x (typical home Wi-Fi / hotspot) over 10.x (often VPN/cellular)
		if ip.begins_with("192.168."):
			return ip
		if fallback.is_empty():
			fallback = ip
	return fallback


static func _collect_broadcast_targets(primary_ip: String) -> Array[String]:
	var targets: Array[String] = ["255.255.255.255"]
	var ips: Array[String] = []
	if not primary_ip.is_empty():
		ips.append(primary_ip)
	for raw in IP.get_local_addresses():
		var ip := str(raw).strip_edges()
		if ip.is_valid_ip_address() and not ip.contains(":") and _is_private_ipv4(ip) and not (ip in ips):
			ips.append(ip)
	for ip in ips:
		var parts := ip.split(".")
		if parts.size() == 4:
			var bcast := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
			if not (bcast in targets):
				targets.append(bcast)
	return targets


func start(bind_host: String = "0.0.0.0", preferred_port: int = 8787, advertise_lan: bool = true, allow_fallback_port: bool = true) -> Dictionary:
	stop()
	_advertise_lan = advertise_lan
	_lan_ip = detect_lan_ipv4() if advertise_lan else "127.0.0.1"
	if advertise_lan and _lan_ip.is_empty():
		return {"ok": false, "error": "wifi"}

	_tcp = TCPServer.new()
	var err := _tcp.listen(preferred_port, bind_host)
	if err != OK and allow_fallback_port:
		err = _tcp.listen(0, bind_host)
	if err != OK:
		_tcp = null
		return {"ok": false, "error": "port"}

	_port = _tcp.get_local_port()
	if _advertise_lan:
		_broadcast_targets = _collect_broadcast_targets(_lan_ip)
		_beacon_udp = PacketPeerUDP.new()
		_beacon_udp.set_broadcast_enabled(true)
		_beacon_timer = 0.25

	return {
		"ok": true,
		"port": _port,
		"local": "ws://127.0.0.1:%d" % _port,
		"address": "ws://%s:%d" % [_lan_ip, _port],
	}


func stop() -> void:
	for c in _clients:
		var ws: WebSocketPeer = c["ws"]
		if ws != null:
			ws.close()
	_clients.clear()
	_rooms.clear()
	if _beacon_udp != null:
		_beacon_udp.close()
		_beacon_udp = null
	_broadcast_targets.clear()
	if _tcp != null:
		_tcp.stop()
		_tcp = null
	_port = 0
	_lan_ip = ""
	_advertise_lan = false


func poll(delta: float) -> void:
	if _tcp == null or not _tcp.is_listening():
		return

	while _tcp.is_connection_available():
		var stream := _tcp.take_connection()
		if stream == null:
			break
		stream.set_no_delay(true)
		var peer := WebSocketPeer.new()
		peer.outbound_buffer_size = 262144
		peer.inbound_buffer_size = 262144
		if peer.accept_stream(stream) == OK:
			_clients.append({
				"ws": peer,
				"player_id": "",
				"room_code": "",
			})

	var idx := _clients.size() - 1
	while idx >= 0:
		var c: Dictionary = _clients[idx]
		var ws: WebSocketPeer = c["ws"]
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				var raw := ws.get_packet().get_string_from_utf8()
				var parsed: Variant = JSON.parse_string(raw)
				if typeof(parsed) == TYPE_DICTIONARY:
					_handle_packet(c, parsed as Dictionary)
		elif st == WebSocketPeer.STATE_CLOSED:
			_handle_disconnect(c)
			_clients.remove_at(idx)
		idx -= 1

	# Tick grace timers for disconnected members
	for code in _rooms.keys():
		if not _rooms.has(code):
			continue
		var room: Dictionary = _rooms[code]
		var members: Dictionary = room["members"]
		var expired: Array[String] = []
		for pid in members.keys():
			var m: Dictionary = members[pid]
			if float(m["grace_left"]) > 0.0:
				m["grace_left"] = float(m["grace_left"]) - delta
				if float(m["grace_left"]) <= 0.0:
					expired.append(str(pid))
		for pid in expired:
			if _rooms.has(code):
				_remove_member_permanently(_rooms[code], pid)

	# Broadcast UDP LAN discovery beacons for open public rooms
	if _advertise_lan and _beacon_udp != null and not _rooms.is_empty():
		_beacon_timer -= delta
		if _beacon_timer <= 0.0:
			_beacon_timer = BEACON_INTERVAL
			_send_lan_beacons()


func _send_lan_beacons() -> void:
	for room in _rooms.values():
		if not bool(room["is_public"]):
			continue
		var members: Dictionary = room["members"]
		if members.is_empty() or members.size() >= 4:
			continue
		var host_id := str(room["host_id"])
		if not members.has(host_id):
			continue
		var host_m: Dictionary = members[host_id]
		if host_m["client"] == null:
			continue
		var payload := JSON.stringify({
			"app": "DD07",
			"port": _port,
			"code": str(room["code"]),
			"host": str(host_m["callsign"]),
			"count": members.size(),
		}).to_utf8_buffer()
		for bcast in _broadcast_targets:
			if _beacon_udp.set_dest_address(bcast, BEACON_PORT) == OK:
				_beacon_udp.put_packet(payload)


func _generate_room_code() -> String:
	for _attempt in range(100):
		var code := ""
		for _i in range(4):
			code += CODE_CHARS[_rng.randi_range(0, CODE_CHARS.length() - 1)]
		if not _rooms.has(code):
			return code
	return "E7%d" % _rng.randi_range(10, 99)


func _send_client(client: Dictionary, obj: Dictionary) -> void:
	var ws: WebSocketPeer = client.get("ws")
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(obj))


func _broadcast_room(room: Dictionary, obj: Dictionary, exclude_pid: String = "") -> void:
	var text := JSON.stringify(obj)
	var members: Dictionary = room["members"]
	for pid in members.keys():
		if str(pid) == exclude_pid:
			continue
		var m: Dictionary = members[pid]
		var cl: Variant = m.get("client")
		if cl is Dictionary:
			var ws: WebSocketPeer = (cl as Dictionary).get("ws")
			if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
				ws.send_text(text)


func _serialize_members(room: Dictionary) -> Array:
	var out: Array = []
	var members: Dictionary = room["members"]
	for m in members.values():
		out.append({
			"player_id": str(m["player_id"]),
			"callsign": str(m["callsign"]),
			"frozen": bool(m["frozen"]),
		})
	return out


func _remove_member_permanently(room: Dictionary, pid: String) -> void:
	var members: Dictionary = room["members"]
	if not members.has(pid):
		return
	members.erase(pid)
	if members.is_empty():
		_rooms.erase(str(room["code"]))
		return
	_broadcast_room(room, {"t": "peer_left", "player_id": pid})
	if str(room["host_id"]) == pid:
		var next_host: Dictionary = {}
		for cand in members.values():
			if not bool(cand["frozen"]):
				next_host = cand
				break
		if next_host.is_empty():
			next_host = members.values()[0]
		room["host_id"] = str(next_host["player_id"])
		_broadcast_room(room, {
			"t": "host_migrated",
			"host_id": str(next_host["player_id"]),
			"host_callsign": str(next_host["callsign"]),
		})


func _handle_disconnect(client: Dictionary) -> void:
	var code := str(client.get("room_code", ""))
	var pid := str(client.get("player_id", ""))
	if code.is_empty() or pid.is_empty() or not _rooms.has(code):
		return
	var room: Dictionary = _rooms[code]
	var members: Dictionary = room["members"]
	if not members.has(pid):
		return
	var m: Dictionary = members[pid]
	if m.get("client") != client:
		return
	m["client"] = null
	m["frozen"] = true
	m["grace_left"] = CALL_FREEZE_GRACE_SEC
	_broadcast_room(room, {"t": "peer_frozen", "player_id": pid, "frozen": true}, pid)


func _handle_packet(client: Dictionary, msg: Dictionary) -> void:
	var mtype := str(msg.get("t", ""))
	var pid := str(msg.get("player_id", client.get("player_id", ""))).strip_edges()
	if not pid.is_empty():
		client["player_id"] = pid

	match mtype:
		"ping":
			_send_client(client, {"t": "pong", "ts": Time.get_ticks_msec()})

		"list_rooms":
			var open_rooms: Array = []
			for r in _rooms.values():
				var members: Dictionary = r["members"]
				if bool(r["is_public"]) and members.size() > 0 and members.size() < 4:
					var hid := str(r["host_id"])
					var host_name := str(members[hid]["callsign"]) if members.has(hid) else "BRIGADE"
					open_rooms.append({
						"code": str(r["code"]),
						"host": host_name,
						"count": members.size(),
						"max": 4,
						"biome": int(r["biome"]),
					})
			_send_client(client, {"t": "rooms_list", "rooms": open_rooms})

		"create_room":
			if pid.is_empty():
				return
			var prev_code := str(client.get("room_code", ""))
			if not prev_code.is_empty() and _rooms.has(prev_code):
				_remove_member_permanently(_rooms[prev_code], pid)
			var requested := str(msg.get("code", "")).strip_edges().to_upper()
			var valid_req := requested.length() == 4 and not _rooms.has(requested)
			if valid_req:
				for ci in range(4):
					var ch := requested.unicode_at(ci)
					if not ((ch >= 65 and ch <= 90) or (ch >= 48 and ch <= 57)):
						valid_req = false
						break
			var code := requested if valid_req else _generate_room_code()
			var callsign := str(msg.get("callsign", "LISTENER")).left(16)
			var room := {
				"code": code,
				"host_id": pid,
				"is_public": bool(msg.get("public", true)),
				"biome": int(msg.get("biome", 1)),
				"members": {
					pid: {
						"player_id": pid,
						"callsign": callsign,
						"frozen": false,
						"client": client,
						"grace_left": 0.0,
					}
				},
			}
			_rooms[code] = room
			client["room_code"] = code
			_beacon_timer = 0.05
			_send_client(client, {
				"t": "room_joined",
				"code": code,
				"host_id": pid,
				"members": _serialize_members(room),
			})

		"join_room", "rejoin_room":
			if pid.is_empty():
				return
			var code := str(msg.get("code", "")).strip_edges().to_upper()
			if not _rooms.has(code):
				_send_client(client, {"t": "error", "reason": "ROOM_NOT_FOUND"})
				return
			var room: Dictionary = _rooms[code]
			var members: Dictionary = room["members"]
			var existing := members.has(pid)
			if not existing and members.size() >= 4:
				_send_client(client, {"t": "error", "reason": "ROOM_FULL"})
				return
			var default_cs := str(members[pid]["callsign"]) if existing else "LISTENER"
			var callsign := str(msg.get("callsign", default_cs)).left(16)
			if existing:
				var m: Dictionary = members[pid]
				m["callsign"] = callsign
				m["frozen"] = false
				m["client"] = client
				m["grace_left"] = 0.0
				_broadcast_room(room, {"t": "peer_frozen", "player_id": pid, "frozen": false}, pid)
			else:
				members[pid] = {
					"player_id": pid,
					"callsign": callsign,
					"frozen": false,
					"client": client,
					"grace_left": 0.0,
				}
				_broadcast_room(room, {"t": "peer_joined", "player_id": pid, "callsign": callsign}, pid)
			client["room_code"] = code
			_send_client(client, {
				"t": "room_joined",
				"code": code,
				"host_id": str(room["host_id"]),
				"members": _serialize_members(room),
			})

		"leave_room":
			var code := str(client.get("room_code", ""))
			if not code.is_empty() and _rooms.has(code) and not pid.is_empty():
				_remove_member_permanently(_rooms[code], pid)
			client["room_code"] = ""

		"player_state":
			var code := str(client.get("room_code", ""))
			if code.is_empty() or not _rooms.has(code):
				return
			_broadcast_room(_rooms[code], {
				"t": "player_state",
				"player_id": pid,
				"state": msg.get("state", {}),
			}, pid)

		"voice":
			var code := str(client.get("room_code", ""))
			if code.is_empty() or not _rooms.has(code):
				return
			_broadcast_room(_rooms[code], {
				"t": "voice",
				"player_id": pid,
				"lvl": float(msg.get("lvl", 0.5)),
				"b64": str(msg.get("b64", "")),
			}, pid)

		"game_event":
			var code := str(client.get("room_code", ""))
			if code.is_empty() or not _rooms.has(code):
				return
			var room: Dictionary = _rooms[code]
			var ev := str(msg.get("ev", ""))
			var data: Dictionary = msg.get("data", {}) if typeof(msg.get("data")) == TYPE_DICTIONARY else {}
			if ev == "call_freeze" and (room["members"] as Dictionary).has(pid):
				(room["members"][pid] as Dictionary)["frozen"] = bool(data.get("frozen", false))
			_broadcast_room(room, {
				"t": "game_event",
				"player_id": pid,
				"ev": ev,
				"data": data,
			}, pid)
