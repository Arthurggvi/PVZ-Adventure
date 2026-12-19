## 商店和铁匠的完整房间画布；交易回执更新同一舞台，输入与尾帧不再被页面重建切断。
extends Control
class_name RiftCommerceHost

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")


## [param command] 导航或操作，[param id] 原业务身份，[param args] 用户目标。
signal requested(command: String,id: String,args: Dictionary)
## 固定美术构图，按实际窗口等比适配。
const DESIGN: Vector2=Vector2(1440,810)
## 只有正式柜台使用本批次，避免在翻牌一帧同步读取回退字库。
const ResourceBatch:=preload("res://scripts/ui/transitions/resource_load_batch.gd")
const ViewRevision = preload("res://scripts/rift/ui/production/rift_view_revision.gd")
## 能在当前房间原位承接的业务操作。
const ACTIONS: Array[String]=["buy","refresh","order","sell_card","sell_book","upgrade","fusion","enchant","extract","upgrade_book","upgrade_affix","reroll","accept_reroll","keep_affix"]
## 已提交快照，导航条件始终从它投影。
var state: RiftRunState
## 房间类型，用于选择独立美术。
var kind: String
## 所有可视与输入共享的缩放画布。
var canvas: Control
## 柜台的实际背景。进出店时由共同桌面连续合成，实体仍使用此画布的取景。
var backdrop: TextureRect
## 进出柜台的转场使用整幅原稿。手机背景在两侧另外延展，本引用不复制纹理。
var backdrop_art: Texture2D
## 第一次完整实体画面已送入窗口，可接选关镜头。
var entry_ready: bool=false
## 唯一常驻业务房间，不在成交时重建。
var room: RiftRoomView
## 可滚动更新的实际阳光数。
var _sun: Label
## 离开房间入口。
var _leave: Button
## 临时失败说明，成功时保持界面安静。
var _notice: Label
## 背包入口，待洗炼决定时不可离开。
var _bag: Button
## 当前余额的显示值与补间。
var _shown_sun: float=0.0
## 连续成交只接续当前显示值，避免数字跳回旧值。
var _money_tween: Tween
## 房间内唯一的详情服务。
var _hover: RiftAssemblyHover
## 单个房间共享的实体舞台，置于底景与二维操作入口之间。
var physical: RiftPhysicalStage
## 收纳回声只影响背包入口，不重放余额或页面动画。
var _bag_tween: Tween
## 进出店取景多铺的画幅比例；静置为零。
var _crossing_zoom: float=0.0

