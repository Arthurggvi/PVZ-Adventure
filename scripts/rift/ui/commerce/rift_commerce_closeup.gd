## 两台相机在同一 World3D 中以等比例视口合成近景、停靠工具与货架。
extends RefCounted
class_name RiftCommerceCloseup

## 铁匠近景保留卡面清晰度，窗口合成时与总览保持相同宽高比。
const FORGE_VIEW_SIZE:=Vector2i(1152,648)
## 画外预热只编译实际材质组合，不需要分配完整画幅。
const WARMUP_SIZE:=Vector2i(320,180)

## 近景相机只看工作件；其所属视口永不接受输入。
var camera:Camera3D
## 仅在真实近景或入场预热期间存在的透明视口；退镜后释放渲染目标。
var viewport:SubViewport
## 工作台与工位的世界锚点。
var site:RiftForgeWorksite
## 近景工作面与真实投影的显示纹理。
var frame:TextureRect
## 独立的原画离焦层，避免全屏读回或模糊价签。
var _far:TextureRect
## 仅在需要离焦时挂到原画上的材质。
var _far_material:=ShaderMaterial.new()
## 原画在总览使用的材质。
var _original:Material
## 铁匠背景的台面光区贯穿总览和近景。
var _forge_focus: bool = false
## 两幅画面对齐时混合为零；达到目的机位时为一。
var amount:float=0.0
## 当前房间，节点随房间一起销毁。
var _stage:Control
## 进入近景后恢复的原始成像分辨率，与设计坐标独立。
var _working_size:Vector2i

## [param stage] 已有固定相机的台面，[param fixed_only] 是否只用布局相机，由实体位置实现检视。
func build(stage:Control,fixed_only:bool=false)->void:
	_stage=stage
	if fixed_only:
		_layout_frame()
		return
	_working_size=FORGE_VIEW_SIZE if stage.room_kind=="blacksmith" else Vector2i(stage.size)
	for child:Node in stage.get_parent().get_children(): # 保持原画的位置，抽屉木作与收款盘始终位于它上面。
		if child==stage: break
		if child is TextureRect and child.texture!=null: _far=child
	if _far: _original=_far.material
	_far_material.shader=preload("rift_commerce_far.gdshader")
	_forge_focus=stage.room_kind=="blacksmith"
	if _forge_focus and is_instance_valid(_far):
		_far_material.set_shader_parameter("forge_focus",true)
		_far.material=_far_material
	# 合成层是稳定的房间节点，但不再强持有不可见的近景渲染目标。
	frame=TextureRect.new()
	if stage.room_kind=="shop":
		# 固定桌面是近景的底层，书封与检视托始终在桌面之上。
		_layout_frame()
	_setup_frame(frame)
	frame.hide()
	if stage.room_kind!="shop":
		_layout_frame()

## [param value] 实际窗口需要的近景尺寸。隐藏视口仍不分配，临时预热维持小画幅。
func set_working_size(value:Vector2i)->void:
	if not is_instance_valid(frame) or _working_size==value: return
	_working_size=value
	if is_instance_valid(viewport) and _stage.director.is_close:
		viewport.size=value
		_stage.wake(.10)

## [param render_size] 实际成像像素。世界、实体、光源仍由布局舞台持有。
func _allocate_viewport(render_size:Vector2i)->void:
	if is_instance_valid(viewport):
		viewport.size=render_size
		return
	viewport=SubViewport.new()
	viewport.name="CommerceCloseupTarget"
	viewport.size=render_size
	viewport.world_3d=_stage.viewport.world_3d
	viewport.transparent_bg=true
	viewport.gui_disable_input=true
	viewport.msaa_3d=_stage.viewport.msaa_3d
	viewport.positional_shadow_atlas_16_bits=_forge_focus
	if _forge_focus: viewport.positional_shadow_atlas_size=1024
	if _stage.room_kind=="shop":
		viewport.positional_shadow_atlas_size=0
	else:
		viewport.positional_shadow_atlas_quad_0=Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
		for i:int in range(1,4): # 工装的近景聚光灯独占同一张接触阴影图。
			viewport.set_positional_shadow_atlas_quadrant_subdiv(i,Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_DISABLED)
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	_stage.add_child(viewport)
	camera=Camera3D.new()
	viewport.add_child(camera)
	camera.fov=_stage.camera.fov
	camera.near=_stage.camera.near
	camera.far=_stage.camera.far
	camera.cull_mask=_stage.WORK
	camera.current=true
	camera.transform=_stage.camera.transform
	frame.texture=viewport.get_texture()

## 进房预热使用真实近景材质与灯影，但只分配小画幅。
## 若近景已被接管则返回空，不能改写正在显示的分辨率。
func prepare_warmup()->SubViewport:
	if not is_instance_valid(frame) or _stage.director.is_close: return null
	_allocate_viewport(WARMUP_SIZE)
	return viewport

## [param target_id] 本次预热的视口。旧预热回调不得释放已经交给真实检视的目标。
func finish_warmup(target_id:int)->void:
	if not is_instance_valid(_stage) or not is_instance_valid(viewport): return
	if viewport.get_instance_id()!=target_id or _stage.director.is_close: return
	_release_viewport()

## 解除采样引用并销毁近景视口及相机；仅停止更新不足以释放 GPU 缓冲。
func _release_viewport()->void:
	if not is_instance_valid(viewport): return
	frame.texture=null
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	viewport.queue_free()
	viewport=null
	camera=null

## 固定实物与二维标签保持对准，共用已有的透明视口。
func _layout_frame()->void:
	var layout:=TextureRect.new() # 仅展示固定相机的渲染结果。
	layout.texture=_stage.viewport.get_texture()
	_setup_frame(layout)

## [param rect] 在当前舞台插入整幅纹理。物理视口均不处理鼠标。
func _setup_frame(rect:TextureRect)->void:
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rect.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode=TextureRect.STRETCH_SCALE
	_stage.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## [param value] 登记真实工作面；静置的总览不显示后建桌沿。
func register_site(value:RiftForgeWorksite)->void:
	site=value
	site.reveal(amount)

## [param value] 更新远景对比、静态桌面覆盖和材质入场。
func blend(value:float)->void:
	var blend_amount: float=clampf(value,0,1) # 镜头静止时不反复提交材质和灯光参数。
	if is_equal_approx(amount,blend_amount): return
	amount=blend_amount
	if _forge_focus: _stage.blend_forge_shadow(amount)
	if is_instance_valid(_far):
		_far.material=_far_material if _forge_focus or amount>0 else _original
		_far_material.set_shader_parameter("focus_amount",amount)
	if is_instance_valid(site): site.reveal(amount)
	if is_instance_valid(_stage.shop_table): _stage.shop_table.reveal(amount)

## [param enabled] 在同投影处交接 WORK；假阴影在更新固定柜体前立即关闭。
func switch(enabled:bool)->void:
	if enabled:
		_allocate_viewport(_working_size)
	if is_instance_valid(camera): camera.transform=_stage.camera.transform
	_stage.camera.cull_mask=(_stage.SHELF|_stage.DOCK) if enabled else (_stage.WORK|_stage.SHELF|_stage.DOCK)
	_stage.lighting.near_light(enabled)
	frame.visible=enabled
	_stage.sync_shadows()
	if enabled: viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	else:
		blend(0.0)
		_release_viewport()
	_stage.request_layout_update()
