extends RefCounted
## The mixing desk. Built in code so that Sfx and Music work in any project, in any autoload order.

const NAMES: Array[StringName] = [&"Music", &"Effects", &"Interface", &"Ambience"]


static func ensure() -> void:
	if AudioServer.get_bus_index(&"Music") != -1 and AudioServer.get_bus_index(&"Ambience") != -1:
		return
	for n in NAMES:
		if AudioServer.get_bus_index(n) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, n)
			AudioServer.set_bus_send(i, &"Master")
	# Many guns at once must not clip.
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	lim.release = 0.15
	AudioServer.add_bus_effect(0, lim)

	var fx := AudioServer.get_bus_index(&"Effects")
	var glue := AudioEffectCompressor.new()
	glue.threshold = -7.0
	glue.ratio = 2.5
	glue.attack_us = 20000.0
	glue.release_ms = 220.0
	AudioServer.add_bus_effect(fx, glue)
	var wall := AudioEffectLowPassFilter.new()
	wall.cutoff_hz = 900.0
	AudioServer.add_bus_effect(fx, wall)
	AudioServer.set_bus_effect_enabled(fx, 1, false)

	var mu := AudioServer.get_bus_index(&"Music")
	# Big blows push the music back a little, then let it return.
	var duck := AudioEffectCompressor.new()
	duck.sidechain = &"Effects"
	duck.threshold = -20.0
	duck.ratio = 2.0
	duck.attack_us = 15000.0
	duck.release_ms = 450.0
	AudioServer.add_bus_effect(mu, duck)
	var dull := AudioEffectLowPassFilter.new()
	dull.cutoff_hz = 700.0
	AudioServer.add_bus_effect(mu, dull)
	AudioServer.set_bus_effect_enabled(mu, 1, false)


## 0..1 from a slider. Squared, so that half way sounds like half.
static func set_volume(bus: StringName, amount: float) -> void:
	ensure()
	var i := AudioServer.get_bus_index(bus)
	if i == -1:
		push_warning("No such sound bus: %s" % bus)
		return
	var a := clampf(amount, 0.0, 1.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(a * a, 0.00001)))
	AudioServer.set_bus_mute(i, a <= 0.0)


static func get_volume(bus: StringName) -> float:
	ensure()
	var i := AudioServer.get_bus_index(bus)
	if i == -1 or AudioServer.is_bus_mute(i):
		return 0.0
	return sqrt(db_to_linear(AudioServer.get_bus_volume_db(i)))
