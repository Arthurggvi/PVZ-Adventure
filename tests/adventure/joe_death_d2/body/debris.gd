## One region definition drives source deletion and solid ejecta. Source ash is emitted
## from the actual deformed surface at each region's erosion time.
extends Node2D
const ROOT="res://tests/adventure/joe_death_d2/"
const Part=preload("solid_part.gd")
const Network=preload("../field/discharge_network.gd")
const Ion=preload("../field/discharge.gdshader")
var rig:RefCounted
var catalog:Array=[]
var parts:Array[Part]=[]
var ash_catalog:Array[Dictionary]=[]
var ash:Array[Dictionary]=[]
var released:Dictionary={}
var t:float=-1.
var main_at:float
var network:Network=Network.new()
var ion:ShaderMaterial
var fx:Node2D
var ash_index:int=0
func bind(actor:RefCounted,m:float,world:Node2D)->void:
	rig=actor;main_at=m
	catalog=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"body/catalog.json"))
	fx=Node2D.new();world.add_child(fx);fx.z_index=70
	ion=ShaderMaterial.new();ion.shader=Ion
	fx.material=ion
	fx.draw.connect(_draw_emission)
func rand(s:float)->float:return fposmod(sin(s*127.1+311.7)*43758.5453,1.)
func _hash(p:Vector2)->float:return fposmod(sin(p.dot(Vector2(127.1,311.7)))*43758.5453,1.)
func _noise(p:Vector2)->float:
	var f:Vector2=p.floor();var u:Vector2=p-f
	u=Vector2(u.x*u.x*(3.-2.*u.x),u.y*u.y*(3.-2.*u.y))
	return lerpf(lerpf(_hash(f),_hash(f+Vector2.RIGHT),u.x),lerpf(_hash(f+Vector2.DOWN),_hash(f+Vector2.ONE),u.x),u.y)
func prepare_ash()->void:
	var rng:=RandomNumberGenerator.new();rng.seed=81704
	for key:String in rig.textures:
		var tex:Texture2D=rig.textures[key];var im:Image=tex.get_image()
		if im.is_compressed():im.decompress()
		var mask:Image=Image.load_from_file(ProjectSettings.globalize_path(ROOT+"body/"+key+"_mask.png"))
		var cap:int=280 if key=="parent" else 39
		var count:int=0;var attempts:int=0
		while count<cap and attempts<cap*40:
			attempts+=1
			var p:=Vector2i(rng.randi_range(0,im.get_width()-1),rng.randi_range(0,im.get_height()-1))
			var c:Color=im.get_pixelv(p)
			if c.a<.83 or mask.get_pixelv(p).r>.002:continue
			var uv:Vector2=Vector2(p)/Vector2(im.get_size())
			var n:float=_noise(uv*Vector2(38.,58.))*.68+_noise(uv*Vector2(94.,143.))*.32
			var born:float=.36+(uv-Vector2(.3575,.3017)).length()*.80+n*.16
			ash_catalog.append({"layer":key,"uv":uv,"born":born,"rgb":c,"seed":rng.randf()});count+=1
	ash_catalog.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.born<b.born)
	print("D2_SOURCE_ASH count=",ash_catalog.size()," original_pixels=true")
func release(group:int,amp:float)->void:
	var count:int=0
	for i:int in range(catalog.size()):
		var r:Dictionary=catalog[i]
		if released.has(i) or (group!=-1 and int(r.group)!=group):continue
		var part:=Part.new();add_child(part)
		if not part.setup(r,rig,rig.anchors.chest,amp,float(i)+17.):part.queue_free();continue
		parts.append(part);released[i]=true;count+=1
	if group==-1:
		for i:int in range(1,5):rig.cut(i)
	else:rig.cut(group)
	print("D2_PLATE_RELEASE group=",group," count=",count," actual_surface=true")
func sample(clock:float,dt:float)->void:
	t=clock;var age:float=t-main_at
	while ash_index<ash_catalog.size() and age>=float(ash_catalog[ash_index].born):
		var r:Dictionary=ash_catalog[ash_index];ash_index+=1
		var p:Vector2=rig.map_point(r.layer,r.uv)
		var q:float=r.seed;var radial:Vector2=(p-Vector2(rig.anchors.chest)).normalized()
		var v:Vector2=radial*lerpf(80.,490.,pow(q,1.5))+Vector2(-130.,-33.)+rig.velocity*.14
		ash.append({"origin":p,"v":v,"at":t,"seed":q,"rgb":r.rgb,"life":2.1+q*2.3})
	for part:Part in parts:
		if is_instance_valid(part):part.advance(dt)
	ion.set_shader_parameter("clock",t)
	queue_redraw();fx.queue_redraw()
func lights()->Array[Vector4]:
	var result:Array[Vector4]=[]
	for p:Part in parts:
		if p.heat>.025:
			var c:Vector2=p.global_position
			result.append(Vector4(c.x,c.y,55.+p.heat*74.,p.heat*.84))
	result.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	return result.slice(0,2)
func _position(r:Dictionary,a:float)->Vector2:
	var v:Vector2=r.v
	return Vector2(r.origin)+v*(1.-exp(-a*2.8))/2.8+Vector2(-78.,-21.)*a+Vector2(0.,23.)*a*a
func _draw()->void:
	for r:Dictionary in ash:
		var a:float=t-float(r.at);var life:float=r.life
		if a<0. or a>life:continue
		var u:float=a/life;var q:float=r.seed
		var p:Vector2=_position(r,a)
		var s:float=(1.+q*3.5)*(1.-u*.54)
		var col:Color=Color(r.rgb).lerp(Color(.08,.08,.13),smoothstep(0.,.42,a))
		col.a=(1.-smoothstep(.54,1.,u))*.85
		draw_colored_polygon(PackedVector2Array([p+Vector2(-s,-s*.42),p+Vector2(s*.61,-s),p+Vector2(s,s*.8),p+Vector2(-s*.61,s*.7)]),col)
## Hot moving matter remains distinct from electrical discharges.
func _draw_emission()->void:
	network.clear()
	for r:Dictionary in ash:
		var a:float=t-float(r.at);var q:float=r.seed
		if a<0. or a>float(r.life) or q<.79:continue
		var p:Vector2=_position(r,a)
		var tail:Vector2=_position(r,maxf(0.,a-.012-q*.028))
		var gain:float=exp(-a*2.35)*(1.-smoothstep(.63,1.,a/float(r.life)))
		network.streak(tail,p,gain*.42,2.6+q*2.7,q*100.)
	for i:int in range(parts.size()):
		var p:Part=parts[i]
		var period:float=.43+float(i%4)*.071
		var age:float=fposmod(p.elapsed+float(i)*.091,period)
		var strength:float=p.heat*.65*(1.-smoothstep(3.0,4.0,p.elapsed))
		if strength<.015:continue
		var from:=Vector3(p.global_position.x,p.global_position.y,p.drift.z*.11)
		var to:Vector3=from+Vector3(-17.-i*2.,13.,9.)
		if p.touched:
			to=Vector3(p.global_position.x-12.-i*3.,p.floor_y-3.,0.)
		network.arc(from,to,age,strength,3100+i*17,-9.,t)
	network.flush(fx)
