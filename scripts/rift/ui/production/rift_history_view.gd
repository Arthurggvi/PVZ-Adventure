## 温室桌上的旅程档案。沿用原书册与拟音，只浏览本档案的分页摘要。
extends Control
class_name RiftHistoryView

## 页外入口固定身份，避免同一张桌上重复打开书册。
const OVERLAY := &"RiftJourneyJournal"
## 纸面、封皮和书脊仍由同一个实物绘制器持有。
const Book := preload("res://scripts/rift/ui/production/rift_trial_desk_pages.gd")
## 静态压印共享书册纸面，与分页和输入相互独立。
const Marks := preload("res://scripts/rift/ui/production/rift_history_ink.gd")
## 只在打开记录时准备资源，复用线程/分帧门面。
const Batch := preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 纸页触点沿用温室其它书册的拟音。
const Foley := preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 左页最多四张记录，不实例化历史物件或战场。
const PAGE_SIZE := 4
## 桌面上的账册落点以及与书脊共同缩放的比例。
const REST := (RiftRouteConfig.DESIGN-Book.EXTENT)*.5
## 独立于窗口分辨率的书册正读尺寸。
const OPEN_SCALE := 1.185
## 数字、日期和纸上辅助墨色。
const INK := Color("273629")
## 浅纸上的次级墨色仍需保留可读对比。
const MUTED := Color("505841")

## [param host] 当前桌面宿主，[param desk] 待锁定的原交互层，[param fetch] 只读分页，
## [param trigger] 书册动画和返回焦点的实际入口，[param chrome] 打开书册时退到暗处的导航印字。
static func show_on(host: Control,desk: Control,fetch: Callable,trigger: Control=null,chrome: Control=null) -> void:
	if host.has_node(NodePath(String(OVERLAY))) or not fetch.is_valid():
		return
	var journal := RiftHistoryView.new() # 当前页面独占书、资源批次与输入锁。
	journal.name = OVERLAY
	host.add_child(journal)
	journal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	journal._open(desk,fetch,trigger,chrome)

## 只在页面停留期间存在的历史查询。
var _fetch: Callable
## 原大厅或旧版游戏壳，关闭档案时仍是同一个实例。
var _desk: Control
## 鼠标和键盘操作交还的位置。
var _trigger: Control
## 保留真实的底景及相纸，只让原桌导航暂时退光。
var _chrome: Control
## 暂停原桌控制区前的鼠标递归状态。
var _desk_mouse = Control.MOUSE_BEHAVIOR_INHERITED
## 暂停原键盘焦点区前的递归状态。
var _desk_focus = Control.FOCUS_BEHAVIOR_INHERITED
## 位于热区下方的桌面局部压光。
var _shade: ColorRect
## 与温室和试炼共用 1920×1080 的设计坐标。
var _stage: Control
## 当前实物书册。
var _book: Book
## 本册共用的纸纹和墨印画材。
var _marks: Marks
## 左页的四个可复用票根，隐藏时也不接收键盘焦点。
var _entries: Array[Button] = []
## 与四个票根一起常驻的数字和图案；翻页时只换值。
var _slips: Array[Dictionary] = []
## 页内列表只在翻页时短移。
var _list: Control
## 右页的当前战绩或主动查看的统计。
var _leaf: Control
## 页签不移动，触摸和手柄都能翻页。
var _previous: Button
## 右翻页签。
var _next: Button
## 只有多页时呈现的页码。
var _pager: Label
## 左页无数据或本页读取失败时的单行状态。
var _notice: Label
## 统计切换钮及当前浏览模式。
var _overview: Button
## 返回的原生按钮。
var _close_button: Button
## 留存本页真实仓库返回值，不缓存历史构筑。
var _digest: Dictionary = {}
## 已确认页码，从零开始。
var _page := 0
## 当前可见条目，从零开始；没有选中项时为 -1。
var _picked := -1
## 开合进度，允许在打开过程中平滑反向。
var _fold := 0.0
## 打开后才允许换页。
var _readable := false
## 收册期间不再响应新的操作。
var _closing := false
## 整本书的开合和桌面压光。
var _motion: Tween
## 左页和右页的轻量翻纸节奏。
var _paper_motion: Tween
## 同时只请求这一册资源，收起时立即释放。
var _batch: Batch

