## 房间级实物舞台。固定布局和近景相机共用世界，设计坐标独立于透明视口的渲染分辨率。
extends Control
class_name RiftPhysicalStage

## [param key] 无拖动的长按，只触发展示详情。
signal held(key:String)
## [param key] 当前物件，[param point] 设计像素轻触点。
signal tapped(key:String,point:Vector2)
## [param kind] 已成交并飞离柜台的品类。
signal collected(kind:String)
## 工作件、活动工具及实际近台。
const WORK:=1
## 固定货架及可分页的库存抽屉。
const SHELF:=2
## 停靠位和未激活的工具。
const DOCK:=4
## 两个视口共用的固定设计分辨率。
const DESIGN:=Vector2(1440,810)
## 铁匠铺总览用等比小目标；纸面与原生热区仍按完整设计坐标放置。
const FORGE_LAYOUT_SIZE:=Vector2i(1088,612)
## 总览相机默认的离台距离，过桌的视差结束后精确还原。
const LAYOUT_DISTANCE: float=15.115
## 只有实际商店建立这块可接影的桌子。
const ShopTable:=preload("res://scripts/rift/ui/commerce/rift_shop_table.gd")
## 工坊当前要装入场景的实物材质，沿用统一的后台读取门面。
const DisplayBatch:=preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 世界根节点；日期、经济及仓储状态均由宿主管理。
var world:=Node3D.new()
## 唯一布局相机，镜头动画从不改写其变换。
var camera:=Camera3D.new()
## 布局视口。近景转场后只在货架、抽屉变化时刷新。
var viewport:=SubViewport.new()
## 初始设计的布局渲染上限；铁匠保留原先的低成本画幅。
var _layout_ceiling: Vector2i
## 当前窗口所需的正常渲染尺寸；小幅预热不得覆盖该值。
var _layout_target: Vector2i
## 工作近景的独立视口与合成层。
var closeup:=RiftCommerceCloseup.new()
## 专职观看控制器。
var director:=RiftCommerceCameraDirector.new()
## 当前真实房间，决定手绘灯位、近台和镜头构图。
var room_kind:String="forge"
## 两个视口共享的静态反射及接触灯。
var lighting:RiftCommerceLighting
## 商店实木桌及布面，供真实陈列和检视机位查询承面。
var shop_table: ShopTable
## 物件及对应印版的房间内注册表。
var _exhibits:=RiftCommerceExhibits.new()
## 仍可交互的实体。已购买的旧物由各自的飞行节点接手。
var objects:Dictionary:
	get: return _exhibits.objects
## 观看相机，用于选取、观察位置和近景点音投影。
var active_camera:Camera3D:
	get: return closeup.camera if director.is_close else camera
## 中央唯一的抓取捕获器。
var _gesture:RiftPhysicalGesture
## 对工作近景的剩余连续刷新请求，单位秒。
var _active:float=0.0
## 对固定货架的剩余连续刷新请求，单位秒。
var _layout_active:float=0.0
## 入场分帧装配时保留待绘制请求，装好的完整布局只提交一次首帧。
var _layout_deferred:bool=false
## 静态布局的待同步标志。一次绘制结束后，SubViewport 的属性仍可读为 UPDATE_ONCE。
var _layout_dirty:bool=false

