extends Control
## HUD: полоски здоровья, голода и жажды, прицел, патроны, экран гибели.

const SettingsScript := preload("res://scripts/settings.gd")

var survival
var weapon
var spawner
var player
var chests: Array = []
var houses: Array = []
var best_wave := 0
var best_kills := 0
var vignette: GradientTexture2D
var last_health := 100.0
var pain := 0.0
var seen_wave := 0
var banner := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# виньетка: прозрачный центр, тёмные края
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 1))
	g.add_point(0.55, Color(1, 1, 1, 0))
	vignette = GradientTexture2D.new()
	vignette.gradient = g
	vignette.width = 256
	vignette.height = 256
	vignette.fill = GradientTexture2D.FILL_RADIAL
	vignette.fill_from = Vector2(0.5, 0.5)
	vignette.fill_to = Vector2(1.05, 0.5)


func _process(delta: float) -> void:
	if survival:
		# красная вспышка по краям, когда игрока бьют
		if survival.health < last_health - 1.0:
			pain = 1.0
		last_health = survival.health
	pain = maxf(0.0, pain - delta * 1.8)
	banner = maxf(0.0, banner - delta)
	if spawner and spawner.wave != seen_wave:
		seen_wave = spawner.wave
		banner = 2.5
	queue_redraw()


func _bar(pos: Vector2, label: String, value: float, col: Color, f: Font) -> void:
	draw_string(f, pos + Vector2(0, 13), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	var bx := pos + Vector2(128, 0)
	draw_rect(Rect2(bx, Vector2(200, 14)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(bx, Vector2(200.0 * clampf(value, 0.0, 100.0) / 100.0, 14)), col)


func _draw() -> void:
	if survival == null:
		return
	var f := ThemeDB.fallback_font
	var s := get_viewport_rect().size
	# затемнение краёв — полупрозрачный слой на весь экран, слабому телефону он дорог
	if SettingsScript.quality > 0:
		draw_texture_rect(vignette, Rect2(Vector2.ZERO, s), false, Color(0, 0, 0, 0.45))
	if SettingsScript.show_fps:
		draw_string_outline(f, Vector2(s.x * 0.5 - 60, 16), "FPS: %d" % Engine.get_frames_per_second(), HORIZONTAL_ALIGNMENT_CENTER, 120, 14, 4, Color.BLACK)
		draw_string(f, Vector2(s.x * 0.5 - 60, 16), "FPS: %d" % Engine.get_frames_per_second(), HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(0.6, 1.0, 0.6))
	if pain > 0.0:
		draw_texture_rect(vignette, Rect2(Vector2.ZERO, s), false, Color(0.8, 0.0, 0.0, pain))
	_bar(Vector2(20, 56), "ЗДОРОВЬЕ", survival.health, Color(0.85, 0.2, 0.2), f)
	_bar(Vector2(20, 84), "ГОЛОД", survival.hunger, Color(0.9, 0.6, 0.2), f)
	_bar(Vector2(20, 112), "ЖАЖДА", survival.thirst, Color(0.3, 0.6, 1.0), f)
	_bar(Vector2(20, 140), "ВЫНОСЛИВОСТЬ", survival.stamina, Color(0.3, 0.8, 0.55), f)
	if spawner:
		draw_string(f, Vector2(20, 178), "УБИЙСТВА: %d" % spawner.kills, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.9))

	if spawner:
		draw_string(f, Vector2(20, 200), "РЕКОРД: волна %d, убийств %d" % [best_wave, best_kills], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
	_draw_radar(s)

	var c := s * 0.5
	if weapon and weapon.head_t > 0.0:
		draw_string_outline(f, Vector2(c.x - 100, c.y - 34), "В ГОЛОВУ!", HORIZONTAL_ALIGNMENT_CENTER, 200, 22, 6, Color.BLACK)
		draw_string(f, Vector2(c.x - 100, c.y - 34), "В ГОЛОВУ!", HORIZONTAL_ALIGNMENT_CENTER, 200, 22, Color(1, 0.75, 0.2))
	var cross := Color(1, 1, 1, 0.8)
	draw_line(c + Vector2(-9, 0), c + Vector2(9, 0), cross, 2.0)
	draw_line(c + Vector2(0, -9), c + Vector2(0, 9), cross, 2.0)

	# кольцо прогресса перезарядки вокруг прицела
	if weapon and weapon.reload_left > 0.0:
		var done: float = 1.0 - weapon.reload_left / weapon.reload_time
		draw_arc(c, 27.0, 0.0, TAU, 40, Color(0, 0, 0, 0.35), 5.0)
		draw_arc(c, 27.0, -PI * 0.5, -PI * 0.5 + TAU * done, 40, Color(1.0, 0.8, 0.3), 3.5)

	# хитмаркер: белый крест при попадании, красный и толще при убийстве
	if weapon and weapon.hit_t > 0.0:
		var a: float = clampf(weapon.hit_t / 0.22, 0.0, 1.0)
		var hc := Color(1, 1, 1, a)
		var hw := 2.0
		if weapon.hit_kill:
			hc = Color(1, 0.2, 0.2, a)
			hw = 3.5
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				draw_line(c + Vector2(8 * sx, 8 * sy), c + Vector2(18 * sx, 18 * sy), hc, hw)

	if weapon:
		var ammo := "%s  %d / %d" % [weapon.title, weapon.mag, weapon.reserve]
		if weapon.reload_left > 0.0:
			ammo = "ПЕРЕЗАРЯДКА..."
		draw_string(f, Vector2(c.x - 90, 40), ammo, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)

	if spawner:
		var info := ""
		if spawner.intermission > 0.0:
			info = "СЛЕДУЮЩАЯ ВОЛНА ЧЕРЕЗ %d" % int(ceil(spawner.intermission))
		else:
			info = "ВОЛНА %d   •   ОСТАЛОСЬ: %d" % [spawner.wave, spawner.remaining()]
		draw_string_outline(f, Vector2(c.x - 200, 72), info, HORIZONTAL_ALIGNMENT_CENTER, 400, 20, 6, Color.BLACK)
		draw_string(f, Vector2(c.x - 200, 72), info, HORIZONTAL_ALIGNMENT_CENTER, 400, 20, Color(1, 0.85, 0.4))
		if banner > 0.0:
			var a := clampf(banner, 0.0, 1.0)
			var big := "ВОЛНА %d" % spawner.wave
			draw_string_outline(f, Vector2(c.x - 250, s.y * 0.3), big, HORIZONTAL_ALIGNMENT_CENTER, 500, 56, 10, Color(0, 0, 0, a))
			draw_string(f, Vector2(c.x - 250, s.y * 0.3), big, HORIZONTAL_ALIGNMENT_CENTER, 500, 56, Color(1, 0.3, 0.2, a))

	if survival.health <= 0.0:
		if spawner:
			var done := "Волна: %d   Убийства: %d" % [spawner.wave, spawner.kills]
			draw_string(f, Vector2(c.x - 250, c.y - 70), done, HORIZONTAL_ALIGNMENT_CENTER, 500, 24, Color.WHITE)
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.3, 0, 0, 0.6))
		draw_string(f, Vector2(c.x - 120, c.y), "ВЫ ПОГИБЛИ", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1, 0.8, 0.8))


