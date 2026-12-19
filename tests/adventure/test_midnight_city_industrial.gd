extends SceneTree

const Media := preload("res://scripts/adventure/midnight_city/city_commercial_media.gd")
const Commercial := preload("res://scripts/adventure/midnight_city/commercial_layout.gd")
const Transit := preload("res://scripts/adventure/midnight_city/city_foreground_transit.gd")
var errors: Array[String]=[]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var m:=Media.new()
	m.configure()
	var selected:=0
	for route: float in [1006.,1014.,1022.,1030.,1040.]:
		var clock:=44.+(route-161.9047619)/40.
		m.advance(clock,true)
		var lights:=m.nearby_lights(route,false,2)
		var local:=false
		for lamp: Dictionary in lights:
			var panel: Dictionary=Commercial.PANELS[int(lamp["id"])]
			if String(panel.get("host","")).begins_with("precinct:bluehour"):
				local=true
			if float(lamp["energy"])<0.:errors.append("negative emission")
		if local:selected+=1
		print("NEON_STATION_LIGHT ",route," ",local," ",lights.size())
		if lights.size()>2:errors.append("dynamic budget")
	if selected<4:errors.append("near receiver excluded")
	m.set_reduced(true)
	if not m.nearby_lights(1022.,false,3).is_empty():errors.append("reduced quality lights")
	var t:=Transit.new()
	t.configure()
	for route: Dictionary in t._routes:
		var last: Dictionary={}
		for j: int in range(1201):
			var time:=float(route["cycle"])*float(j)/1200.
			var state:=t._motion(route,time)
			var sample:=t._sample(route,float(state["s"]))
			var a:=t._car_pose(route,float(state["s"]),-1.)
			var b:=t._car_pose(route,float(state["s"]),1.)
			if not last.is_empty() and (sample["p"] as Vector3).distance_to(last["p"])>1.5:
				errors.append("train discontinuity")
			last=sample
			if (a["p"] as Vector3).distance_to(b["p"])<6.5:errors.append("car collision")
	t.release()
	print("INDUSTRIAL_RUNTIME_TEST local_selected=",selected,"/5 errors=",errors)
	quit(0 if errors.is_empty() else 1)
