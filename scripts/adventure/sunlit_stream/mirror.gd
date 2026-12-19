## 战斗角色的实时倒影。借用原生 2D 画布捕捉当前姿势，先按各自吃水线翻转，再由三维溪面折散。
extends Node

## 只有本场地的角色身体和相应祖先可进入取样视口。
const CAST := 1<<26
## 屏幕与水面的投影关系。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 水上闪光和凝霜由场景内的事件时钟统一推进。
const Surface := preload("res://scripts/adventure/sunlit_stream/surface_events.gd")
## 同一帧的脚点上限。远处或阴影中的过量角色仍有水线。
const LIMIT := 104
## 影片内的两个小画幅分别保留演员本体和水面倒影。
var source: SubViewport
## 逐物体镜像后的画面，未命中演员处透明。
var inverted: SubViewport
## 整组投影一次调用。
var patches: MultiMesh
## 覆在角色最下沿的真实水色，使用与镜像相同的脚点。
var collars: MultiMesh
## 所有角色共用一次局部光照，沿用水面的接触点与受热时刻。
var coat: ShaderMaterial
## 热光和霜花消失后仅再发一次清零。
var afterglow := false
## 相机平移的逆变换，取景像素与战场世界互转。
var screen_to_world: Transform2D
## 实际战斗画布。
var screen: Viewport
## 场景自有的相机。
var rig: Optics
## 还需要等待多久才更新本体，单位秒。
var remaining := 0.
## 已有倒影的角色数量。
var used := 0
## 前次投影是否有活跃演员。
var visible_cast := false
## 只有本帧实际抓取角色时才需要重新上传倒影矩形。水面明暗和脚边涟漪仍逐帧跟随。
var refresh := false
## 逻辑坐标到缓冲像素的比例。
var scale_to_frame: Vector2

## 在 [param optics] 的主渲染材质上绑定当局角色专用的两块小缓存。
func install(optics: Optics) -> void:
	rig = optics
	screen = get_viewport()
	source = _viewport("Figures")
	inverted = _viewport("UpsideDown")
	source.canvas_cull_mask = CAST
	RenderingServer.viewport_attach_canvas(source.get_viewport_rid(),screen.world_2d.canvas)
	scale_to_frame = Vector2(inverted.size)/Optics.FRAME
	patches = MultiMesh.new()
	patches.transform_format = MultiMesh.TRANSFORM_2D
	patches.use_custom_data = true
	patches.instance_count = LIMIT
	patches.visible_instance_count = 0
	patches.mesh = QuadMesh.new()
	var tiles := MultiMeshInstance2D.new() # 每个脚点只投影一块有限的区域。
	tiles.multimesh = patches
	var lens := ShaderMaterial.new() # 读演员画布的实际颜色。
	lens.shader = preload("res://shaders/adventure/sunlit_stream/invert.gdshader")
	lens.set_shader_parameter(&"figures",source.get_texture())
	tiles.material = lens
	inverted.add_child(tiles)
	rig.water.set_shader_parameter(&"actors",inverted.get_texture())
	collars = MultiMesh.new()
	collars.transform_format = MultiMesh.TRANSFORM_2D
	collars.use_custom_data = true
	collars.instance_count = LIMIT
	collars.visible_instance_count = 0
	collars.mesh = QuadMesh.new()
	var layer := MultiMeshInstance2D.new() # 只画在演员表面，原生操作界面在独立画布。
	layer.name = "WetEdges"
	layer.z_as_relative = false
	layer.z_index = 3100
	layer.multimesh = collars
	coat = rig.material(preload("res://shaders/adventure/sunlit_stream/wash.gdshader")) # 角色的局部树荫和水层。
	coat.set_shader_parameter(&"figures",source.get_texture())
	coat.set_shader_parameter(&"creek",rig.view.get_texture())
	layer.material = coat
	add_child(layer)

## 创建名为 [param title] 的离屏画布，平时静止，不接收鼠标或物理事件。
func _viewport(title: String) -> SubViewport:
	var view := SubViewport.new() # 紧凑档保持相同的投影和轮廓，降低采样分辨率。
	view.name = title
	view.size = Vector2i(400,225) if rig.compact else Vector2i(688,387)
	view.transparent_bg = true
	view.disable_3d = true
	view.gui_disable_input = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	return view