## Радар: верх круга — куда смотрит игрок. Красные точки — зомби, жёлтые — полные сундуки,
## зелёные квадраты — двери открытых домов.
func _draw_radar(s: Vector2) -> void:
	if player == null or spawner == null:
		return
	var center := Vector2(s.x - 92.0, 154.0)
	var radius := 72.0
	var span := 55.0   # метров от центра до края
	draw_circle(center, radius, Color(0, 0, 0, 0.45))
	draw_arc(center, radius, 0.0, TAU, 40, Color(1, 1, 1, 0.3), 2.0)
	var inv: Basis = player.global_transform.basis.inverse()
	var origin: Vector3 = player.global_position
	for house in houses:
		var door_rel: Vector3 = inv * (house["door"] - origin)
		var door_at := Vector2(door_rel.x, door_rel.z) / span * radius
		if door_at.length() < radius - 5.0:
			draw_rect(Rect2(center + door_at - Vector2(4, 4), Vector2(8, 8)), Color(0.3, 1.0, 0.4), false, 2.0)
	for chest in chests:
		if chest.opened:
			continue
		var rel: Vector3 = inv * (chest.global_position - origin)
		var at := Vector2(rel.x, rel.z) / span * radius
		if at.length() < radius - 4.0:
			draw_rect(Rect2(center + at - Vector2(3, 3), Vector2(6, 6)), Color(1.0, 0.85, 0.25))
	for z in spawner.pool:
		if not z.active:
			continue
		var rel: Vector3 = inv * (z.global_position - origin)
		var at := (Vector2(rel.x, rel.z) / span * radius).limit_length(radius - 4.0)
		draw_circle(center + at, 4.0, Color(1.0, 0.25, 0.2))
	draw_colored_polygon(PackedVector2Array([center + Vector2(0, -7), center + Vector2(5, 5), center + Vector2(-5, 5)]), Color.WHITE)
