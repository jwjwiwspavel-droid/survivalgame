extends Node
## Сетевая игра на двоих по локальной сети (ENet, порт 24680).
## Хост ведёт мир: город, зомби, день и ночь, волны. Клиент получает снимки мира
## и шлёт своё положение, выстрелы, взрывы и шум. Лут, окна, растяжки, погода и сюжет —
## у каждого игрока свои.

const Netlink := preload("res://scripts/netlink.gd")
const PORT := 24680
const HOST_RATE := 0.1      # снимки мира хосту: 10 раз в секунду
const CLIENT_RATE := 0.067  # положение клиента: около 15 раз в секунду

signal status(text: String)
signal connected_changed(on: bool)
signal session_lost(reason: String)

var main                    # main.gd: сюда приходят сообщения и отсюда берутся данные
var role := Netlink.ROLE_OFFLINE
var peer_id := 0            # id второго игрока (на хосте)
var connected := false      # соединение установлено
var send_t := 0.0


func _ready() -> void:
	# сеть работает и когда игра на паузе (меню, выбор улучшения)
	process_mode = Node.PROCESS_MODE_ALWAYS


## Адрес этого устройства в локальной сети, чтобы напарник мог подключиться.
func local_address() -> String:
	for a in IP.get_local_addresses():
		var s := str(a)
		if s.contains(":") or s.begins_with("127.") or s.begins_with("169.254."):
			continue
		return s
	return ""


## Создать игру и ждать напарника.
func host() -> bool:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 1)
	if err != OK:
		status.emit("Не удалось открыть порт %d (код %d)" % [PORT, err])
		return false
	multiplayer.multiplayer_peer = peer
	_connect_signals()
	role = Netlink.ROLE_HOST
	Netlink.attach(role, self)
	status.emit("Игра создана. Адрес для напарника: %s" % local_address())
	return true


## Подключиться к игре хоста по его адресу.
func join(ip: String) -> bool:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		status.emit("Неверный адрес или сеть недоступна (код %d)" % err)
		return false
	multiplayer.multiplayer_peer = peer
	_connect_signals()
	role = Netlink.ROLE_CLIENT
	status.emit("Подключаемся к %s..." % ip)
	return true


## Закрыть соединение и вернуть игру в офлайн-режим.
func close() -> void:
	if role == Netlink.ROLE_OFFLINE:
		return
	var peer = multiplayer.multiplayer_peer
	if peer != null:
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	role = Netlink.ROLE_OFFLINE
	connected = false
	peer_id = 0
	Netlink.detach()


func _connect_signals() -> void:
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
		multiplayer.connected_to_server.connect(_on_connected_to_server)
		multiplayer.connection_failed.connect(_on_connection_failed)
		multiplayer.server_disconnected.connect(_on_server_disconnected)


func _on_peer_connected(id: int) -> void:
	if role != Netlink.ROLE_HOST or connected:
		return
	peer_id = id
	connected = true
	connected_changed.emit(true)


func _on_peer_disconnected(id: int) -> void:
	if role == Netlink.ROLE_HOST and id == peer_id:
		connected = false
		peer_id = 0
		session_lost.emit("СВЯЗЬ С НАПАРНИКОМ ПОТЕРЯНА")


func _on_connected_to_server() -> void:
	connected = true
	Netlink.attach(Netlink.ROLE_CLIENT, self)
	connected_changed.emit(true)


func _on_connection_failed() -> void:
	session_lost.emit("Не удалось подключиться. Проверьте адрес и Wi-Fi")


func _on_server_disconnected() -> void:
	if connected:
		connected = false
		session_lost.emit("СВЯЗЬ С ХОСТОМ ПОТЕРЯНА")


func _process(delta: float) -> void:
	if not connected or main == null:
		return
	send_t -= delta
	if send_t > 0.0:
		return
	send_t = HOST_RATE if role == Netlink.ROLE_HOST else CLIENT_RATE
	main.net_tick()


# ---------- отправка (с той стороны, которая посылает) ----------

