## 战斗界面使用原生票根、卡费、翻页和工具控件。只给本场实例装潢，切回选卡时解除缩放。
extends Node

## 正式剧票底纸，三栏分别为普通、紫卡、模仿者。
const PAPER := preload("res://assets/adventure/carnival/house/tickets.svg")
## 候场票夹与三种按键纸样。
const BINDER := preload("res://assets/adventure/carnival/house/casting.svg")
## 九宫格铜木票夹，保留原有 78 像素阳光槽。
const RACK := preload("res://assets/adventure/carnival/house/rack.svg")
## 铲子和手套工具箱。
const BOX := preload("res://assets/adventure/carnival/house/case.svg")
## 统一印刷字体，档案姓名继续用工程的全字符字体。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 战场宿主，不重新记录卡片数量和费用。
var _game: MainGameManager
## 缩放前的档案比例，保留装备皮肤。
var _profile_scale := Vector2.ZERO
## 当前是否在战斗中。
var _active := false
## 片头后短暂收起选角用的整排卡槽。只恢复自己收起的实例。
var _stowed := false
## 只在第一次开场安装的皮肤。
var _decorated := false
## 同一张场内卡在飞入和落座间只印一次。
var _stock := {}
## 一场对局只给真实控制排插入一次中央留白。
var _balconies: Node2D
## 本局卡槽独占的九宫格，原生翻页仍然更新它的边距。
var _panel: StyleBoxTexture

## [param game] 提供当前卡栏，程序化外观不额外生成任何交互。
func setup(game: MainGameManager) -> void:
	_game = game
	var counter := preload("res://scripts/adventure/carnival/box_office.gd").new() # 钱袋、进度和续场确认。
	add_child(counter)
	counter.setup(game)
	var announcement := preload("res://scripts/adventure/carnival/callboard.gd").new() # 在原生提示画布上安装三拍字牌和大波灯牌。
	announcement.hang(game.ui_remind_word)
	EventBus.subscribe("main_game_progress_update",_progress)
	_game.card_manager.canvas_layer_card_slot_front.child_entered_tree.connect(_temporary)

## 在演出把控制权交还给战斗的一帧收起选角横栏。原生卡槽可操作时再按实际列数分配左右票架。
func hold_rack() -> void:
	if not _active and _game.card_slot_root.visible:
		_stowed = true
		_game.card_slot_root.hide()
	if not _decorated:
		_decorated = true
		_decorate()

## [param state] 由本局的进度总线发布。已印好的票根用至结算，退出后与卡栏同寿命。
func _progress(state: MainGameManager.E_MainGameProgress) -> void:
	if Global.main_game != _game:
		return
	if _stowed and state != MainGameManager.E_MainGameProgress.PREPARE:
		_game.card_slot_root.show()
		_stowed = false
	var in_battle := state == MainGameManager.E_MainGameProgress.MAIN_GAME # 战斗才需给左上角档案和舞台开窗。
	if in_battle == _active:
		return
	_active = in_battle
	var profile: Control = _game.battle_profile_hud # 宽度由战斗类根据有无装备初始化。
	if not _active:
		return
	if not _decorated:
		_decorated = true
		_decorate()
	if is_instance_valid(profile) and not Global.mobile.enabled:
		if _profile_scale == Vector2.ZERO:
			_profile_scale = profile.scale
		profile.scale = _profile_scale * 0.69
	var slots := _game.card_manager.card_slot_battle # 保持原生的冷却、阳光和翻页。
	if not is_instance_valid(slots):
		return
	_print_rack(slots)
	if not is_instance_valid(_balconies):
		var splitter := preload("res://scripts/adventure/carnival/ticket_balconies.gd").new() # 主持台中线与拱廊之间不放卡片。
		splitter.mount(slots)
		_balconies = splitter
	for card: Card in slots.curr_cards: # 保留所有真实卡片的费用和层叠。
		_stamp(card)
	for card: Card in _game.card_manager.curr_temp_cards: # 临时卡也使用同一套票纸。
		_stamp(card)

