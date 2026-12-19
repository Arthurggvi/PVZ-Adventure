## 源图非壳体像素直接生成细灰与带电碎屑，爆后向外随风；不使用黑洞捕获。
extends Node2D
var catalog:Array[Dictionary]=[]
var seeds:Array[Dictionary]=[]
var clock:float=-1.
var start:float=6.65
var ready_to_draw:bool=false
var actor:Node2D
var root:Vector2
func bind(body:Node2D)->void:
	actor=body
	var base:String=body.get_script().resource_path.get_base_dir().path_join("../")
	var art:Image=Image.load_from_file(base+"assets/joe_pose_04.png")
	var mask:Image=(load(base+"fragments/total_delete_mask.png") as Texture2D).get_image()
	var meta:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(base+"assets/pose_meshes.json")).poses[4]
	var region:Image=Image.load_from_file(base+"assets/render_regions_04.png")
	var rect:Vector2=Vector2(art.get_size())
	var scale:float=meta.image_to_local.scale
	var offset:=Vector2(meta.image_to_local.offset[0],meta.image_to_local.offset[1])
	var rng:=RandomNumberGenerator.new();rng.seed=41578
	var limit:int=300 if not OS.has_feature("mobile") else 210
	var attempts:int=0
	while catalog.size()<limit and attempts<15000:
		attempts+=1
		var p:=Vector2i(rng.randi_range(0,art.get_width()-1),rng.randi_range(0,art.get_height()-1))
		var c:Color=art.get_pixelv(p)
		if c.a<.88 or mask.get_pixelv(p).r>.5:continue
		var id:int=roundi(region.get_pixelv(p).r*255.)
		var bone:int=clampi(id-1,0,12)
		if id>=14:bone=10 if id==14 else 12
		catalog.append({"point":Vector2(p)*scale+offset,"bone":bone,"seed":rng.randf(),"rgb":c})
	print("JOE_V7_SOURCE_ASH seeds=",catalog.size())
func _capture()->void:
	var bank:Array=actor.poses
	var bones:Array=actor.parts.bones
	var rest:Dictionary=bank[4].anchors
	var joints:Dictionary=actor.anchors
	root=joints.chest
	for r:Dictionary in catalog:
		var pair:Array=bones[int(r.bone)]
		var a:Vector2=rest[pair[0]]
		var axis:Vector2=rest[pair[1]]-a
		var x:Vector2=joints[pair[0]]
		var target:Vector2=joints[pair[1]]-x
		var v:Vector2=(Vector2(r.point)-a).rotated(-axis.angle())
		v.x*=target.length()/maxf(axis.length(),.001)
		var pos:Vector2=x+v.rotated(target.angle())
		var q:float=r.seed
		var radial:Vector2=(pos-root).normalized()
		var birth:float=.30+clampf(pos.distance_to(root)/185.,0.,1.)*.68+q*.16
		var speed:float=lerpf(65.,420.,pow(q,2.))
		var velocity:Vector2=radial*speed+Vector2(-95.,-24.)
		seeds.append({"origin":pos,"v":velocity,"birth":birth,"life":2.2+q*1.65,"q":q,"rgb":r.rgb})
	ready_to_draw=true
func sample(t:float)->void:
	clock=t
	if t>=start and not ready_to_draw:_capture()
	queue_redraw()
func _draw()->void:
	if not ready_to_draw:return
	var verts:=PackedVector2Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	for r:Dictionary in seeds:
		var age:float=clock-start-float(r.birth)
		var life:float=r.life
		if age<0. or age>life:continue
		var u:float=age/life;var q:float=r.q
		var v:Vector2=r.v
		var pos:Vector2=Vector2(r.origin)+v*(1.-exp(-2.8*age))/2.8+Vector2(-70.,-17.)*age+Vector2(0.,27.)*age*age
		pos+=Vector2(sin(age*5.+q*23.),cos(age*3.8+q*17.))*8.*u
		var dir:Vector2=(v*exp(-age*2.8)+Vector2(-70.,-17.+54.*age)).normalized()
		var n:Vector2=dir.orthogonal()
		var size:float=lerpf(1.5,5.8,q)*(1.-u*.54)
		var alpha:float=smoothstep(0.,.07,age)*(1.-smoothstep(.55,1.,u))
		var color:Color=Color(r.rgb).lerp(Color(.15,.16,.19),smoothstep(0.,.3,age))
		if q>.68:color=color.lerp(Color(.45,.81,1.),exp(-age*3.6))
		color.a=alpha*(.89 if q>.68 else .56)
		var length:float=size*(1.2+2.8*exp(-age*2.))
		var k:int=verts.size()
		verts.append_array(PackedVector2Array([pos-dir*length,pos+n*size,pos+dir*size,pos-n*size]))
		colors.append_array(PackedColorArray([Color(color,0.),color,color,Color(color,0.)]))
		indices.append_array(PackedInt32Array([k,k+1,k+2,k,k+2,k+3]))
	if not indices.is_empty():RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),indices,verts,colors)