## [param desk] 要保持可见的原桌面，[param fetch] 当前档案的分页接口，
## [param trigger] 实际入口，[param chrome] 随书册换光的文字和图标。
func _open(desk: Control,fetch: Callable,trigger: Control,chrome: Control) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_desk = desk
	_trigger = trigger if is_instance_valid(trigger) else get_viewport().gui_get_focus_owner()
	_chrome = chrome
	_fetch = fetch
	if is_instance_valid(_desk):
		_desk_mouse = _desk.mouse_behavior_recursive
		_desk_focus = _desk.focus_behavior_recursive
		_desk.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		_desk.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_shade = ColorRect.new()
	_shade.color = Color(.03,.035,.023,0)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage = Control.new()
	_stage.size = RiftRouteConfig.DESIGN
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	Global.mobile.bind_modal(self, _fit)
	resized.connect(_fit)
	_fit()
	_prepare()

## 异步读取阶段先保留原桌面，书册就绪后在原入口开始动作。
func _prepare() -> void:
	var paths: PackedStringArray = Book.paper_paths() # 当前书册与入口图标共用贴图。
	paths.append(RiftRouteConfig.ART+"icon_back.svg")
	paths.append(RiftRouteConfig.ART+"icon_journey.svg")
	paths.append(Foley.EVENT_ROOT+"page.ogg")
	paths.append(Foley.EVENT_ROOT+"transfer.ogg")
	_batch = Batch.new()
	if _batch.start(paths,2400)==OK:
		while _batch.poll()==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
			if _closing or not is_inside_tree(): return
	_book = Book.new()
	_book.hide()
	_stage.add_child(_book)
	_book.prepare_paper()
	_marks = Marks.new(load(Book.PAPER) as Texture2D) # 已由书册强持有，直接复用同一张纸。
	_book.pivot_offset = Book.EXTENT*.5
	await get_tree().process_frame
	if _closing or not is_inside_tree(): return
	_build_left()
	_build_tools()
	_render(_fetch.call(0,PAGE_SIZE))
	_appear()

## 按同一画幅比例缩放，不改实际大厅控件的位置。
func _fit() -> void:
	if Global.mobile.enabled:
		var area: Rect2 = Global.mobile.safe_rect(10) # 书本四周偏暗的底稿不参与交互，优先放大整本记录。
		var edge := Book.EXTENT + Vector2(110, 122) # 给书角阴影和翻页留出空隙。
		var zoom := minf(area.size.x/edge.x, area.size.y/edge.y) # 以实际书页纸幅限制两侧翻页触点。
		_stage.scale = Vector2.ONE*zoom
		_stage.position = area.get_center()-RiftRouteConfig.DESIGN*zoom*.5
		return
	var factor: float = minf(size.x/RiftRouteConfig.DESIGN.x,size.y/RiftRouteConfig.DESIGN.y) # 局部布局转为真实触摸区域。
	_stage.scale = Vector2.ONE*factor
	_stage.position = (size-RiftRouteConfig.DESIGN*factor)*.5

## 以原触点为书脊起点；兼容早期大厅从固定页脚打开。
func _spine_origin() -> Vector2:
	if is_instance_valid(_trigger) and _stage.scale.x>0:
		var at: Vector2 = _trigger.get_global_transform_with_canvas()*(_trigger.size*.5) # 保留鼠标和键盘使用的同一入口。
		return _stage.get_global_transform_with_canvas().affine_inverse()*at-Book.EXTENT*.5
	return Vector2(147,952)-Book.EXTENT*.5