## 原生档案在改窗口时会按全宽自行布局。等它完成后将档案和技能入口一起放回本关左包厢。
func _fit_box() -> void:
	if not _active or not is_instance_valid(_game):
		return
	if is_instance_valid(_game.battle_profile_hud) and _profile_scale!=Vector2.ZERO:
		_game.battle_profile_hud.scale = _profile_scale*0.69

## 复制 [param slots] 的原生九宫格。共享主题和其他场景不受本场印刷影响。
func _print_rack(slots: CardSlotBattle) -> void:
	var owned := slots.get_theme_stylebox(&"panel") as StyleBoxTexture # 边距由原生选择布局设置。
	if owned != null and owned!=_panel:
		_panel = owned.duplicate() as StyleBoxTexture
		_panel.texture = RACK
		slots.add_theme_stylebox_override(&"panel",_panel)
	slots.curr_sun_value.add_theme_color_override(&"font_color",Art.IVORY)
	slots.curr_sun_value.add_theme_font_override(&"font",Art.TYPE)
	slots.curr_sun_value.add_theme_font_size_override(&"font_size",Global.mobile.font_size(16, 17, 18))

## [param item] 可能是卡牌拖动的临时对象，待其准备完成再读组件。
func _temporary(item: Node) -> void:
	if _active and item is Card:
		_stamp.call_deferred(item)

## [param card] 只替换票纸和数字的配色，保留实际植物、遮罩和计时。
func _stamp(card: Card) -> void:
	if not is_instance_valid(card) or not card.is_node_ready():
		return
	var key := card.get_instance_id() # 仅存身份，不持有临时卡。
	if _stock.has(key):
		return
	_stock[key] = true
	card.tree_exiting.connect(func() -> void: _stock.erase(key),CONNECT_ONE_SHOT)
	var stamp := AtlasTexture.new() # 普通票纸为铜绿，紫卡和模仿者仍然可辨认。
	stamp.atlas = PAPER
	var lane := 0 # 票纸的横向编号。
	match card.curr_card_gb:
		CardBase.E_CardBg.CB02Purple: lane = 1
		CardBase.E_CardBg.CB03Gray: lane = 2
	stamp.region = Rect2(lane*100,0,100,140)
	card.card_bg.texture = stamp
	card.cost.add_theme_color_override(&"font_color",Art.IVORY)

## 原生候选页已按预算装配，所有卡面与留在原处的低亮预览同步换纸。
func casting() -> void:
	var slot := _game.card_manager.card_slot_norm # 候选页不会重排，模仿卡交还原页面处理。
	if not is_instance_valid(slot) or not slot.card_slot_candidate.is_content_ready():
		return
	var board := slot.card_slot_candidate # 票夹与实际候选板同一尺寸。
	board.texture = _paper(0,0,465,513)
	var addon := board.get_node(^"ImitaterBG") as TextureRect # 原生冒险不允许模仿者的右侧空托盘。
	if not board.card_imitater.visible:
		addon.hide()
	_print_rack(slot.card_slot_battle)
	for option: CardCandidateContainer in board.get_all_candidates(): # 选走时留下的占位底纸沿用同一编号。
		if is_instance_valid(option.card):
			_stamp(option.card)
			option.card_bg.texture = option.card.card_bg.texture
			option.cost.add_theme_color_override(&"font_color",Art.IVORY)
	for child: Node in board.get_children(): # 保留翻页、清除、重选和确认的原按键反馈。
		if child is TextureButton:
			_button(child)
	board.label_page.add_theme_color_override(&"font_color",Art.IVORY)
	if not _decorated:
		_decorated = true
		_decorate()

## [param x]、[param y] 为纸样坐标，[param w]、[param h] 为原始图样尺寸。
func _paper(x: int, y: int, w: int, h: int) -> AtlasTexture:
	var image := AtlasTexture.new() # 保留透明圆角。
	image.atlas = BINDER
	image.region = Rect2(x,y,w,h)
	image.filter_clip = true
	return image