## [param character] 刚刚在真实场地生成。祖先只走一次，身体包括暂时隐藏、之后会换出的分件。
func capture(character: Character000Base) -> void:
	if not is_instance_valid(character.body):
		return
	var branch: Node = character.body # 避免把生命条、地影和状态文字附到水里。
	while branch!=null and not branch is CanvasLayer and not branch is Viewport:
		if branch is CanvasItem:
			if branch.visibility_layer&CAST:
				break
			branch.visibility_layer |= CAST
		branch = branch.get_parent()
	_parts(character.body)

## [param piece] 的可绘制子树与身体共享投影层。独立画布、点击区域和碰撞均留在原画布。
func _parts(piece: Node) -> void:
	for child: Node in piece.get_children(): # 所有子项随角色一并退场，不给全局资源写入任何可见性。
		if child is CanvasLayer or child is Viewport or child is Area2D or child is Control:
			continue
		if child is CanvasItem:
			child.visibility_layer |= CAST
		_parts(child)

## [param delta] 为此帧水面时长，在提交分件前判断是否轮到原有的倒影采样。
func begin(delta: float) -> void:
	remaining -= delta
	refresh = not visible_cast or remaining<=0.
	used = 0
	screen_to_world = screen.canvas_transform.affine_inverse()

## [param pin] 是投影前的画布脚点，[param point] 是同一点在溪面上的位置，[param swimmer] 区分宽叶和直立角色。
func cast(pin: Vector2, point: Vector2, swimmer: bool) -> void:
	if used>=LIMIT:
		return
	# 复用原始画布脚点，省去逐物体的反向相机投影。
	pin.y += -.5 if swimmer else 1.
	if pin.x< -48. or pin.x>1114. or pin.y>602.:
		return
	if refresh:
		var patch := Vector2(97.,119.) if swimmer else Vector2(88.,105.) # 取样限制在本行高度内。
		var size := patch*Vector2(1.,.55)*scale_to_frame # 垂直倒影进入近处水面。
		patches.set_instance_transform_2d(used,Transform2D(0.,size,0.,pin*scale_to_frame+Vector2(0.,size.y*.5)))
		patches.set_instance_custom_data(used,Color(pin.x/Optics.FRAME.x,pin.y/Optics.FRAME.y,patch.x/Optics.FRAME.x,patch.y/Optics.FRAME.y))
	var center := screen_to_world*(pin-Vector2(.0,42.)) # 仅接水部分需要多一层局部薄膜。
	collars.set_instance_transform_2d(used,Transform2D(.0,Vector2(112.,127.),.0,center))
	collars.set_instance_custom_data(used,Color(pin.x,pin.y,point.x+(32. if swimmer else .0),point.y))
	used += 1

## 更新接水线与 [param surface] 的冰火照明。空场停掉两路倒影，水面自身仍可变化。
func expose(surface: Surface) -> void:
	if collars.visible_instance_count!=used:
		collars.visible_instance_count = used
	if used==0:
		hide_image()
		return
	var heat := surface.flare.z>.005 or surface.ribbon.y>.005 or surface.frost.w>.001 # 只在环境变化时同步。
	if heat or afterglow:
		coat.set_shader_parameter(&"ignition",surface.flare if heat else Vector4.ZERO)
		coat.set_shader_parameter(&"fireline",surface.ribbon if heat else Vector2.ZERO)
		coat.set_shader_parameter(&"frost",surface.frost if heat else Vector4.ZERO)
		afterglow = heat
	if refresh:
		remaining = 1./(18. if rig.compact else 30.)
		source.global_canvas_transform = Transform2D(0.,scale_to_frame,0.,Vector2.ZERO)*screen.global_canvas_transform*screen.canvas_transform
		patches.visible_instance_count = used
		source.render_target_update_mode = SubViewport.UPDATE_ONCE
		inverted.render_target_update_mode = SubViewport.UPDATE_ONCE
		rig.water.set_shader_parameter(&"cast_strength",1.)
		visible_cast = true

## 相机离开棋盘时，立即收起最近一次抓取的倒影。
func hide_image() -> void:
	if visible_cast:
		collars.visible_instance_count = 0
		rig.water.set_shader_parameter(&"cast_strength",0.)
		visible_cast = false

## 只解除本场借用的画布。角色、祖先与相机本身均属于场景，不跨关复用。
func _exit_tree() -> void:
	if is_instance_valid(screen) and is_instance_valid(source):
		RenderingServer.viewport_remove_canvas(source.get_viewport_rid(),screen.world_2d.canvas)