## [param source] 当前真实房间，[param stagger] 与翻牌并行时，将当前真实房间的搭建分到相邻帧。
func setup(source: RiftRunState,stagger: bool=false,message: String="") -> void:
	var tree: SceneTree=get_tree() # 加载期间如果页面离开，旧柜台不再交付。
	if stagger:
		await tree.process_frame
		if not is_inside_tree(): return
	state=source
	kind=str(source.room_definition().kind)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fonts: ResourceBatch # 文字材质接手这份引用前暂时持有回退字库。
	if stagger:
		fonts=ResourceBatch.new()
		var entrance_assets:=PackedStringArray(["res://assets/fonts/方正少儿_GBK.ttf",RiftCommerceArt.backdrop_path(kind)]) # 进房才预取本次使用的背景和木纹。
		if not entrance_assets.has(RiftForgeWorksite.WOOD_PATH):
			entrance_assets.append(RiftForgeWorksite.WOOD_PATH)
		if fonts.start(entrance_assets,1000)==OK:
			while fonts.poll()==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await tree.process_frame
				if not is_inside_tree():
					fonts.abandon()
					return
	theme=RiftAssemblyTheme.create()
	canvas=Control.new()
	canvas.size=DESIGN
	canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	backdrop=RiftCommerceArt.backdrop(canvas,kind)
	backdrop_art=backdrop.texture
	if Global.mobile.enabled:
		Global.mobile.use_wide(self)
		Phone.extend_table(backdrop,kind=="shop")
	if stagger:
		await tree.process_frame
		if not is_inside_tree(): return
	physical=RiftPhysicalStage.new()
	canvas.add_child(physical)
	physical.set_room_kind(kind)
	if stagger:
		physical.defer_initial_layout(true)
	physical.setup(Vector2.ZERO,RiftPhysicalStage.output_scale(self,DESIGN)*1.04) # 为过桌镜头最大 3.2% 的取景余量预留像素。
	_hover=RiftAssemblyHover.attach(canvas)
	room=RiftShopRoom.new() if kind=="shop" else RiftForgeRoom.new()
	canvas.add_child(room)
	room.size=DESIGN
	room.mouse_filter=Control.MOUSE_FILTER_IGNORE
	room.set("physical",physical)
	room.stagger_entry=stagger
	room.requested.connect(func(action: String,args: Dictionary): requested.emit("action",action,args))
	await room.setup(state)
	if not is_inside_tree(): return
	room.stagger_entry=false
	_chrome()
	_notice.text=message
	RiftCommerceViewControl.install(canvas,physical,kind,(room as RiftShopRoom).toolbar if kind=="shop" else null)
	physical.collected.connect(_collected)
	_shown_sun=float(state.data.sun)
	_update(false)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	get_viewport().size_changed.connect(_fit) # 逻辑画布不变时也追踪实际窗口尺寸。
	_fit()
	if stagger or kind=="shop":
		physical.defer_initial_layout(false)
	if stagger:
		await RenderingServer.frame_post_draw
		if not is_inside_tree(): return
	entry_ready=true
	_tutorial_room()

## 只留品类、余额和三个明确入口，说明进入悬停或长按详情。
func _chrome() -> void:
	var title:=RiftUiStyle.label(canvas,Global.localization.revision_text("ui.rift.ui.production.rift_commerce_host._chrome", "商店") if kind=="shop" else Global.localization.revision_text("ui.rift.ui.production.rift_commerce_host._chrome", "铁匠"),34,Color("ead9b8")) # 左上角识别房间。
	if kind=="shop":
		title.add_theme_font_override("font",RiftRouteConfig.font())
	title.position=Vector2(54,26)
	title.size=Vector2(200,54)
	title.add_theme_color_override("font_outline_color",Color("191914"))
	title.add_theme_constant_override("outline_size",5)
	var balance:=HBoxContainer.new() # 账户余额与报价手柄使用同一枚阳光图案。
	balance.mouse_filter=Control.MOUSE_FILTER_IGNORE
	balance.alignment=BoxContainer.ALIGNMENT_END
	balance.add_theme_constant_override("separation",15)
	canvas.add_child(balance)
	balance.position=Vector2(962,31) if kind=="shop" else Vector2(942,31)
	balance.size=Vector2(192,48) if kind=="shop" else Vector2(179,48)
	RiftAssemblyGlyph.icon(balance,"economy",28).tint=Color("f2cf79")
	_sun=RiftAssemblyTheme.number(balance,"",30,Color("f2cf79"))
	_sun.add_theme_constant_override("outline_size",6)
	_sun.add_theme_color_override("font_outline_color",Color("251e15"))
	_icon("contracts","试炼与契约",Vector2(1174,25),_navigate.bind("contracts"))
	_bag=_icon("inventory","背包",Vector2(1270,25),_navigate.bind("inventory"))
	_icon("save","保存并返回",Vector2(1350,25),_navigate.bind("exit"))
	_leave=Button.new()
	canvas.add_child(_leave)
	_leave.text=Global.localization.revision_text("ui.rift.ui.production.rift_commerce_host._chrome", "离开  →")
	_leave.position=Vector2(1220,748)
	_leave.size=Vector2(172,48)
	_leave.add_theme_font_size_override("font_size",23)
	if kind=="shop":
		_leave.add_theme_font_override("font",RiftRouteConfig.font())
	for key: String in ["normal","disabled"]: _leave.add_theme_stylebox_override(key,StyleBoxEmpty.new()) # 留给手绘房间更多空间。
	_leave.pressed.connect(_navigate.bind("leave"))
	_notice=RiftUiStyle.label(canvas,"",22,Color("f3b19b"))
	_notice.position=Vector2(320,750)
	_notice.size=Vector2(780,44)
	_notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_constant_override("outline_size",5)
	_notice.add_theme_color_override("font_outline_color",Color("201b17"))
	if Global.mobile.enabled:
		title.add_theme_font_size_override("font_size", Global.mobile.font_size(34, 36, 42))
		_sun.add_theme_font_size_override("font_size",Global.mobile.font_size(30,32,38))
		if kind=="shop":
			balance.position.x = 920
		else:
			balance.position = Vector2(53,198)
			balance.alignment = BoxContainer.ALIGNMENT_BEGIN
		_leave.position=Vector2(1204,723)
		_leave.size=Vector2(194,72)
		_leave.add_theme_font_size_override("font_size",Global.mobile.font_size(23,26,32))
		_leave.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color("191609bb"),Color("d8b77185"),10))
		_notice.add_theme_font_size_override("font_size",Global.mobile.font_size(22,24,27))
		_notice.position=Vector2(90,740)
		_notice.size=Vector2(716,64)

