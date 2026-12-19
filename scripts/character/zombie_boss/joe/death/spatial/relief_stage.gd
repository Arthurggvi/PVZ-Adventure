## Temporary, reversible 2.5D stage. It uses actual native light materials
## and actor nodes, but no camera-wide image deformation.
extends Node
const Geometry=preload("relief_geometry.gd")
const Art=preload("relief_art.gdshader")
var board:Sprite2D
var source_mat:ShaderMaterial
var geometry:Geometry=Geometry.new()
var projector:RefCounted
var root:Node2D
var meshes:Array[MeshInstance2D]=[]
var materials:Array[ShaderMaterial]=[]
var original_board_visible:bool
var mask:SubViewport
var mask_deck:MeshInstance2D
var mask_side:MeshInstance2D
var actors:Array[Dictionary]=[]
## 按实例ID登记本演出已知演员，保持数组的原有投影顺序。
var _actor_ids: Dictionary = {}
## 只保存真正已提交给三个舞台材质的参数；数组独立快照防止原地写入漏更新。
var _published_uniforms: Dictionary = {}
var active:bool=false
var initialized:bool=false
var camera_transform:Transform2D
var previous_eye:Vector3
var previous_basis:Basis
var previous_size:Vector2
## 视场可独立于机位变化。遮挡网格须使用当前的透视系数。
var previous_tangent:float=0.
var geometry_dirty:bool=true
var uniform_names:PackedStringArray
var game:MainGameManager
var host:ZB000Base
var host_foot:Vector2
## 当前角色胸腔的世界坐标，用作立绘与体积喷流共用的投影锚点。
var host_chest:=Vector2.INF
## 乔所在平面的舞台变换，供已经从同一层剥离的碎屑绘制使用。
var host_plane:=Transform2D.IDENTITY
## 开闸至终爆的持续冲风载荷。只改变演员的临时绘制姿势。
var wind_load:float=0.
## 炉灰波包发出后的秒数，驱动各桥跨稍有先后的倾倒。
var wind_clock:float=0.
var refresh_at:float=-1.

func bind(battle:MainGameManager,b:Sprite2D,p:RefCounted,dying:ZB000Base,foot:Vector2,low:bool)->void:
	game=battle;host=dying;host_foot=foot;board=b;projector=p
	source_mat=board.get("_composite")
	original_board_visible=board.visible
	root=Node2D.new();root.name="ReviewReliefStage";board.get_parent().add_child(root)
	root.z_index=board.z_index;root.hide()
	geometry.bind(projector,board.get("platform_texture"),low)
	for u:Dictionary in source_mat.shader.get_shader_uniform_list():uniform_names.append(u.name)
	for layer:int in [0,2,1]:
		var item:=MeshInstance2D.new();root.add_child(item)
		item.texture=board.texture
		item.texture_filter=board.texture_filter
		var mat:=ShaderMaterial.new();mat.shader=Art
		mat.set_shader_parameter("relief_layer",layer)
		item.material=mat;meshes.append(item);materials.append(mat)
	mask=SubViewport.new();mask.name="ReliefDeckOcclusion";mask.size=Vector2i(2,2);mask.transparent_bg=true;mask.disable_3d=true
	mask.render_target_update_mode=SubViewport.UPDATE_DISABLED;add_child(mask)
	mask_side=MeshInstance2D.new();mask_deck=MeshInstance2D.new()
	mask.add_child(mask_side);mask.add_child(mask_deck)
	mask_side.texture=board.get("platform_texture");mask_deck.texture=mask_side.texture
	_refresh_actors()
	initialized=true
	print("D2_RELIEF_BOUND actors=",actors.size()," deep_well=true deck_sidewalls=4")

func _refresh_actors()->void:
	for i:int in range(actors.size()-1,-1,-1):
		if not is_instance_valid(actors[i].node):
			_actor_ids.erase(actors[i].id)
			actors.remove_at(i)
	_remember(host)
	for cell:PlantCell in game.board.cells():
		for plant:Plant000Base in cell.living_plants():_remember(plant)
	for zombie:Zombie000Base in game.zombie_manager.all_zombies_1d:
		if is_instance_valid(zombie) and not zombie.is_death:_remember(zombie)

