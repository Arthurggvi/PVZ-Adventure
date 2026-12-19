## 覆盖在温室路线桌上的两轮发牌。持有实物和检视状态，保存仍由旅程控制器提交。
extends Control

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")

## 沿用商店的实体台面、检视与接触拟音。
const SOUND := preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 贴合商店固定相机的画布尺寸。
const DESIGN := RiftPhysicalStage.DESIGN
## 三张候选从画外落到路线牌上时的高度及错拍，单位为设计像素和真实秒。
const CARD_HEIGHT := 418.0
## 同一次落牌的接触和收势时间。
const LAND_SECONDS := 0.49
## 牌角回到桌面后的短回弹。
const SETTLE_SECONDS := 0.16
## 依次进入同一机位，保留每一次落桌声。
const STAGGER := 0.115
## 实体检视位置和对应拖拽范围，均以商店舞台像素计。
const INSPECT_CENTER := Vector2(528,405)
## 检视时纸牌前后空间留给旋转。
const INSPECT_REGION := Rect2(280,130,490,550)
## 两种起手允许的工艺在大厅遮幕下各试印一次；实际候选使用带卡种的权威键。
const STUDIO_PROOFS := ["starter_cotton_proof","starter_argent_proof"]
## 长词条使用滚动，其余牌的纸页只留实际阅读空间，单位为舞台像素。
const MAX_FACTS_HEIGHT: float = 228.0

## 当前批次三张牌已准备，可在上一手抛完后立即落下。
signal hand_prepared

## 每次动作只产生一条舞台时间轴。
var _motion: Tween
## 同一温室的物理舞台，两个回合共用商店原模型和输入。
var physical: RiftPhysicalStage
## 真实候选接收本页唯一业务意图。
var _requested: Callable
## 最终用于绘制及命中的唯一安全画布。
var _canvas: Control
## 只压低背后的路线桌亮度，不盖住实体牌或详情文字。
var _shade: ColorRect
## 当前回合和下一手分别持有权威快照，装台不改动存档。
var _round: RiftRunState
## 当前为下一次落牌准备的快照。
var _prepared: RiftRunState
## 三张当前候选的冻结键。
var _keys: Array[String] = []
## 下一手在画外已装好的实体键。
var _staged: Array[String] = []
## 模型逐帧准备期间禁止提前读到未完成的手牌。
var _loading: bool = false
## 首次真实 GPU 绘制尚未完成时由原场景切换器持有遮幕。
var warming: bool = false
## 首个检视、回桌、保存和抛牌期间统一控制本页输入。
var _busy: bool = true
## 当前聚焦的实物键；空字符串代表总览。
var _active: String = ""
## 等待所有真正离开安全画幅的实物数。
var _flying: int = 0
## 最后一张离屏后通知原视图装下一手或开放路线。
var _after_flights: Callable
## 总览留给鼠标、触控和键盘的原生命中。
var _hits: Array[Button] = []
## 对应本轮卡种的标题。
var _title: Label
## 已选基座及弹药去处。
var _subtitle: Label
## 只在抬起实物时显示的简短手势提示。
var _hint: Label
## 同一位置展示保存失败等实际消息。
var _notice: Label
## 检视右侧的实物信息。
var _sheet: Panel
## 读取当前实体印面的品名。
var _name: Label
## 从真实候选投影的数值、槽位及效果。
var _facts: VBoxContainer
## 内容超过纸页安全区时才出现滚动条。
var _facts_scroll: ScrollContainer
## 未翻牌时可从原命中区悬停查看同一份卡片。
var _hover_service: RiftAssemblyHover
## 明确确认后才发送卡片身份。
var _confirm: Button
## 退出当前检视并保留本轮候选。
var _back: Button
## 走旅程原有的保存退出路径。
var _leave: Button
## 卡面和路线角落共用的墨色。
const INK := Color("e4e4cf")
## 起手回合提示使用柔和的灰绿。
const MUTED := Color("b2b9a4")

## [param requested] 控制器的原业务入口。台面可先于本局候选准备。
func setup(requested: Callable) -> void:
	_requested = requested
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas = Control.new()
	_canvas.size = DESIGN
	_canvas.clip_contents = not Global.mobile.enabled
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_hover_service = RiftAssemblyHover.attach(_canvas)
	theme = Theme.new()
	theme.default_font = RiftRouteConfig.font()
	_shade = ColorRect.new()
	_shade.color = Color("101915")
	_shade.modulate.a = 0.0
	_shade.size = DESIGN
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_shade)
	physical = RiftPhysicalStage.new()
	physical.set_room_kind("starter")
	_canvas.add_child(physical)
	physical.setup()
	_build_controls()
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	_fit()

## [param state] 可选的已存起手快照。用同一舞台在大厅背后提前完成真实材质的首次绘制。
func warm_studio(state: RiftRunState) -> void:
	warming = true
	var sample := RiftUiArt.texture("base_1") # 同一实印路径也提前执行一次插画合版。
	for tier: int in STUDIO_PROOFS.size(): # 稀有牌边框及材质不与普通款共用。
		var key: String = STUDIO_PROOFS[tier] # 与冻牌按卡种生成的键保持独立。
		var facts := {"kind":"base","title":"基座","art":sample,"rarity":tier,
			"finish_id":RiftFinishProfile.finish_id("base",tier),"signature":key,"affix_limit":1,"sockets":[null]} # 试印纸芯、铭带及开局的空装配位。
		physical.set_object(key,facts,Vector2(518+397*tier,405),CARD_HEIGHT)
	physical.wake(.20)
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	for key: String in STUDIO_PROOFS: # 进台时已经画好，继续持有到真牌接手材质。
		physical.get_object(key).hide()
	physical.request_layout_update()
	if state != null and state.is_starter_draft():
		await prepare_round(state)
	warming = false

## [param state] 原仓库已冻结的手牌；逐帧装好印面，保留上一手飞行中的节点。
func prepare_round(state: RiftRunState) -> void:
	_loading = true
	_prepared = state
	_staged.clear()
	for offer: Dictionary in state.data.starter_offers: # 分散印画合成和网格入树的主线程开销。
		await get_tree().process_frame
		if not is_inside_tree():
			return
		var key := RiftStartProfile.offer_id(offer) # 命中、检视和提交都只认这一身份。
		var facts := RiftPhysicalDescriptor.from_record(state,offer,false,key) # 沿用商店的印面、弹槽和真实词条。
		var entry := physical.set_object(key,facts,Vector2(_seat(_staged.size()).x,-340),CARD_HEIGHT) # 准备期间完全在画外。
		entry.hide()
		_staged.append(key)
	for key: String in STUDIO_PROOFS: # 等真牌接续两种工艺，立即释放试印。
		physical.remove_object(key)
	_loading = false
	hand_prepared.emit()

## [param finished] 落稳后交回操作。物理台面已在上个镜头或抛牌时开始准备。
func reveal(finished: Callable = Callable()) -> void:
	if _loading:
		await hand_prepared
		if not is_inside_tree():
			return
	_round = _prepared
	_keys.assign(_staged)
	_active = ""
	_notice.text = ""
	var base_round: bool = _round.data.phase == RiftRunState.START_BASE # 两轮任务用不同动词。
	_title.text = Global.localization.revision_text("ui.rift.ui.production.rift_starter_draft.reveal", "选择基座") if base_round else Global.localization.revision_text("ui.rift.ui.production.rift_starter_draft.reveal", "选择子弹")
	_subtitle.text = "" if base_round else Global.localization.revision_text("ui.rift.ui.production.rift_starter_draft.reveal", "装填至  ")+str(_round.build.base_definition(_round.build.base_ids()[0]).name)
	_confirm.text = Global.localization.revision_text("ui.rift.ui.production.rift_starter_draft.reveal", "选用") if base_round else Global.localization.revision_text("ui.rift.ui.production.rift_starter_draft.reveal", "装填")
	_hint.hide()
	for item: Control in [_title,_subtitle,_leave]: # 上一手飞完后本轮操作再进入。
		item.show()
		item.modulate.a = 0.0
	_motion = create_tween().set_ignore_time_scale(true).set_parallel()
	_motion.tween_property(_shade,"modulate:a",.30,.48).set_trans(Tween.TRANS_SINE)
	for item: Control in [_title,_subtitle,_leave]: # 与真实牌落下共用起点。
		_motion.tween_property(item,"modulate:a",1.0,.35).set_delay(.12).set_trans(Tween.TRANS_SINE)
	for index: int in range(_keys.size()): # 每张实物有自己的落点和接触回执。
		var card := physical.get_object(_keys[index]) # 已装好的真实纸芯与印画。
		var at := _seat(index) # 和最初路线的牌心使用同一投影。
		var delay := .10 + STAGGER*index # 第一张牌先留出已落定路线的短停。
		_fall(0.0,card,at,index)
		card.show()
		_motion.tween_method(_fall.bind(card,at,index),0.0,LAND_SECONDS+SETTLE_SECONDS,
			LAND_SECONDS+SETTLE_SECONDS).set_delay(delay)
		_motion.tween_callback(SOUND.contact.bind(self,"proof_drop",.65)).set_delay(delay+LAND_SECONDS)
		RiftAssemblyHover.change(_hits[index],card.data.hover)
	physical.wake(LAND_SECONDS+SETTLE_SECONDS+STAGGER*_keys.size()+.25)
	_motion.chain().tween_callback(_ready_for_input.bind(finished))

## [param elapsed] 离开上沿后的真实秒数，[param card] 已有实体，[param at] 桌面落点，[param index] 用于微小错向。
func _fall(elapsed: float,card: RiftPhysicalObject,at: Vector2,index: int) -> void:
	var amount := minf(elapsed/LAND_SECONDS,1.0) # 落桌前正常重力加速。
	var pitch := smoothstep(.03,.96,amount) # 逐渐收住初始偏转，印面自然翻正。
	var settle := smoothstep(0.0,SETTLE_SECONDS,maxf(elapsed-LAND_SECONDS,0.0)) # 短余势从第一次接触开始。
	var drift := (1.0-settle)*sin(PI*settle) # 落后一小次离桌，不持续颤动。
	var at_start := Vector2(at.x+float(index-1)*42.0,-304.0) # 纸卡连同纸边完全从上沿之外进入。
	var pixel := Vector2(lerpf(at_start.x,at.x,pitch),lerpf(at_start.y,at.y+8.0,amount*amount)-8.0*settle-13.0*drift) # 贴桌时留下可察觉的短滑。
	card.position = physical.point(pixel)
	card.rotation = _rest(index)+Vector3(-.27,.51*float(1-index)+.22,.22*float(index-1)-.14)*(1.0-pitch)
	card.body.position.z = .57*(1.0-amount*amount)+.16*drift

## [param index] 候选在本轮的位置；对准底下尚未解锁的真实路线牌。
func _seat(index: int) -> Vector2:
	var pose := RiftRouteConfig.POSES[index] # 1920×1080 上的同一张桌面。
	return Vector2(float(pose.x),float(pose.y))*DESIGN.x/RiftRouteConfig.DESIGN.x

## [param index] 候选在本轮的位置；实体坐标绕正 Z 轴与画布旋转方向相反。
func _rest(index: int) -> Vector3:
	return Vector3(-.042,-.056,-float(RiftRouteConfig.POSES[index].rz))

## [param index] 原生按钮命中的候选；移的始终是牌桌上已落定的这一张。
func _inspect(index: int) -> void:
	if _busy or not _active.is_empty() or index >= _keys.size():
		return
	_active = _keys[index]
	_set_busy(true)
	var held := physical.get_object(_active) # 同一张实体牌的品名和印刷色。
	_name.text = str(held.data.title)
	_name.add_theme_color_override("font_color",Color(held.data.tint).lerp(INK,.62))
	RiftUiStyle.clear(_facts)
	RiftAssemblyPopover.item_details(_facts,held.data.hover)
	Phone.readout(_facts)
	_fit_sheet.call_deferred()
	_facts_scroll.set_deferred("scroll_vertical",0)
	_hint.modulate.a = 0.0
	_hint.show()
	_sheet.position.x = 830
	_sheet.modulate.a = 0.0
	_sheet.show()
	_settle_view(true)

## [param opening] 检视时抬起选中牌，其余留在左手边，返回时原件沿现姿滑回。
func _settle_view(opening: bool) -> void:
	_motion = create_tween().set_ignore_time_scale(true).set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var compact := 0 # 其余两张牌在左侧保留错开的可见位置。
	for index: int in range(_keys.size()): # 一个实体只被当前时间轴控制一次。
		var card := physical.get_object(_keys[index]) # 不复制卡牌或印面。
		var point := _seat(index) # 回桌目标。
		var height := CARD_HEIGHT # 回桌原始尺寸。
		var facing := _rest(index) # 总览的小幅自然斜置。
		var lift := 0.0 # 离开桌面的世界高度。
		if opening and _keys[index] == _active:
			point = INSPECT_CENTER
			height = 486.0
			lift = .72
			facing = Vector3(-.105,-.225,.052)
		elif opening:
			point = Vector2(158,284+240*compact)
			height = 166.0
			facing = Vector3(-.07,-.20,.09 if compact == 0 else -.09)
			compact += 1
		_motion.tween_property(card,"position",physical.point(point,lift),.30)
		_motion.tween_property(card,"scale",Vector3.ONE*height/336.0,.30)
		var from := card.rotation # 从拖拽后的真实角度走最短返程。
		var target := from + Vector3(angle_difference(from.x,facing.x),angle_difference(from.y,facing.y),angle_difference(from.z,facing.z)) # 允许已连续翻过几圈。
		_motion.tween_property(card,"rotation",target,.30)
	_motion.tween_property(_shade,"modulate:a",.56 if opening else .30,.30)
	_motion.tween_property(_sheet,"position:x",807.0 if opening else 830.0,.27)
	_motion.tween_property(_sheet,"modulate:a",1.0 if opening else 0.0,.23)
	_motion.tween_property(_hint,"modulate:a",1.0 if opening else 0.0,.23)
	physical.wake(.40)
	_motion.chain().tween_callback(_finish_view.bind(opening))

## [param opening] 到达检视台面后启用商店的抓取器，返回则再开放三个原生命中。
func _finish_view(opening: bool) -> void:
	if opening:
		physical.inspect(_active,INSPECT_REGION)
		_tutorial_prompt()
	else:
		_active = ""
		_sheet.hide()
		_hint.hide()
	_ready_for_input(Callable())

## 取消检视只改变观看状态，不写入选择。
func _return() -> void:
	if _busy or _active.is_empty():
		return
	_set_busy(true)
	physical.stop_inspect()
	_settle_view(false)

## 用户明确确认才产生意图；拖拽中的卡不能误触提交。
func _choose() -> void:
	if _busy or _active.is_empty() or physical.is_grabbing():
		return
	_set_busy(true)
	_notice.text = ""
	_requested.call("starter",_active,{})