## [param key] 的按下、悬停、禁用状态各自换纸；原按钮大小及回调不变。
func _button(key: TextureButton) -> void:
	var caption := key.get_node_or_null(^"Label") as Label # 旧式开演按键字在贴图上，其余有单独子标签。
	key.ignore_texture_size = true
	key.stretch_mode = TextureButton.STRETCH_SCALE
	if caption==null:
		key.texture_normal = _paper(472,2,156,42)
		key.texture_hover = _paper(472,50,156,42)
		key.texture_disabled = _paper(472,98,156,42)
		caption = Label.new()
		caption.text = "请 开 幕"
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key.add_child(caption)
		caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		caption.add_theme_font_override(&"font",Art.TYPE)
		caption.add_theme_font_size_override(&"font_size",21)
	else:
		var short := key.size.x<95 # 翻页与重选按钮宽度不同。
		key.texture_normal = _paper(472,212 if short else 148,70 if short else 111,29)
		key.texture_hover = _paper(472,244 if short else 180,70 if short else 111,29)
		key.texture_disabled = key.texture_normal
	key.texture_pressed = key.texture_hover
	caption.add_theme_color_override(&"font_color",Art.IVORY)
	caption.add_theme_color_override(&"font_outline_color",Art.INK)
	caption.add_theme_color_override(&"font_shadow_color",Art.INK)
	caption.add_theme_constant_override(&"outline_size",1)
	caption.add_theme_constant_override(&"shadow_outline_size",0)

## [param color] 为绒布底色，[param edge] 为旧铜边色，返回只在本场使用的控件样式。
func _cloth(color: Color, edge: Color = Color("bd854a")) -> StyleBoxFlat:
	var style := StyleBoxFlat.new() # 热区和内容边距不随按下变化。
	style.bg_color = color
	style.set_border_width_all(1)
	style.border_color = edge
	style.set_corner_radius_all(5)
	return style

## 给普通档案的 [param back] 印上左侧包厢扇面和金边票牌。原生头像和等级控件保持可用。
func _balcony(back: Panel) -> void:
	var center := Vector2(162,171) # 真实档案头像底边的中心。
	for i: int in 15: # 半圆扇面两色交替。
		var a := PI*(1+i/15.0) # 辐条起点。
		var b := PI*(1+(i+1)/15.0) # 辐条末端。
		var left := center+Vector2.from_angle(a)*147.0 # 两边圆弧等距。
		var right := center+Vector2.from_angle(b)*147.0 # 一片丝绒布面。
		back.draw_colored_polygon(PackedVector2Array([center,left,right]),Color("4c122b") if i%2 else Color("260f24"))
		back.draw_line(center,left,Color("cd763883"),2,true)
	for radius: int in [147,141,130]: # 装在包厢内的半圆铜框。
		back.draw_arc(center,radius,PI,TAU,58,Art.GOLD if radius!=141 else Art.INK,3.5,true)
	for i: int in [0,1,2,3,4,5,6,7,8]: # 沿弧顶嵌入暖色灯珠。
		back.draw_circle(center+Vector2.from_angle(PI*(1.05+0.1125*i))*136,4.0,Art.IVORY)
	for side: int in [-1,1]: # 铭牌两侧的收边菱花。
		var end := Vector2(200+165*side,202) # 与用户名两端对齐。
		back.draw_circle(end,23,Art.INK)
		back.draw_circle(end,20,Color("911336"))
		back.draw_circle(end,20,Art.GOLD,false,2.5,true)
		Art.gleam(back,end,13,Art.GOLD)

## [param panel] 是右包厢的菜单按钮底板，沿用原生按钮交互。
func _menu_trim(panel: Panel) -> void:
	var plate := Rect2(Vector2.ZERO,panel.size).grow(-3) # 票根内侧细金线。
	panel.draw_rect(plate,Color("dda766b5"),false,0.95)
	for x: float in [12.0,panel.size.x-12.0]: # 左右两根铜钉。
		Art.gleam(panel,Vector2(x,panel.size.y*0.5),5.5,Art.GOLD)

