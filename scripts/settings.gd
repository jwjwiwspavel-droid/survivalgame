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
static var quality_manual := false  # игрок выбрал качество сам — автоматически не меняем
static var show_fps := false


static func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		quality = detect_quality()
		return
	quality = clampi(int(cf.get_value("graphics", "quality", detect_quality())), 0, 2)
	quality_manual = bool(cf.get_value("graphics", "manual", false))
	show_fps = bool(cf.get_value("graphics", "show_fps", false))
	sensitivity = clampf(float(cf.get_value("controls", "sensitivity", sensitivity)), 0.4, 2.5)
	volume = clampf(float(cf.get_value("audio", "volume", volume)), 0.0, 1.0)
	difficulty = clampi(int(cf.get_value("game", "difficulty", difficulty)), 0, 2)


static func save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("graphics", "quality", quality)
	cf.set_value("graphics", "manual", quality_manual)
	cf.set_value("graphics", "show_fps", show_fps)
	cf.set_value("controls", "sensitivity", sensitivity)
	cf.set_value("audio", "volume", volume)
	cf.set_value("game", "difficulty", difficulty)
	cf.save(PATH)


## Качество для первого запуска: телефон с малой памятью или слабой видеокартой
## сразу получает низкое, чтобы не начинать с тормозов.
static func detect_quality() -> int:
	var ram := int(OS.get_memory_info().get("physical", -1))
	if ram > 0 and ram < 3_500_000_000:   # телефоны с 3 ГБ памяти и меньше
		return 0
	var gpu := RenderingServer.get_video_adapter_name()
	for weak in ["Mali-4", "Mali-T", "Mali-G31", "Mali-G51", "Adreno (TM) 3", "Adreno (TM) 4", "Adreno (TM) 50", "PowerVR"]:
		if gpu.contains(weak):
			return 0
	return 1


## Качество: разрешение 3D-картинки, сглаживание и тени. Интерфейс всегда в полном разрешении.
static func apply_graphics(viewport: Viewport, sun: DirectionalLight3D) -> void:
	# 3D считается не крупнее этой высоты в пикселях: на экране 1080p это в разы меньше работы
	var screen := DisplayServer.window_get_size()
	var short_side := maxf(1.0, float(mini(screen.x, screen.y)))
	match quality:
		0:
			viewport.scaling_3d_scale = clampf(540.0 / short_side, 0.45, 0.85)
			viewport.msaa_3d = Viewport.MSAA_DISABLED
			sun.shadow_enabled = false
		1:
			viewport.scaling_3d_scale = clampf(800.0 / short_side, 0.6, 1.0)
			viewport.msaa_3d = Viewport.MSAA_DISABLED
			sun.shadow_enabled = true
			# одна карта теней вместо четырёх и ближе к игроку
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 40.0
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
		_:
			viewport.scaling_3d_scale = 1.0
			viewport.msaa_3d = Viewport.MSAA_4X
			sun.shadow_enabled = true
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 60.0
			RenderingServer.directional_shadow_atlas_set_size(2048, true)


static func apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))


static func look_sensitivity() -> float:
	return 0.004 * sensitivity
