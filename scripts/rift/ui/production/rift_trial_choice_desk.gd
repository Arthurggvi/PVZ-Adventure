## 在温室桌上签署试炼。候选、风险、签印和下一张牌只来自已发布的旅程快照。
extends Control

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")

## 共用的焦边、铜纹和实物纸纤维。每张牌独立印出真实风险。
const STOCK := "trial_paper"
## 风险数值使用已签试炼相同的模型。
const Readout := preload("res://scripts/rift/ui/production/rift_trial_desk_model.gd")
## 实物案上的印章声部。
const Foley := preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 原生按钮与可翻契纸共用的位置。
const Tile := preload("res://scripts/rift/ui/production/rift_trial_choice_card.gd")
## 首领后的下一桌才需要实体木面和移灯材质。
const ThemeLight := preload("res://scripts/rift/ui/production/rift_theme_table_light.gd")
## 大厅窗光的同材质交接。
const LIGHT := preload("res://shaders/rift/rift_table_arrival.gdshader")
## 盖章后留下的实体牌姿，也是下一页真实发牌的原坐标。
const PASS := {"x":960.0,"y":552.0,"w":260.0,"h":393.0,"z":0.0,"rx":0.0,"ry":0.0,"rz":-.035,"alpha":1.0}
## 已有桌面全幅比例。
const DESIGN := RiftRouteConfig.DESIGN
## 旧金与岩红在降暗桌面中保留阅读对比。
const INK := Color("efe1c5")

## 当前已提交的候选或下一阶段。
var _state: RiftRunState
## 当前页视图提交意图的唯一出口。
var _request: Callable
## 与路线、战果使用同一个坐标的实物。
var _stage: Control
## 真实温室木纹和大厅窗光的临时材质。
var _table: TextureRect
## 已有大厅环境交接时短暂持有。
var _lighting: ShaderMaterial
## 仅用一层低分辨率柔光强调危险，不常驻动画。
var _wash: TextureRect
## 接住旧战果画牌，最后翻成下一页承接的原件。
var _lead: RiftRouteCard
## 最后闭合成的实体牌背。
var _back: Texture2D
## 所有候选及相纸的背面共用一张纸纹。
var _stock: Texture2D
## 焦边实物和回收相纸共用原选关的柔边影。
var _shadow: Texture2D
## 层号与实际印数，不在整版写规则。
var _heading: Label
## 固定的已签章槽位。
var _sockets: Control
## 当前候选，已签仍留在原槽位。
var _tiles: Array[Tile] = []
## 试阅的真实牌索引，负值表示尚未点选。
var _selected := -1
## 保存期间阻止第二次提交的候选身份。
var _pending := ""
## 从本局是否仍可进入详情及提交。
var _moving := true
## 原桌工具弹出时同步锁住背后的契纸。
var _menu := false
## 只显示选中项的短条件和有意义的保存失败。
var _note: Label
## 真实签署或选定战场的唯一确认按钮。
var _confirm: Button
## 暂停、返回、背包与只读契约册沿用原工具。
var _chrome: RiftRouteChrome
## 当前唯一的纸张时间轴。
var _motion: Tween

## [param state] 支持层末的正式待签检查点。
static func accepts(state: RiftRunState) -> bool:
	return state!=null and state.rules.cycle!=null and state.data.phase==RiftRunState.FLOOR

## 只为当前书面准备一小组既有纸张、纹样及音色。
static func arrival_resources() -> PackedStringArray:
	return PackedStringArray([RiftRouteConfig.texture_path("table"),RiftRouteConfig.texture_path("shadow"),RiftRouteConfig.texture_path("back_elite"),
		RiftRouteConfig.ART+"RiftSerif.otf",RiftRouteConfig.texture_path(STOCK),
		Foley.EVENT_ROOT+"stamp.ogg",Foley.EVENT_ROOT+"page.ogg",Foley.EVENT_ROOT+"transfer.ogg"])

