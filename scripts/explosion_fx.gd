extends Node3D
## Визуал взрыва: вспышка, огненные искры, дым и короткий свет. Удаляется сам.

const LIFE := 1.6

var radius := 5.0
var age := 0.0
var flash: MeshInstance3D
var light: OmniLight3D


func _ready() -> void:
	var fire := StandardMaterial3D.new()
	fire.albedo_color = Color(1.0, 0.7, 0.2)
	fire.emission_enabled = true
	fire.emission = Color(1.0, 0.55, 0.1)
	fire.emission_energy_multiplier = 4.0
	fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 12
	ball.rings = 6
	flash = MeshInstance3D.new()
	flash.mesh = ball
	flash.material_override = fire
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.scale = Vector3.ONE * 0.1
	add_child(flash)

	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.omni_range = radius * 2.5
	light.light_energy = 6.0
	light.shadow_enabled = false
	add_child(light)

	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.albedo_color = Color(0.13, 0.12, 0.11)
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var puff := SphereMesh.new()
	puff.radius = 0.3
	puff.height = 0.6
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = smoke_mat
	var smoke := _particles(puff, 22, 1.3)
	smoke.direction = Vector3.UP
	smoke.spread = 40.0
	smoke.initial_velocity_min = 1.5
	smoke.initial_velocity_max = 4.0
	smoke.gravity = Vector3(0, 0.6, 0)
	smoke.scale_amount_min = 1.0
	smoke.scale_amount_max = 2.4
	smoke.emission_sphere_radius = 0.6

	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.09, 0.09, 0.09)
	spark_mesh.material = fire
	var sparks := _particles(spark_mesh, 34, 0.6)
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.initial_velocity_min = radius * 0.8
	sparks.initial_velocity_max = radius * 1.6
	sparks.gravity = Vector3(0, -9.8, 0)
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.4

	var dirt_mat := StandardMaterial3D.new()
	dirt_mat.albedo_color = Color(0.25, 0.18, 0.1)
	var clod := BoxMesh.new()
	clod.size = Vector3(0.2, 0.16, 0.2)
	clod.material = dirt_mat
	var dirt := _particles(clod, 16, 0.9)
	dirt.direction = Vector3.UP
	dirt.spread = 60.0
	dirt.initial_velocity_min = 3.0
	dirt.initial_velocity_max = radius * 1.2
	dirt.gravity = Vector3(0, -12.0, 0)

	smoke.restart()
	sparks.restart()
	dirt.restart()


func _particles(mesh: Mesh, count: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = life
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _process(delta: float) -> void:
	age += delta
	if age < 0.2:
		var k := age / 0.2
		flash.scale = Vector3.ONE * lerpf(0.2, radius * 0.9, sqrt(k))
	elif age < 0.35:
		flash.scale = Vector3.ONE * radius * 0.9 * (1.0 - (age - 0.2) / 0.15)
	else:
		flash.visible = false
	light.light_energy = maxf(0.0, 6.0 * (1.0 - age / 0.35))
	if age > LIFE:
		queue_free()