## Клиент: удар по зомби отправляется хосту, он считает урон и смерть.
func send_hit(slot: int, amount: float, at: Vector3, head_mult: float, source: Vector3) -> void:
	if connected:
		rpc_id(1, "_c_hit", slot, amount, at, head_mult, source)


## Клиент просит хоста выпустить сюжетного зомби: зомби живут только у него.
func send_story_spawn(kind: String, pos: Vector3) -> void:
	if connected:
		rpc_id(1, "_c_story", kind, pos)


func send_boom(pos: Vector3, radius: float, dmg: float) -> void:
	if connected:
		rpc_id(1, "_c_boom", pos, radius, dmg)


func send_noise(pos: Vector3, radius: float, loud: bool) -> void:
	if connected:
		rpc_id(1, "_c_noise", pos, radius, loud)


func send_client_state(d: Dictionary) -> void:
	if connected:
		rpc_id(1, "_c_state", d)


func send_host_state(d: Dictionary) -> void:
	if connected:
		rpc_id(peer_id, "_h_state", d)


func send_hurt(amount: float) -> void:
	if connected:
		rpc_id(peer_id, "_h_hurt", amount)


func send_reward(points: int) -> void:
	if connected:
		rpc_id(peer_id, "_h_reward", points)


func send_wave(number: int, bonus: int) -> void:
	if connected:
		rpc_id(peer_id, "_h_wave", number, bonus)


func send_start() -> void:
	if connected:
		rpc_id(peer_id, "_h_start")


func send_airdrop(pos: Vector3) -> void:
	if connected:
		rpc_id(peer_id, "_h_airdrop", pos)


## Игрок погиб: сессия заканчивается у обоих.
func send_dead() -> void:
	if not connected:
		return
	if role == Netlink.ROLE_HOST:
		rpc_id(peer_id, "_h_dead")
	else:
		rpc_id(1, "_c_dead")


# ---------- приём ----------

@rpc("authority", "unreliable")
func _h_state(d: Dictionary) -> void:
	if main != null:
		main.net_on_host_state(d)


@rpc("any_peer", "unreliable")
func _c_state(d: Dictionary) -> void:
	if main != null:
		main.net_on_client_state(d)


@rpc("any_peer", "reliable")
func _c_hit(slot: int, amount: float, at: Vector3, head_mult: float, source: Vector3) -> void:
	if main != null:
		main.net_on_hit(slot, amount, at, head_mult, multiplayer.get_remote_sender_id(), source)


@rpc("any_peer", "reliable")
func _c_story(kind: String, pos: Vector3) -> void:
	if main != null and kind in ["normal", "runner", "soldier", "bloater", "boss"]:
		main.net_on_story_spawn(kind, pos)


@rpc("any_peer", "reliable")
func _c_boom(pos: Vector3, radius: float, dmg: float) -> void:
	if main != null:
		main.net_on_boom(pos, radius, dmg, multiplayer.get_remote_sender_id())


@rpc("any_peer", "unreliable")
func _c_noise(pos: Vector3, radius: float, loud: bool) -> void:
	if main != null:
		main.net_on_noise(pos, radius, loud)


@rpc("any_peer", "reliable")
func _c_dead() -> void:
	if main != null:
		main.net_on_peer_dead()


@rpc("authority", "reliable")
func _h_hurt(amount: float) -> void:
	if main != null:
		main.net_on_hurt(amount)


@rpc("authority", "reliable")
func _h_reward(points: int) -> void:
	if main != null:
		main.net_on_reward(points)


@rpc("authority", "reliable")
func _h_wave(number: int, bonus: int) -> void:
	if main != null:
		main.net_on_wave(number, bonus)


@rpc("authority", "reliable")
func _h_start() -> void:
	if main != null:
		main.net_on_start()


@rpc("authority", "reliable")
func _h_airdrop(pos: Vector3) -> void:
	if main != null:
		main.net_on_airdrop(pos)


@rpc("authority", "reliable")
func _h_dead() -> void:
	if main != null:
		main.net_on_peer_dead()