## [param id] 已成功入账的冻结键，[param done] 最后一张离屏后触发。
func play_committed(id: String,done: Callable) -> bool:
	if id != _active or not _keys.has(id):
		return false
	RiftTutorialCue.complete(self,_tutorial_step())
	_set_busy(true)
	_hint.hide()
	_flying = _keys.size()
	_after_flights = done
	# 优先抛出已选那张，保留当下翻面和余转。其余牌使用同一条飞行轨迹安静出画。
	physical.toss(id,_card_left,"paper_feed")
	_motion = create_tween().set_ignore_time_scale(true).set_parallel()
	_motion.tween_property(_sheet,"modulate:a",0.0,.18)
	_motion.tween_property(_title,"modulate:a",0.0,.28)
	_motion.tween_property(_subtitle,"modulate:a",0.0,.28)
	_motion.tween_property(_leave,"modulate:a",0.0,.28)
	var delay := .12 # 已选卡稍领先，左侧的余牌不同时发声。
	for key: String in _keys: # 同一批次全部退出后才开放下一个镜头。
		if key == id:
			continue
		_motion.tween_callback(physical.toss.bind(key,_card_left)).set_delay(delay)
		delay += .075
	return true

## 飞行组件在实物完全离屏时通知。本页不靠固定延时猜测出画时刻。
func _card_left() -> void:
	_flying -= 1
	if _flying > 0:
		return
	var finished := _after_flights # 重入下一轮前释放上一轮的回调。
	_after_flights = Callable()
	_keys.clear()
	_active = ""
	_sheet.hide()
	finished.call()

## [param done] 暖暗衬底退开后回到完全相同的路线桌。
func dismiss(done: Callable) -> void:
	_motion = create_tween().set_ignore_time_scale(true)
	_motion.tween_property(_shade,"modulate:a",0.0,.22).set_trans(Tween.TRANS_SINE)
	_motion.tween_callback(done)

## [param state] 当前仓库快照；相同候选的重绘保留现有检视角度。
func matches(state: RiftRunState) -> bool:
	return _prepared != null and state != null and state.data.run_id == _prepared.data.run_id \
		and state.data.phase == _prepared.data.phase and state.data.starter_offers == _prepared.data.starter_offers

## [param message] 明确说明真实失败，允许在现有牌面上重试。
func reject(message: String) -> void:
	_notice.text = message
	_ready_for_input(Callable())

## [param message] 导航等外部反馈，在原位显示。
func set_notice(message: String) -> void:
	_notice.text = message

## 冻结牌面不变时同步已读回状态；新候选由 prepare_round 接管。
func reconcile(state: RiftRunState,message: String) -> void:
	if not matches(state): return
	var revision=preload("res://scripts/rift/ui/production/rift_view_revision.gd")
	if not revision.accepts(_prepared,state): return
	_prepared=state
	if _round!=null and _round.data.phase==state.data.phase: _round=state
	if message.is_empty(): set_notice(message)
	else: reject(message)

## [param finished] 可选的初次入场或换轮回调；解锁后才让控制器恢复计时。
func _ready_for_input(finished: Callable) -> void:
	_set_busy(false)
	_tutorial_prompt()
	if not Input.get_connected_joypads().is_empty():
		var target := _hits[0] if _active.is_empty() else _back # 手柄进入就有清楚的焦点，默认不触发提交。
		target.grab_focus()
	if finished.is_valid():
		finished.call()

## [param busy] 动作或保存中屏蔽重复选择，同时维持鼠标、触控及键盘的原生命中。
func _set_busy(busy: bool) -> void:
	_busy = busy
	var overview := _active.is_empty() # 检视时透明热区退出，不遮挡实物拖拽。
	_hover_service.suspend(busy or not overview)
	for button: Button in _hits: # 透明热区在旋转期间完全不参与事件分发。
		button.visible = overview
		button.disabled = busy or not overview
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
	_leave.disabled = busy
	_leave.focus_mode = Control.FOCUS_NONE if busy else Control.FOCUS_ALL
	for button: Button in [_confirm,_back]: # 失焦或回桌时释放详情焦点。
		button.disabled = busy or overview
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL

## 两组操作共用一个安静的角落和窄详情纸页。
func _build_controls() -> void:
	_title = _label(_canvas,Rect2(88,52,512,56),35,INK)
	_subtitle = _label(_canvas,Rect2(89,109,540,37),20,MUTED)
	_hint = _label(_canvas,Rect2(358,685,340,39),20,MUTED)
	_hint.text = Global.localization.revision_text("ui.rift.ui.production.rift_starter_draft._build_controls", "拖拽查看")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.hide()
	_notice = _label(_canvas,Rect2(360,747,720,32),19,Color("e8b79d"))
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_leave = _button(_canvas,"保存并返回",Rect2(1190,53,168,48),_requested.bind("exit","",{}))
	_leave.hide()
	for index: int in RiftStartProfile.OFFER_COUNT: # 使用真正的三张落位，而非整页巨型控件。
		var hit := _button(_canvas,"",Rect2(_seat(index)-Vector2(153,215),Vector2(306,430)),_inspect.bind(index)) # 覆盖实际印画及纸边。
		_hits.append(hit)
		RiftAssemblyHover.bind(hit,{})
	_sheet = Panel.new()
	_sheet.position = Vector2(807,199)
	_sheet.size = Vector2(505,410)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := StyleBoxFlat.new() # 边缘保留一根细线，为深色木纹上的正文提供对比。
	paper.bg_color = Color(.090,.118,.100,.94)
	paper.border_color = Color(.60,.66,.54,.44)
	paper.border_width_left = 1
	paper.shadow_color = Color(0,0,0,.23)
	paper.shadow_size = 12
	_sheet.add_theme_stylebox_override("panel",paper)
	_canvas.add_child(_sheet)
	_name = _label(_sheet,Rect2(32,26,432,58),40,INK)
	_name.clip_text = true
	_facts_scroll = ScrollContainer.new()
	_facts_scroll.position = Vector2(34,104)
	_facts_scroll.size = Vector2(435,217)
	_facts_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_facts_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_sheet.add_child(_facts_scroll)
	_facts = VBoxContainer.new()
	_facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_facts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_facts.add_theme_constant_override("separation",9)
	_facts_scroll.add_child(_facts)
	_confirm = _button(_sheet,"",Rect2(29,328,205,60),_choose)
	_confirm.add_theme_color_override("font_color",Color("f2ddae"))
	_back = _button(_sheet,Global.localization.revision_text("ui.rift.ui.production.rift_starter_draft._build_controls", "返回"),Rect2(358,333,97,52),_return)
	if Global.mobile.enabled:
		_title.add_theme_font_size_override("font_size", Global.mobile.font_size(35, 36, 42))
		_subtitle.add_theme_font_size_override("font_size", Global.mobile.font_size(20, 25, 30))
		_hint.add_theme_font_size_override("font_size", Global.mobile.font_size(20, 25, 30))
		_notice.add_theme_font_size_override("font_size", Global.mobile.font_size(19, 24, 28))
		_leave.position = Vector2(1100, 44)
		_leave.size = Vector2(256, 74)
		_sheet.size.x = 568
		paper.set_corner_radius_all(12)
		paper.set_border_width_all(2)
		paper.border_color = Color("847954")
		_name.size.x = 500
		_facts_scroll.size.x = 500
		_facts_scroll.scroll_deadzone = 8
		_confirm.size = Vector2(280, 72)
		_back.size = Vector2(166, 72)
		_back.position.x = 366
		for action: Button in [_leave, _back, _confirm]: # 有文案的按钮使用统一笺纸尺度，实体卡面的隐形热区不变。
			action.add_theme_font_size_override("font_size", Global.mobile.font_size(23, 27, 34))
			var line := Color("a99568") if action == _confirm else Color("8b907277") # 选用以金线突出，返回与离开保持次级。
			action.add_theme_stylebox_override("normal", RiftAssemblyTheme.flat(Color("423620ad") if action == _confirm else Color("17211b96"), line, 9))
			action.add_theme_stylebox_override("hover", RiftAssemblyTheme.flat(Color("3c402cf0"), line, 9))
			action.add_theme_stylebox_override("pressed", RiftAssemblyTheme.flat(Color("101814e0"), line, 9))
	_facts.minimum_size_changed.connect(_fit_sheet)
	_sheet.hide()
	_set_busy(true)

