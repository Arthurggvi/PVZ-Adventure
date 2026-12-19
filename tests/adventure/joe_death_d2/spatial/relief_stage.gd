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
var active:bool=false
var initialized:bool=false
var camera_transform:Transform2D

func bind(game:MainGameManager,b:Sprite2D,p:RefCounted)->void:
	board=b;projector=p
	source_mat=board.get("_composite")
	original_board_visible=board.visible
	root=Node2D.new();root.name="ReviewReliefStage";board.get_parent().add_child(root)
	root.z_index=board.z_index;root.hide()
	geometry.bind(projector,board.get("platform_texture"))
	for layer:int in [0,2,1]:
		var item:=MeshInstance2D.new();root.add_child(item)
		item.texture=board.texture
		item.texture_filter=board.texture_filter
		var mat:=ShaderMaterial.new();mat.shader=Art
		mat.set_shader_parameter("relief_layer",layer)
		item.material=mat;meshes.append(item);materials.append(mat)
	mask=SubViewport.new();mask.name="ReliefDeckOcclusion";mask.transparent_bg=true;mask.disable_3d=true
	mask.render_target_update_mode=SubViewport.UPDATE_DISABLED;add_child(mask)
	mask_side=MeshInstance2D.new();mask_deck=MeshInstance2D.new()
	mask.add_child(mask_side);mask.add_child(mask_deck)
	mask_side.texture=board.get("platform_texture");mask_deck.texture=mask_side.texture
	for cell:PlantCell in game.board.cells():
		for plant:Plant000Base in cell.living_plants():_remember(plant)
	for zombie:Zombie000Base in game.zombie_manager.all_zombies_1d:
		if is_instance_valid(zombie) and not zombie.is_death:_remember(zombie)
	initialized=true
	print("D2_RELIEF_BOUND actors=",actors.size()," deep_well=true deck_sidewalls=4")

func _remember(actor:Node2D)->void:
	if not is_instance_valid(actor):return
	for r:Dictionary in actors:
		if r.node==actor:return
	actors.append({"node":actor,"base":actor.transform,"projected":false})

## The actual gameplay transforms are never edited. The drawing server gets
## a temporary projected parent transform after the native actor is sampled.
func restore_actors()->void:
	for r:Dictionary in actors:
		if bool(r.projected) and is_instance_valid(r.node):
			RenderingServer.canvas_item_set_transform(r.node.get_canvas_item(),r.base)
		r.projected=false

func _actor_projection(actor:Node2D)->Transform2D:
	var base:Transform2D=actor.global_transform
	var canvas_to_screen:Transform2D=actor.get_canvas_transform()
	var foot:Vector2=base.origin
	var depth:float=projector.deck_depth(foot.y)
	# All parts of an upright character share one support plane; unlike
	# the ground mesh, the head does not slide to another lane's depth.
	var p:Vector2=projector.screen(foot,depth)
	var px:Vector2=projector.screen(foot+base.x*64.,depth)
	var py:Vector2=projector.screen(foot+base.y*64.,depth)
	var screen_transform:=Transform2D((px-p)/64.,(py-p)/64.,p)
	var projected_world:Transform2D=canvas_to_screen.affine_inverse()*screen_transform
	var parent_transform:Transform2D=base*actor.transform.affine_inverse()
	if actor.top_level:parent_transform=Transform2D.IDENTITY
	return parent_transform.affine_inverse()*projected_world

func sample()->void:
	if not initialized:return
	restore_actors()
	active=projector.active
	root.visible=active
	board.visible=original_board_visible and not active
	mask.render_target_update_mode=SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if not active:return
	var names:Array=source_mat.shader.get_shader_uniform_list()
	for u:Dictionary in names:
		var key:String=u.name
		var value:Variant=source_mat.get_shader_parameter(key)
		if value==null:continue
		for mat:ShaderMaterial in materials:mat.set_shader_parameter(key,value)
	meshes[0].mesh=geometry.surface(0)
	meshes[1].mesh=geometry.underside()
	meshes[2].mesh=geometry.surface(1)
	var size:Vector2i=Vector2i(roundi(projector.size.x*.5),roundi(projector.size.y*.5))
	if mask.size!=size:mask.size=size
	var tr:Transform2D=Transform2D(Vector2(.5,0.),Vector2(0.,.5),Vector2.ZERO)*projector.canvas
	mask_side.mesh=meshes[1].mesh;mask_side.transform=tr
	mask_deck.mesh=meshes[2].mesh;mask_deck.transform=tr
	for r:Dictionary in actors:
		var actor:Node2D=r.node
		if not is_instance_valid(actor):continue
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