## [param state] 已提交候选，[param requested] 控制器，[param carry] 战果相纸值及姿态。
func setup(state: RiftRunState,requested: Callable,carry: Dictionary={}) -> void:
	_state = state
	_request = requested
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_stage = Control.new()
	_stage.size = DESIGN
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_table = _picture(RiftRouteConfig.texture("table"),Rect2(Vector2.ZERO,DESIGN))
	_wash = _picture(_lamp(),Rect2(153,24,1614,896))
	_wash.modulate.a = 0.0
	_back = RiftRouteConfig.texture("back_elite")
	_stock = RiftRouteConfig.texture(STOCK)
	_shadow = RiftRouteConfig.texture("shadow")
	_lead = RiftRouteCard.new()
	_lead.shadow_texture = _shadow
	_stage.add_child(_lead)
	_configure_photo(carry)
	_make_labels()
	_make_tools()
	_fill(state)
	_heading.modulate.a = 0.0
	_sockets.modulate.a = 0.0
	_chrome.modulate.a = 0.0
	if Global.mobile.enabled:
		Global.mobile.use_wide(self)
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	_fit()
	if state.data.get("trial_context","")=="after_boss" and ThemeLight.needs_shader_warmup():
		var warm_light := ThemeLight.new() # 预热留在签契桌入场，不占用下一段收纸动作帧。
		add_child(warm_light)
		warm_light.warm_shaders(_table.texture,_back)

## [param carry] 真正离场的发牌或战果照片。首帧用同一姿态。
func _configure_photo(carry: Dictionary) -> void:
	var artwork: Texture2D = carry.get("art") as Texture2D # 大厅的相片已由原跨场层持有。
	if artwork==null and carry.has("face"):
		artwork = RiftRouteConfig.texture(str(carry.face))
	_lead.back_texture = artwork if artwork!=null else _stock
	_lead.set_pose(carry.get("pose",{"x":960.0,"y":433.0,"w":300.0,"h":450.0,"rz":.13,"alpha":0.0}))

## [param launch] 正在保留的大厅木纹。与选关共用柔和的照明迁移参数。
func prepare_table_light(launch: Texture2D) -> void:
	if launch==null: return
	_lighting = ShaderMaterial.new()
	_lighting.shader = LIGHT
	_lighting.set_shader_parameter(&"before_light",launch)
	_table.material = _lighting

## 上一页仍可绘制时，从同一位置淡入现有木纹。
func cover_layout() -> void:
	_table.modulate.a = 0.0

## [param carry] 大厅交来的同一张照片，[param finished] 铺开后才恢复原工具和计时。
func enter(carry: Dictionary,finished: Callable) -> void:
	if not carry.is_empty(): _configure_photo(carry)
	_deal(finished)

## [param state] 已保存阶段。允许不重建同一个待选批次。
func matches(state: RiftRunState) -> bool:
	return accepts(state) and _state.data.run_id==state.data.run_id and _state.data.phase==state.data.phase \
		and _state.data.floor==state.data.floor and _state.data.room==state.data.room \
		and _state.data.get("trial_context","")==state.data.get("trial_context","") and _state.data.get("trial_offers",[])==state.data.get("trial_offers",[])

## [param state] 新存档，[param message] 原操作失败才显示的短状态。
func reconcile(state: RiftRunState,message: String) -> void:
	if not matches(state) or not preload("res://scripts/rift/ui/production/rift_view_revision.gd").accepts(_state,state): return
	_state = state
	_chrome.update_state(state)
	_pending = ""
	for tile: Tile in _tiles: # 保存重读后以实际签名为准。
		if tile.id in state.data.get("trial_picks",[]): tile.wax()
	if _selected>=0 and _tiles[_selected].id in state.data.get("trial_picks",[]):
		_tiles[_selected].highlight(false)
		_selected = -1
	_sockets.queue_redraw()
	_sync_input()
	_preview_note()
	if not message.is_empty(): _note.text = message

