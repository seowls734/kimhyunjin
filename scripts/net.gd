extends Node
## 네트워크/로비 관리 (오토로드 "Net").
## 호스트가 모든 물리 시뮬레이션을 돌리고, 참가자는 입력만 보내고 상태(스냅샷)를 받아 그린다.

signal lobby_changed
signal connected_ok
signal connection_failed
signal server_disconnected
signal rejected(reason: String)
signal level_requested(ch: int, st: int)
signal snapshot_received(data: Array)
signal event_received(name: String, args: Array)

const DEFAULT_PORT := 7777
const MAX_SLOTS := 4
const PROTOCOL := 1

## mode: "local" | "host" | "client"
var mode := "local"
## slot: {"kind": "none"|"local"|"ai"|"remote", "device": String, "peer": int}
var slots: Array = []
## 원격 입력: slot -> [slot, dir, jump_held, jump_seq, down_seq, cmd_seq]
var remote_inputs := {}
var game_running := false


func _ready() -> void:
	reset_slots_local()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func reset_slots_local() -> void:
	slots = []
	for i in MAX_SLOTS:
		slots.append({"kind": "none", "device": "", "peer": 0})
	slots[0] = {"kind": "local", "device": "kb1", "peer": 1}
	slots[1] = {"kind": "ai", "device": "", "peer": 0}


func is_online() -> bool:
	return mode != "local"


func is_authority() -> bool:
	return mode != "client"


func my_id() -> int:
	return multiplayer.get_unique_id() if mode != "local" else 1


func active_slot_count() -> int:
	var n := 0
	for s in slots:
		if s.kind != "none":
			n += 1
	return n


## 이 컴퓨터가 직접 조작하는 슬롯인지
func is_mine(i: int) -> bool:
	var s: Dictionary = slots[i]
	if mode == "client":
		return s.kind == "remote" and s.peer == my_id()
	return s.kind == "local"


func device_of(i: int) -> String:
	var s: Dictionary = slots[i]
	if mode == "client":
		return "any"
	return s.device


func slot_label(i: int) -> String:
	var s: Dictionary = slots[i]
	match s.kind:
		"local":
			return Inputs.DEVICE_NAMES.get(s.device, s.device)
		"ai":
			return "AI 친구"
		"remote":
			if mode == "client" and s.peer == my_id():
				return "나 (온라인)"
			return "온라인 플레이어"
	return "비어 있음"


# ---------------------------------------------------------------- 연결

func host(port: int) -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_SLOTS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = "host"
	slots = []
	for i in MAX_SLOTS:
		slots.append({"kind": "none", "device": "", "peer": 0})
	slots[0] = {"kind": "local", "device": "kb1", "peer": 1}
	lobby_changed.emit()
	return OK


func join(ip: String, port: int) -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = "client"
	slots = []
	for i in MAX_SLOTS:
		slots.append({"kind": "none", "device": "", "peer": 0})
	return OK


func close() -> void:
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = "local"
	game_running = false
	remote_inputs.clear()
	reset_slots_local()


func _on_connected() -> void:
	_hello.rpc_id(1, PROTOCOL)
	connected_ok.emit()


func _on_connection_failed() -> void:
	close()
	connection_failed.emit()


func _on_server_disconnected() -> void:
	close()
	server_disconnected.emit()


func _on_peer_connected(_id: int) -> void:
	pass  # 슬롯 배정은 _hello 에서


func _on_peer_disconnected(id: int) -> void:
	if mode != "host":
		return
	for i in MAX_SLOTS:
		if slots[i].kind == "remote" and slots[i].peer == id:
			# 게임 중이면 AI 가 대신 맡아서 계속 진행
			slots[i] = {"kind": "ai" if game_running else "none", "device": "", "peer": 0}
			remote_inputs.erase(i)
	broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _hello(protocol: int) -> void:
	if mode != "host":
		return
	var id := multiplayer.get_remote_sender_id()
	if protocol != PROTOCOL:
		_reject(id, "게임 버전이 달라요")
		return
	if game_running:
		_reject(id, "이미 게임이 진행 중이에요. 호스트가 로비로 돌아오면 다시 접속해 주세요")
		return
	var free := -1
	for i in MAX_SLOTS:
		if slots[i].kind == "none":
			free = i
			break
	if free == -1:
		for i in MAX_SLOTS:
			if slots[i].kind == "ai":
				free = i
				break
	if free == -1:
		_reject(id, "방이 가득 찼어요 (최대 4명)")
		return
	slots[free] = {"kind": "remote", "device": "", "peer": id}
	broadcast_lobby()


func _reject(id: int, reason: String) -> void:
	_rejected.rpc_id(id, reason)
	get_tree().create_timer(0.5).timeout.connect(func():
		if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id))


@rpc("authority", "call_remote", "reliable")
func _rejected(reason: String) -> void:
	rejected.emit(reason)


func broadcast_lobby() -> void:
	lobby_changed.emit()
	if mode == "host":
		_sync_lobby.rpc(slots, game_running)


@rpc("authority", "call_remote", "reliable")
func _sync_lobby(s: Array, running: bool) -> void:
	slots = s
	game_running = running
	lobby_changed.emit()


# ---------------------------------------------------------------- 게임 중 통신

func send_input(data: Array) -> void:
	_client_input.rpc_id(1, data)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _client_input(data: Array) -> void:
	if mode != "host" or data.size() < 6:
		return
	var slot: int = data[0]
	if slot < 0 or slot >= MAX_SLOTS:
		return
	var s: Dictionary = slots[slot]
	if s.kind != "remote" or s.peer != multiplayer.get_remote_sender_id():
		return
	remote_inputs[slot] = data


func start_level(ch: int, st: int) -> void:
	if mode == "host":
		_load_level.rpc(ch, st)


@rpc("authority", "call_remote", "reliable")
func _load_level(ch: int, st: int) -> void:
	level_requested.emit(ch, st)


func send_snapshot(data: Array) -> void:
	if mode == "host":
		_snapshot.rpc(data)


@rpc("authority", "call_remote", "unreliable_ordered")
func _snapshot(data: Array) -> void:
	snapshot_received.emit(data)


func send_event(ev_name: String, args: Array = []) -> void:
	if mode == "host":
		_event.rpc(ev_name, args)


@rpc("authority", "call_remote", "reliable")
func _event(ev_name: String, args: Array) -> void:
	event_received.emit(ev_name, args)
