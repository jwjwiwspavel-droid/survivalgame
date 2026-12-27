extends RefCounted
## Предметы сюжета: части рации, страницы дневника, журнал, кейс и генератор.
## Каждый — небольшая модель, которая крутится над пятном света и видна издалека.

const MeshKit := preload("res://scripts/meshkit.gd")
const Floater := preload("res://scripts/floater.gd")


static func item(kind: String, n: int) -> Node3D:
	var root := Node3D.new()
	var k := MeshKit.new()
	var tint := Color(0.4, 0.85, 1.0)
	match kind:
		"part":
			match n:
				0:  # батарея
					k.box(Vector3.ZERO, Vector3(0.34, 0.24, 0.18), Color(0.12, 0.13, 0.15), 0.025)
					k.box(Vector3(0, 0.02, 0), Vector3(0.35, 0.09, 0.19), Color(0.9, 0.65, 0.1), 0.01)
					for sx in [-1.0, 1.0]:
						k.tube(Vector3(0.09 * sx, 0.11, 0), Vector3(0.09 * sx, 0.18, 0), 0.028, 0.028, Color(0.75, 0.75, 0.8), 8)
				1:  # антенна
					k.box(Vector3(0, -0.12, 0), Vector3(0.18, 0.08, 0.14), Color(0.18, 0.2, 0.18), 0.015)
					k.tube(Vector3(0, -0.08, 0), Vector3(0, 0.3, 0), 0.018, 0.008, Color(0.8, 0.82, 0.85), 6)
					k.ball(Vector3(0, 0.31, 0), Vector3(0.028, 0.028, 0.028), Color(0.9, 0.2, 0.15))
					k.tube(Vector3(-0.1, 0.12, 0), Vector3(0.1, 0.12, 0), 0.008, 0.008, Color(0.8, 0.82, 0.85), 6)
				_:  # плата
					k.box(Vector3.ZERO, Vector3(0.34, 0.025, 0.24), Color(0.08, 0.38, 0.18), 0.008)
					for c in [Vector3(-0.08, 0.03, -0.04), Vector3(0.07, 0.03, 0.05), Vector3(0.1, 0.03, -0.06)]:
						k.box(c, Vector3(0.07, 0.035, 0.06), Color(0.07, 0.07, 0.08), 0.006)
					for i in 5:
						k.box(Vector3(-0.13 + i * 0.05, 0.018, 0.09), Vector3(0.018, 0.01, 0.05), Color(0.95, 0.75, 0.25))
		"page":
			tint = Color(1.0, 0.92, 0.6)
			k.box(Vector3.ZERO, Vector3(0.26, 0.34, 0.045), Color(0.45, 0.1, 0.12), 0.012)
			k.box(Vector3(0.008, 0, 0), Vector3(0.245, 0.315, 0.052), Color(0.92, 0.89, 0.78))
			k.box(Vector3(0, 0, 0.029), Vector3(0.27, 0.35, 0.008), Color(0.45, 0.1, 0.12), 0.003)
			k.box(Vector3(0, 0.07, 0.035), Vector3(0.17, 0.06, 0.004), Color(0.92, 0.89, 0.78))
		"log":
			tint = Color(1.0, 0.75, 0.3)
			k.box(Vector3.ZERO, Vector3(0.34, 0.42, 0.05), Color(0.26, 0.31, 0.17), 0.012)
			k.box(Vector3(0, -0.01, 0.028), Vector3(0.27, 0.33, 0.008), Color(0.93, 0.92, 0.85))
			k.box(Vector3(0, 0.17, 0.035), Vector3(0.14, 0.045, 0.02), Color(0.7, 0.7, 0.72), 0.008)
			for i in 6:
				k.box(Vector3(0, 0.1 - i * 0.045, 0.034), Vector3(0.21, 0.01, 0.002), Color(0.2, 0.2, 0.22))
			k.box(Vector3(0.06, -0.12, 0.035), Vector3(0.09, 0.05, 0.002), Color(0.75, 0.1, 0.08))
		_:  # кейс с антидотом
			tint = Color(0.35, 0.65, 1.0)
			k.box(Vector3.ZERO, Vector3(0.55, 0.36, 0.2), Color(0.06, 0.2, 0.55), 0.04)
			k.box(Vector3.ZERO, Vector3(0.57, 0.03, 0.21), Color(0.7, 0.72, 0.76), 0.008)
			for face in [-1.0, 1.0]:
				k.box(Vector3(0, 0.08, 0.103 * face), Vector3(0.11, 0.035, 0.008), Color(0.95, 0.95, 0.95))
				k.box(Vector3(0, 0.08, 0.103 * face), Vector3(0.035, 0.11, 0.009), Color(0.95, 0.95, 0.95))
			k.tube(Vector3(-0.08, 0.2, 0), Vector3(0.08, 0.2, 0), 0.022, 0.022, Color(0.1, 0.1, 0.12), 8)
	var spin: Node3D = Floater.new()
	spin.position.y = 0.55
	var mi := MeshInstance3D.new()
	mi.mesh = k.build()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spin.add_child(mi)
	root.add_child(spin)
	# пятно света под предметом
	root.add_child(_halo(tint, 0.6))
	return root


