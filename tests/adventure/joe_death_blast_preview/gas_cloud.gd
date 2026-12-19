## 多层膨胀燃气与烟尘：同一体密度着色器，不使用静态爆炸帧贴图。
extends Node2D
const ROOT="res://tests/adventure/joe_death_blast_preview/"
const Gas=preload(ROOT+"gas.gdshader")
var puffs:Array[Dictionary]=[]
var clock:float=0.
var rear:bool
func bind(is_rear:bool)->void:
	rear=is_rear
	var mat:=ShaderMaterial.new();mat.shader=Gas
	var im:=Image.load_from_file(ProjectSettings.globalize_path(ROOT+"gas_noise.png"))
	mat.set_shader_parameter("gas_noise",ImageTexture.create_from_image(im));material=mat
	z_index=3946 if rear else 3960
func rand(s:float)->float:return fposmod(sin(s*127.1+311.7)*43758.5453,1.)
func emit(c:Vector2,t:float,kind:String,axis:Vector2,amp:float,p2:bool,event_id:int)->void:
	var big:bool=kind=="main"
	var count:int=((17 if rear else 14) if p2 else (13 if rear else 10)) if big else (5 if kind=="secondary" else (1 if kind=="leak" else 3))
	for i:int in range(count):
		var seed:float=float(i)+float(event_id)*173.5+(48. if rear else 0.)
		var q:float=rand(seed+1.1)
		var z:float=lerpf(65.,190.,rand(seed+2.5)) if rear else lerpf(-175.,45.,rand(seed+2.5))
		var angle:float=seed*2.399963
		var radial:=Vector2(cos(angle),sin(angle)*.82)
		var dir:Vector2=(radial*.91+axis*(1.27 if big else 1.65)).normalized()
		var speed:float=lerpf(220.,610.,q)*amp if big else lerpf(95.,310.,q)*amp
		var birth:float=rand(seed+3.7)*(.095 if big else .065)
		var life:float=lerpf(1.25,2.45,q) if big else lerpf(.40,.96,q)
		if kind=="secondary":life*=1.18
		var size:float=lerpf(25.,53.,rand(seed+7.))*amp if big else lerpf(10.,23.,rand(seed+7.))*amp
		var spread:float=lerpf(1.35,2.4,rand(seed+9.))
		var loc:Vector2=c+radial*(8.+q*17.)*amp
		puffs.append({"start":loc,"birth":t+birth,"life":life,"v":dir*speed,"z":z,
			"seed":rand(seed+13.),"size":size,"spread":spread,"rotation":angle,
			"cool":.93 if p2 and big and i%3!=0 else .0,
			"opacity":(.72 if rear else .55) if big else (.42 if kind=="leak" else .60),"kind":kind})
func sample(t:float)->void:
	clock=t
	for i:int in range(puffs.size()-1,-1,-1):
		var r:Dictionary=puffs[i]
		if t>float(r.birth)+float(r.life):puffs.remove_at(i)
	queue_redraw()
func _draw()->void:
	if puffs.is_empty():return
	var points:=PackedVector2Array();var uvs:=PackedVector2Array()
	var cols:=PackedColorArray();var indices:=PackedInt32Array()
	var ordered:Array[Dictionary]=puffs.duplicate()
	ordered.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a.z)>float(b.z))
	for rec:Dictionary in ordered:
		var a:float=clock-float(rec.birth)
		var life:float=rec.life
		if a<0. or a>=life:continue
		var age:float=a/life
		# Impulse, drag, then furnace wind and buoyancy. Puffs separate at
		# different depths instead of forming a single expanding circular sprite.
		var v:Vector2=rec.v
		var centre:Vector2=Vector2(rec.start)+v*((1.-exp(-4.7*a))/4.7)+Vector2(-145.,-30.)*a
		centre+=Vector2(sin(a*3.+float(rec.seed)*17.),cos(a*3.3+float(rec.seed)*22.))*age*15.
		var factor:float=1./maxf(.58,1.+float(rec.z)/850.)
		var radius:float=float(rec.size)*(.19+float(rec.spread)*(1.-exp(-a*7.5)))*factor
		var angle:float=Vector2(rec.v).angle()+a*(float(rec.seed)-.5)*1.35
		var x:Vector2=Vector2(radius*(1.32+.26*age),0.).rotated(angle)
		var y:Vector2=Vector2(0.,radius*.79).rotated(angle)
		var start:int=points.size()
		points.append_array(PackedVector2Array([centre-x-y,centre+x-y,centre+x+y,centre-x+y]))
		uvs.append_array(PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]))
		var data:=Color(age,float(rec.seed),float(rec.cool),float(rec.opacity))
		cols.append_array(PackedColorArray([data,data,data,data]))
		indices.append_array(PackedInt32Array([start,start+1,start+2,start,start+2,start+3]))
	if not indices.is_empty():RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),indices,points,cols,uvs)