## [param key] 图标身份，[param hint] 说明，[param at] 位置，[param action] 意图。至少 64×56 的触控命中面积。
func _icon(key: String,hint: String,at: Vector2,action: Callable) -> Button:
	var button:=Button.new() # 单个可聚焦的导航控件。
	canvas.add_child(button)
	button.position=at
	button.size=Vector2(64,56)
	button.icon=RiftCommerceArt.icon(key)
	button.expand_icon=true
	button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width",32)
	for style: String in ["normal","disabled"]: button.add_theme_stylebox_override(style,StyleBoxEmpty.new()) # 默认透明。
	if Global.mobile.enabled:
		button.size=Vector2(86,76)
		button.position=Vector2(1134 + ["contracts","inventory","save"].find(key)*94,17)
		button.add_theme_constant_override("icon_max_width",46)
		button.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color("17180caa"),Color("d5c48d5a"),10))
		button.accessibility_name=hint
	button.pressed.connect(action)
	RiftAssemblyHover.bind(button,{"kind":"fact","title":hint,"body":hint})
	var hold:=RiftCommerceHold.new() # 手机可长按辨认图标，松开不执行。
	button.add_child(hold)
	hold.setup(button)
	return button

## [param command] 导航身份。保存返回由旅程控制器保存当前检查点，房内动作才等待交易和候选。
func _navigate(command: String) -> void:
	if not entry_ready or not is_inside_tree(): return
	if command!="exit":
		if bool(room.call("is_busy")): return
		if room.has_method("can_navigate") and not bool(room.call("can_navigate")): return
		if command in ["inventory","leave"] and RiftCommerceFlow.pending(state): return
	_hover.dismiss()
	requested.emit(command,"",{})

## [param source] 新快照，[param accepted] 事务结果，[param message] 失败说明；只交给仍在此房间的实物。
func receive(source: RiftRunState,accepted: bool,message: String="") -> bool:
	if not entry_ready or not matches(source) or not ViewRevision.accepts(state,source): return false
	if accepted and not ViewRevision.advances(state,source): return false
	state=source
	room.call("receive_state",source,accepted,message)
	_notice.text=message
	_update(accepted)
	return true

