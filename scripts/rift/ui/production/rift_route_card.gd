## 按脏姿态绘制实体路线牌；静止时不执行逐帧逻辑，也不创建临时纹理。
class_name RiftRouteCard
extends Control

## 只有正式路线台的牌需要压字、染料和动态金属印面。
const Finish := preload("res://scripts/rift/ui/production/rift_route_face.gd")
const Quad := preload("res://scripts/rift/ui/production/rift_route_quad.gd")

## 卡背贴图，需预烘焙五设计像素的小圆角透明区域。
var back_texture: Texture2D:
	set(value):
		back_texture = value
		_sync_finish()
		queue_redraw()
## 卡片翻面后显示的异时空插画。
var front_texture: Texture2D:
	set(value):
		front_texture = value
		_sync_finish()
		queue_redraw()
## 可选软阴影；设计尺寸四周留四十像素透明余量。
var shadow_texture: Texture2D:
	set(value):
		shadow_texture = value
		queue_redraw()
## 悬停反射强度，仅影响压纹边缘，不制造外围霓虹。
var hover_alpha := 0.0:
	set(value):
		hover_alpha = clampf(value, 0.0, 1.0)
		if _finish!=null:
			_finish.focus_amount(hover_alpha)
		else:
			queue_redraw()
## 外部可直接赋值的姿态；读取时返回独立字典。
var pose: Dictionary:
	set(value):
		set_pose(value)
	get:
		return get_pose()
## 当前归一化姿态，唯一透明度来源为其中的 alpha。
var _pose: Dictionary = RiftRouteProjection.normalized({})
## 压字、纸边和阴影共用的姿态变换，更新一次即可投影所有角点。
var _space: Transform3D
## 牌心朝向观察点的余弦，供印字跟进可见性。
var _facing: float
## 当前可见面是否为卡片正面。
var _front_visible := false
## 靠近相机的纸张轮廓。
var _near := PackedVector2Array()
## 两侧纸边的连续顶点，一次提交所有厚度侧壁。
var _side_points := PackedVector2Array()
## 固定绕序的三角形索引，翻转时仍复用同一侧壁拓扑。
var _side_indices := PackedInt32Array()
## 可见面的共享顶点纹理网格。
var _quads: Array[Dictionary] = []
## 软阴影的投影四角。
var _shadow_points := PackedVector2Array()
## 紧贴桌面的局部阴影四角。
var _contact_points := PackedVector2Array()
## 原生路线牌的印面与压字节点，原件进房时会一同移交。
var _finish: Finish

## 初始化为纯绘制控件，输入由页面控制器统一接收。
func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1920.0, 1080.0)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC # 抑制翻到斜面时细叶纹样的采样闪动。
	_rebuild_geometry()

## [param kind] 当前正式房型，[param title] 印在牌上的短名，[param effects] 是否允许可选动效。
func configure_finish(kind: String,title: String,effects: bool) -> void:
	_finish=Finish.new()
	add_child(_finish)
	_finish.setup(kind,title,back_texture)
	_finish.enable_effects(effects)
	_quads.clear()
	_sync_finish()
	queue_redraw()

## [param at] 原生热区内的光向。只调整反光，不反复建立网格。
func light_at(at: Vector2) -> void:
	if _finish!=null:
		_finish.light_at(at)

## [param active] 悬停选择发生变化；一次扫边由当前实体管理。
func sweep(active: bool) -> void:
	if _finish!=null:
		_finish.sweep(active)

## [param strength] 本牌触桌后瞬时反光亮度。
func contact_amount(strength: float) -> void:
	if _finish!=null:
		_finish.contact_amount(strength)

## [param active] 当前是否允许可选渲染。
func enable_effects(active: bool) -> void:
	if _finish!=null:
		_finish.enable_effects(active)

## 更新刚体姿态；[param value] 接受 x、y、z、rx、ry、rz、w、h、alpha 字段。
func set_pose(value: Dictionary) -> void:
	# 完整姿态避免调用者遗漏尺寸时发生伸缩。
	var next := RiftRouteProjection.normalized(value)
	next["alpha"] = clampf(float(next["alpha"]), 0.0, 1.0)
	if next == _pose:
		return
	_pose = next
	_rebuild_geometry()
	queue_redraw()

## 返回独立姿态快照，阻止调用者绕过脏标记修改内部字典。
func get_pose() -> Dictionary:
	return _pose.duplicate(true)

## 返回当前实际可见面，已包含牌心偏离光学中心的影响。
func is_front_visible() -> bool:
	return _front_visible

