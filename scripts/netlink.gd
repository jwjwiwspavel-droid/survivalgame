extends RefCounted
## Связь сети с остальными скриптами: кто хост, кто клиент и куда отправлять события.
## В офлайн-игре role = ROLE_OFFLINE, и все проверки ниже ничего не меняют.

const ROLE_OFFLINE := 0
const ROLE_HOST := 1
const ROLE_CLIENT := 2

static var role := ROLE_OFFLINE
static var node = null   # net.gd: через него уходят сетевые сообщения


static func attach(new_role: int, new_node: Object) -> void:
	role = new_role
	node = new_node


static func detach() -> void:
	role = ROLE_OFFLINE
	node = null


static func is_host() -> bool:
	return role == ROLE_HOST and node != null


static func is_client() -> bool:
	return role == ROLE_CLIENT and node != null