## [param display_size] 非零时只绘制桌角陈列，按设计像素裁小视口与视角；完整房间仍用双相机。
## [param render_scale] 每个设计像素对应的实际输出像素数；默认保持旧分辨率。
func setup(display_size:Vector2=Vector2.ZERO,render_scale:float=1.0)->void:
	if _gesture: return
	var display_only:bool=display_size!=Vector2.ZERO # 只观赏的桌角不建立近景、探针或输入。
	mouse_filter=Control.MOUSE_FILTER_PASS
	size=display_size if display_only else DESIGN
	_layout_ceiling=FORGE_LAYOUT_SIZE if room_kind=="blacksmith" and not display_only else Vector2i(size)
	_layout_target=_target_size(size,_layout_ceiling,render_scale)
	viewport.size=_layout_target
	if display_only or room_kind in ["shop","starter"]:
		viewport.positional_shadow_atlas_size=0 # 固定软影及静态窗光不需要实时聚光阴影图集。
	if room_kind=="blacksmith":
		# 兼容渲染需要给持续点亮的聚光留一个图集槽；总览只混入软影。
		viewport.positional_shadow_atlas_size=256
		viewport.positional_shadow_atlas_quad_0=Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
	viewport.transparent_bg=true
	viewport.gui_disable_input=true
	viewport.world_3d=World3D.new()
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	viewport.msaa_3d=Viewport.MSAA_2X
	add_child(viewport)
	viewport.add_child(world)
	world.add_child(camera)
	camera.fov=rad_to_deg(2.0*atan(tan(deg_to_rad(15.0))*size.y/DESIGN.y))
	camera.near=11.0 if display_only else .08
	camera.far=22.0 if display_only else 50.0
	camera.position=Vector3(0,0,LAYOUT_DISTANCE)
	camera.cull_mask=WORK|SHELF|DOCK
	camera.current=true
	lighting=RiftPhysicalLight.studio(world,room_kind,display_only)
	closeup.build(self,display_only or room_kind=="starter")
	add_child(director)
	director.build(self)
	closeup.set_working_size(_close_target(render_scale))
	_gesture=RiftPhysicalGesture.new(self)
	_exhibits.attach(self)
	set_room_kind(room_kind)
	if display_only:
		mouse_filter=Control.MOUSE_FILTER_IGNORE
		set_process_input(false)
		set_process_unhandled_key_input(false)
		set_process(false)
	else:
		wake(.12)

## [param host] 全屏或等比合成的实际宿主，[param design] 宿主设计画布。
## 返回每个设计像素需要的输出像素数；考虑逻辑坐标与实际窗口渲染分辨率差异。
static func output_scale(host:Control,design:Vector2)->float:
	var logical:Vector2=host.get_viewport_rect().size # 当前逻辑画布单位。
	var extent:Vector2=host.size if host.size.x>0. and host.size.y>0. else logical # 尚未布局时以可见画布作为保守回退。
	if logical.x<=0. or logical.y<=0. or design.x<=0. or design.y<=0.: return 1.0
	var pixels:Vector2=host.get_viewport().get_texture().get_size() # 根视口真实颜色目标尺寸，不做像素读回。
	var density:float=maxf(pixels.x/logical.x,pixels.y/logical.y) if pixels.x>0. and pixels.y>0. else 1.0 # 保守覆盖非等比显示，不降低所需采样率。
	return minf(extent.x/design.x,extent.y/design.y)*density

## [param design] 相机对应的原设计区域，[param ceiling] 既有渲染上限，[param scale_factor] 实际输出比例。
## 16:9 画幅整组向上取整，保证两台相机的光学中心和纵横比严格一致。
static func _target_size(design:Vector2,ceiling:Vector2i,scale_factor:float)->Vector2i:
	var requested:Vector2=design*clampf(scale_factor,.35,1.0) # 极小窗口仍保留最低可读尺寸。
	if ceiling.x*9==ceiling.y*16:
		var rows:int=clampi(ceili(requested.x/16.),1,floori(float(ceiling.x)/16.)) # 向上覆盖实际输出。
		return Vector2i(16,9)*rows
	return Vector2i(mini(ceiling.x,ceili(requested.x)),mini(ceiling.y,ceili(requested.y)))

## [param scale_factor] 实际窗口比例。铁匠近景保留原独立成像上限。
func _close_target(scale_factor:float)->Vector2i:
	var ceiling:Vector2i=RiftCommerceCloseup.FORGE_VIEW_SIZE if room_kind=="blacksmith" else Vector2i(size) # 不因总览已缩小而丢失近景原上限。
	return _target_size(size,ceiling,scale_factor)