## 只更换普通头像框、面板和常驻按键的样式，不覆盖已有装备外观。
func _decorate() -> void:
	if not Global.mobile.enabled:
		get_viewport().size_changed.connect(_fit_box,CONNECT_DEFERRED)
	var portrait: Control = _game.battle_profile_hud # 美术套装继续按游戏档案读取。
	if is_instance_valid(portrait) and _game._battle_hud_skin == null:
		for child: Node in portrait.get_children(): # 框架和姓名均在官方控件上。
			if child is Panel:
				child.add_theme_stylebox_override(&"panel",StyleBoxEmpty.new())
				child.draw.connect(_balcony.bind(child))
				child.queue_redraw()
			elif child is Label:
				if not Global.save_service.is_current_profile_loaded():
					child.text = "特邀嘉宾"
				var plate := _cloth(Color("471528"),Art.GOLD) # 姓名沿用完整中文字库。
				plate.set_border_width_all(3)
				plate.set_corner_radius_all(9)
				child.add_theme_stylebox_override(&"normal",plate)
				child.add_theme_color_override(&"font_color",Art.IVORY)
				child.add_theme_constant_override(&"outline_size",0)
				child.add_theme_color_override(&"font_shadow_color",Art.INK)
				child.add_theme_color_override(&"font_outline_color",Art.INK)
				child.add_theme_font_override(&"font",preload("res://assets/fonts/方正少儿_GBK.ttf"))
				child.add_theme_font_size_override(&"font_size",28)
	var menu := _game.get_node(^"CanvasLayerUI/All_UI/MainGameMenuButton") # 保留原版弹窗和点击。
	var back := menu.get_node(^"Panel") as Panel # 保留鼠标触发和键盘焦点。
	back.add_theme_stylebox_override(&"panel",_cloth(Color("58132cee")))
	back.draw.connect(_menu_trim.bind(back))
	back.queue_redraw()
	var title := menu.get_node(^"Label") as Label # 菜单标签另用宋体。
	title.add_theme_color_override(&"font_color",Art.IVORY)
	title.add_theme_color_override(&"font_outline_color",Art.INK)
	title.add_theme_color_override(&"font_shadow_color",Art.INK)
	title.add_theme_constant_override(&"outline_size",1)
	title.add_theme_constant_override(&"shadow_outline_size",0)
	title.add_theme_font_override(&"font",Art.TYPE)
	title.add_theme_font_size_override(&"font_size",Global.mobile.font_size(17, 21, 25))
	var speed := _game.get_node(^"CanvasLayerUI/All_UI/BattleSpeedButton") as Button # 倍速的按下、悬停均有颜色反馈。
	var glove := _game.battle_glove_button # 工具槽和手套冷却条分开。
	for state: StringName in [&"normal",&"hover",&"pressed",&"hover_pressed",&"disabled",&"focus"]: # 原生按键状态。
		var lit := state in [&"hover",&"pressed",&"hover_pressed"] # 高亮色。
		speed.add_theme_stylebox_override(state,_cloth(Color("981537") if lit else Color("241221")))
		var box := StyleBoxTexture.new() # 不共享按钮的按压反馈。
		box.texture = BOX
		box.modulate_color = Color(1.4,1.24,1.21) if lit else Color.WHITE
		glove.add_theme_stylebox_override(state,box)
	speed.add_theme_color_override(&"font_color",Art.GOLD)
	_game.card_slot_root.ui_shovel.texture = BOX
	for hotkey: Label in [_game.card_slot_root.ui_shovel.get_node(^"Label"),glove.get_node(^"ShortcutKey")]: # 动态键位提示仍由原生键位服务写入。
		hotkey.add_theme_stylebox_override(&"normal",_cloth(Art.INK))
		hotkey.add_theme_color_override(&"font_color",Art.GOLD)