## 封皮从记录入口沿桌面滑入再打开；第一帧保持整个大厅原样。
func _appear() -> void:
	_book.position = _spine_origin()
	_book.rotation = -.09
	_book.scale = Vector2.ONE*.10
	_book.modulate.a = 0
	_book.ink.modulate.a = 0
	_lock_book(true)
	_book.show()
	_motion = _tween()
	_motion.tween_property(_book,"position",REST,.54).set_trans(Tween.TRANS_CUBIC)
	_motion.tween_property(_book,"scale",Vector2.ONE*OPEN_SCALE,.54).set_trans(Tween.TRANS_CUBIC)
	_motion.tween_property(_book,"rotation",0.0,.49)
	_motion.tween_property(_book,"modulate:a",1.0,.18)
	_motion.tween_property(_shade,"color:a",.30,.50)
	if is_instance_valid(_chrome):
		_motion.tween_property(_chrome,"modulate:a",0.0,.24).set_delay(.06)
	_motion.tween_method(_turn,0.0,1.0,.37).set_delay(.17)
	_motion.tween_property(_book.ink,"modulate:a",1.0,.20).set_delay(.38)
	_motion.tween_callback(Foley.contact.bind(self,"transfer_rub",.22)).set_delay(.14)
	_motion.tween_callback(Foley.contact.bind(self,"page_settle",.37)).set_delay(.49)
	_motion.finished.connect(_ready_to_read,CONNECT_ONE_SHOT)

## 书页落稳后再开放原生热区。
func _ready_to_read() -> void:
	_readable = true
	_lock_book(false)
	if is_instance_valid(_chrome): _chrome.hide()
	if not Input.get_connected_joypads().is_empty():
		(_entries[0] if _picked>=0 else _close_button).grab_focus()
	_batch = null

## 从原来的翻开角度收回，鼠标与焦点在真实到位后归还。
func _close() -> void:
	if _closing:
		return
	_closing = true
	_readable = false
	if _batch!=null:
		_batch.abandon()
		_batch = null
	if _motion!=null and _motion.is_valid(): _motion.kill()
	if _paper_motion!=null and _paper_motion.is_valid(): _paper_motion.kill()
	if not is_instance_valid(_book) or not _book.visible:
		_finish_close()
		return
	_lock_book(true)
	_motion = _tween()
	_motion.tween_property(_book.ink,"modulate:a",0.0,.17)
	_motion.tween_method(_turn,_fold,0.0,.29)
	_motion.tween_property(_book,"position",_spine_origin(),.46).set_delay(.08)
	_motion.tween_property(_book,"scale",Vector2.ONE*.10,.46).set_delay(.08)
	_motion.tween_property(_book,"rotation",-.09,.46).set_delay(.08)
	_motion.tween_property(_book,"modulate:a",0.0,.17).set_delay(.36)
	_motion.tween_property(_shade,"color:a",0.0,.44).set_delay(.07)
	if is_instance_valid(_chrome):
		_chrome.show()
		_motion.tween_property(_chrome,"modulate:a",1.0,.31).set_delay(.19)
	_motion.tween_callback(Foley.contact.bind(self,"page_settle",.27)).set_delay(.06)
	_motion.finished.connect(_finish_close,CONNECT_ONE_SHOT)

## 原封套、按钮和焦点留在原桌，书册作为短生命周期覆盖层释放。
func _finish_close() -> void:
	if is_instance_valid(_chrome): _chrome.modulate.a = 1.0 # 大厅仍在初次淡入时打开，返回也要回到完整读数。
	if is_instance_valid(_desk):
		_desk.mouse_behavior_recursive = _desk_mouse
		_desk.focus_behavior_recursive = _desk_focus
	if is_instance_valid(_trigger) and _trigger.is_visible_in_tree():
		_trigger.grab_focus()
	queue_free()

## [param value] 材料表现唯一的翻开比例。
func _turn(value: float) -> void:
	_fold = value
	_book.turn(value)

## [param locked] 原生控件在纸页运动过程中也保持同一输入门槛。
func _lock_book(locked: bool) -> void:
	_book.ink.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if locked else Control.MOUSE_BEHAVIOR_INHERITED
	_book.ink.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if locked else Control.FOCUS_BEHAVIOR_INHERITED

