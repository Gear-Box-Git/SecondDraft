class_name Sparks
extends Node3D
## A short spray of sparks and a ring of dust where metal meets metal.

func burst(at: Vector3, up: Vector3, size: float) -> void:
	position = at
	if Settings.get_v("access/reduced_flashing"):
		size *= 0.5
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = int(18 * size) + 4
	p.lifetime = 0.45
	p.direction = up
	p.spread = 85.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 5.5 * size
	p.gravity = -up * 9.0
	p.scale_amount_min = 0.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6 * size
	var b := BoxMesh.new()
	b.size = Vector3(0.035, 0.035, 0.12)
	p.mesh = b
	p.particle_flag_align_y = true
	p.material_override = Models.glow_mat(Color("ffc27a"), 4.0)
	add_child(p)
	p.emitting = true
	get_tree().create_timer(0.8).timeout.connect(queue_free)
