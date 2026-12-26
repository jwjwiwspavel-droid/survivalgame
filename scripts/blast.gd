extends RefCounted
## Взрыв: урон зомби, бочкам и игрокам в радиусе, плюс вспышка, дым и звук.
## В сети взрыв считает хост: зомби живут у него. Клиент показывает взрыв, шлёт его хосту
## и сам получает урон только себе.

const ExplosionFx := preload("res://scripts/explosion_fx.gd")
const Hearing := preload("res://scripts/hearing.gd")
const Netlink := preload("res://scripts/netlink.gd")


## Взрыв в точке pos. shooter — кто бросил (1 — игрок на этом компьютере, иначе id клиента).
static func detonate(tree: SceneTree, parent: Node, pos: Vector3, radius: float, dmg: float, shooter: int = 1) -> void:
	var fx := ExplosionFx.new()
	fx.radius = radius
	parent.add_child(fx)
	fx.global_position = pos
	tree.call_group("fx", "boom", pos)

	if Netlink.is_client():
		# зомби на хосте: взрыв посчитает он; здесь только свой игрок и бочки
		Netlink.node.send_boom(pos, radius, dmg)
		_damage_barrels(tree, pos, radius, dmg)
		_damage_player(tree.get_first_node_in_group("player"), pos, radius)
		return

	# взрыв слышно по всему кварталу
	Hearing.emit(tree, pos, 75.0, true)
	for z in tree.get_nodes_in_group("zombies"):
		if not z.active:
			continue
		var d: float = z.global_position.distance_to(pos + Vector3(0, 0.9, 0))
		if d < radius:
			z.take_hit(dmg * (1.0 - d / radius), Vector3.ZERO, 1.0, shooter, pos)
	_damage_barrels(tree, pos, radius, dmg)
	_damage_player(tree.get_first_node_in_group("player"), pos, radius)
	# второй игрок: если бросил хост, его аватар тоже получает урон; если бросил клиент —
	# он уже получил урон у себя, поэтому здесь его не трогаем
	if shooter == 1:
		for r in tree.get_nodes_in_group("remote_players"):
			_damage_player(r, pos, radius)


static func _damage_barrels(tree: SceneTree, pos: Vector3, radius: float, dmg: float) -> void:
	for b in tree.get_nodes_in_group("barrels"):
		if b.broken:
			continue
		var db: float = b.global_position.distance_to(pos)
		if db < radius:
			b.take_hit(dmg * (1.0 - db / radius), Vector3.ZERO, 1.0)


static func _damage_player(p, pos: Vector3, radius: float) -> void:
	if p == null:
		return
	var dp: float = p.global_position.distance_to(pos)
	if dp < radius * 0.7:
		p.take_damage(45.0 * (1.0 - dp / (radius * 0.7)))
