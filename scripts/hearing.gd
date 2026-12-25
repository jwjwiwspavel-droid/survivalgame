extends RefCounted
## Слух зомби: шум разносится по городу на разное расстояние.
## Выстрел и взрыв слышно издалека; шаги бегом — на средней дистанции;
## тихая ходьба пригнувшись почти не слышна.

const Netlink := preload("res://scripts/netlink.gd")


## Шум в точке pos. Каждый зомби в радиусе услышит его и пойдёт к источнику.
## В сети зомби живут на хосте: клиент отправляет шум ему, а не обрабатывает сам.
static func emit(tree: SceneTree, pos: Vector3, radius: float, loud: bool = false) -> void:
	if Netlink.is_client():
		Netlink.node.send_noise(pos, radius, loud)
		return
	for z in tree.get_nodes_in_group("zombies"):
		if z.has_method("hear_sound"):
			z.hear_sound(pos, radius, loud)