## [param scale_factor] 每个设计像素对应的输出像素数。尺寸未变时不分配；不改变世界、镜头或热区。
func fit_render_targets(scale_factor:float)->void:
	if not _gesture: return
	var target:Vector2i=_target_size(size,_layout_ceiling,scale_factor) # 仅实际输出尺寸变化才重新配置缓冲。
	if target!=_layout_target:
		_layout_target=target
		viewport.size=target
		request_layout_update()
	closeup.set_working_size(_close_target(scale_factor))

## [param kind] 只读房间标识。商店需要单独的三维验货托，铁匠台由已有工装建立。
func set_room_kind(kind:String)->void:
	room_kind=kind
	if not _gesture: return
	lighting.configure(kind)
	if kind=="shop" and not is_instance_valid(closeup.site):
		shop_table=ShopTable.new()
		world.add_child(shop_table)
		shop_table.build(self)
		var counter:=RiftForgeWorksite.new() # 店内没有铁匠机座，自行安装近台。
		world.add_child(counter)
		counter.build(self,shop_table.surface_at(ShopTable.DISPLAY_FOOT).origin)

## [param enabled] 只控制观看运动，不降低材质或机械效果。
func set_reduced_motion(enabled:bool)->void:
	director.fixed_view(enabled)

## [param pixel] 固定设计像素，[param z] 世界深度；反投影只使用不动的布局相机。
func point(pixel:Vector2,z:float=0.0)->Vector3:
	var sample: Vector2=pixel*_render_scale(camera) # 布局像素换算成实际视口坐标。
	var ray:=camera.project_ray_normal(sample) # 固定机位的透视射线。
	var origin:=camera.project_ray_origin(sample) # 同一机位的射线原点。
	return origin+ray*((z-origin.z)/ray.z)

## [param location] 世界位置；返回固定布局中的设计像素。
func screen(location:Vector3)->Vector2:
	return camera.unproject_position(location)/_render_scale(camera)
## [param location] 世界位置；返回实际观看相机对应的设计像素。
func project_for_view(location:Vector3)->Vector2:
	var lens: Camera3D=active_camera # 命中检测跟随正在显示的机位。
	return lens.unproject_position(location)/_render_scale(lens)

## [param pixel] 设计像素；返回活动视口同一条世界射线的原点与方向。
func ray_for_view(pixel:Vector2)->Dictionary:
	var lens: Camera3D=active_camera # 投影和逆投影始终使用同一套换算。
	var sample: Vector2=pixel*_render_scale(lens) # 实际透明缓冲的像素。
	return {"origin":lens.project_ray_origin(sample),"direction":lens.project_ray_normal(sample)}

## [param lens] 布局或近景相机。返回其渲染像素与界面设计像素的比例。
func _render_scale(lens: Camera3D) -> Vector2:
	return lens.get_viewport().get_visible_rect().size/size

## [param amount] 过桌镜头的进退幅度。只在可见光区移动，零处是精确的交互机位。
func frame_crossing(amount: float) -> void:
	var position_at: Vector3=Vector3(0,0,LAYOUT_DISTANCE)+Vector3(.16,-.075,-.31)*amount # 三个轴一起形成机台和卡片的透视差。
	if camera.position==position_at: return
	camera.position=position_at
	request_layout_update()

## [param amount] 近景混合比例。实时接触影开始出现时交出原总览的软影。
func blend_forge_shadow(amount: float) -> void:
	lighting.contact.shadow_opacity=smoothstep(.03,.69,amount)
	_exhibits.sync_work_shadow("forge_main")

## [param node] 物件或整座工装，[param layer] 可见层位。新装配的物件可继承根元数据。
func set_layer(node:Node3D,layer:int)->void:
	node.set_meta("commerce_layer",layer)
	if node is GeometryInstance3D: node.layers=layer
	for mesh:Node in node.find_children("*","GeometryInstance3D",true,false): mesh.layers=layer # 也包含无 owner 的程序化子件。
	request_layout_update()

