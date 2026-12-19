## The single playback and light source registry for all commercial media.
## Authored geometry and metadata are compiled by build_commercial_district.py.
## Every visual and dynamic source samples the same timeline and source mean.
extends RefCounted

const Layout := preload("res://scripts/adventure/midnight_city/commercial_layout.gd")
const Urban := preload("res://scripts/adventure/midnight_city/cinematic_layout.gd")
const ART := "res://assets/adventure/midnight_city/world3d/"
const UPDATE_RATE := 20.0
const LUMA := Vector3(.2126,.7152,.0722)
var _atlas: Texture2D
var _state: Image
var _texture: ImageTexture
var _legacy: Dictionary={}
var _colors: Array[Vector3]=[]
var _positions: Array[Vector3]=[]
var _faces: Array[Dictionary]=[]
var _bound_materials: Array[ShaderMaterial]=[]
var _large: Array[int]=[]
var _tick: int=-2147483648
var _reduced: bool=false
var _clock: float=0.0
var _last_lamps: int=0
var _blend_count: int=0
var _facades: Array[Dictionary]=[]

func configure() -> void:
	_atlas=load(ART+"commercial_atlas.webp") as Texture2D
	assert(_atlas!=null)
	_state=Image.create(Layout.PANELS.size(),4,false,Image.FORMAT_RGBAF)
	_state.fill(Color(0,0,0,0))
	_texture=ImageTexture.create_from_image(_state)
	for item: Dictionary in Layout.PANELS:
		var i:=int(item["id"])
		assert(i==_colors.size() and Layout.CAMPAIGNS.has(item["campaign"]))
		_colors.append(Vector3.ZERO)
		_positions.append(_v3(item["p"]))
		if item["category"]!="small" or item["form"]=="near":
			_large.append(i)
			var total:=0.0
			for face: Dictionary in item["faces"]:
				total+=float(face["area"])
			for face: Dictionary in item["faces"]:
				_faces.append({"id":i,"p":_v3(face["p"]),"normal":_v3(face["normal"]),
					"fraction":float(face["area"])/maxf(total,.001),"area":float(face["area"])})
		if not String(item["legacy"]).is_empty():
			_legacy["%d|%s"%[int(item["owner"]),item["legacy"]]]=i
	advance(0.0,true)

func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]),float(a[1]),float(a[2]))

func _rect(a: Array) -> Color:
	return Color(float(a[0]),float(a[1]),float(a[2]),float(a[3]))

func legacy_slot(owner: int,mesh_id: String) -> int:
	return int(_legacy.get("%d|%s"%[owner,mesh_id],-1))

func bind(material: ShaderMaterial) -> void:
	material.set_shader_parameter("commercial_atlas",_atlas)
	material.set_shader_parameter("commercial_state",_texture)
	material.set_shader_parameter("commercial_clock",_clock)
	if not _bound_materials.has(material):
		_bound_materials.append(material)

func bind_facade(material: ShaderMaterial,slot: int) -> void:
	material.set_shader_parameter("commercial_mean_enabled",true)
	material.set_shader_parameter("commercial_mean",_colors[slot])
	_facades.append({"material":material,"slot":slot})

func set_reduced(value: bool) -> void:
	if value==_reduced:
		return
	_reduced=value
	advance(_clock,true)

func advance(clock: float,force: bool=false) -> void:
	_clock=clock
	for material: ShaderMaterial in _bound_materials:
		material.set_shader_parameter("commercial_clock",clock if not _reduced else 0.0)
	var tick:=floori(clock*UPDATE_RATE)
	if not force and (tick==_tick or _reduced):
		return
	_tick=tick
	_blend_count=0
	for item: Dictionary in Layout.PANELS:
		var id:=int(item["id"])
		var seq: Array=Layout.CAMPAIGNS[item["campaign"]]
		var duration:=float(item["duration"])
		var t:=(_clock+float(item["phase"]))/duration if not _reduced else float(item["phase"])/duration
		var index:=posmod(floori(t),seq.size())
		var next:=posmod(index+1,seq.size())
		var blend:=smoothstep(.79,1.0,fposmod(t,1.0)) if seq.size()>1 and not _reduced else 0.0
		var a: Dictionary=seq[index]
		var b: Dictionary=seq[next]
		var rect: Array=a["uv"]
		var aspect: float=float(rect[2])*_atlas.get_width()/maxf(float(rect[3])*_atlas.get_height(),.001)
		_state.set_pixel(id,0,_rect(a["uv"]))
		_state.set_pixel(id,1,_rect(b["uv"]))
		_state.set_pixel(id,2,Color(blend,float(item["gain"]),aspect,float(item["material"])))
		_state.set_pixel(id,3,Color(float(item["motion"]),float(item["phase"]),duration,1.0 if _reduced else 0.0))
		_colors[id]=_v3(a["rgb"]).lerp(_v3(b["rgb"]),blend)
		if item.has("mean_override") or item["form"]=="hologram":
			_colors[id]=_v3(item["mean"])
		if int(item["motion"])==4 and not _reduced:
			_colors[id]*=.92+.08*sin(clock*.86+float(item["phase"]))
		if blend>.001 and blend<.999:
			_blend_count+=1
	_texture.update(_state)
	for item: Dictionary in _facades:
		var material: ShaderMaterial=item["material"]
		material.set_shader_parameter("commercial_mean",_colors[int(item["slot"])])