func _remember(actor:Node2D)->void:
	if not is_instance_valid(actor):return
	var identity: int = actor.get_instance_id() # 真实演员身份，失效时从本场集合移除。
	if _actor_ids.has(identity):return
	_actor_ids[identity]=true
	actors.append({"id":identity,"node":actor,"base":actor.transform,"projected":false})

## The actual gameplay transforms are never edited. The drawing server gets
## a temporary projected parent transform after the native actor is sampled.
func restore_actors()->void:
	for r:Dictionary in actors:
		if bool(r.projected) and is_instance_valid(r.node):
			RenderingServer.canvas_item_set_transform(r.node.get_canvas_item(),r.node.transform)
		r.projected=false

func _actor_projection(actor:Node2D)->Transform2D:
	var base:Transform2D=actor.global_transform
	var canvas_to_screen:Transform2D=actor.get_canvas_transform()
	var foot:Vector2=base.origin
	var depth:float=projector.deck_depth(host_foot.y if actor==host else foot.y)
	# All parts of an upright character share one support plane; unlike
	# the ground mesh, the head does not slide to another lane's depth.
	var p:Vector2=projector.screen(foot,depth)
	var px:Vector2=projector.screen(foot+base.x*64.,depth)
	var py:Vector2=projector.screen(foot+base.y*64.,depth)
	var screen_transform:=Transform2D((px-p)/64.,(py-p)/64.,p)
	if actor!=host and (geometry.pressure_age>=0. or wind_load>.001):
		var bend:Vector3=geometry.deck_bend(foot) # 同一桥跨上的演员跟随支撑面短暂上拱。
		screen_transform.origin=projector.screen(foot+Vector2(bend.x,bend.y),depth+bend.z)
		var reach:float=((foot-host_foot)*Vector2(1.,1.9)).length() # 冲击按距离分先后到达各行。
		var lag:float=wind_clock-reach/1260. # 与桥板强压、地面扬尘公用速度。
		var wave:float=smoothstep(0.,.11,lag)*(1.-smoothstep(.14,.68,lag)) # 扑压后角色从脚点弹回。
		var trailing:float=wind_load*(.37+.21*sin(wind_clock*6.5-reach*.018))*smoothstep(0.,.25,lag)
		var lean:float=signf(foot.x-host_foot.x)*(.25*wave+.18*trailing) # 上半身顺风倾斜，脚底贴住实际铆板。
		screen_transform.y-=screen_transform.x*lean
	if actor==host and host_chest.is_finite():
		# 脚点处的切线外推至胸口，在近距离仰拍时会与立体爆心错开几十像素。
		var local_chest:Vector2=base.affine_inverse()*host_chest # 胸腔在演员局部平面上的位置。
		if absf(local_chest.y)>1.:
			var chest_screen:Vector2=projector.screen(host_chest,depth) # 与体积及全屏折射同源。
			var chest_side:Vector2=projector.screen(host_chest+base.x*64.,depth) # 肩部横轴上的第二个点。
			screen_transform.x=(chest_side-chest_screen)/64.
			screen_transform.y=(chest_screen-p-screen_transform.x*local_chest.x)/local_chest.y
	var projected_world:Transform2D=canvas_to_screen.affine_inverse()*screen_transform
	if actor==host:
		host_plane=projected_world*base.affine_inverse()
	var parent_transform:Transform2D=base*actor.transform.affine_inverse()
	if actor.top_level:parent_transform=Transform2D.IDENTITY
	return parent_transform.affine_inverse()*projected_world