## [param key] 实例键，[param data] 展示事实，[param center] 布局像素，[param height] 像素高度，[param prepared] 已完成的印面。
## [param sample] 仅用于固定的小型陈列，不会离开货格或参与加工。
func set_object(key:String,data:Dictionary,center:Vector2,height:float,prepared:Texture2D=null,sample:bool=false)->RiftPhysicalObject:
	if not _gesture: setup()
	return _exhibits.place(key,data,center,height,prepared,sample)

## [param data] 已备好纹理的描述。返回的印版需持有到正式安装，否则按弱缓存回收。
func prepare_print(data:Dictionary)->Texture2D:
	return _exhibits.print_for(data)

## [param data] 本次实际可见物件，[param sample] 小货格只取外壳，[param still_current] 这一轮物料仍在等待装配。
## 返回临时资源批次；更新的选择撤销旧批次，装配完成后由实际印版接管资源。
func prepare_display(data: Dictionary,sample: bool,still_current: Callable) -> DisplayBatch:
	var paths := RiftPhysicalInk.display_resources(data,sample) # 只读取正在安装的印花、遮罩和纸纹。
	var batch := DisplayBatch.new() # 局部准备完成后不把其他物料留在显存。
	var tree: SceneTree=get_tree() # 离房时放弃结果，避免回到已释放的舞台。
	if batch.start(paths,1800)!=OK:
		return batch
	while is_inside_tree() and still_current.is_valid() and still_current.call():
		if batch.poll()!=ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return batch
		await tree.process_frame
	batch.abandon()
	return null

## [param data] 即将摆出的纸卡。已有印版直接复用，冷印版在后台合成。
func prepare_print_background(data: Dictionary) -> Texture2D:
	return await _exhibits.prepare_print(data,get_tree())

## [param key] 实例键。飞行中的已成交品与不存在的物品返回空。
func get_object(key:String)->RiftPhysicalObject:
	return objects.get(key)

## [param origin] 旧工位，[param destination] 新工位。返回同一个实物，保留所有卡坯部件与阴影。
func transfer_object(origin: String,destination: String) -> RiftPhysicalObject:
	return _exhibits.transfer(origin,destination)

## [param key] 立即退出输入与绘制，安全释放实物及其总览阴影。
func remove_object(key:String)->void:
	var obj:=get_object(key) # 旧物可能已经转交给飞行节点。
	if not obj: return
	release_key(key)
	var patch:=_exhibits.detach(key) # 布局下一帧必须反映消失。
	obj.hide()
	patch.hide()
	obj.queue_free()
	patch.queue_free()
	if room_kind!="blacksmith" or key=="forge_main": wake(.08)

## [param key] 只释放对应实物的检视绑定，让下一件注册不受影响。
func release_key(key:String)->void:
	if _gesture.key==key: stop_inspect()

## [param key] 正在检视的实物，[param region] 总览检视区。调用本身不会移动镜头。
func inspect(key:String,region:Rect2)->void:
	_gesture.inspect(key,region)

## 退出中央抓取，独立于观看镜头是否保留在工区。
func stop_inspect()->void:
	if _gesture: _gesture.cancel()

## [param seconds] 工作件或手势需要的真实绘制时长，不唤醒近景后的固定抽屉。
func wake(seconds:float=1.0)->void:
	if director.is_close:
		_active=maxf(_active,seconds)
		if closeup.viewport.render_target_update_mode!=SubViewport.UPDATE_ALWAYS:
			closeup.viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	else: request_layout_update(seconds)
	set_process(true)
## [param seconds] 固定物料变化只刷一帧；停靠动画可传入实际持续时间。
func request_layout_update(seconds:float=0.0)->void:
	_layout_active=maxf(_layout_active,seconds)
	if _layout_deferred:
		return
	_layout_dirty=true
	if _layout_active==0:
		viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	elif viewport.render_target_update_mode!=SubViewport.UPDATE_ALWAYS:
		viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	set_process(true)