func nearby_lights(route: float,live: bool,limit: int) -> Array[Dictionary]:
	var output: Array[Dictionary]=[]
	_last_lamps=0
	if _reduced or limit<=0:
		return output
	# Physical emitters in the one nearest periodic copy. Rank by plausible
	# incident energy at the truck, not by screen pixel or authored color.
	var candidates: Array[Dictionary]=[]
	for face: Dictionary in _faces:
		var id:=int(face["id"])
		var item: Dictionary=Layout.PANELS[id]
		var n: Vector3=face["normal"]
		var p: Vector3=face["p"]
		p+=n*.48
		p.x=fposmod(p.x+route+Urban.PERIOD*.5,Urban.PERIOD)-Urban.PERIOD*.5
		var distance:=p.distance_to(Vector3(-2.0,2.0,-55.0))
		var radius:=float(item["radius"])
		var ratio:=distance/radius
		var is_near:=String(item["form"])=="near"
		var near_delta:=Vector3(-2.0,15.0,-44.0)-p
		var near_distance:=near_delta.length()
		if ratio>=1.75 and (not is_near or near_distance/radius>=1.6):
			continue
		var rgb:=_colors[id]
		if live and bool(item["live"]):
			# News signal itself stays the actual live texture. Its moving
			# spill is a bounded calibrated neutral approximation, no readback.
			rgb=Vector3(.19,.24,.31)
		var peak:=maxf(rgb.x,maxf(rgb.y,rgb.z))
		var energy:=float(item["power"])*peak*.63*float(face["fraction"])
		var forward:=maxf((Vector3(-2.0,2.0,-55.0)-p).dot(n)/maxf(distance,.01),0.0)
		var score:=energy*(1.0-smoothstep(.52,1.8,ratio))/(.28+ratio*ratio)*pow(forward,.65)
		var local_score:=0.0
		if is_near:
			var q:=near_distance/radius
			var incidence:=maxf(near_delta.dot(n)/maxf(near_distance,.01),0.)
			local_score=energy*(1.-smoothstep(.45,1.4,q))/(.28+q*q)*pow(incidence,.65)
			local_score*=1.-smoothstep(22.,52.,absf(p.x))
			score=maxf(score,local_score)
		if score<.012:
			continue
		var tint:=rgb/maxf(peak,.001)
		var color:=Color(tint.x,tint.y,tint.z,1).linear_to_srgb()
		candidates.append({"pos":p,"color":color,"radius":radius,
			"energy":energy,"haze":energy*.00185,"shadow":true,"dynamic":true,
			"commercial":true,"normal":n,"score":score,"local_score":local_score,"id":id})
	# A local receiver (rail, platform and glazing) has its own candidate
	# domain. Reserve one slot only while its influence is meaningful.
	# This prevents an extremely bright far billboard monopolising both slots.
	if limit>=2:
		var best: Dictionary={}
		var second:=0.0
		for item: Dictionary in candidates:
			var strength: float=item["local_score"]
			if best.is_empty() or strength>float(best["local_score"]):
				if not best.is_empty():second=maxf(second,float(best["local_score"]))
				best=item
			else:second=maxf(second,strength)
		if not best.is_empty() and float(best["local_score"])>.018:
			var strength: float=best["local_score"]
			var fade:=smoothstep(.018,.12,strength)
			var local: Dictionary=best.duplicate()
			local["energy"]=float(local["energy"])*fade
			local["haze"]=float(local["haze"])*fade
			output.append(local)
			candidates.erase(best)
			limit-=1
	candidates.sort_custom(func(a: Dictionary,b: Dictionary)->bool:return float(a["score"])>float(b["score"]))
	var cut: float=float(candidates[limit]["score"]) if candidates.size()>limit else 0.0
	for i: int in range(mini(limit,candidates.size())):
		var entry: Dictionary=candidates[i]
		var scale:=smoothstep(0.0,maxf(.12,float(entry["score"])*.45),float(entry["score"])-cut) if cut>0 else 1.0
		entry["energy"]=float(entry["energy"])*scale
		entry["haze"]=float(entry["haze"])*scale
		output.append(entry)
	_last_lamps=output.size()
	return output