## 开合和淡接均按真实秒运行，离开即释放。
func _tween() -> Tween:
	return create_tween().set_parallel(true).set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## 形成左页的一列票根，每行只显示日期、层数和分数。
func _build_left() -> void:
	var ink: Control = _book.ink # 整页跟随原纸面缩放。
	_label(ink,Global.localization.revision_text("ui.rift.ui.production.rift_history_view._build_left", "旅程记录"),Rect2(71,62,414,62),43,INK)
	var rule: Control = _mark_layer(ink,Vector2(71,137)) # 账册页眉的一道铜线。
	rule.draw.connect(_marks.index_rule.bind(rule))
	_list = Control.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ink.add_child(_list)
	for index: int in PAGE_SIZE: # 同四个热区用于所有页面。
		var button: Button = _button(_list,"",Rect2(67,157+index*104,432,86),_select.bind(index)) # 日期和分数作为只读子控件。
		var plate: Control = _mark_layer(button,Vector2.ZERO) # 原生按钮管触摸，票根只画实际纸形。
		plate.draw.connect(_draw_slip.bind(plate,index))
		var flat := StyleBoxEmpty.new() # 鼠标和键盘在同一块纸面上受光。
		for state: String in ["normal","hover","pressed","focus","disabled"]: # 背景由票根画层统一负责。
			button.add_theme_stylebox_override(state,flat)
		button.mouse_entered.connect(plate.queue_redraw)
		button.mouse_exited.connect(plate.queue_redraw)
		button.focus_entered.connect(plate.queue_redraw)
		button.focus_exited.connect(plate.queue_redraw)
		var emblem: RiftAssemblyGlyph = _glyph(button,"link",Rect2(13,27,31,31),MUTED) # 仅换印面的终止原因。
		var score: Label = _label(button,"",Rect2(261,10,150,62),39,INK) # 分数保持对齐。
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_slips.append({"plate":plate,"seal":emblem,"date":_label(button,"",Rect2(60,8,92,42),30,INK),
			"time":_label(button,"",Rect2(60,46,92,27),19,MUTED),"floor":_label(button,"",Rect2(167,14,100,58),27,MUTED),"score":score})
		_entries.append(button)
	_notice = _label(ink,"",Rect2(75,654,415,38),22,MUTED)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_previous = _button(ink,"‹",Rect2(151,594,68,60),_page_by.bind(-1))
	_previous.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.rift_history_view._build_left", "上一页")
	_previous.add_theme_stylebox_override("normal",_trim(Color("722e1810"),Color("a6773e49"),6))
	_pager = _label(ink,"",Rect2(218,594,128,60),26,INK)
	_pager.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next = _button(ink,"›",Rect2(346,594,68,60),_page_by.bind(1))
	_next.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.rift_history_view._build_left", "下一页")
	_next.add_theme_stylebox_override("normal",_trim(Color("722e1810"),Color("a6773e49"),6))

## 右页工具只保留统计与返回两枚小页签。
func _build_tools() -> void:
	var ink: Control = _book.ink # 同方向的页边按键。
	_leaf = Control.new()
	_leaf.position = Vector2(583,132)
	_leaf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ink.add_child(_leaf)
	_overview = _button(ink,"",Rect2(886,61,62,60),_toggle_overview)
	_pictogram(_overview,"journey",Rect2(14,14,34,33),MUTED)
	_overview.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.rift_history_view._build_tools", "统计")
	_overview.tooltip_text = Global.localization.revision_text("ui.rift.ui.production.rift_history_view._build_tools", "统计")
	_overview.toggle_mode = true
	_overview.add_theme_stylebox_override("normal",_trim(Color("d5b87931"),Color("99734466"),7))
	_close_button = _button(ink,"",Rect2(955,61,66,60),_close)
	_pictogram(_close_button,"back",Rect2(15,13,36,34),INK)
	_close_button.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.rift_history_view._build_tools", "返回")
	_close_button.tooltip_text = Global.localization.revision_text("ui.rift.ui.production.rift_history_view._build_tools", "返回")
	_close_button.add_theme_stylebox_override("normal",_trim(Color("d5b87931"),Color("99734466"),7))

