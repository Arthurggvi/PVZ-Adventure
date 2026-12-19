extends Node

const Art := preload("res://scripts/adventure/midnight_city/city_art_direction.gd")
const Layout := preload("res://scripts/adventure/midnight_city/cinematic_layout.gd")
func _ready() -> void:
	var errors:=PackedStringArray()
	var shots: Dictionary={}
	var old:=Art.sample(-1.0)
	var max_step:=0.0
	for i: int in range(1801):
		var s:=Art.sample(float(i))
		shots[s["shot"]]=true
		if s["focal"]<Layout.FOCAL_BOUNDS[0] or s["focal"]>Layout.FOCAL_BOUNDS[1] or s["tilt"]<Layout.TILT_BOUNDS[0] or s["tilt"]>Layout.TILT_BOUNDS[1]:
			errors.append("camera outside conservative bounds")
		for key: String in ["focal","tilt","exposure","halation","air","shutter","quiet","transit"]:
			if not is_finite(float(s[key])):
				errors.append("invalid art parameter "+key)
			if absf(float(s[key])-float(old[key]))>(3.0 if key=="focal" else .3):
				errors.append("discontinuous profile "+key)
		max_step=maxf(max_step,absf(float(s["focal"])-float(old["focal"])))
		old=s
	if shots.size()!=6:
		errors.append("missing shot family")
	for key: String in ["focal","tilt","exposure","halation","air","shutter","quiet","transit"]:
		if not is_equal_approx(float(Art.sample(0.0)[key]),float(Art.sample(1800.0)[key])):
			errors.append("periodic discontinuity "+key)
	print("MIDNIGHT_ART_DIRECTION shot_families=",shots.size()," max_focal_step=",max_step," errors=",errors)
	get_tree().quit(0 if errors.is_empty() else 1)
