## 温室桌上的事件章节。只接收已提交的事件快照，把叙事、选择和回执留在同一纸页。
extends Control

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")

## 本地化仅用于展示，不改写原始身份及规则。
const EventText = preload("res://scripts/localization/rift_event_text.gd")
const ViewRevision = preload("res://scripts/rift/ui/production/rift_view_revision.gd")

## 故事的纸张、字体和实际可交互行。
const Folio := preload("res://scripts/rift/ui/production/event/rift_event_folio.gd")
## 所有可见物件与资源变化共用的投影和摆放方式。
const Tiles := preload("res://scripts/rift/ui/production/event/rift_event_tiles.gd")
const EventPicker := preload("res://scripts/rift/ui/production/event/rift_event_picker_v2.gd")
const EventBoard := preload("res://scripts/rift/ui/production/event/rift_event_visual_board.gd")
const EventChoices := preload("res://scripts/rift/ui/production/event/rift_event_visual_choices.gd")
const EventFacts := preload("res://scripts/rift/ui/production/event/rift_event_visual_facts.gd")
## 选中物、已到账的卡与书能放进同一桌角。
const Props := preload("res://scripts/rift/ui/production/event/rift_event_props.gd")
## 当前页纹理按平台在后台或按帧准备。
const ResourceBatch := preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 页边适应原有画布，左件保留和选关相同的长宽比。
const PLATE := {"x":385.0,"y":326.0,"z":0.0,"rx":0.0,"ry":PI,"rz":-.045,"w":345.0,"h":517.5}
## 一页最多展示的目标数；超出时只改写页内一块。
const PAGE_SIZE: int = 6

## 当前已存 Run 与经事件流净化的公开资料。
var _state: RiftRunState
## 本页正在读出的公开版本，写盘失败时保留。
var _public: Dictionary
## 原控制器命令入口，点击只发送身份。
var _request: Callable
## 等比的路线舞台、原件和它右边的纸页。
var _stage: Control
## 与路线共享木纹的桌面，转场时独立于事件纸页等比铺满。
var _table: TextureRect
## 选关滑过来的同一件插画卡。
var _plate: RiftRouteCard
## 原实体卡的舞台，仅当有实物时才建立三维视口。
var _props: Props
## 只随内容高度展开的纸张。
var _folio: Folio
## 标题固定在同一纸页，每次纸页换段只更新正文列。
var _title: Label
## 与标题分离的正文、物品和行动。
var _body: VBoxContainer
## 一次性出现的错误提示；成功时不会留下空白块。
var _notice: Label
## 左上保存返回和左下契约挂在原桌角。
var _tools: Array[Button] = []
## 共用悬停与长按信息浮签。
var _hover: RiftAssemblyHover
## 当前被按下的实体行与正常底色，用于失败时原地恢复。
var _selected: Button
## 保存失败时用于恢复选中行。
var _rest: StyleBox
## 叙事与随后排序出现的操作/物品。
var _lines: Array[Label] = []
## 正文之后才出现的操作或真实物品。
var _arrivals: Array[Control] = []
## 只绑定当前可见行的缩略图，按资源路径合并同种卡。
var _portraits: Dictionary = {}
## 翻页或闭合时取消，避免旧缩略图跳到下一页。
var _portrait_batch: ResourceBatch
## 局部转场与一段纸页阅读均绑定本场节点。
var _motion: Tween
## 可以由玩家读完全文操作完成的时间轴。
var _reading: Tween
## 阅读呈现完成后交还给控制器的回调。
var _ready_to_read: Callable
## 单次朗读完成通知；切换内容时先撤销旧信号。
var _reading_pending: bool=false
## 真实结果在读完正文后才摆进画面。
var _props_waiting: bool = false
## 写盘、换段或收纸期间同步关闭业务输入。
var _locked: bool = true
## 有前置目标的行为仅在本纸页暂存，不写盘。
var _action: String = ""
## 确认时沿用的原行为句。
var _action_line: String = ""
## 依次还要选择的实际字段及候选。
var _steps: Array[Dictionary] = []
## 确认后才交给控制器的身份。
var _args: Dictionary = {}
## 确认时呈现的已选物件名称。
var _chosen: Array[String] = []
## 从零起的当前目标步骤。
var _step: int = 0
## 键盘取消和触摸返回共享当前这一页的真实按钮。
var _back_button: Button
## 从零起的当前候选页。
var _page: int = 0

## [param state] 已保存事件，[param original] 从本帧选关交过来的实际牌，[param requested] 原控制器。
func setup(state: RiftRunState,original: RiftRouteCard,requested: Callable,restored: bool=false,message: String="") -> void:
	_state = state
	_public = EventText.view(state)
	_request = requested
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Theme.new()
	theme.default_font = RiftRouteConfig.font()
	_stage = Control.new()
	_stage.size = RiftRouteConfig.DESIGN
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_hover = RiftAssemblyHover.attach(self)
	_table = TextureRect.new() # 同一张温室桌，回到此房也不需要重走路线。
	_table.size = RiftRouteConfig.DESIGN
	_table.texture = RiftRouteConfig.texture("table")
	_table.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_table.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_table)
	_plate = original
	if _plate==null:
		_plate = RiftRouteCard.new()
		_plate.front_texture = RiftRouteConfig.texture("front_event")
		_plate.shadow_texture = RiftRouteConfig.texture("shadow")
		_plate.set_pose(PLATE)
	_stage.add_child(_plate)
	_props = Props.new()
	_props.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_folio = Folio.new()
	_stage.add_child(_folio)
	_folio.setup(Vector2(730,544))
	_title = Folio.words(_folio.content,str(_public.name),50 if _state.rules.events.revision>=2 else 58)
	_body = VBoxContainer.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_theme_constant_override("separation",10 if _state.rules.events.revision>=2 else 14)
	_folio.content.add_child(_body)
	_notice = Folio.words(_folio.content,"",22,Tiles.LOSS)
	_notice.hide()
	_stage.add_child(_props)
	_tool("back",Vector2(82,60),"保存并返回","exit")
	_tool("trial",Vector2(82,937),"试炼","contracts")
	if Global.mobile.enabled:
		Global.mobile.use_wide(self)
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	_fit()
	if restored:
		_restore_receipt(message)
		return
	_render_chapter(true,0)
	_notice.text=message
	_notice.visible=not message.is_empty()
	for part: Control in _arrivals: # 开纸时行动和物品仍在正文之后。
		part.modulate.a = 0.0
	_title.modulate.a = 0.0
	_folio.modulate.a = 0.0
	_folio.scale.x = .94
	_lock(true)
	_motion = _animation()
	if original!=null:
		_motion.tween_method(_slide.bind(_plate.get_pose(),PLATE),0.0,1.0,.49)
	_motion.tween_property(_folio,"scale:x",1.0,.33).set_delay(.10)
	_motion.tween_property(_folio,"modulate:a",1.0,.31).set_delay(.10)
	_motion.tween_property(_title,"modulate:a",1.0,.19).set_delay(.29)
	for tool: Button in _tools: # 边角随纸页出现。
		tool.modulate.a = 0.0
		_motion.tween_property(tool,"modulate:a",1.0,.24).set_delay(.22)
	_motion.chain().tween_callback(_read.bind(Callable()))

## 重新读取已经保存的纸页。没有领取操作、奖励音效或重复发牌。
func _restore_receipt(message: String) -> void:
	_plate.set_pose(PLATE)
	_reset_picker()
	_render_chapter(false,_public.get("effects",_public.get("receipt",[]).slice(1)).size())
	_folio.fit()
	_prepare_portraits()
	_notice.text=message
	_notice.visible=not message.is_empty()
	_lock(true)
	_props_waiting=_public.stage!="choice"
	_reading_pending=true
	_finish_reading()

## 房间身份只是复用条件；新修订必须另行投影。
func matches(state: RiftRunState) -> bool:
	return state!=null and _state!=null and RiftEventFlow.active(state) and state.data.run_id==_state.data.run_id \
		and state.data.content_id==_state.data.content_id and state.data.floor==_state.data.floor \
		and state.data.room==_state.data.room and state.data.selected==_state.data.selected \
		and state.data.event.id==_state.data.event.id

## 仅保留相同权威快照的正文及选择器；变化的快照交给宿主完整恢复。
func reconcile(state: RiftRunState,message: String) -> bool:
	if not matches(state) or not ViewRevision.same(_state,state): return false
	if not message.is_empty(): return reject(state,message)
	_state=state
	return true

## [param state] 已成功提交的分支或后续领取，[param finished] 原控制器的解锁回调。
func accept(state: RiftRunState,finished: Callable) -> bool:
	if not matches(state) or not ViewRevision.advances(_state,state): return false
	_stop_reading()
	_lock(true)
	RiftTutorialCue.complete(self,"rift_event")
	var first: bool = _public.stage=="choice" # 第一次翻到结局才重新读叙事。
	var shown: int = _public.get("effects",_public.get("receipt",[]).slice(1)).size() # 选择多份时只新进本次收到的那份。
	_state = state
	_public = EventText.view(state)
	_motion = _animation()
	_motion.tween_interval(.19)
	if first:
		_motion.chain().tween_property(_body,"modulate:a",0.0,.16)
	_motion.chain().tween_callback(_show_committed.bind(first,shown,finished))
	return true

## [param first] 进入结局或单次追加，[param shown] 已呈现件数，[param finished] 收尾回调。
func _show_committed(first: bool,shown: int,finished: Callable) -> void:
	_reset_picker()
	_render_chapter(first,shown)
	_body.modulate.a = 1.0
	_read(finished)

## [param state] 保存失败后读回的同一房间，[param message] 必要错误提示。保留原页与当前目标。
func reject(state: RiftRunState,message: String) -> bool:
	if not matches(state) or not ViewRevision.same(_state,state) or EventText.view(state)!=_public:
		return false
	_state = state
	if is_instance_valid(_selected) and _rest!=null:
		_selected.add_theme_stylebox_override("normal",_rest)
		_selected.scale = Vector2.ONE
	_selected = null
	_notice.text = message
	_notice.show()
	_lock(false)
	RiftUiFeedback.cue(self,"error")
	return true

## [param finished] 实际收纸后才开放下一站。
func depart(finished: Callable) -> void:
	_stop_reading()
	_lock(true)
	_props.present([])
	var tail: Dictionary = _plate.get_pose() # 收纸时原照片向桌子中轴滑回。
	tail.x = float(tail.x)+92.0
	tail.rz = -.028
	tail.alpha = 0.0
	_motion = _animation()
	_motion.tween_property(_folio,"modulate:a",0.0,.28)
	_motion.tween_property(_folio,"scale:x",.93,.32)
	_motion.tween_method(_slide.bind(_plate.get_pose(),tail),0.0,1.0,.34)
	for tool: Button in _tools: # 边角与纸页一同收起。
		_motion.tween_property(tool,"modulate:a",0.0,.20)
	_motion.chain().tween_callback(_finish_departure.bind(finished))
	RiftUiFeedback.cue(self,"page")

## [param finished] 纸页已收，等仍在桌上的最后一个实物真正滑出画面才移交路线。
func _finish_departure(finished: Callable) -> void:
	if _props.is_presenting():
		_props.settled.connect(finished,CONNECT_ONE_SHOT)
	else:
		finished.call()

## [param animate_story] 是否进入新叙事，[param shown] 前次已出现的回执数。
func _render_chapter(animate_story: bool,shown: int) -> void:
	_clear_body()
	if _public.stage=="choice":
		_story(str(_public.story),animate_story)
		var visual_clock: bool=_state.rules.events.revision>=2 and str(_state.data.event.id)=="clockdoor"
		if not str(_public.clue).is_empty() and not visual_clock:
			for clue: String in str(_public.clue).split("\n",false): # 谜题的必要线索按条排版。
				_paragraph(clue,27,animate_story,Folio.MUTED)
		if _state.rules.events.revision>=2:
			var choice: Dictionary=EventFacts.primary(_state)
			if not choice.is_empty():
				_arrivals.append(EventBoard.odds(_body,_state,choice,{},_queue_portrait,not str(_public.clue).is_empty()))
		if visual_clock:
			_clock_doors()
		for option: Dictionary in _public.choices: # 行为保持配置中的作者文案。
			if visual_clock and str(option.id)!="leave":
				continue
			var link: Button = Folio.link(_body,str(option.label).trim_suffix("。")) # 行尾作为轻读的选择句。
			link.pressed.connect(_choose.bind(option,link))
			link.disabled = not RiftEventFlow.available(_state,str(option.id),{}) if str(option.target).is_empty() else (RiftEventSelection.supports(str(option.target)) and not RiftEventSelection.has_target(_state,str(option.target)))
			if _state.rules.events.revision>=2 and str(option.id)!="leave":
				link.add_theme_font_size_override("font_size",Global.mobile.font_size(34,36,43))
				link.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color("465c44"),Color("a38b54"),6))
				link.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("566e51"),Color("a38b54"),6))
				link.add_theme_stylebox_override("pressed",RiftAssemblyTheme.flat(Color("384b37"),Color("a38b54"),6))
				for key: String in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
					link.add_theme_color_override(key,Color("fbf1db"))
			_arrivals.append(link)
		return
	_story(EventText.receipt_story(str(_state.data.event.id), str(_public.receipt[0])),animate_story)
	_outcomes(shown)
	if _public.stage=="result":
		var leave: Button = _trailing(Global.localization.revision_text("ui.rift.rift_event_chapter._render_chapter", "继续  →")) # 完整看完结果后由玩家主动翻回下一站。
		leave.pressed.connect(_submit.bind("continue",{},leave))
		_arrivals.append(leave)
	elif _public.pending.kind=="books":
		_books()
	elif _public.pending.kind=="compound":
		_arrivals.append(Folio.words(_body,Global.localization.revision_text("ui.rift.rift_event_chapter._render_chapter", "选取材料  %d / %d")%[_public.pending.picked.size(),int(_public.pending.count)],27,Folio.ACTION))
		_arrivals.append(EventChoices.compound_progress(_body,_state,_queue_portrait))
		_options(EventPicker.compound(_state),_compound_pick)
	elif _public.pending.kind=="socket_marks":
		var book: Dictionary=_public.pending.book
		_arrivals.append(Tiles.add(_body,Tiles.book(_state,book),_queue_portrait))
		_arrivals.append(Folio.words(_body,Global.localization.revision_text("ui.rift.rift_event_chapter._render_chapter", "选择空刻印槽  ·  剩余%d")%int(_public.pending.left),27,Folio.ACTION))
		_socket_marks()
	else:
		_stars()

## 三扇真实选择用可观察钟表的方向呈现；不读取谜题答案。
func _clock_doors() -> void:
	var row: HBoxContainer=EventBoard.band(_body)
	var clues: PackedStringArray=str(RiftEventFlow.view(_state).clue).split("\n",false)
	for option: Dictionary in _public.choices:
		if str(option.id)=="leave":
			continue
		var index: int=int(str(option.id).substr(4))
		var clue: String=clues[index]
		var button: Button=Folio.link(row,"")
		button.custom_minimum_size=Vector2(0,132)
		button.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color("efe2c2"),Color("aa936a"),7))
		button.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("e0e8cf"),EventBoard.POSITIVE,7))
		var column:=VBoxContainer.new()
		button.add_child(column)
		column.mouse_filter=Control.MOUSE_FILTER_IGNORE
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		EventBoard.center(column,EventText.clock_title(clue),27)
		var clock: RiftAssemblyGlyph=RiftAssemblyGlyph.icon(column,"speed",43)
		clock.tint=EventBoard.BRONZE
		clock.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		EventBoard.center(column,EventText.clock_observation(clue),22,Folio.MUTED)
		button.accessibility_name=clue
		button.disabled=not RiftEventFlow.available(_state,str(option.id),{})
		button.pressed.connect(_choose.bind(option,button))
		_arrivals.append(button)

## [param shown] 已看过的奖励个数。实际选中后只有新入账的物件出现动效。
func _outcomes(shown: int) -> void:
	var entries: Array = [] # 结果只读，旧档继续从原确认回执读取。
	if _public.has("effects"):
		var shown_bases: Dictionary={}
		for entry: Dictionary in _public.effects: # 只来自执行后的记录。
			if _state.rules.events.revision>=2 and entry.key=="event_mod" and entry.has("uid"):
				# 多次刻印期间只保留同一基座的最新图示，旧痕仍可在槽位上查看。
				if _public.stage=="followup" and _public.pending.kind=="socket_marks":
					continue
				if str(_state.data.event.id)=="nail":
					if shown_bases.has(str(entry.uid)):
						continue
					shown_bases[str(entry.uid)]=true
				var visual: Control=EventBoard.change_row(_body,_state,entry,_queue_portrait)
				if visual!=null:
					_arrivals.append(visual)
					continue
			if entry.key=="book" and int(entry.amount)>0 and str(entry.id).begins_with(RiftEventComposite.PREFIX) and _state.valid_book({"id":entry.id,"quality":entry.quality}):
				var visual: Control=EventChoices.compound_result(_body,_state,entry,_queue_portrait)
				if visual!=null:
					_arrivals.append(visual)
					continue
			if str(_state.data.event.id)=="pages" and entry.key=="book" and int(entry.amount)<0:
				continue
			entries.append(Tiles.outcome(_state,entry))
	else:
		for line: String in _public.receipt.slice(1): # 首行已作为结尾叙事。
			entries.append(Tiles.legacy(line))
	if entries.is_empty():
		return
	var grid: GridContainer = _grid(2) # 最多两列，实际只有一件时让它占整列。
	grid.columns = 1 if entries.size()==1 else 2
	for index: int in entries.size(): # 分开显示同名但实际独立的书。
		var tile: Button = Tiles.add(grid,entries[index],_queue_portrait) # 已获得的物品可点按固定查看。
		if index>=shown:
			_arrivals.append(tile)

## 已揭晓的真实书堆。选过的格子仍留原位。
func _books() -> void:
	var pending: Dictionary = _public.pending # 已确认的候选与真实剩余数量。
	var count: int = int(pending.take)-pending.picked.size() # 一次只确认一本。
	_arrivals.append(Folio.words(_body,Global.localization.revision_text("ui.rift.rift_event_chapter._books", "选 %d 本")%count,25,Folio.ACTION))
	var grid: GridContainer = _grid(2) # 物件可扫读，长按查看真实附魔。
	for index: int in pending.items.size(): # 书目序号是事务唯一选择依据。
		var tile: Button = Tiles.add(grid,Tiles.book(_state,pending.items[index]),_queue_portrait,index in pending.picked,_pick_book.bind(index)) # 保持领取前后的格位。
		tile.set_meta("book_index",index)
		_arrivals.append(tile)

## 后续升星仍直接选择正式基座；正文保留该次事件的结尾。
func _stars() -> void:
	var count: int = int(_public.pending.left) # 还可强化的真实次数。
	_arrivals.append(Folio.words(_body,Global.localization.revision_text("ui.rift.rift_event_chapter._stars", "选植物  ·  %d 次")%count,25,Folio.ACTION))
	_options(RiftTargetChoices.cards(_state,"star","",false),_pick_star,true)

func _compound_pick(source: Button,item: Dictionary) -> void:
	_submit("compound_pick",{"index":item.value},source)

func _pick_socket(source: Button,item: Dictionary) -> void:
	_submit("pick_socket",{"socket":item.value},source)

## [param source] 对应可见实物，[param index] 已揭晓的书目。
func _pick_book(source: Button,index: int) -> void:
	_submit("pick_book",{"index":index},source)

## [param source] 对应可见实物，[param item] 可强化基座。
func _pick_star(source: Button,item: Dictionary) -> void:
	_submit("pick_star",{"target":item.value},source,_preview_card.bind(str(item.value)))

## [param choice] 可公开动作，[param source] 对应的已选行。
func _choose(choice: Dictionary,source: Button) -> void:
	var kind: String = str(choice.target) # 仅分配目标选择器，不查询未确认的礼包。
	if kind.is_empty():
		_submit(str(choice.id),{},source)
		return
	if not _claim_action(source): return
	_reset_picker()
	_action = str(choice.id)
	_action_line = str(choice.label)
	_steps = _target_steps(kind)
	_turn_local(_render_picker)

## 一次目标选择的暂存状态只在确认、返回根页或新快照时整体重置。
func _reset_picker() -> void:
	if not _action.is_empty(): _page=0
	_action=""
	_action_line=""
	_steps.clear()
	_args.clear()
	_chosen.clear()
	_step=0

## [param kind] 权威要求的目标类型。整理步骤时不透露分支、价格和掉落。
func _target_steps(kind: String) -> Array[Dictionary]:
	if RiftEventSelection.supports(kind):
		var custom: Array[Dictionary]=[]
		for key: String in RiftEventSelection.FIELDS[kind]:
			custom.append({"key":key,"title":EventText.selection_title(key),"items":EventPicker.rows.bind(_args,_state,kind,key)})
		return custom
	if kind=="book":
		return [{"key":"book","title":Global.localization.revision_text("ui.rift.rift_event_chapter._target_steps", "选一本书"),"items":func() -> Array[Dictionary]: return RiftTargetChoices.books(_state)}]
	if kind=="trial":
		return [{"key":"trial","title":Global.localization.revision_text("ui.rift.rift_event_chapter._target_steps", "选一项试炼"),"items":_trials}]
	var steps: Array[Dictionary] = [{"key":"target","title":Global.localization.revision_text("ui.rift.rift_event_chapter._target_steps", "选一张卡"),"items":func() -> Array[Dictionary]: return RiftTargetChoices.cards(_state,kind,"",false)}] # 先选定真实物件。
	if kind=="affix":
		steps.append({"key":"affix","title":Global.localization.revision_text("ui.rift.rift_event_chapter._target_steps", "选一道刻痕"),"items":func() -> Array[Dictionary]: return RiftTargetChoices.affixes(_state,str(_args.target))})
	if kind=="strategy":
		steps.append({"key":"strategy","title":Global.localization.revision_text("ui.rift.rift_event_chapter._target_steps", "选发射方式"),"items":_strategies})
	return steps

## 在原纸页内完成前置选择和明确确认。
func _render_picker() -> void:
	_clear_body()
	var back: Button = Folio.link(_body,Global.localization.revision_text("ui.rift.rift_event_chapter._render_picker", "‹  返回"))
	_back_button=back
	back.pressed.connect(_back_picker.bind(back))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.autowrap_mode = TextServer.AUTOWRAP_OFF
	back.custom_minimum_size.y = 86 if Global.mobile.enabled else 46
	_arrivals.append(back)
	if _step==_steps.size():
		Folio.words(_body,_action_line,32)
		if _state.rules.events.revision>=2:
			_render_operands()
			var choice: Dictionary=_state.rules.events.choice_for(str(_state.data.event.id),_action)
			_arrivals.append(EventBoard.odds(_body,_state,choice,_args,_queue_portrait,true))
			if str(_state.data.event.id)=="gear":
				_arrivals.append(Folio.words(_body,Global.localization.revision_text("ui.rift.rift_event_chapter._render_picker", "物理槽和容量不变；额外次数加入取弹序列。"),24,Folio.MUTED))
		else:
			Folio.words(_body,"  ·  ".join(_chosen),27,Folio.MUTED)
		var confirm: Button = _trailing(Global.localization.revision_text("ui.rift.rift_event_chapter._render_picker", "确认  →")) # 带消耗的行为不会因为误点一个目标就生效。
		confirm.disabled = not RiftEventFlow.available(_state,_action,_args)
		if confirm.disabled:
			Folio.words(_body,Global.localization.revision_text("ui.rift.rift_event_chapter._render_picker", "当前不可选"),23,Folio.MUTED)
		confirm.pressed.connect(_submit.bind(_action,_args.duplicate(),confirm))
		_arrivals.append(confirm)
		return
	var step: Dictionary = _steps[_step] # 当前页的目标绑定本次动作与明确步骤，而不是调用时的当前索引。
	var select: Callable=_pick_target.bind(_action,_step)
	Folio.words(_body,str(step.title),32)
	if step.key=="slot" and _state.rules.events.revision>=2:
		for button: Button in EventChoices.slot_buttons(_body,_state,str(_args.target),step.items.call(),_queue_portrait,select):
			_arrivals.append(button)
	elif step.key=="stake" and _state.rules.events.revision>=2:
		for button: Button in EventChoices.stakes(_body,step.items.call(),select):
			_arrivals.append(button)
	else:
		_options(step.items.call(),select,step.key in ["target","donor"])

## 实物与确认纸面共用已选对象。不会提前展示随机结果。
func _preview_operands() -> void:
	var objects: Array[Dictionary]=[]
	for key: String in ["target","donor"]:
		var uid: String=str(_args.get(key,""))
		var card: Dictionary=_state.build.inventory.card(uid)
		if not card.is_empty():
			objects.append(RiftPhysicalDescriptor.from_record(_state,card,false,uid))
	_props.present(objects)

func _render_operands() -> void:
	var row: HBoxContainer=EventBoard.band(_body)
	for key: String in ["target","donor"]:
		var uid: String=str(_args.get(key,""))
		var card: Dictionary=_state.build.inventory.card(uid)
		if card.is_empty():
			continue
		var col: VBoxContainer=EventBoard.tile(row)
		EventBoard.picture(col,RiftUiArt.card_key(_state.build,card),Vector2(80,80),_queue_portrait)
		EventBoard.center(col,RiftCardText.display_name_for(_state.build,card),27)
		EventBoard.center(col,Global.localization.revision_text("ui.rift.rift_event_chapter._render_operands", "改造对象") if key=="target" else (Global.localization.revision_text("ui.rift.rift_event_chapter._render_operands", "材料 · 消耗") if str(_state.data.event.id) in ["ammo","scrap"] else Global.localization.revision_text("ui.rift.rift_event_chapter._render_operands", "第二对象")),22,Folio.MUTED)
	if _args.has("slot") and _args.has("target"):
		var uid: String=str(_args.target)
		var slot: int=int(_args.slot)
		var projection: Dictionary=preload("res://scripts/rift/battle/rift_slot_program.gd").project(RiftBattleLoadouts.new(_state.build),uid)
		_arrivals.append(EventBoard.socket_strip(_body,_state,uid,projection,_queue_portrait,slot,0))
	if _args.has("stake"):
		var value: Label=EventBoard.center(row,Global.localization.revision_text("ui.rift.rift_event_chapter._render_operands", "下注  ")+str(int(_args.stake)),44,EventBoard.BRONZE)
		value.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	elif _args.has("affix"):
		var book: Dictionary=_state.build.inventory.card(str(_args.target)).affixes[int(_args.affix)]
		var col: VBoxContainer=EventBoard.tile(row)
		EventBoard.picture(col,"book",Vector2(62,82),_queue_portrait)
		EventBoard.center(col,RiftCardText.display_book_name(_state,book),23)
	_arrivals.append(row)

## 按基座分页而非把物理槽拆成零散文字行。
func _socket_marks() -> void:
	var items: Array[Dictionary]=EventPicker.sockets(_state)
	var bases: Array[String]=[]
	for item: Dictionary in items:
		var uid: String=str(item.value).get_slice(":",0)
		if uid not in bases:
			bases.append(uid)
	if bases.is_empty():
		return
	_page=clampi(_page,0,bases.size()-1)
	for button: Button in EventChoices.slot_buttons(_body,_state,bases[_page],items,_queue_portrait,_pick_socket,true):
		_arrivals.append(button)
	if bases.size()>1:
		var pager:=HBoxContainer.new()
		_body.add_child(pager)
		pager.alignment=BoxContainer.ALIGNMENT_END
		_page_arrow(pager,-1,_page==0)
		Folio.words(pager,"%d / %d"%[_page+1,bases.size()],22,Folio.MUTED)
		_page_arrow(pager,1,_page==bases.size()-1)
		_arrivals.append(pager)

## [param items] 原库存目标，[param select] 点击回调，[param card_readout] 只给可见卡牌计算完整详情。
func _options(items: Array[Dictionary],select: Callable,card_readout: bool=false) -> void:
	if items.is_empty():
		Folio.words(_body,Global.localization.revision_text("ui.rift.rift_event_chapter._options", "这里没有可用的目标。"),25,Folio.MUTED)
		return
	var pages: int = ceili(float(items.size())/PAGE_SIZE) # 只装配当前页至多六个条目。
	_page = clampi(_page,0,pages-1)
	var grid: GridContainer = _grid(2) # 两列留足中文名和实物空间。
	var owners: Dictionary = RiftAssemblyModel.owner_map(_state.build) if card_readout else {} # 一页复用真实装配归属。
	for index: int in range(_page*PAGE_SIZE,mini(items.size(),(_page+1)*PAGE_SIZE)): # 原顺序保存目标身份。
		var item: Dictionary = items[index] # 使用原先共用的详情及图像。
		if card_readout:
			item["readout"] = RiftAssemblyModel.card(_state.build,str(item.value),owners)
		if _state.rules.events.revision>=2:
			item["visual_large"]=true
		var tile: Button = Tiles.add(grid,item,_queue_portrait,false,select.bind(item)) # 点按选择，长按仍可查看。
		tile.set_meta("target_value",item.value)
		_arrivals.append(tile)
	if pages>1:
		var pager := HBoxContainer.new() # 页码只有需要翻页时才出现。
		pager.alignment = BoxContainer.ALIGNMENT_END
		_body.add_child(pager)
		_page_arrow(pager,-1,_page==0)
		var number: Label = Folio.words(pager,"%d / %d"%[_page+1,pages],22,Folio.MUTED) # 当前真实页码。
		number.autowrap_mode = TextServer.AUTOWRAP_OFF
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_page_arrow(pager,1,_page==pages-1)
		_arrivals.append(pager)

## [param pager] 页脚区域，[param direction] 左右翻页方向，[param limit] 该方向是否已到边界。
func _page_arrow(pager: HBoxContainer,direction: int,limit: bool) -> void:
	var button: Button = Folio.link(pager,"‹" if direction<0 else "›")
	button.pressed.connect(_turn_page.bind(_page+direction,button))
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.custom_minimum_size = Vector2(60,54)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.disabled = limit
	button.accessibility_name = Global.localization.revision_text("ui.rift.rift_event_chapter._page_arrow", "上一页") if direction<0 else Global.localization.revision_text("ui.rift.rift_event_chapter._page_arrow", "下一页")

## [param source] 对应可见行，[param item] 当前选中的实际条目。
func _pick_target(source: Button,item: Dictionary,action: String,step: int) -> void:
	# 在读取字段和修改参数之前，验证当前步骤和按钮身份，并独占本次交互。
	if action!=_action or _action.is_empty() or step!=_step or step<0 or step>=_steps.size(): return
	if not is_instance_valid(source) or source.get_meta("target_value",null)!=item.value: return
	if not _claim_action(source): return
	var field: String = str(_steps[step].key)
	_args[field] = item.value
	if field in ["target","donor"]:
		if _state.rules.events.revision>=2:
			_preview_operands()
		else:
			_preview_card(str(item.value))
	elif field=="book":
		var book: Dictionary = _state.data.books[int(item.value)] # 确认前只陈列玩家自己的材料。
		_props.present([RiftPhysicalDescriptor.from_record(_state,book,true,"held-book")])
	_chosen.append(str(item.title))
	_step += 1
	_turn_local(_render_picker)

## 按钮与键盘取消共用当前页的返回按钮和同一接纳门。
func _back_picker(source: Button) -> void:
	if _action.is_empty() or source!=_back_button or not _claim_action(source): return
	if _step==0:
		_props.present([])
		_reset_picker()
		_turn_local(_render_chapter.bind(false,0))
		return
	_step -= 1
	var field: String = str(_steps[_step].key) # 退回选物时把该物放回去。
	_args.erase(field)
	if field in ["target","donor","book"]:
		if _state.rules.events.revision>=2:
			_preview_operands()
		else:
			_props.present([])
	_chosen.pop_back()
	_turn_local(_render_picker)

## 绑定创建按钮时的实际目的页；旧按钮不能对后来页面施加偏移。
func _turn_page(destination: int,source: Button) -> void:
	if destination<0 or absi(destination-_page)!=1 or not _claim_action(source): return
	_page=destination
	_turn_local(_render_picker if not _action.is_empty() else _render_chapter.bind(false,999),false)

## 适用的真实试炼历史，已暂停的条目不可再选。
func _trials() -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 这只是一组目标身份。
	for index: int in _state.data.trials.size(): # 保留原始试炼位置。
		if RiftEventContracts.suspended(_state,index):
			continue
		var trial: Dictionary = _state.data.trials[index] # 可选的已知契约。
		result.append(RiftTargetChoices.item(index,str(_state.rules.cycle.trial_definition(trial.id,int(trial.floor)).label),""))
	return result

## 现有发射模式的可见名称。
func _strategies() -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 策略合法性仍在提交确认时验证。
	for id: String in RiftFireStrategy.IDS: # 保留序列、随机与并发的原语义。
		result.append(RiftTargetChoices.item(id,EventText.strategy_name(id),""))
	return result

## [param id] 权威动作，[param args] 真实目标，[param button] 选中行。写盘完成前只压印选择。
func _submit(id: String,args: Dictionary,button: Button,preview: Callable=Callable()) -> void:
	if not _claim_action(button): return
	if preview.is_valid(): preview.call()
	_request.call("action",id,args)

## 所有纸页业务和本地步进共用当前节点、可见性与输入权限。
func _can_interact() -> bool:
	return not _locked and is_inside_tree() and is_visible_in_tree() and can_process() and mouse_behavior_recursive!=Control.MOUSE_BEHAVIOR_DISABLED and focus_behavior_recursive!=Control.FOCUS_BEHAVIOR_DISABLED

func _live_action(button: Button,scope: Control) -> bool:
	return _can_interact() and is_instance_valid(button) and not button.is_queued_for_deletion() and button.is_visible_in_tree() and not button.disabled and scope.is_ancestor_of(button)

## 先锁定，再产生印记、修改步骤、换页、预览或事务。
func _claim_action(source: Button) -> bool:
	if not _live_action(source,_body): return false
	_lock(true)
	_stamp(source)
	return true

## [param button] 当前可见选择。用淡墨压印，不生成提前成功的物件。
func _stamp(button: Button) -> void:
	_selected = button
	_rest = button.get_theme_stylebox("normal")
	button.add_theme_stylebox_override("normal",Folio._line(Color("#65794e22"),Color("70805b")))
	button.pivot_offset = button.size*.5
	var mark: Tween = button.create_tween().set_ignore_time_scale(true) # 短促的纸上压印回弹。
	mark.tween_property(button,"scale",Vector2(1.007,1.042),.09)
	mark.tween_property(button,"scale",Vector2.ONE,.13)
	RiftUiFeedback.cue(self,"tap")

## 只负责已接纳操作的时间轴，不再在修改本地状态后争夺输入权限。
func _turn_local(build: Callable,reset_page: bool=true) -> void:
	assert(_locked)
	if reset_page:
		_page = 0
	_motion = _animation()
	_motion.tween_property(_body,"modulate:a",0.0,.17)
	_motion.chain().tween_callback(_turn_in.bind(build))

## [param build] 已有的本地步进内容。沿原纸张翻到下一段。
func _turn_in(build: Callable) -> void:
	build.call()
	_body.modulate.a = 1.0
	RiftUiFeedback.cue(self,"page")
	_read(Callable())

## 清除旧内容时保留纸页和标题，浮签同步停止。
func _clear_body() -> void:
	_hover.dismiss()
	_cancel_portraits()
	_selected = null
	_rest = null
	_back_button=null
	_lines.clear()
	_arrivals.clear()
	RiftUiStyle.clear(_body)
	_notice.hide()
	_folio.scroll.scroll_vertical = 0

## [param key] 现有物品插画身份，[param target] 已摆好尺寸的缩略图位置。
func _queue_portrait(key: String,target: TextureRect) -> void:
	var path: String = RiftUiArt.uri(key) # 只接收正式美术门面登记的身份。
	if not path.is_empty() and ResourceLoader.exists(path,"Texture2D"):
		if not _portraits.has(path):
			_portraits[path] = []
		_portraits[path].append(target)

## 正文和纸页正常播放，解码完成的原图以短淡入交给仍然可见的格子。
func _prepare_portraits() -> void:
	if _portraits.is_empty():
		return
	var paths := PackedStringArray(_portraits.keys()) # 每种原图每页只读一次。
	var batch := ResourceBatch.new() # 不让六张卡图在打开选择页的同一帧解码。
	if batch.start(paths,1200)!=OK:
		return
	_portrait_batch = batch
	while batch.poll()==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		if _portrait_batch!=batch:
			return
	var fade: Tween # 插画位置从一开始就留好，不改变纸页尺寸。
	for path: String in paths: # 仅给本次仍在纸上的实际格子赋图。
		var texture: Texture2D = batch.get_resource(path) as Texture2D # 载入失败时仍可按真实卡名识别。
		if texture==null:
			continue
		if fade==null:
			fade = _animation()
		for target: TextureRect in _portraits[path]: # 多个副本共享一份纹理。
			target.texture = texture
			target.modulate.a = 0.0
			fade.tween_property(target,"modulate:a",1.0,.15)
	_portrait_batch = null

## 撤回未交付的缩略图，页内纹理由可见卡自己持有。
func _cancel_portraits() -> void:
	if _portrait_batch!=null:
		_portrait_batch.abandon()
		_portrait_batch = null
	_portraits.clear()

## 离开时不让后台结果回填已释放的纸页。
func _exit_tree() -> void:
	_stop_reading()
	_cancel_portraits()

## 先撤销旧阅读/进场时间轴及解锁回调，再切换正文。
func _stop_reading() -> void:
	if _reading!=null and _reading.is_valid(): _reading.kill()
	if _motion!=null and _motion.is_valid(): _motion.kill()
	_reading=null
	_motion=null
	_reading_pending=false
	_ready_to_read=Callable()
	_props_waiting=false
	if is_instance_valid(_props) and _props.settled.is_connected(_unlock_reading):
		_props.settled.disconnect(_unlock_reading)

## [param text] 公开叙事，[param animated] 是否依停顿逐段读出。
func _story(text: String,animated: bool) -> void:
	for sentence: String in Folio.sentences(text): # 少量短段落保持单一阅读列。
		_paragraph(sentence,29 if _state.rules.events.revision>=2 else 33,animated)

## [param text] 一段正文，[param px] 字号，[param animated] 是否入阅读队列，[param tone] 墨色。
func _paragraph(text: String,px: int,animated: bool,tone: Color=Folio.INK) -> void:
	var line: Label = Folio.words(_body,text,px,tone) # 全宽从开始就参与排版，阅读中不会挤动其它文字。
	if _state.rules.events.revision>=2:
		line.add_theme_constant_override("line_spacing",5)
	if animated:
		line.modulate.a = 0.0
		_lines.append(line)

## [param done] 分段呈现完成时的回调。玩家可点击纸面立即读全文。
func _read(done: Callable) -> void:
	_reading_pending=true
	_ready_to_read = done
	_folio.fit()
	_prepare_portraits()
	_reading = _animation()
	var delay: float = .06 # 标题先进入视线。
	for line: Label in _lines: # 每句从浅到深，至少隔开一个短停顿。
		_reading.tween_property(line,"modulate:a",1.0,.31).set_delay(delay)
		delay += clampf(.20+line.text.length()*.005,.31,.53)
	_props_waiting = _public.stage!="choice"
	if _props_waiting:
		_reading.tween_callback(_reveal_props).set_delay(delay)
	var cue: String = "page" if _public.get("effects",[]).is_empty() else "book" # 有真实回执时才有一次物件声。
	_reading.tween_callback(RiftUiFeedback.cue.bind(self,cue)).set_delay(delay)
	for part: Control in _arrivals: # 先读正文，再看选项和实际物件。
		part.modulate.a = 0.0
		_reading.tween_property(part,"modulate:a",1.0,.22).set_delay(delay)
		delay += .055
	_reading.chain().tween_callback(_finish_reading)

## 合上一次阅读时间轴后再打开实际按钮。
func _finish_reading() -> void:
	if not _reading_pending: return
	_reading_pending=false
	_reading = null
	_reveal_props()
	for line: Label in _lines: # 跳过时同样保持完整字面。
		line.modulate.a = 1.0
	for part: Control in _arrivals: # 不留下半透明的选项。
		part.modulate.a = 1.0
	if _props.is_presenting():
		_props.settled.connect(_unlock_reading,CONNECT_ONE_SHOT)
	else:
		_unlock_reading()

## 文字和真实物件都停稳后才交还本页的操作。
func _unlock_reading() -> void:
	if not is_inside_tree() or not _locked: return
	_lock(false)
	if str(_public.get("stage",""))=="choice":
		RiftTutorialCue.offer(self,"rift_event","选一项奇遇",[_folio],false,func(): return not _locked)
	if _ready_to_read.is_valid():
		var done: Callable = _ready_to_read # 只交还一次。
		_ready_to_read = Callable()
		done.call()

## [param uid] 已明确指向的真实库存卡。正面材质、星级和镶槽沿用起手印面。
func _preview_card(uid: String) -> void:
	var record: Dictionary = _state.build.inventory.card(uid) # 不通过显示名猜测植物或副本。
	if not record.is_empty():
		_props.present([RiftPhysicalDescriptor.from_record(_state,record,false,uid)])

## 将确认过的物件摆到照片前。耗掉的卡先从原位置滑回桌面，随后的结果再出现。
func _reveal_props() -> void:
	if not _props_waiting:
		return
	_props_waiting = false
	var objects: Array[Dictionary] = [] # 多张同名牌仍凭库存身份区分。
	var seen: Dictionary = {} # 同一张牌的升星或变换不复制成好几张。
	for entry: Dictionary in _public.get("effects",[]): # 只读成功后冻结的回执。
		if objects.size()>=Props.MAX_ON_DESK:
			break
		if (str(entry.key) in ["card","star","strategy"] and int(entry.amount)>0) or (entry.key=="event_mod" and entry.has("uid")):
			var uid: String = str(entry.uid) # 稳定副本可保留旧姿态。
			var record: Dictionary = _state.build.inventory.card(uid) # 已消耗的实物直接退出。
			if not record.is_empty() and not seen.has(uid):
				seen[uid] = true
				objects.append(RiftPhysicalDescriptor.from_record(_state,record,false,uid))
		elif entry.key=="book" and int(entry.amount)>0:
			var identity: String = "event-book-"+str(objects.size()) # 多本真实书按本章落桌顺序排列。
			objects.append(RiftPhysicalDescriptor.from_record(_state,entry,true,identity))
	if _public.stage=="followup" and _public.pending.kind=="compound":
		for index: int in _public.pending.picked:
			if objects.size()>=Props.MAX_ON_DESK:
				break
			objects.append(RiftPhysicalDescriptor.from_record(_state,_state.data.books[index],true,"held-book-"+str(index)))
	elif _public.stage=="followup" and _public.pending.kind=="socket_marks" and objects.size()<Props.MAX_ON_DESK:
		objects.append(RiftPhysicalDescriptor.from_record(_state,_public.pending.book,true,"held-mark"))
	_props.present(objects)

## [param event] 点击阅读区或接受键可以直接读完整段，仍需再点才能选择。
func _input(event: InputEvent) -> void:
	if _reading==null or not _reading.is_running():
		return
	var pointer: bool = event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed \
		or event is InputEventScreenTouch and event.pressed # 触摸和鼠标共用同一阅读区。
	if event.is_action_pressed("ui_accept") or (pointer and _folio.get_global_rect().has_point(event.position)):
		get_viewport().set_input_as_handled()
		_reading.kill()
		_finish_reading()

## [param event] 取消先退出临时选择，保留正文。
func _unhandled_input(event: InputEvent) -> void:
	if not _action.is_empty() and event.is_action_pressed("ui_cancel") and _live_action(_back_button,_body):
		get_viewport().set_input_as_handled()
		_back_picker(_back_button)

## [param locked] 只锁事件与桌角按钮，滚动和读完整段仍可使用。
func _lock(locked: bool) -> void:
	_locked = locked
	_body.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if locked else Control.MOUSE_BEHAVIOR_INHERITED
	_body.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if locked else Control.FOCUS_BEHAVIOR_INHERITED
	for tool: Button in _tools: # 工具在写盘、换段和收纸期间不穿透。
		tool.disabled = locked
	_hover.suspend(locked)

## [param columns] 实际显示列数，随内容而非视口高度伸展。
func _grid(columns: int) -> GridContainer:
	var grid := GridContainer.new() # 并排物件共享一条基线。
	grid.columns = columns
	grid.add_theme_constant_override("h_separation",17)
	grid.add_theme_constant_override("v_separation",6)
	_body.add_child(grid)
	return grid

## [param caption] 当前明确操作；靠右落在末行边缘。
func _trailing(caption: String) -> Button:
	var button: Button = Folio.link(_body,caption) # 与选择行使用同一墨迹和细底线。
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	return button

## [param key] 原路线图标，[param at] 原桌角像素，[param title] 按键说明，[param command] 正式动作。
func _tool(key: String,at: Vector2,title: String,command: String) -> void:
	var button := Button.new() # 静时只保留可操作的图标。
	button.position = at
	button.size = Vector2(68,68)
	button.icon = RiftRouteConfig.icon(key)
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width",39)
	if Global.mobile.enabled:
		button.position -= Vector2(20,20)
		button.size = Vector2(108,108)
		button.add_theme_constant_override("icon_max_width",68)
	button.tooltip_text = title
	button.accessibility_name = title
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for mode: String in ["normal","pressed","disabled"]: # 与原桌角一样保持无框。
		button.add_theme_stylebox_override(mode,StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("#d7c28c20"),Color("#d7c28c35"),5))
	button.add_theme_stylebox_override("focus",RiftAssemblyTheme.flat(Color.TRANSPARENT,Color("98a28e"),5))
	_stage.add_child(button)
	_tools.append(button)
	button.pressed.connect(_navigate_tool.bind(command,button))

## 桌角导航由外层控制器接管，不修改本页步骤；失效或禁用工具不发送命令。
func _navigate_tool(command: String,source: Button) -> void:
	if _tools.has(source) and _live_action(source,_stage):
		_request.call(command,"",{})

## [param t] 平滑进度，[param origin] 实物原姿态，[param finish] 桌上书签目标。
func _slide(t: float,origin: Dictionary,finish: Dictionary) -> void:
	var pose: Dictionary = origin.duplicate() # 保留实际纸厚与面朝向。
	for key: String in finish: # 同一牌面连续移动，不切换贴图。
		pose[key] = lerpf(float(origin.get(key,1.0)),float(finish[key]),t)
	_plate.set_pose(pose)

## 窗口改变时桌面、原件、热区与纸页一起等比缩放。
func _fit() -> void:
	if not is_instance_valid(_stage) or not _stage.is_inside_tree():
		return
	Phone.fit_photo(self, _stage, _table)

## UI 时间与战斗倍速独立，宿主释放时自动停止。
func _animation() -> Tween:
	return create_tween().set_parallel(true).set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
