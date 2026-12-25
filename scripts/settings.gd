extends RefCounted
## Настройки игры: качество графики, чувствительность и громкость.
## Сохраняются в user://settings.cfg, поэтому остаются после перезапуска.

const PATH := "user://settings.cfg"
const QUALITY_NAMES := ["НИЗКОЕ", "СРЕДНЕЕ", "ВЫСОКОЕ"]
const DIFFICULTY_NAMES := ["ЛЁГКАЯ", "СРЕДНЯЯ", "ТЯЖЁЛАЯ"]
# множители по сложности: сколько зомби в волне и сколько урона они наносят
const DIFFICULTY_COUNT := [0.7, 1.0, 1.35]
const DIFFICULTY_DAMAGE := [0.7, 1.0, 1.3]

static var quality := 1          # 0 — низкое, 1 — среднее, 2 — высокое
static var sensitivity := 1.0    # множитель к базовой чувствительности
static var volume := 0.8         # громкость 0..1
static var difficulty := 1       # 0 — лёгкая, 1 — средняя, 2 — тяжёлая


static func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	quality = clampi(int(cf.get_value("graphics", "quality", quality)), 0, 2)
	sensitivity = clampf(float(cf.get_value("controls", "sensitivity", sensitivity)), 0.4, 2.5)
	volume = clampf(float(cf.get_value("audio", "volume", volume)), 0.0, 1.0)
	difficulty = clampi(int(cf.get_value("game", "difficulty", difficulty)), 0, 2)


static func save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("graphics", "quality", quality)
	cf.set_value("controls", "sensitivity", sensitivity)
	cf.set_value("audio", "volume", volume)
	cf.set_value("game", "difficulty", difficulty)
	cf.save(PATH)


## Качество: масштаб картинки, сглаживание и тени. На слабых телефонах — самые дешёвые настройки.
static func apply_graphics(viewport: Viewport, sun: DirectionalLight3D) -> void:
	match quality:
		0:
			viewport.scaling_3d_scale = 0.7
			viewport.msaa_3d = 0
			sun.shadow_enabled = false
		1:
			viewport.scaling_3d_scale = 0.9
			viewport.msaa_3d = 1
			sun.shadow_enabled = true
		_:
			viewport.scaling_3d_scale = 1.0
			viewport.msaa_3d = 2
			sun.shadow_enabled = true


static func apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))


static func look_sensitivity() -> float:
	return 0.004 * sensitivity
