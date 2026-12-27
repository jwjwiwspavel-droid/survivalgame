extends Node3D
## Живой город: огонь в бочках и разбитых машинах и стаи ворон, которые взлетают из-под ног.

const MeshKit := preload("res://scripts/meshkit.gd")
const SettingsScript := preload("res://scripts/settings.gd")

const FLOCKS := [Vector3(2.0, 0.05, -13.0), Vector3(-2.0, 0.05, 27.0), Vector3(24.0, 0.05, 2.0),
		Vector3(-29.0, 0.05, -1.5), Vector3(76.0, 0.05, -12.0), Vector3(-73.0, 0.05, 71.0)]
const BIRDS := 5

var player
var fires: Array = []          # [позиция, размер]: заполняет city_scenery.gd
var _flocks: Array = []
var _flame_mesh: QuadMesh
var _crackle: AudioStreamWAV
var _caw: AudioStreamWAV


func _ready() -> void:
	_crackle = _make_crackle()
	_caw = _make_caw()
	for f in fires:
		_fire(f[0], f[1])
	_make_flocks()


func _fire(at: Vector3, size: float) -> void:
	if _flame_mesh == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo = true
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(1, 1, 1, 0))
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.width = 48
		tex.height = 48
		mat.albedo_texture = tex
		_flame_mesh = QuadMesh.new()
		_flame_mesh.size = Vector2(0.55, 0.55)
		_flame_mesh.material = mat
	var p := CPUParticles3D.new()
	p.mesh = _flame_mesh
	p.amount = 8 if SettingsScript.quality == 0 else 20
	p.lifetime = 0.85
	p.preprocess = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.24, 0.05, 0.24) * size
	p.direction = Vector3.UP
	p.spread = 9.0
	p.gravity = Vector3(0.2, 1.4, 0.0)
	p.initial_velocity_min = 0.4 * size
	p.initial_velocity_max = 1.1 * size
	p.scale_amount_min = 0.7 * size
	p.scale_amount_max = 1.4 * size
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 0.82, 0.35, 0.9))
	fade.set_color(1, Color(0.6, 0.08, 0.02, 0.0))
	fade.add_point(0.45, Color(1.0, 0.4, 0.05, 0.7))
	p.color_ramp = fade
	p.position = at
	p.visibility_range_end = 90.0
	add_child(p)
	# дрожащий отсвет на земле
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, cull_disabled;
uniform float seed = 0.0;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float flicker = 0.8 + 0.12 * sin(TIME * 11.0 + seed) + 0.08 * sin(TIME * 27.0 + seed * 3.0);
	ALBEDO = vec3(0.34, 0.14, 0.03) * pow(max(1.0 - r, 0.0), 1.6) * flicker;
}
"""
	var glow := ShaderMaterial.new()
	glow.shader = shader
	glow.set_shader_parameter("seed", randf() * 10.0)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 6.5 * size
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = glow
	mi.position = Vector3(at.x, 0.22, at.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 70.0
	add_child(mi)
	var snd := AudioStreamPlayer3D.new()
	snd.stream = _crackle
	snd.unit_size = 3.0
	snd.max_distance = 22.0
	snd.pitch_scale = randf_range(0.85, 1.15)
	snd.position = at
	snd.autoplay = true
	add_child(snd)


func _make_flocks() -> void:
	var black := Color(0.035, 0.035, 0.045)
	var k := MeshKit.new()
	k.ball(Vector3(0, 0.12, 0), Vector3(0.085, 0.085, 0.16), black, 8, 6)
	k.ball(Vector3(0, 0.2, -0.13), Vector3(0.055, 0.055, 0.065), black, 7, 5)
	k.tube(Vector3(0, 0.2, -0.18), Vector3(0, 0.18, -0.27), 0.02, 0.002, Color(0.35, 0.3, 0.12), 5)
	k.box(Vector3(0, 0.12, 0.18), Vector3(0.08, 0.012, 0.14), black)
	for sx in [-1.0, 1.0]:
		k.tube(Vector3(0.03 * sx, 0.07, 0), Vector3(0.035 * sx, 0.0, 0.01), 0.008, 0.008, Color(0.2, 0.17, 0.1), 4)
	var body := k.build()
	var w := MeshKit.new()
	w.triangle(Vector3(0, 0, -0.08), Vector3(0.32, 0, 0.04), Vector3(0, 0, 0.08), black, Vector3.UP)
	w.triangle(Vector3(0, 0, -0.08), Vector3(0.32, 0, 0.04), Vector3(0, 0, 0.08), black, Vector3.DOWN)
	var wing := w.build(MeshKit.material(0.8, 0.0, true))
	for home in FLOCKS:
		var flock := {"home": home, "birds": [], "flying": false, "t": 0.0}
		var snd := AudioStreamPlayer3D.new()
		snd.stream = _caw
		snd.unit_size = 6.0
		snd.max_distance = 45.0
		snd.position = home
		add_child(snd)
		flock["sound"] = snd
		for i in BIRDS:
			var bird := Node3D.new()
			var mi := MeshInstance3D.new()
			mi.mesh = body
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 60.0
			bird.add_child(mi)
			var wings := []
			for sx in [-1.0, 1.0]:
				var pivot := Node3D.new()
				pivot.position = Vector3(0.06 * sx, 0.15, 0)
				var wm := MeshInstance3D.new()
				wm.mesh = wing
				wm.scale.x = sx
				wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wm.visibility_range_end = 60.0
				pivot.add_child(wm)
				pivot.rotation.z = -1.25 * sx   # сложены
				bird.add_child(pivot)
				wings.append(pivot)
			add_child(bird)
			flock["birds"].append({"node": bird, "wings": wings, "vel": Vector3.ZERO, "phase": randf() * TAU})
		_settle(flock)
		_flocks.append(flock)


func _settle(flock: Dictionary) -> void:
	flock["flying"] = false
	flock["t"] = 0.0
	for b in flock["birds"]:
		var n: Node3D = b["node"]
		var home: Vector3 = flock["home"]
		n.position = home + Vector3(randf_range(-1.6, 1.6), 0.0, randf_range(-1.6, 1.6))
		n.rotation = Vector3(0, randf() * TAU, 0)
		n.visible = true
		var side := -1.0
		for wing in b["wings"]:
			wing.rotation.z = -1.25 * side
			side = 1.0


func _scare(flock: Dictionary, from: Vector3) -> void:
	flock["flying"] = true
	flock["t"] = 0.0
	flock["sound"].play()
	for b in flock["birds"]:
		var n: Node3D = b["node"]
		var away: Vector3 = n.position - from
		away.y = 0.0
		var dir := away.normalized().rotated(Vector3.UP, randf_range(-0.7, 0.7))
		b["vel"] = dir * randf_range(3.5, 6.0) + Vector3(0, randf_range(2.5, 4.5), 0)
		n.rotation.y = atan2(-dir.x, -dir.z)


func _process(delta: float) -> void:
	if player == null:
		return
	var p: Vector3 = player.global_position
	for flock in _flocks:
		flock["t"] += delta
		var t: float = flock["t"]
		var home: Vector3 = flock["home"]
		var d := Vector2(p.x - home.x, p.z - home.z).length()
		if not flock["flying"]:
			if d < 9.0:
				_scare(flock, p)
			elif d < 45.0:
				# клюют что-то на асфальте
				for b in flock["birds"]:
					var n: Node3D = b["node"]
					n.rotation.x = -maxf(0.0, sin(t * 3.0 + b["phase"]) - 0.6) * 1.6
			continue
		if t > 7.0:
			for b in flock["birds"]:
				b["node"].visible = false
			if t > 60.0 and d > 35.0:
				_settle(flock)
			continue
		for b in flock["birds"]:
			var n: Node3D = b["node"]
			n.position += b["vel"] * delta
			n.rotation.x = 0.15
			var flap := sin(t * 19.0 + b["phase"]) * 0.9
			b["wings"][0].rotation.z = -flap
			b["wings"][1].rotation.z = flap


func _make_crackle() -> AudioStreamWAV:
	var rate := 11025
	var count := rate * 2
	var data := PackedByteArray()
	data.resize(count * 2)
	var low := 0.0
	var snap := 0.0
	for i in count:
		low = lerpf(low, randf_range(-1.0, 1.0), 0.06)
		if randf() < 0.0022:
			snap = randf_range(0.4, 1.0)
		snap *= 0.96
		var s := low * 0.5 + snap * randf_range(-1.0, 1.0)
		data.encode_s16(i * 2, int(clampf(s * 0.6, -1.0, 1.0) * 28000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = count
	return wav


func _make_caw() -> AudioStreamWAV:
	var rate := 11025
	var count := int(rate * 1.1)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in count:
		var t := float(i) / rate
		var s := 0.0
		for start in [0.0, 0.32, 0.68]:
			var u: float = (t - start) / 0.22
			if u > 0.0 and u < 1.0:
				phase += (620.0 - 190.0 * u) / rate
				s = (fmod(phase, 1.0) * 2.0 - 1.0) * sin(PI * u) * (0.75 + 0.25 * randf())
		data.encode_s16(i * 2, int(clampf(s * 0.5, -1.0, 1.0) * 26000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav
