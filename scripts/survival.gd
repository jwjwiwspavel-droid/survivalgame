extends Node
## Выживание: здоровье, голод, жажда и выносливость.

signal stats_changed

var health := 100.0
var hunger := 100.0
var thirst := 100.0
var stamina := 100.0
var hunger_rate := 0.35
var thirst_rate := 0.5
var starve_damage := 1.5
var emit_t := 0.0
var armor_mult := 1.0


func _process(delta: float) -> void:
	if health <= 0.0:
		return
	hunger = maxf(0.0, hunger - hunger_rate * delta)
	thirst = maxf(0.0, thirst - thirst_rate * delta)
	if hunger <= 0.0 or thirst <= 0.0:
		health = maxf(0.0, health - starve_damage * delta)
	elif hunger > 50.0 and thirst > 50.0 and health < 100.0:
		health = minf(100.0, health + 0.8 * delta)
	emit_t += delta
	if emit_t >= 0.2:
		emit_t = 0.0
		stats_changed.emit()


func damage(amount: float) -> void:
	if health <= 0.0:
		return
	health = maxf(0.0, health - maxf(0.0, amount) * armor_mult)
	stats_changed.emit()


func heal(amount: float) -> void:
	health = minf(100.0, health + maxf(0.0, amount))
	stats_changed.emit()


func eat(amount: float) -> void:
	hunger = minf(100.0, hunger + maxf(0.0, amount))
	stats_changed.emit()


func drink(amount: float) -> void:
	thirst = minf(100.0, thirst + maxf(0.0, amount))
	stats_changed.emit()


func consume_stamina(amount: float) -> bool:
	if stamina <= 0.0:
		return false
	stamina = maxf(0.0, stamina - maxf(0.0, amount))
	return stamina > 0.0


func restore_stamina(amount: float) -> void:
	var previous := stamina
	stamina = minf(100.0, stamina + maxf(0.0, amount))
	if absf(stamina - previous) > 0.5:
		stats_changed.emit()