## [param animate] 余额接续上一次的屏幕值，实物音效由各自时间线负责。
func _update(animate: bool) -> void:
	_bag.disabled=RiftCommerceFlow.pending(state)
	_leave.disabled=_bag.disabled
	if _money_tween!=null and _money_tween.is_valid(): _money_tween.kill()
	if animate:
		_money_tween=create_tween()
		_money_tween.tween_method(_number,_shown_sun,float(state.data.sun),.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else: _number(float(state.data.sun))

## [param value] 仅显示插值，不参与实际报价。
func _number(value: float) -> void:
	_shown_sun=value
	_sun.text=str(roundi(value))
	_sun.accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_commerce_host._number", "阳光 ")+_sun.text

## [param material] 已离屏的真实商品类型；极短收纳声与背包回弹完成这笔交接。
func _collected(material: String) -> void:
	preload("res://scripts/rift/ui/production/rift_commerce_sound.gd").contact(self,"collect_book" if material=="book" else "collect_card")
	if _bag_tween!=null and _bag_tween.is_valid(): _bag_tween.kill()
	_bag.pivot_offset=_bag.size*.5
	_bag_tween=create_tween()
	_bag_tween.tween_property(_bag,"scale",Vector2.ONE*1.12,.065).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_bag_tween.parallel().tween_property(_bag,"rotation",-.055,.065)
	_bag_tween.tween_property(_bag,"scale",Vector2.ONE,.19).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bag_tween.parallel().tween_property(_bag,"rotation",0.0,.19)

## 保持实际输入区域与美术一致，不用屏幕宽高猜测点击位置。
func _fit() -> void:
	if not is_inside_tree() or not is_instance_valid(canvas) or not canvas.is_inside_tree(): return
	if Global.mobile.enabled:
		Phone.fit_table(canvas,DESIGN,backdrop)
		canvas.position-=DESIGN*canvas.scale*(_crossing_zoom*.5)
		canvas.scale*=1.0+_crossing_zoom
	else:
		var factor: float=minf(size.x/DESIGN.x,size.y/DESIGN.y)*(1.0+_crossing_zoom) # 桌面原构图的推拉比例。
		canvas.scale=Vector2.ONE*factor
		canvas.position=(size-DESIGN*factor)*.5
	if is_instance_valid(physical):
		physical.fit_render_targets(RiftPhysicalStage.output_scale(self,DESIGN)*1.04) # 与动画取景分离，不随每一帧放大缩小而重新分配。

## [param zoom] 相纸过桌时的取景余量，灯下落稳后恢复房间的交互构图。
func set_crossing_zoom(zoom: float) -> void:
	if is_equal_approx(zoom,_crossing_zoom):
		return
	_crossing_zoom=zoom
	_fit()

## [param source] 当前快照；只接受同一局、同一楼层和同一间房。
func matches(source: RiftRunState) -> bool:
	return state!=null and source!=null and source.data.phase==RiftRunState.ROOM and source.data.run_id==state.data.run_id and source.data.floor==state.data.floor and source.data.room==state.data.room and source.data.selected==state.data.selected and str(source.room_definition().kind)==kind

## [param source] 同房间外部刷新，[param message] 导航失败说明。保留当前焦点与物品位置。
func reconcile(source: RiftRunState,message: String) -> bool:
	if not entry_ready or not matches(source) or not ViewRevision.accepts(state,source): return false
	if not ViewRevision.same(state,source): return receive(source,false,message)
	_notice.text=message
	return true

## 只提示柜台中的真实操作件，不强制消费阳光或材料。
func _tutorial_room() -> void:
	var gate := func(): return entry_ready and not physical.is_grabbing() and (not room.has_method("can_navigate") or bool(room.call("can_navigate"))) and mouse_behavior_recursive!=Control.MOUSE_BEHAVIOR_DISABLED
	if kind=="shop":
		var shop := room as RiftShopRoom
		if shop==null or shop.counter==null: return
		var goods: Array=shop.counter.goods.values()
		var anchors: Array=goods.slice(0,mini(goods.size(),3))
		if anchors.is_empty(): anchors=[shop.counter.nameplate,shop.counter.buy]
		RiftTutorialCue.offer(self,"rift_shop","点商品 · 看价格",anchors,false,gate)
	else:
		var forge := room as RiftForgeRoom
		if forge==null or forge.drawer==null: return
		RiftTutorialCue.offer(self,"rift_forge","选材料 · 选工序",[forge.drawer],false,gate)
