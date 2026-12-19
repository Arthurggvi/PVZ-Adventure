extends Node

const Media := preload("res://scripts/adventure/midnight_city/city_commercial_media.gd")
const Layout := preload("res://scripts/adventure/midnight_city/commercial_layout.gd")

func _ready() -> void:
	var m:=Media.new()
	m.configure()
	var errors:=PackedStringArray()
	var first: Image=m.get("_state")
	var initial:=first.get_data()
	var changed:=false
	var max_lamps:=0
	var seen: Dictionary={}
	for sample: int in range(180):
		var time:=float(sample)*.25
		m.advance(time,true)
		var lamps:=m.nearby_lights(time*40.0,false,2)
		max_lamps=maxi(max_lamps,lamps.size())
		if lamps.size()>2:
			errors.append("light budget")
		for light: Dictionary in lamps:
			var id:=int(light["id"])
			seen[id]=true
			var expected: Vector3=m.get("_colors")[id]
			var peak:=maxf(expected.x,maxf(expected.y,expected.z))
			var tint:=expected/maxf(peak,.001)
			var rgb: Color=(light["color"] as Color).srgb_to_linear()
			if Vector3(rgb.r,rgb.g,rgb.b).distance_to(tint)>.0005:
				errors.append("timeline emission mismatch")
			if not (light["pos"] as Vector3).is_finite() or float(light["energy"])<0.0:
				errors.append("invalid light")
		if initial!=first.get_data():
			changed=true
	if not changed or seen.size()<5 or max_lamps!=2:
		errors.append("playback/route coverage")
	var legacy_count:=0
	for item: Dictionary in Layout.PANELS:
		if not String(item["legacy"]).is_empty():
			legacy_count+=1
			if m.legacy_slot(int(item["owner"]),item["legacy"])!=int(item["id"]):
				errors.append("legacy lookup")
	if legacy_count!=10:
		errors.append("legacy screen count")
	m.set_reduced(true)
	var static_state:=first.get_data()
	m.advance(1000.0)
	if static_state!=first.get_data() or not m.nearby_lights(12.0,true,2).is_empty():
		errors.append("FX off")
	m.set_reduced(false)
	if m.nearby_lights(0.0,false,2).is_empty():
		errors.append("FX restore")
	print("MIDNIGHT_COMMERCIAL ",m.diagnostics()," active_sources=",seen.size()," errors=",errors)
	get_tree().quit(0 if errors.is_empty() else 1)