## [param result] 仓库返回的冻结一页。首条真实记录自动展开。
func _render(result: Dictionary) -> void:
	_digest = result
	var rows: Array = result.get("rows",[]) # 结果为空仍然只展示真正存在的项目。
	_picked = 0 if not rows.is_empty() else -1
	_overview.set_pressed_no_signal(false)
	_overview.disabled = result.is_empty()
	_notice.text = ""
	for index: int in PAGE_SIZE: # 重用本页按钮，替换同样三列印字。
		var button: Button = _entries[index] # 原生焦点和点击继续由这一行提供。
		button.visible = index<rows.size()
		if not button.visible: continue
		var row: Dictionary = rows[index] # 当前快照完整保留供右页阅读。
		var stamp: String = _date(row) # 页内与详情遵循账本同一时区。
		var score: String = _number(int(row.score)) # 视觉焦点集中在成绩。
		var outcome: Dictionary = _outcome(str(row.result)) # 印样语义由已保存终止原因决定。
		var slip: Dictionary = _slips[index] # 本页的印字，不反复新建文本或控件。
		slip["palette"] = outcome
		slip.seal.kind = str(outcome.icon)
		slip.date.text = stamp.substr(5,5).replace("-",".")
		slip.time.text = stamp.substr(11,5)
		slip.floor.text = Global.localization.revision_text("ui.rift.ui.production.rift_history_view._render", "%d 层")%int(row.floor)
		slip.score.text = score
		button.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.rift_history_view._render", "%s，%d 层，%s 分")%( [stamp,int(row.floor),score] )
	_mark_selection()
	_render_leaf(false)
	_update_pager()

## [param delta] 翻页方向。边界以仓库记录总量为准。
func _page_by(delta: int) -> void:
	if not _readable or _closing or (_paper_motion!=null and _paper_motion.is_running()):
		return
	var destination: int = _page+delta # 先确认合法，不在边界请求仓库。
	if destination<0 or destination*PAGE_SIZE>=int(_digest.get("count",0)):
		return
	var result: Dictionary = _fetch.call(destination,PAGE_SIZE) # 仅读取下一页的四行摘要。
	if result.is_empty():
		_notice.text = Global.localization.revision_text("ui.rift.ui.production.rift_history_view._page_by", "本页暂不可读")
		return
	_lock_book(true)
	var flick := _tween() # 先轻移原页印字，翻过纸边后再交换真实内容。
	_paper_motion = flick
	flick.tween_property(_list,"modulate:a",0.0,.11)
	flick.tween_property(_list,"position:x",-13.0*delta,.11)
	flick.tween_property(_leaf,"modulate:a",0.0,.11)
	flick.chain().tween_callback(_land_page.bind(destination,result,delta))

## [param page] 已取得的页码，[param data] 冻结内容，[param direction] 翻入方向。
func _land_page(page: int,data: Dictionary,direction: int) -> void:
	_page = page
	_render(data)
	_list.position.x = 14.0*direction
	_paper_motion = _tween()
	_paper_motion.tween_property(_list,"position:x",0.0,.22)
	_paper_motion.tween_property(_list,"modulate:a",1.0,.20)
	_paper_motion.tween_property(_leaf,"modulate:a",1.0,.23)
	_paper_motion.finished.connect(_lock_book.bind(false),CONNECT_ONE_SHOT)
	Foley.contact(self,"page_settle",.36)

## 页码与翻页按钮只在真实存在两页时展示。
func _update_pager() -> void:
	var pages: int = maxi(1,ceili(float(_digest.get("count",0))/PAGE_SIZE)) # 空册不产生空白分页。
	_previous.visible = pages>1
	_next.visible = pages>1
	_pager.visible = pages>1
	_previous.disabled = _page<=0
	_next.disabled = _page>=pages-1
	_pager.text = "%d / %d"%[_page+1,pages]

## [param index] 本页票根索引。仅换右页，不挪动选择区域。
func _select(index: int) -> void:
	if not _readable or _closing or (_picked==index and not _overview.button_pressed): return
	_picked = index
	_overview.set_pressed_no_signal(false)
	_mark_selection()
	_render_leaf(true)