## 在姿态变化时重建几何，静止状态复用网格。
func _rebuild_geometry() -> void:
	_space = RiftRouteProjection.card_space(_pose)
	_facing = RiftRouteProjection.facing(_space)
	_front_visible = _facing < 0.0
	# 正反面的纸厚偏移保持两点二设计像素。
	var depth := -1.1 if _front_visible else 1.1
	_near = RiftRouteProjection.perimeter(_space, depth)
	_side_points = _near + RiftRouteProjection.perimeter(_space, -depth)
	if _side_indices.is_empty():
		_build_side_indices(_near.size())
	if _finish==null:
		_quads = RiftRouteProjection.mesh_quads(_space, depth, _front_visible)
	else:
		_sync_finish()
	_shadow_points = RiftRouteProjection.ground_corners(_space,40.0 + maxf(0.0, float(_pose["z"])) * 0.09)
	_contact_points = RiftRouteProjection.ground_corners(_space,12.0)

## [param count] 每面轮廓的采样点数。纸厚的两个三角形与原有单边绘制采用相同绕序。
func _build_side_indices(count: int) -> void:
	_side_indices.resize(count*6)
	for index: int in count: # 每段纸壁在共享顶点数组中占两个三角形。
		var next: int=(index+1)%count # 两圈轮廓都在末端闭合。
		var start: int=index*6 # 当前侧壁的六个索引起点。
		_side_indices[start]=count+index
		_side_indices[start+1]=count+next
		_side_indices[start+2]=next
		_side_indices[start+3]=count+index
		_side_indices[start+4]=next
		_side_indices[start+5]=index

## 纹理或姿态变动时同步正反面的真实插画及物理锚点。
func _sync_finish() -> void:
	if _finish!=null:
		_finish.place(_space,_facing,_shown_surface(),float(_pose.alpha))

## 返回当前朝向真的可以看到的纹理。
func _shown_surface() -> Texture2D:
	return front_texture if _front_visible and front_texture!=null else back_texture

## 绘制缓存的阴影、纸边及可见牌面。
func _draw() -> void:
	# 整牌透明度同时作用于纸边、贴图和阴影。
	var alpha := float(_pose["alpha"])
	if alpha <= 0.0:
		return
	_draw_shadow(alpha)
	# 提交已索引的纸厚，不要求每段侧壁单独三角化或发起绘制调用。
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),_side_indices,_side_points,
		PackedColorArray([Color(.64,.67,.62,alpha)]))
	if _finish==null:
		_draw_plain_surface(alpha)
	# 轮廓闭合后只增加极细的中性纸边反射。
	var outline := _near.duplicate()
	outline.append(outline[0])
	draw_polyline(outline, Color(0.77, 0.79, 0.73, alpha * (0.40 + hover_alpha * 0.12)), 0.7, true)

## [param alpha] 完整纸牌透明度。续战和读档单独创建的原画继续使用原有贴图网格。
func _draw_plain_surface(alpha: float) -> void:
	var surface: Texture2D=_shown_surface() # 原画由当前真实可见面选择。
	if surface==null:
		return
	var shade: float=1.0-(1.0-absf(_space.basis.z.z))*.24 # 网格使用同一角度亮度。
	var tint:=Color(shade,shade,shade,alpha) # 一致的颜色和透明度避免网格出缝。
	for quad: Dictionary in _quads: # UV 已由投影网格按原面和翻面排列。
		Quad.draw(get_canvas_item(),quad.points,tint,quad.uvs,surface.get_rid())

## 绘制随高度软化的影子；整张牌使用同一方向光投影和索引拓扑。
func _draw_shadow(alpha: float) -> void:
	var height:=maxf(0.0,float(_pose["z"]))
	var opacity:=0.56*exp(-height/560.0)*alpha
	if shadow_texture!=null:
		var uv:=PackedVector2Array(RiftRouteProjection.UV_CORNERS)
		Quad.draw(get_canvas_item(),_shadow_points,Color(1.0,1.0,1.0,opacity),uv,shadow_texture.get_rid())
		if height<36.0:
			Quad.draw(get_canvas_item(),_contact_points,Color(1.0,1.0,1.0,alpha*.32*(1.0-height/36.0)),uv,shadow_texture.get_rid())
	else:
		for layer_index in range(6):
			var layer_points:=RiftRouteProjection.ground_corners(_space,2.0+float(layer_index)*(2.2+height*.012))
			Quad.draw(get_canvas_item(),layer_points,Color(.03,.05,.04,opacity/9.0))
