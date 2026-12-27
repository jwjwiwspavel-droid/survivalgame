extends Node3D
## Предмет медленно крутится и покачивается, чтобы его было заметно.

var _t := 0.0
var _base := 0.0


func _ready() -> void:
	_base = position.y
	_t = randf() * TAU


func _process(delta: float) -> void:
	_t += delta
	rotation.y += delta * 1.4
	position.y = _base + sin(_t * 2.2) * 0.07