## 统计可按需翻出，再按一次回到刚才的战绩。
func _toggle_overview() -> void:
	_mark_selection()
	_render_leaf(true)

## 票根墨色跟随真实当前项。选中时用明亮字号对住深色纸面。
func _mark_selection() -> void:
	for index: int in _entries.size(): # 四枚纸签复用，不创建整表格背景。
		if not _entries[index].visible: continue
		var slip: Dictionary = _slips[index] # 同一符号由底纸抬出。
		var selected: bool = index==_picked and not _overview.button_pressed # 纸签与右页的一致选定状态。
		var primary: Color = Color("fff0c7") if selected else INK # 分数和日期的主要墨色。
		var fine: Color = Color("e5d7b5") if selected else MUTED # 层数与同日时刻。
		slip.date.add_theme_color_override("font_color",primary)
		slip.score.add_theme_color_override("font_color",primary)
		slip.floor.add_theme_color_override("font_color",fine)
		slip.time.add_theme_color_override("font_color",fine)
		slip.seal.tint = Color("ead3a7") if selected else slip.palette.ink
		slip.seal.queue_redraw()
		slip.plate.queue_redraw()

## [param plate] 当前票根的画布，[param index] 票根在可见页的顺序。
func _draw_slip(plate: Control,index: int) -> void:
	var entry: Button = _entries[index] # 让鼠标和键盘提供完全一致的纸面受光。
	var palette: Dictionary = _slips[index].get("palette",{}) # 空票根不会绘入当前页。
	if palette.is_empty(): return
	_marks.ticket(plate,palette,index==_picked and not _overview.button_pressed,entry.is_hovered() or entry.has_focus())

