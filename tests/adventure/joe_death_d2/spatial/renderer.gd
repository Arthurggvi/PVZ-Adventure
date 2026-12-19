## A depth-resolved 3D radiative volume in two real perspective viewports.
## The original battlefield plane and the spatial field share one camera.
extends Node
const RadiativeShader=preload("radiative_volume.gdshader")
const ReliefProjection=preload("relief_projection.gd")
const Relief=preload("relief_stage.gd")
const UNIT:float=.01
const FOV:float=43.
var views:Array[SubViewport]=[]
var cameras:Array[Camera3D]=[]
var roots:Array[Node3D]=[]
var volumes:Array[MeshInstance3D]=[]
var mats:Array[ShaderMaterial]=[]
var board:Sprite2D
var dimensions:Vector2
var projection:Dictionary={}
var active:bool=false
var resolution_scale:float=.84
var atlas:Texture2D
var projector:ReliefProjection=ReliefProjection.new()
var relief:Relief
var source_depth:float
var source_foot:Vector2

func bind(b:Sprite2D,game:MainGameManager,foot:Vector2)->void:
	board=b;source_foot=foot;source_depth=projector.deck_depth(foot.y)
	dimensions=get_viewport().get_visible_rect().size
	atlas=ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path("res://tests/adventure/joe_death_d2/field/density_atlas.png")))
	for i:int in range(2):
		var v:=SubViewport.new();v.name="VolumeRear" if i==0 else "VolumeFront"
		v.size=_size();v.transparent_bg=true;v.own_world_3d=true
		v.render_target_update_mode=SubViewport.UPDATE_DISABLED
		add_child(v);views.append(v)
		var root:=Node3D.new();v.add_child(root);roots.append(root)
		var c:=Camera3D.new();v.add_child(c);c.fov=FOV;c.near=.03;c.far=120.
		c.keep_aspect=Camera3D.KEEP_HEIGHT;c.current=true;cameras.append(c)
		var a:=MeshInstance3D.new();root.add_child(a);volumes.append(a)
		var cube:=BoxMesh.new();cube.size=Vector3(7200.,4400.,4300.);a.mesh=cube
		# Backface proxy also works when the physical volume reaches the lens.
		var m:=ShaderMaterial.new();m.shader=RadiativeShader
		m.set_shader_parameter("rear",i==0)
		m.set_shader_parameter("density_atlas",atlas)
		a.material_override=m;mats.append(m)
	relief=Relief.new();add_child(relief);relief.bind(game,board,projector)
	print("D2_RADIATIVE_BIND volumes=",volumes.size()," samples=64 render_size=",_size())

func _size()->Vector2i:return Vector2i(roundi(dimensions.x*resolution_scale),roundi(dimensions.y*resolution_scale))

func _basis(canvas:Transform2D)->Transform3D:
	var x:=Vector3(canvas.x.x,-canvas.x.y,0.)*UNIT
	var y:=Vector3(-canvas.y.x,canvas.y.y,0.)*UNIT
	var z:=Vector3(0.,0.,(canvas.x.length()+canvas.y.length())*.5*UNIT)
	var o:=Vector3(canvas.origin.x-dimensions.x*.5,dimensions.y*.5-canvas.origin.y,0.)*UNIT
	return Transform3D(Basis(x,y,z),o)

func _plane_extent(b:Basis,distance:float,tan_half:float,aspect:float)->float:
	var eye:Vector3=b.z*distance
	var ratio:float=1.
	for x:float in [-1.,1.]:
		for y:float in [-1.,1.]:
			var ray:Vector3=b*Vector3(x*tan_half*aspect,y*tan_half,-1.)
			if absf(ray.z)<.001:continue
			var hit:Vector3=eye-ray*(eye.z/ray.z)
			ratio=maxf(ratio,maxf(absf(hit.x)/(dimensions.x*UNIT*.5),absf(hit.y)/(dimensions.y*UNIT*.5)))
	return ratio

func sample(q:Dictionary,core:Vector2,source:Vector2,lens:Vector4)->void:
	var vp:Viewport=get_viewport()
	dimensions=vp.get_visible_rect().size
	var canvas:Transform2D=vp.get_canvas_transform()
	var trans:Transform3D=_basis(canvas)
	var tan_half:float=tan(deg_to_rad(FOV*.5))
	var aspect:float=dimensions.x/dimensions.y
	var pitch:float=lens.x;var yaw:float=lens.y
	var axis:=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var camera_basis:Basis=Basis.looking_at(-axis,Vector3.UP)
	var distance:float=dimensions.y*UNIT*.5/tan_half*maxf(.72,lens.z)
	distance/=_plane_extent(camera_basis,distance,tan_half,aspect)
	var eye:Vector3=camera_basis.z*distance
	var angle_active:bool=absf(pitch)+absf(yaw)>.0002 or absf(lens.z-1.)>.0002
	projector.bind(canvas,dimensions,eye,camera_basis,tan_half,angle_active)
	var source_transform:Transform3D=projector.volume_transform(trans,source_depth)
	for i:int in range(2):
		roots[i].transform=source_transform
		cameras[i].transform=Transform3D(camera_basis,eye)
		var sz:Vector2i=_size()
		if views[i].size!=sz:views[i].size=sz
	var inv:Transform2D=canvas.affine_inverse()
	var projected:Vector2=cameras[1].unproject_position(source_transform*Vector3(source.x,-source.y,0.))/Vector2(views[1].size)
	projection={"eye":eye,"right":camera_basis.x,"up":camera_basis.y,"back":camera_basis.z,
		"tan_half":tan_half,"plane_size":dimensions*UNIT,"aspect":aspect,"subject":projected,
		"uv_x":inv.x*dimensions.x,"uv_y":inv.y*dimensions.y,"uv_origin":inv.origin}
	var a:float=q.age
	active=float(q.draw)>.002 or float(q.compression)>.002 and float(q.launch_age)<.18 or float(q.column)>.002 or float(q.final_charge)>.002 and a<.02 or (a>=0. and a<3.65)
	for i:int in range(2):
		views[i].render_target_update_mode=SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
		volumes[i].visible=active
		volumes[i].position=Vector3(core.x,-core.y,0.) if a<0. else Vector3(source.x,-source.y,0.)
		if active:
			for key:String in ["age","column","hush","compression","pinch","fissure","launch_age","jet","final_charge","stress"]:
				mats[i].set_shader_parameter(key,q[key])
			mats[i].set_shader_parameter("clock",q.t)
			mats[i].set_shader_parameter("draw_amount",q.draw)
			mats[i].set_shader_parameter("reach_fraction",q.reach)
			mats[i].set_shader_parameter("scope",1. if q.final else .64)

	relief.sample()

func render_arc(p:Vector3)->Vector2:return relief.arc_point(p,source_foot)
func cleanup()->void:
	if is_instance_valid(relief):relief.cleanup()

func textures()->Array[Texture2D]:
	return [views[0].get_texture(),views[1].get_texture()]

func platform()->Texture2D:return board.get("platform_texture")