## 在演出时刻 [param t] 刷新地形及演员的绘制变换。[param chest] 是本帧胸腔的世界坐标。
## [param launch_age] 和 [param main_age] 分别为两次冲击的时龄；未触发时为负。
func sample(t:float,chest:Vector2=Vector2.INF,launch_age:float=-1.,main_age:float=-1.)->void:
	if not initialized:return
	host_chest=chest
	restore_actors()
	active=projector.active
	root.visible=active
	board.visible=original_board_visible and not active
	if not active:
		host_plane=Transform2D.IDENTITY
		mask.render_target_update_mode=SubViewport.UPDATE_DISABLED
		if mask.size!=Vector2i(2,2):mask.size=Vector2i(2,2)
		geometry_dirty=true;return
	if t>=refresh_at:
		refresh_at=t+.35;_refresh_actors()
	var wave:float=main_age if main_age>=0. else launch_age # 主爆优先，新的一道波头从乔脚下启程。
	var was_bent:bool=geometry.pressure_age>=0. # 波头离场后的第一帧也需要重投影一次以复原桥面。
	geometry.pressure_age=wave if wave>=0. and wave<2.05 else -1.
	geometry.pressure_gain=47. if main_age>=0. else 24.
	geometry.pressure_origin=host_foot
	wind_load=smoothstep(.07,.40,launch_age)*(1.-smoothstep(-.80,-.40,main_age))
	wind_clock=main_age if main_age>=0. else launch_age
	geometry_dirty=geometry_dirty or was_bent or geometry.pressure_age>=0.
	if geometry.pressure_age>=0. or was_bent:
		for mat:ShaderMaterial in materials: # 背景、桥面和桥底共用相位，材质内仅钢结构响应。
			mat.set_shader_parameter("impact_foot",host_foot)
			mat.set_shader_parameter("impact_age",geometry.pressure_age)
			mat.set_shader_parameter("impact_gain",1.75 if main_age>=0. else .91)
	for key:String in uniform_names:
		var value:Variant=source_mat.get_shader_parameter(key)
		if value==null:continue
		if _published_uniforms.has(key) and _published_uniforms[key]==value:continue
		for mat:ShaderMaterial in materials:mat.set_shader_parameter(key,value)
		_published_uniforms[key]=value.duplicate(true) if value is Array or value is Dictionary else value
	if geometry_dirty or not camera_transform.is_equal_approx(projector.canvas) or not previous_eye.is_equal_approx(projector.eye) or not previous_basis.is_equal_approx(projector.basis) or previous_size!=projector.size or not is_equal_approx(previous_tangent,projector.tan_half):
		camera_transform=projector.canvas;previous_eye=projector.eye;previous_basis=projector.basis;previous_size=projector.size
		previous_tangent=projector.tan_half
		geometry_dirty=false
		meshes[0].mesh=geometry.surface(0)
		meshes[1].mesh=geometry.underside()
		meshes[2].mesh=geometry.surface(1)
		var scale:float=minf(.5,sqrt(533.*300./maxf(1.,projector.size.x*projector.size.y)))
		var size:Vector2i=Vector2i(roundi(projector.size.x*scale),roundi(projector.size.y*scale))
		if mask.size!=size:mask.size=size
		var tr:Transform2D=Transform2D(Vector2(scale,0.),Vector2(0.,scale),Vector2.ZERO)*projector.canvas
		mask_side.mesh=meshes[1].mesh;mask_side.transform=tr
		mask_deck.mesh=meshes[2].mesh;mask_deck.transform=tr
		mask.render_target_update_mode=SubViewport.UPDATE_ONCE
	for r:Dictionary in actors:
		if not is_instance_valid(r.node):continue # 终爆在本帧释放的敌人不再进入强类型赋值。
		var actor:Node2D=r.node
		r.base=actor.transform
		var pose:Transform2D=_actor_projection(actor)
		RenderingServer.canvas_item_set_transform(actor.get_canvas_item(),pose)
		r.projected=true

func texture()->Texture2D:return mask.get_texture()

func arc_point(p:Vector3,anchor:Vector2)->Vector2:
	if not active:
		var f:float=1./maxf(.62,1.+p.z/950.)
		return Vector2(600.,330.)+(Vector2(p.x+p.z*.18,p.y-p.z*.28)-Vector2(600.,330.))*f
	var pos:=Vector2(p.x,p.y)
	var deck:float=projector.deck_depth(pos.y)
	var close:float=1.-smoothstep(42.,175.,absf(pos.x-anchor.x))
	var depth:float=lerpf(deck,projector.deck_depth(anchor.y),close)-p.z
	return projector.point(pos,depth)

func cleanup()->void:
	restore_actors()
	if is_instance_valid(board):board.visible=original_board_visible
	if is_instance_valid(root):root.queue_free()
	active=false