## [param animate] 浏览单条时只让新墨迹和纸页落位。
func _render_leaf(animate: bool) -> void:
	RiftUiStyle.clear(_leaf)
	if _overview.button_pressed:
		_render_overview()
	elif _picked>=0:
		_render_receipt(_digest.rows[_picked])
	else:
		_pictogram(_leaf,"journey",Rect2(173,128,74,74),Color("768162"))
		var text: String = "记录暂不可读" if _digest.is_empty() else "暂无记录" # 使用唯一的空态短句。
		_label(_leaf,text,Rect2(0,235,417,68),34,MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if animate:
		if _paper_motion!=null and _paper_motion.is_valid(): _paper_motion.kill()
		_leaf.modulate.a = .38
		_leaf.position.x = 591
		_paper_motion = _tween()
		_paper_motion.tween_property(_leaf,"position:x",583.0,.20)
		_paper_motion.tween_property(_leaf,"modulate:a",1.0,.19)
		Foley.contact(self,"page_settle",.23)

## [param row] 仓库当前记录。分数独占中心，需要对比的指标集中在下方。
func _render_receipt(row: Dictionary) -> void:
	var stamp: Dictionary = _outcome(str(row.result)) # 守关、生命和主动结束都有不同印色及可见短名。
	_label(_leaf,_date(row).replace("-","."),Rect2(3,3,411,42),25,MUTED)
	var seal: Control = _mark_layer(_leaf,Vector2(266,53)) # 印泥渗入同一张纸，边缘随原有印记旋转。
	seal.rotation = -.045
	seal.draw.connect(_marks.stamp.bind(seal,stamp.ink))
	_label(seal,str(stamp.title),Rect2(10,0,117,41),23,stamp.ink).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var imprint: Control = _mark_layer(_leaf,Vector2(0,91)) # 计分版与纸面融在一起，花纹避开正中的字。
	imprint.draw.connect(_marks.score_print.bind(imprint,stamp.ink))
	var score: String = _number(int(row.score)) # 用真正记录的原始成绩。
	var line: Label = _label(_leaf,score,Rect2(0,102,414,140),107,INK.lerp(stamp.ink,.18)) # 最大读数用较深油墨，与铜圈分开。
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_color_override("font_shadow_color",Color("fff0c5a0"))
	line.add_theme_constant_override("shadow_offset_y",1)
	var width: float = line.get_theme_font("font").get_string_size(score,HORIZONTAL_ALIGNMENT_LEFT,-1,107).x # 单位贴近实际末位，低分也保持连贯。
	_label(_leaf,Global.localization.revision_text("ui.rift.ui.production.rift_history_view._render_receipt", "分"),Rect2(minf(389,217+width*.5),172,36,42),24,MUTED)
	_label(_leaf,Global.localization.revision_text("ui.rift.ui.production.rift_history_view._render_receipt", "%d 层")%int(row.floor),Rect2(0,256,417,44),28,INK).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress(row)
	_metric("speed","耗时",RiftSettlementPanel.duration(int(row.elapsed_ms)),Vector2(7,357))
	_metric("defense","击败首领",str(int(row.bosses)),Vector2(227,357))
	_metric("capacity","构筑","%.1f"%(float(row.build_x2)*.5),Vector2(7,442))
	_metric("economy","奖励分",_number(int(row.effective)),Vector2(227,442))

## 汇总仍可查看真实累计与当日账本。默认右页显示单局。
func _render_overview() -> void:
	_label(_leaf,Global.localization.revision_text("ui.rift.ui.production.rift_history_view._render_overview", "累计"),Rect2(3,8,411,66),40,INK)
	_metric("control","对局",_number(int(_digest.total_runs)),Vector2(7,98))
	_metric("speed","耗时",RiftSettlementPanel.duration(int(_digest.total_ms)),Vector2(227,98))
	_label(_leaf,Global.localization.revision_text("ui.rift.ui.production.rift_history_view._render_overview", "今日"),Rect2(3,208,411,61),34,INK)
	_metric("control","已结算",str(int(_digest.daily_runs)),Vector2(7,290))
	_metric("capacity","原始分",_number(int(_digest.daily_raw)),Vector2(227,290))
	_metric("economy","下局奖励效率","%.1f%%"%(float(_digest.efficiency)*100.0),Vector2(7,389))
	_metric("economy","今日剩余金币",_number(maxi(0,int(_digest.daily_coin_cap)-int(_digest.daily_coins))),Vector2(227,389))

## [param row] 已到达的层与房。守关层沿用路线的第十一格。
func _progress(row: Dictionary) -> void:
	var track := Control.new() # 节点作为单个画布项绘制，只在查看该局时计算一次。
	track.position = Vector2(29,302)
	track.size = Vector2(356,42)
	track.mouse_filter = Control.MOUSE_FILTER_PASS
	track.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.rift_history_view._progress", "第%d层，第%d房")%[int(row.floor),int(row.room)]
	track.tooltip_text = track.accessibility_name
	var boss: bool = int(row.room)==11 or int(row.floor)%RiftCycleRules.FLOORS_PER_CYCLE==0 # 实际守关节点仅出现在对应层。
	track.draw.connect(_marks.route.bind(track,int(row.room),boss))
	_leaf.add_child(track)

## [param kind] 现有机制图标，[param title] 指标名，[param value] 权威数值，[param at] 纸张局部位置。
func _metric(kind: String,title: String,value: String,at: Vector2) -> void:
	var field := Control.new() # 一行两枚的轻量读数，不铺第二层大底。
	field.position = at
	field.size = Vector2(202,74)
	field.mouse_filter = Control.MOUSE_FILTER_PASS
	field.accessibility_name = "%s %s"%[title,value]
	field.tooltip_text = title
	_leaf.add_child(field)
	var dye: Color = _marks.metric_ink(kind) # 原来的图标按其语义压上不同墨色。
	field.draw.connect(_marks.metric_mark.bind(field,dye))
	_glyph(field,kind,Rect2(5,16,28,28),dye)
	_label(field,value,Rect2(52,0,161,47),30,INK)
	_label(field,title,Rect2(53,43,157,26),19,dye)

## [param row] 仓库UTC时间加上原账本分日时区。日期和时刻供左右两页共用。
func _date(row: Dictionary) -> String:
	return Time.get_datetime_string_from_unix_time(int(row.ended_at)+int(_digest.day_offset),true).substr(0,16)

## [param result] 旧档或本局落盘的终止原因，返回印样。
func _outcome(result: String) -> Dictionary:
	match result:
		"boss_defeat": return {"title":"首领战败","icon":"damage","ink":Color("704955"),"stock":Color("d6bdc2")}
		"no_lives": return {"title":"生命耗尽","icon":"heal","ink":Color("8c4b3d"),"stock":Color("e0c4ad")}
		_: return {"title":"主动结束","icon":"link","ink":Color("3f6451"),"stock":Color("c6cbaa")}

## [param parent] 同一张纸的宿主，[param at] 画层的本地位置。
func _mark_layer(parent: Control,at: Vector2) -> Control:
	var layer := Control.new() # 装饰画布不产生额外热区。
	layer.position = at
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(layer)
	return layer

## [param value] 实际整数，较大分数在窄纸签上也能迅速读出。
func _number(value: int) -> String:
	var shown: String = str(value) # 以窄逗号插入原数字之间。
	for mark: int in range(shown.length()-3,0,-3): # 从右边分组，不影响已有索引。
		shown = shown.insert(mark,",")
	return shown

## [param host] 纸张父节点，[param value] 短文案，[param bounds] 局部区域，[param px] 设计字号，[param ink] 墨色。
func _label(host: Control,value: String,bounds: Rect2,px: int,ink: Color) -> Label:
	var label := Label.new() # 继承同一册的中文衬线与笔画纹理。
	label.text = value
	label.position = bounds.position
	label.size = bounds.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",ink)
	host.add_child(label)
	return label

## [param host] 图案所在纸签，[param kind] 已有机制图名，[param bounds] 局部尺寸，[param ink] 纸上墨色。
func _glyph(host: Control,kind: String,bounds: Rect2,ink: Color) -> RiftAssemblyGlyph:
	var glyph: RiftAssemblyGlyph = RiftAssemblyGlyph.icon(host,kind,bounds.size.x) # 沿用原有的可辨识笔画。
	glyph.position = bounds.position
	glyph.size = bounds.size
	glyph.tint = ink
	return glyph

## [param host] 图案所在页签，[param key] 原路线纹样，[param bounds] 设计位置，[param ink] 纸上墨色。
func _pictogram(host: Control,key: String,bounds: Rect2,ink: Color) -> void:
	var art := TextureRect.new() # 图案不会吞掉页签点击。
	art.texture = RiftRouteConfig.icon(key)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.position = bounds.position
	art.size = bounds.size
	art.modulate = ink
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(art)

## [param host] 书页，[param title] 必要的符号，[param bounds] 实际设计命中区，[param action] 点击操作。
func _button(host: Control,title: String,bounds: Rect2,action: Callable) -> Button:
	var button := Button.new() # 保留真实原生焦点和手柄行为。
	button.text = title
	button.position = bounds.position
	button.size = bounds.size
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",39)
	button.add_theme_color_override("font_color",INK)
	button.add_theme_color_override("font_hover_color",INK)
	button.add_theme_color_override("font_pressed_color",INK)
	button.add_theme_color_override("font_disabled_color",Color("777b64"))
	button.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	button.add_theme_stylebox_override("disabled",StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover",_trim(Color("f0e5bd99"),Color("7f835e60"),5))
	button.add_theme_stylebox_override("pressed",_trim(Color("c4cdaa"),Color("687a57"),5))
	button.add_theme_stylebox_override("focus",_trim(Color.TRANSPARENT,Color("47663b"),5))
	button.pressed.connect(action)
	host.add_child(button)
	return button

## [param fill] 纸面色，[param border] 细金属或墨边，[param radius] 票根角弧。
func _trim(fill: Color,border: Color,radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new() # 全部使用同一套纸签倒角。
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	return style

## [param event] Escape 或手柄取消收册。翻页键只能作用于当前账册。
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]:
		get_viewport().set_input_as_handled()
		_page_by(1 if event.keycode==KEY_PAGEDOWN else -1)