## A small, separate specular receiver budget. Physical rectangular
## screens reflect the actual playback atlas; split faces reflect their
## measured mean. This does not steal any of the ten dynamic light slots.
func nearby_reflections(route: float) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if _reduced:return result
	var receiver:=Vector3(-2.,14.,-47.)
	var candidates: Array[Dictionary]=[]
	for face: Dictionary in _faces:
		var id: int=face["id"]
		var item: Dictionary=Layout.PANELS[id]
		var form: String=item["form"]
		if form in ["hologram","letters","neon"]:continue
		var p: Vector3=face["p"]
		p.x=fposmod(p.x+route+Urban.PERIOD*.5,Urban.PERIOD)-Urban.PERIOD*.5
		if absf(p.x)>160. or p.z<-250.:continue
		var n: Vector3=face["normal"]
		if absf(n.y)>.10:continue
		var size: Array=item["size"]
		var h:=maxf(.15,float(size[1]))
		var w:=minf(float(size[0]),maxf(.15,float(face["area"])/h))
		var delta:=receiver-p
		var d:=maxf(3.,delta.length())
		var front:=maxf(0.,delta.dot(n)/d)
		var rgb:=_colors[id]*float(item["gain"])*1.30
		var peak:=maxf(rgb.x,maxf(rgb.y,rgb.z))
		var score:=sqrt(w*h)/(d+8.)*(.24+.76*sqrt(front))*sqrt(maxf(peak,.025))
		if form=="near":score*=1.22
		var exact: bool=form in ["flat","legacy","near","roof","bridge","blade"] and absf(w-float(size[0]))<.08 and not bool(item["live"])
		candidates.append({"p":p,"n":n,"size":Vector2(w,h),"id":id,"rgb":rgb,"exact":exact,"score":score})
	# At most one visible face per panel unless its two sides are distinct
	# physical receiver domains. The ranking is bounded, not per pixel.
	candidates.sort_custom(func(a: Dictionary,b: Dictionary)->bool:return float(a["score"])>float(b["score"]))
	var used: Dictionary={}
	for e: Dictionary in candidates:
		if result.size()>=6:break
		if used.has(e["id"]):continue
		used[e["id"]]=true
		result.append(e)
	return result

func sound_activity(route: float) -> Dictionary:
	var weight:=0.0
	var pan:=0.0
	var districts:=Vector3.ZERO
	var pans:=Vector3.ZERO
	for id: int in _large:
		var p:=_positions[id]
		var x:=fposmod(p.x+route+Urban.PERIOD*.5,Urban.PERIOD)-Urban.PERIOD*.5
		var d:=Vector2(x,p.z+55.0).length()
		var w:=exp(-pow(d/105.0,2.0))
		weight+=w
		var spatial_pan:=clampf(x/100.0,-1.0,1.0)
		pan+=spatial_pan*w
		var item: Dictionary=Layout.PANELS[id]
		var owner:=int(item["owner"])
		var district: String=String(Urban.BUILDINGS[owner]["block"]).get_slice("_",0) if owner>=0 else "civic"
		var type:=0 if district=="media" or district=="hotel" else (2 if district=="civic" else 1)
		districts[type]+=w
		pans[type]+=spatial_pan*w
	var total:=districts.x+districts.y+districts.z
	var district_pan:=Vector3(pans.x/maxf(.001,districts.x),pans.y/maxf(.001,districts.y),pans.z/maxf(.001,districts.z))
	return {"density":clampf(weight/3.8,0.0,1.0),"pan":pan/maxf(weight,.001),
		"district_mix":districts/maxf(total,.001),"district_pan":district_pan}

func diagnostics() -> Dictionary:
	var owners: Dictionary={}
	var large:=0
	var small:=0
	var hero:=0
	for item: Dictionary in Layout.PANELS:
		if int(item["owner"])>=0:
			owners[item["owner"]]=true
		match String(item["category"]):
			"small":small+=1
			"hero":hero+=1
			_:large+=1
	return {"buildings":owners.size(),"panels":Layout.PANELS.size(),"large":large,
		"small":small,"hero":hero,"active_lamps":_last_lamps,"transitions":_blend_count,
		"atlas":str(_atlas.get_size()),"batches":Layout.BATCHES.size(),
		"facets":_faces.size(),"holograms":Layout.HOLOGRAMS.size(),"near_media":Layout.NEAR_BATCHES.size(),"clock":_clock}