## 让纸页和操作随真实内容在牌桌上居中，保持标题、属性和操作的相对顺序。
func _fit_sheet() -> void:
	var body_height: float = minf(_facts.get_combined_minimum_size().y,410.0 if Global.mobile.enabled else MAX_FACTS_HEIGHT) # 复杂词条可以完整滚读。
	_facts_scroll.size.y = body_height
	var actions_top: float = _facts_scroll.position.y+body_height+18.0 # 正文与操作留一处空隙。
	_confirm.position.y = actions_top
	_back.position.y = actions_top if Global.mobile.enabled else actions_top+4.0
	_sheet.size.y = actions_top + (99.0 if Global.mobile.enabled else 72.0)
	_sheet.position.y = (DESIGN.y-_sheet.size.y)*.5

## [param parent] 文本所在图层，[param bounds] 安全区，[param px] 设计字号，[param color] 文本墨色。
func _label(parent: Control,bounds: Rect2,px: int,color: Color) -> Label:
	var label := Label.new() # 文本只占自己的设计区，图层下方可继续拖拽。
	label.position = bounds.position
	label.size = bounds.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color",color)
	label.add_theme_font_size_override("font_size",px)
	parent.add_child(label)
	return label

## [param parent] 输入图层，[param title] 可见名称，[param bounds] 命中区，[param pressed] 动作。
func _button(parent: Control,title: String,bounds: Rect2,pressed: Callable) -> Button:
	var button := Button.new() # 悬停保留实物，键盘焦点仅一根细边。
	button.position = bounds.position
	button.size = bounds.size
	button.text = title
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",23)
	button.add_theme_color_override("font_color",INK)
	button.add_theme_color_override("font_hover_color",Color("fff0c9"))
	for style: String in ["normal","hover","disabled","pressed"]: # 保留透明安静的桌面。
		button.add_theme_stylebox_override(style,StyleBoxEmpty.new())
	var focus := StyleBoxFlat.new() # 只给键盘选态绘制细线。
	focus.draw_center = false
	focus.border_color = Color(.76,.77,.63,.70)
	focus.set_border_width_all(1)
	button.add_theme_stylebox_override("focus",focus)
	parent.add_child(button)
	button.pressed.connect(pressed)
	return button

## 按实际窗口等比套合路线桌及物理台面的所有命中位置。
func _fit() -> void:
	if not _canvas.is_inside_tree():
		return
	if Global.mobile.enabled:
		var bounds := Phone.fit(_canvas, DESIGN) # 遮光层覆盖桌沿，物理牌仍按原稿投影。
		_shade.position = bounds.position
		_shade.size = bounds.size
		return
	var factor := minf(size.x/DESIGN.x,size.y/DESIGN.y) # 宽高比变化不改变牌面和触区的相对位置。
	_canvas.scale = Vector2.ONE*factor
	_canvas.position = (size-DESIGN*factor)*.5

## [param event] 取消键在检视中回桌，桌面则走已有保存返回。
func _unhandled_input(event: InputEvent) -> void:
	if _busy or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _active.is_empty():
		_requested.call("exit","",{})
	else:
		_return()

## 同一张真实牌：先挑选，再确认；无需再手动装填起手弹药。
func _tutorial_step() -> String:
	return "rift_base" if _round.data.phase==RiftRunState.START_BASE else "rift_ammo"

func _tutorial_prompt() -> void:
	if _round==null: return
	var step: String=_tutorial_step()
	var text: String="选一个基座" if step=="rift_base" else "选一种弹药"
	var anchors: Array=_hits
	if not _active.is_empty():
		text=Global.localization.revision_text("ui.rift.ui.production.rift_starter_draft._tutorial_prompt", "选用") if step=="rift_base" else Global.localization.revision_text("ui.rift.ui.production.rift_starter_draft._tutorial_prompt", "装填")
		anchors=[_confirm]
	RiftTutorialCue.offer(self,step,text,anchors,false,func(): return not _busy and not physical.is_grabbing())