## [param deferred] 是否冻结屏外装配。完成时先提交落座后的阴影，静置只画一帧。
func defer_initial_layout(deferred:bool)->void:
	_layout_deferred=deferred
	if deferred:
		viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	else:
		# 宿主可能仍在暂停输入，首帧现在同步投影并消耗装配期的刷新请求。
		_layout_active=0.0
		_layout_dirty=false
		sync_shadows()
		viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		set_process(true)

## [param target] 画外预热的视口。以小画幅提交已布置的真实材质，随后恢复工作分辨率。
func prime_viewport(target: SubViewport) -> void:
	var full_size: Vector2i=target.size # 前后都是 16:9，世界布局坐标不变。
	target.size=Vector2i(320,180)
	target.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if is_instance_valid(target):
		# 预热期间可能发生真实窗口变化，不还原已过期的布局分辨率。
		target.size=_layout_target if target==viewport else full_size

## [param key] 成交物件，[param done] 布局抛料完成回调。
func purchase(key:String,done:Callable)->void: toss(key,done,"buy")
## [param key] 从台面取走的实物，[param done] 完全离屏后回调，[param cue] 抛出时的原有接触声。
## 开局和购买共用原姿态、重力、旋转、投影和离屏判断。
func toss(key:String,done:Callable,cue:String="")->void: _exhibits.toss(key,done,cue)
## 是否已有手指或鼠标托住真实工作件。
func is_grabbing()->bool: return _gesture!=null and _gesture.pointer!=-2
## 手动翻面，不自动收回用户的姿态。
func flip()->void: _gesture.flip()
## 只对有书脊的实体操作其真实铰链。
func open_book()->void: _gesture.open_book()
## 按当前可见层同步假阴影，近景 WORK 完全关停跟随影。
func sync_shadows()->void:
	for key:String in objects: _exhibits.sync_shadow(key,objects[key]) # 各物件的可见性可独立变化。

## [param event] 只屏蔽主触点抓取期间的额外手指，其余事件由原生 GUI 按层级投递。
func _input(event:InputEvent)->void:
	if _gesture and _gesture.secondary(event) and _gesture.handle(event): get_viewport().set_input_as_handled()

## [param event] 原生 GUI 只在舞台之上的按钮、抽屉与弹窗均未命中时投递至此，并保持主指捕获。
func _gui_input(event:InputEvent)->void:
	if _gesture and _gesture.handle(event.xformed_by(get_global_transform_with_canvas())): accept_event()
## [param event] 商店和工台接收原有实物快捷键；开局以拖拽查看牌面。
func _unhandled_key_input(event:InputEvent)->void:
	if room_kind!="starter" and is_visible_in_tree() and _gesture and _gesture.handle(event): get_viewport().set_input_as_handled()

## [param what] 系统窗口失焦后解除当前抓取，不会修改交易或清除检视绑定。
func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and _gesture: _gesture.release_capture(false)

## [param delta] 帧秒数。工作与固定布局分别请求最后一帧，然后各自进入静止。
func _process(delta:float)->void:
	if not _gesture: return
	_active=maxf(0,_active-delta)
	_layout_active=maxf(0,_layout_active-delta)
	# 先扣已经过去的一帧，再给还在开合或转动的实物预约下一帧。长帧不能吞掉新申请。
	if _gesture.step(delta): wake(.085)
	if _layout_dirty or viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS:
		sync_shadows()
		_layout_dirty=false
	elif director.is_close:
		if room_kind=="shop": _exhibits.sync_work_shadow(_gesture.key)
		elif room_kind=="blacksmith" and closeup.amount<.59: _exhibits.sync_work_shadow("forge_main")
	if _layout_active==0 and viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS: viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	if _active==0 and is_instance_valid(closeup.viewport) and closeup.viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS: closeup.viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	if _active==0 and _layout_active==0: set_process(false)