## [param state] 已保存候选，保持原冻结排序。
func _fill(state: RiftRunState) -> void:
	for tile: Tile in _tiles: # 相同批次的双签始终保留现有票根。
		_stage.remove_child(tile)
		tile.queue_free()
	_tiles.clear()
	_selected = -1
	_state = state
	_chrome.update_state(state)
	_heading.text = Global.localization.revision_text("ui.rift.ui.production.rift_trial_choice_desk._fill", "签下试炼")
	_confirm.text = Global.localization.revision_text("ui.rift.ui.production.rift_trial_choice_desk._fill", "签下   ›")
	for id: String in state.data.trial_offers: # 不在视觉层挑选、改写或打乱候选。
		var item: Dictionary = Readout.offered(state,id) # 与原冻结条件一起印在纸上。
		item["id"] = id
		var paper := Tile.new() # 只有实际存在的选项创建控件。
		_stage.add_child(paper)
		paper.setup(item,_stock,_shadow)
		paper.pressed.connect(_select.bind(_tiles.size()))
		if id in state.data.get("trial_picks",[]): paper.wax()
		paper.modulate.a = 0.0
		_tiles.append(paper)
	# 操作工具不被高处滑入的纸片遮挡，实物照片压住最初的牌堆。
	_stage.move_child(_lead,-1)
	_stage.move_child(_chrome,-1)
	_sockets.queue_redraw()
	_preview_note()
	_sync_input()

## [param index] 候选在同一桌上的位置。沿轻弧线摊开，五张纸不叠字。
func _rest(index: int) -> Vector2:
	var offset: float = index-float(_tiles.size()-1)*.5 # 每组仍用原候选顺序。
	return Vector2(960+307.0*offset,510+absf(offset)*13)-Tile.EXTENT*.5

## [param finished] 契纸落稳后，从上一个完整页面接过实际输入。
func _deal(finished: Callable) -> void:
	_moving = true
	_sync_input()
	_motion = _tween()
	if _table.modulate.a<1.0:
		_motion.tween_property(_table,"modulate:a",1.0,.29)
	_motion.tween_property(_wash,"modulate:a",1.0,.51)
	if _lighting!=null:
		_motion.tween_method(_table_light,0.0,1.0,.54)
	var beginning: Dictionary = _lead.get_pose() # 遮幕退去的第一帧仍是原来的战果相纸。
	_lead.show()
	_lead.front_texture = _stock
	_motion.tween_method(_turn_photo.bind(beginning),0.0,RiftRouteTrajectory.TURN_SECONDS,.55)
	_motion.tween_property(_lead,"modulate:a",0.0,.13).set_delay(.43)
	_motion.tween_property(_heading,"modulate:a",1.0,.29).set_delay(.33)
	_motion.tween_property(_sockets,"modulate:a",1.0,.27).set_delay(.37)
	_motion.tween_property(_chrome,"modulate:a",1.0,.27).set_delay(.39)
	for index: int in _tiles.size(): # 逐件滑出，静态时仅绘制当前选择。
		var tile: Tile = _tiles[index] # 与场内同一个真实命中区移动。
		var pause: float = .34+float(index)*.054 # 原件背面露出后，再从牌心分出后续契纸。
		tile.position = Vector2(PASS.x,PASS.y)-Tile.EXTENT*.5
		tile.scale = Vector2.ONE*.93
		tile.rotation = float(PASS.rz)
		_motion.tween_property(tile,"position",_rest(index),.39).set_delay(pause).set_trans(Tween.TRANS_QUART)
		_motion.tween_property(tile,"scale",Vector2.ONE,.34).set_delay(pause)
		_motion.tween_property(tile,"rotation",(index-float(_tiles.size()-1)*.5)*.043,.39).set_delay(pause)
		_motion.tween_property(tile,"modulate:a",1.0,.12).set_delay(pause)
	_motion.tween_callback(Foley.contact.bind(self,"transfer_rub",.38)).set_delay(.20)
	_motion.tween_callback(Foley.contact.bind(self,"page_settle",.30)).set_delay(.65)
	_motion.finished.connect(_land.bind(finished),CONNECT_ONE_SHOT)

## [param elapsed] 相纸真实翻转时间，[param origin] 上场的同一张原件。借现有透视让相纸翻出契纸材质。
func _turn_photo(elapsed: float,origin: Dictionary) -> void:
	_lead.set_pose(RiftRouteTrajectory.turn_pose(elapsed,origin,PASS))

## [param finished] 桌面停止后要交还的操作权。
func _land(finished: Callable) -> void:
	_lead.hide()
	_lead.back_texture = null
	_lead.front_texture = null
	_moving = false
	_pending = ""
	_sync_input()
	_tutorial_trial()
	if finished.is_valid(): finished.call()

## [param weight] 真正的窗光结束后释放材质引用。
func _table_light(weight: float) -> void:
	if _lighting==null: return
	_lighting.set_shader_parameter(&"light_travel",weight)
	if is_equal_approx(weight,1.0):
		_table.material = null
		_lighting = null

## [param index] 仅展开真正点选的待签项目。
func _select(index: int) -> void:
	if _moving or _menu or _tiles[index].disabled: return
	_selected = index
	for n: int in _tiles.size(): # 当前纸边颜色是选择是否生效的直接反馈。
		_tiles[n].highlight(n==index)
	_preview_note()
	_sync_input()

## 只在需要时展示条件或次要效果的名称。
func _preview_note() -> void:
	_confirm.visible = _selected>=0
	_note.text = ""
	if _selected<0: return
	var record: Dictionary = _tiles[_selected].record # 所有风险都来自原定义。
	var details := PackedStringArray() # 圈内首项已经有完整短名和数值。
	for index: int in range(1,record.metrics.size()): # 次要图标的精确名字不占据其余四张。
		var metric: Dictionary = record.metrics[index] # 字词与数值同时保留。
		details.append(str(metric.label)+" "+str(metric.value))
	if not str(record.note).is_empty(): details.append(str(record.note))
	_note.text = "  ·  ".join(details)

## 只有清楚地点下签署才发事务，不以悬停代替确认。
func _send() -> void:
	if _selected<0 or _moving or _menu or not _pending.is_empty(): return
	_pending = _tiles[_selected].id
	_sync_input()
	_request.call("trial",_pending,{})

## [param selected] 真实已存去向，[param id] 权威接纳的契纸，[param finished] 新阶段需要的实体牌姿。
func play_committed(selected: RiftRunState,id: String,finished: Callable) -> bool:
	if _selected<0 or id!=_pending or _tiles[_selected].id!=id: return false
	if str(selected.data.get("trial_context","")).is_empty():
		RiftTutorialCue.complete(self,"rift_trial_two" if str(_state.data.get("trial_context",""))=="after_boss" else "rift_trial")
	_moving = true
	_sync_input()
	var paper: Tile = _tiles[_selected] # 仅在保存成功后落章。
	var stamp: Control = paper.wax() # 同一张纸上的实物印记。
	stamp.modulate.a = 0.0
	stamp.scale = Vector2.ONE*1.57
	_motion = _tween()
	_motion.tween_property(stamp,"modulate:a",1.0,.16)
	_motion.tween_property(stamp,"scale",Vector2.ONE,.23).set_trans(Tween.TRANS_BACK)
	_motion.tween_callback(Foley.contact.bind(self,"stamp_impact",.55)).set_delay(.09)
	_motion.finished.connect(_after_stamp.bind(selected,paper,finished),CONNECT_ONE_SHOT)
	return true

## [param state] 已签阶段，[param paper] 刚印好的原纸，[param finished] 交给下一真实页面。
func _after_stamp(state: RiftRunState,paper: Tile,finished: Callable) -> void:
	if state.data.phase==RiftRunState.FLOOR:
		_state = state
		_chrome.update_state(state)
		paper.highlight(false)
		_selected = -1
		_sockets.queue_redraw()
		_preview_note()
		_land(finished.bind({},null))
		return
	_confirm.hide()
	_note.text = ""
	_motion = _tween()
	_motion.tween_property(_heading,"modulate:a",0.0,.22)
	_motion.tween_property(_sockets,"modulate:a",0.0,.24)
	_motion.tween_property(_chrome,"modulate:a",0.0,.22)
	_motion.tween_property(_wash,"modulate:a",0.0,.31)
	for tile: Tile in _tiles: # 未签的契纸回到同一叠下，中央保留盖过的那张。
		_motion.tween_property(tile,"position",Vector2(960,552)-Tile.EXTENT*.5,.32)
		_motion.tween_property(tile,"rotation",-.035,.30)
		if tile==paper:
			_stage.move_child(tile,_lead.get_index()-int(tile.get_index()<_lead.get_index()))
			_motion.tween_property(tile,"scale:x",.085,.17).set_delay(.17)
		else:
			_motion.tween_property(tile,"scale",Vector2.ONE*.47,.31)
			_motion.tween_property(tile,"modulate:a",0.0,.22)
	_motion.finished.connect(_turn_signed.bind(paper,finished),CONNECT_ONE_SHOT)

## [param paper] 签印完毕的契纸，[param finished] 原地翻成的纸牌交给正式下一桌。
func _turn_signed(paper: Tile,finished: Callable) -> void:
	paper.hide()
	_lead.show()
	_lead.back_texture = _back
	_lead.front_texture = null
	_lead.modulate.a = 1.0
	var edge: Dictionary = PASS.duplicate() # 翻到侧边时宽度连续，旧纸和新牌身份在此接手。
	edge.w = 23.0
	_lead.set_pose(edge)
	_motion = _tween()
	_motion.tween_method(_photo_to.bind(edge,PASS),0.0,1.0,.25).set_trans(Tween.TRANS_CUBIC)
	_motion.tween_callback(Foley.contact.bind(self,"page_settle",.33)).set_delay(.15)
	_motion.finished.connect(func(): finished.call(_lead.get_pose(),_back),CONNECT_ONE_SHOT)

## [param weight] 插值进度，[param origin] 上个实物姿态，[param target] 最终停靠。
func _photo_to(weight: float,origin: Dictionary,target: Dictionary) -> void:
	var pose: Dictionary = origin.duplicate() # 各字段同频，避免接纸时跳姿态。
	for field: String in ["x","y","z","w","h","rx","ry","rz","alpha"]: # 共用路线透视的全部字段。
		pose[field] = lerpf(float(origin.get(field,0.0)),float(target.get(field,0.0)),weight)
	_lead.set_pose(pose)

## 铺开文字和数值之后再恢复真实的鼠标、触摸及手柄按钮。
func _sync_input() -> void:
	var locked: bool = _moving or not _pending.is_empty() # 只有仓库反馈能释放提交等待。
	for tile: Tile in _tiles: # 已签名的选项独立保留禁用。
		var enabled: bool = not locked and not _menu and not tile.id in _state.data.get("trial_picks",[])
		tile.disabled = not enabled
		tile.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	_confirm.disabled = locked or _menu or _selected<0
	_chrome.set_locked(locked)

## [param opened] 原暂停面是否挡住桌面。
func _menu_changed(opened: bool) -> void:
	_menu = opened
	_sync_input()

## 只构建一组标题、音色槽、风险条件和单一确认。
func _make_labels() -> void:
	_heading = _label("",Vector2(460,104),Vector2(1000,95),63)
	_sockets = Control.new()
	_sockets.position = Vector2(960,234)
	_sockets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_sockets)
	_sockets.draw.connect(_draw_sockets)
	var scope: Label = _label(Global.localization.revision_text("ui.rift.ui.production.rift_trial_choice_desk._make_labels", "本局生效"),Vector2(871,261),Vector2(178,37),23) # 一处交代代价持续多久。
	scope.add_theme_color_override("font_color",Color("c9a786"))
	scope.reparent(_sockets)
	_note = _label("",Vector2(396,761),Vector2(1128,103),27)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm = Button.new()
	_confirm.position = Vector2(829,890)
	_confirm.size = Vector2(262,67)
	_confirm.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_confirm.add_theme_font_override("font",RiftRouteConfig.font())
	_confirm.add_theme_font_size_override("font_size",31)
	_confirm.add_theme_stylebox_override("normal",RiftUiStyle.style(Color("553229"),Color("c89964"),5))
	_confirm.add_theme_stylebox_override("hover",RiftUiStyle.style(Color("6c4031"),Color("efbc7e"),5))
	_confirm.add_theme_stylebox_override("pressed",RiftUiStyle.style(Color("392821"),Color("c18859"),5))
	_confirm.add_theme_stylebox_override("focus",RiftUiStyle.style(Color.TRANSPARENT,Color("e8c491"),5))
	_confirm.pressed.connect(_send)
	_stage.add_child(_confirm)

## 硬印槽通过颜色及填充展示待签、已签位置。
func _draw_sockets() -> void:
	var count: int = 2 if str(_state.data.get("trial_context",""))=="after_boss" else 1 # 首领战后的实际选择数。
	var signed_count: int = _state.data.get("trial_picks",[]).size() # 恢复存档也能重建这些槽位。
	_sockets.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.rift_trial_choice_desk._draw_sockets", "已签 %d / %d")%[signed_count,count]
	for i: int in count: # 不用重复的解释文本占据契纸区域。
		var at := Vector2((i-float(count-1)*.5)*43,0) # 每个槽位是带凹印的铜圈。
		_sockets.draw_circle(at,13,Color("8e4231") if i<signed_count else Color("251e1b"),true,-1,true)
		_sockets.draw_arc(at,13,0,TAU,25,Color("c09872"),1.0,true)
		if i<signed_count: _sockets.draw_circle(at,5,Color("e3ab78"),true,-1,true)

## 保留原存档离开、暂停、背包和签后读册入口。
func _make_tools() -> void:
	_chrome = RiftRouteChrome.new()
	_stage.add_child(_chrome)
	_chrome.setup(_state,_request,true)
	_chrome.overlay_changed.connect(_menu_changed)

## [param value] 动态文本，[param at] 起点，[param area] 热区以外的印刷尺寸，[param points] 字号。
func _label(value: String,at: Vector2,area: Vector2,points: int) -> Label:
	var label: Label = RiftRouteConfig.caption(_stage,value,at,area,points) # 风格沿用本桌衬线。
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color",INK)
	return label

## [param art] 已有桌面或柔光，[param area] 当前画幅里的位置和尺寸。
func _picture(art: Texture2D,area: Rect2) -> TextureRect:
	var picture := TextureRect.new() # 展开暗部不截断任何真实操作。
	picture.texture = art
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.position = area.position
	picture.size = area.size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(picture)
	return picture

## 一个低分辨率静态暖色光位，外缘融回原木纹。
func _lamp() -> GradientTexture2D:
	var colors := Gradient.new() # 墨红有暗心，无持续闪光。
	colors.offsets = PackedFloat32Array([0.0,.55,1.0])
	colors.colors = PackedColorArray([Color("751f2368"),Color("51231e49"),Color("180d0b00")])
	var light := GradientTexture2D.new() # 书面只混一张有限尺寸叠色。
	light.width = 128
	light.height = 80
	light.gradient = colors
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(.5,.48)
	light.fill_to = Vector2(1,.48)
	return light

## 整桌等比缩放，木纹、纸张和操作点不分离。
func _fit() -> void:
	if not is_instance_valid(_stage) or not _stage.is_inside_tree():
		return
	Phone.fit_photo(self, _stage, _table)

## 画面使用真实秒，和战斗倍速无关。
func _tween() -> Tween:
	return create_tween().set_parallel(true).set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _tutorial_trial() -> void:
	var after_boss: bool=str(_state.data.get("trial_context",""))=="after_boss"
	var key: String="rift_trial_two" if after_boss else "rift_trial"
	RiftTutorialCue.offer(self,key,"签两项敌军强化" if after_boss else "签一项敌军强化",_tiles,false,func(): return not _moving and not _menu and _pending.is_empty())
