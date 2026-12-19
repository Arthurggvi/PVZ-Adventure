extends Node

const Soundscape := preload("res://scripts/adventure/midnight_city/city_soundscape.gd")

## Regression: the city mix must never attenuate the shared music/battle buses.
func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var master := AudioServer.get_bus_index(&"Master")
	var music := AudioServer.get_bus_index(&"BGM")
	var sfx := AudioServer.get_bus_index(&"SFX")
	var track := AudioServer.get_bus_index(&"BGM Track")
	var original_count := AudioServer.bus_count
	var master_effects: Array[AudioEffect] = []
	for i: int in range(AudioServer.get_bus_effect_count(master)):
		master_effects.append(AudioServer.get_bus_effect(master, i))
	var levels := [AudioServer.get_bus_volume_db(master), AudioServer.get_bus_volume_db(music),
		AudioServer.get_bus_volume_db(sfx), AudioServer.get_bus_volume_db(track)]
	var errors := PackedStringArray()
	for iteration: int in range(2):
		var city := Soundscape.new()
		add_child(city)
		city.configure(self)
		city.configure(self) # Repeated initialization must not duplicate bus ownership.
		var group_name := StringName("MidnightCityAmbienceGroup_%s" % city.get_instance_id())
		var group := AudioServer.get_bus_index(group_name)
		if group < 0 or AudioServer.bus_count != original_count + Soundscape.TRACKS.size() + 1:
			errors.append("incorrect city bus count")
		else:
			if AudioServer.get_bus_send(group) != &"SFX" or not is_equal_approx(AudioServer.get_bus_volume_db(group), -3.5):
				errors.append("incorrect ambience group routing or trim")
			for i: int in range(Soundscape.TRACKS.size()):
				var source := AudioServer.get_bus_index(StringName("MidnightCityAmbience_%s_%d" % [city.get_instance_id(), i]))
				if source <= group or AudioServer.get_bus_send(source) != group_name:
					errors.append("incorrect spatial voice send")
		if AudioServer.get_bus_effect_count(master) != master_effects.size() + 1:
			errors.append("unexpected master effect")
		else:
			var limiter := AudioServer.get_bus_effect(master, master_effects.size()) as AudioEffectHardLimiter
			if limiter == null or not is_equal_approx(limiter.ceiling_db, -2.0) or not is_zero_approx(limiter.pre_gain_db):
				errors.append("master peak guard configuration")
		var diag := city.diagnostics()
		if not is_zero_approx(float(diag["master_trim_db"])):
			errors.append("master attenuation remains")
		for i: int in range(master_effects.size()):
			if AudioServer.get_bus_effect(master, i) != master_effects[i]:
				errors.append("pre-existing master effect changed")
		if levels != [AudioServer.get_bus_volume_db(master), AudioServer.get_bus_volume_db(music),
			AudioServer.get_bus_volume_db(sfx), AudioServer.get_bus_volume_db(track)]:
			errors.append("shared bus volume changed")
		city.free()
		if AudioServer.bus_count != original_count or AudioServer.get_bus_effect_count(master) != master_effects.size():
			errors.append("city mix leaked after exit")
		for i: int in range(master_effects.size()):
			if AudioServer.get_bus_effect(master, i) != master_effects[i]:
				errors.append("pre-existing master effect removed")
	print("MIDNIGHT_CITY_AUDIO_ROUTING ", "PASS" if errors.is_empty() else "FAIL", " errors=", errors)
	get_tree().quit(0 if errors.is_empty() else 1)