static func _halo(tint: Color, radius: float) -> MeshInstance3D:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, cull_disabled;
uniform vec3 tint : source_color = vec3(1.0);
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float pulse = 0.75 + 0.25 * sin(TIME * 3.0);
	float ring = smoothstep(0.62, 0.72, r) * (1.0 - smoothstep(0.76, 0.9, r));
	ALBEDO = tint * (pow(max(1.0 - r, 0.0), 1.5) * 0.55 + ring * 0.6) * pulse;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint", tint)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = mat
	mi.position.y = 0.09
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Генератор у АЗС: красный корпус, бак, выхлоп, провод и лампы, которые загораются после запуска.
static func generator() -> Node3D:
	var root := Node3D.new()
	var k := MeshKit.new()
	var red := Color(0.62, 0.11, 0.07)
	var metal := Color(0.3, 0.31, 0.34)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.tube(Vector3(0.62 * sx, 0.05, 0.36 * sz), Vector3(0.62 * sx, 0.95, 0.36 * sz), 0.035, 0.035, metal, 6)
		k.tube(Vector3(0.62 * sx, 0.95, -0.36), Vector3(0.62 * sx, 0.95, 0.36), 0.035, 0.035, metal, 6)
	for sz in [-1.0, 1.0]:
		k.tube(Vector3(-0.62, 0.95, 0.36 * sz), Vector3(0.62, 0.95, 0.36 * sz), 0.035, 0.035, metal, 6)
	k.box(Vector3(0, 0.34, 0), Vector3(1.05, 0.46, 0.6), Color(0.14, 0.14, 0.15), 0.06)
	k.box(Vector3(0, 0.74, 0), Vector3(1.1, 0.28, 0.66), red, 0.09)
	k.tube(Vector3(0.22, 0.88, 0), Vector3(0.22, 0.94, 0), 0.07, 0.07, Color(0.08, 0.08, 0.08), 10)
	k.tube(Vector3(-0.52, 0.42, 0.18), Vector3(-0.82, 0.62, 0.18), 0.07, 0.06, metal, 8)
	k.box(Vector3(0.2, 0.36, 0.31), Vector3(0.5, 0.3, 0.02), Color(0.75, 0.73, 0.68), 0.008)
	for i in 4:
		k.tube(Vector3(0.04 + i * 0.11, 0.4, 0.32), Vector3(0.04 + i * 0.11, 0.4, 0.34), 0.03, 0.03, Color(0.1, 0.1, 0.1), 8)
	k.tube(Vector3(0.53, 0.2, 0.0), Vector3(1.5, 0.05, 0.5), 0.028, 0.028, Color(0.05, 0.05, 0.06), 6)
	k.tube(Vector3(1.5, 0.05, 0.5), Vector3(2.6, 0.05, -0.2), 0.028, 0.028, Color(0.05, 0.05, 0.06), 6)
	k.mottle(0.2)
	var body := MeshInstance3D.new()
	body.name = "body"
	body.mesh = k.build()
	root.add_child(body)
	var lamp := MeshInstance3D.new()
	lamp.name = "lamp"
	var bulb := SphereMesh.new()
	bulb.radius = 0.07
	bulb.height = 0.14
	lamp.mesh = bulb
	lamp.position = Vector3(-0.3, 0.94, 0)
	lamp.material_override = MeshKit.glow_material(Color(1.0, 0.15, 0.08), 2.0)
	root.add_child(lamp)
	root.add_child(_halo(Color(1.0, 0.55, 0.2), 1.5))
	return root


## Запустили: лампа зеленеет, над площадкой загорается свет, гудит мотор.
static func power_on(node: Node3D) -> void:
	node.get_node("lamp").material_override = MeshKit.glow_material(Color(0.2, 1.0, 0.3), 2.5)
	var light := OmniLight3D.new()
	light.position = Vector3(1.5, 3.6, 0.0)
	light.omni_range = 15.0
	light.light_color = Color(1.0, 0.86, 0.62)
	light.light_energy = 2.2
	node.add_child(light)
	var hum := AudioStreamPlayer3D.new()
	hum.stream = _engine_loop()
	hum.unit_size = 7.0
	hum.max_distance = 55.0
	hum.autoplay = true
	node.add_child(hum)


static func shake(node: Node3D) -> void:
	var body: Node3D = node.get_node("body")
	body.position = Vector3(randf_range(-0.006, 0.006), randf_range(-0.004, 0.004), 0.0)


static func _engine_loop() -> AudioStreamWAV:
	var rate := 22050
	var count := rate
	var data := PackedByteArray()
	data.resize(count * 2)
	var noise := 0.0
	for i in count:
		var t := float(i) / rate
		noise = lerpf(noise, randf_range(-1.0, 1.0), 0.2)
		var pulse := pow(maxf(0.0, sin(TAU * 34.0 * t)), 4.0)
		var s := sin(TAU * 68.0 * t) * 0.25 + pulse * (0.55 + noise * 0.6) + noise * 0.12
		data.encode_s16(i * 2, int(clampf(s * 0.55, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = count
	return wav
