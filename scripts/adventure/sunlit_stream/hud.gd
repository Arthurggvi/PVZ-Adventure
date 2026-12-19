## 浮光的战斗界面。所有材质、主题和描金只装在本场实例，原生卡片仍负责冷却、付费、快捷键和触摸。
extends Node

## 战斗与观景共用的本场镜头导演。
const Stream := preload("res://scripts/adventure/sunlit_stream/stream.gd")
## 玻璃底托的反射采自同一片树林。
const JADE := preload("res://shaders/adventure/sunlit_stream/lacquer.gdshader")
## 圆角卡面保留品种底色和太阳价签。
const PACKET := preload("res://shaders/adventure/sunlit_stream/packet.gdshader")
## 叶片、花萼与进度刻度。
const Enamel := preload("res://scripts/adventure/sunlit_stream/enamel.gd")
## 大波和最终波的水线预警。
const Warning := preload("res://scripts/adventure/sunlit_stream/warning.gd")
## 目录文字使用项目自有中文字体。
const FACE := preload("res://assets/fonts/方正少儿_GBK.ttf")
## 随天色入夜的玉色托盘，按本场的色温一起变化。
var plates: Array[ShaderMaterial] = []
## 本局到达的蓝调进度，供稍后才挂入的续战面板使用。
var dusk_amount := 0.
## 当前实例的预览和菜单按钮。
var battle: MainGameManager
## 当局树冠，持续随漂流更新。
var grove: Texture2D
## 在备战布局确定后再接入。
var slots: CardSlotBattle
## 只计已经入场的首通钱币。续战会保留上一阶段那些还没捡起的钱币。
var landed_coins := 0
## 旗帜波的永久配方与短时掉落分开，避免几波卷轴叠在同一个落点。
var recipes := 0

## 将 [param game] 原生布局与 [param reflection] 的实时倒影绑定。[param chart] 决定暂停页返回的真实目标。
func install(game: MainGameManager, reflection: Texture2D, chart: bool) -> void:
	battle = game
	grove = reflection
	var stream := game.get_node(^"SunlitStream") as Stream # 只在走过晨昏时更新底托颜色。
	stream.weather.tone_changed.connect(_blue)
	slots = game.card_manager.card_slot_battle
	if is_instance_valid(slots):
		_bank()
		slots.battle_cards_ready.connect(_cards)
		battle.card_manager.canvas_layer_card_slot_front.child_entered_tree.connect(_temporary)
	_tools()
	_profile()
	_meter()
	_pause(chart)
	_credit()
	if chart:
		battle.drop_item_manager.dim_coin.all_drop_coin_parent.child_entered_tree.connect(_rain_drop,CONNECT_DEFERRED)
	battle.canvas_layer_ui.child_entered_tree.connect(_at_fork)
	for word: TextureRect in [battle.ui_remind_word.approaching,battle.ui_remind_word.final_wave]: # 两种预警各有独立的缩放时机。
		var heading := Warning.new() # 不改变原来计时器与音效。
		battle.ui_remind_word.add_child(heading)
		heading.install(word,word==battle.ui_remind_word.final_wave,grove)

## 布置原生选卡器，不改动库存、拖拽、触摸、键盘或翻页。返回浅滩演员可更新的提示签。
func prepare_cards() -> Label:
	var tray := battle.card_manager.card_slot_norm.card_slot_candidate # 原有的 8 列或触控 6 列布局。
	var chinese := Global.localization.get_locale()=="zh_CN" # 装饰文案沿用当前语言。
	tray.material = _glass(5,tray.size)
	tray.label_page.label_settings = null
	tray.label_page.add_theme_font_size_override("font_size",Global.mobile.font_size(18,18,20))
	tray.get_node(^"ImitaterBG").visible = tray.card_imitater.visible
	_type(tray.label_page,Color("fff1b6"))
	for key: StringName in [&"CancalCardButton",&"LastPageButton",&"NextPageButton",&"TextureButton",&"ReCardButton"]: # 所有点击区域保持不变。
		var button := tray.get_node(NodePath(key)) as TextureButton # 只换底板和强调色。
		button.material = _glass(2,button.size)
		_shine(button,button.material)
		var label := button.get_node_or_null(^"Label") as Label # 原版确认文字在木纹贴图内，需要一份可读的文字。
		if label==null:
			label = Label.new()
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.add_child(label)
			label.text = "顺流出发" if chinese else "Set out"
			label.add_theme_font_size_override("font_size",20)
		elif not Global.mobile.enabled:
			if key==&"CancalCardButton":
				label.text = "清空已选" if chinese else "Clear"
			elif key==&"ReCardButton":
				label.text = "上次阵容" if chinese else "Last deck"
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_type(label,Color("ffe8a4") if key==&"TextureButton" else Color("f6f6d5"))
	if tray.all_show_page.size()<=1:
		tray.get_node(^"LastPageButton").hide()
		tray.get_node(^"NextPageButton").hide()
	var empty := _paper(-1) # 空槽和战斗卡槽共用纹饰。
	for page: GridContainer in tray.all_show_page: # 不额外创建候选页。
		for cell: Node in page.get_children(): # 仅给占位格替换外观。
			if cell is TextureRect:
				cell.material = empty
	for container: CardCandidateContainer in tray.get_all_candidates(): # 同一张卡入选和退回时沿用同一材质。
		_bind(container.card)
		container.card_bg.material = _paper(container.card.curr_card_gb)
		container.cost.add_theme_color_override("font_color",Color("fff6ce"))
	var guide := Control.new() # 与选卡匣同时滑入和退去的轻量说明。
	guide.name = "LandingNote"
	guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide.position = Vector2(497.,403.)
	guide.size = Vector2(387.,71.)
	tray.add_child(guide)
	_back(guide,2)
	var note := Label.new() # 只在轻触或指向水客时替换文字。
	note.position = Vector2(19.,5.)
	note.size = guide.size-Vector2(38.,10.)
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size",Global.mobile.font_size(16,17,18) if chinese else 14)
	_type(note)
	guide.add_child(note)
	return note

## 把确认后补入的临时睡莲也纳入同一副卡面；已绑定的实卡保持其资源和输入。
func ready_cards() -> void:
	_cards()

## 根据 [param key] 生成原控件使用的底托，用 [param extent] 固定像素宽度，返回专属材质。
func _glass(key: int, extent: Vector2) -> ShaderMaterial:
	var material := ShaderMaterial.new() # 只接入渲染，无共享资源写入。
	material.shader = JADE
	material.set_shader_parameter(&"branches",grove)
	material.set_shader_parameter(&"style",key)
	material.set_shader_parameter(&"evening",dusk_amount)
	plates.append(material)
	material.set_shader_parameter(&"size_px",extent)
	return material

## [param tint] 由实际天色驱动。曲目切换、沿溪观景和重开都沿用同一套亮度。
func _blue(tint: float) -> void:
	dusk_amount = tint
	for plate: ShaderMaterial in plates: # 不干预种子品种、明暗冷却和热区。
		plate.set_shader_parameter(&"evening",tint)

## 在 [param parent] 的其余子项后面加 [param key] 款玻璃底，按 [param box] 定位或跟随全尺寸，返回反光材质。
func _back(parent: Control, key: int, box: Rect2 = Rect2()) -> ShaderMaterial:
	var panel := ColorRect.new() # 透明边缘不截获输入。
	panel.name = "Glass"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := Node2D.new() # 容器只排版原有 Control。
	layer.name = "Setting"
	parent.add_child(layer)
	parent.move_child(layer,0)
	layer.add_child(panel)
	panel.position = box.position
	panel.size = box.size if box.has_area() else parent.size
	panel.material = _glass(key,panel.size)
	if not box.has_area():
		parent.resized.connect(_resize.bind(parent,panel))
	return panel.material as ShaderMaterial

## [param parent] 改变布局时，跟随 [param panel] 更新圆弧尺寸。
func _resize(parent: Control, panel: ColorRect) -> void:
	panel.size = parent.size
	(panel.material as ShaderMaterial).set_shader_parameter(&"size_px",panel.size)

## [param button] 的原生命中区域不变，只把 [param material] 的高光交给悬停控制。
func _shine(button: BaseButton, material: ShaderMaterial) -> void:
	button.mouse_entered.connect(material.set_shader_parameter.bind(&"light",1.))
	button.mouse_exited.connect(material.set_shader_parameter.bind(&"light",0.))

## [param label] 保留原有文字、翻译和字号。功能标签使用 [param tint]，倒影最亮时仍有暗描线。
func _type(label: Label, tint: Color = Color("fff7da")) -> void:
	label.add_theme_font_override("font",FACE)
	label.add_theme_color_override("font_color",tint)
	label.add_theme_color_override("font_shadow_color",Color("0c272c"))
	label.add_theme_color_override("font_outline_color",Color("102931"))
	label.add_theme_constant_override("outline_size",0)
	label.add_theme_constant_override("shadow_outline_size",0)
	label.add_theme_constant_override("shadow_offset_x",0)
	label.add_theme_constant_override("shadow_offset_y",1)

## [param tint] 是半透明的阴影或按键色。[param rim] 不透明时加入一圈细边。
func _flat(tint: Color, rim: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var plate := StyleBoxFlat.new() # 本地样式。
	plate.bg_color = tint
	plate.set_corner_radius_all(6)
	if rim.a>0.:
		plate.set_border_width_all(1)
		plate.border_color = rim
	return plate

## 沿用原面板的四向内边距，使阳光入账目标、实卡和铲子仍与指针一致。
func _bank() -> void:
	# 面板自己隐藏木质底纹，保留原生样式实例的动态右边距。第九张免槽的睡莲需要这块翻页空间。
	slots.self_modulate.a = .0
	_back(slots,0)
	Enamel.make(slots,Enamel.Kind.SUN)
	slots.curr_sun_value.add_theme_color_override("font_color",Color("ffefad"))
	var empty := _paper(-1) # 同一层的占位共用。
	for node: Node in slots.get_node(^"CardUiList").get_children(): # 只是空槽位，保留尺寸。
		if node is TextureRect:
			node.material = empty
	_cards()

## [param variety] 为原卡面类型，-1 用于槽位。返回当前卡独占的悬停光泽。
func _paper(variety: int) -> ShaderMaterial:
	var material := ShaderMaterial.new() # 临时卡与固定卡各自响应输入。
	material.shader = PACKET
	material.set_shader_parameter(&"variety",variety)
	return material

## 换卡后重新应用到新实例。原卡槽排除未选择的候选卡。
func _cards() -> void:
	for card: Card in slots.curr_cards: # 已确认卡组。
		_bind(card)
	for card: Card in battle.card_manager.curr_temp_cards: # 已在飞行的副本。
		_bind(card)

## 等待 [param child] 分配真实的牌面后再换装。
func _temporary(child: Node) -> void:
	if child is Card:
		_late_card.call_deferred(weakref(child))

## [param ref] 的飞牌可能在同一帧内被原生卡槽接回。
func _late_card(ref: WeakRef) -> void:
	_bind(ref.get_ref() as Card)

## 只使用 [param card] 实例自己的材质和主题；冷却方向与裁剪和实际点击按钮保持原状。
func _bind(card: Card) -> void:
	if not is_instance_valid(card) or not card.is_node_ready() or card.has_meta(&"stream_border"):
		return
	card.set_meta(&"stream_border",true)
	card.card_bg.material = _paper(card.curr_card_gb)
	_shine(card.get_node(^"Button"),card.card_bg.material)
	card.cost.add_theme_color_override("font_color",Color("fff6ce"))
	card.cost.add_theme_font_size_override("font_size",11)
	var mask := card.get_node(^"ProgressBar") as ProgressBar # 仍是原生 ProgressBar 驱动的实际比例。
	mask.add_theme_stylebox_override("background",_flat(Color(.026,.094,.112,.43)))
	mask.add_theme_stylebox_override("fill",_flat(Color(.003,.086,.145,.47)))

## 铲子、手套、工具快捷键和独立倍速状态。
func _tools() -> void:
	var shovel := battle.card_slot_root.ui_shovel # 原铲子的贴图区，内部的按钮和图案未换。
	shovel.material = _glass(1,shovel.size)
	_shine(shovel.get_node(^"Button"),shovel.material)
	var glove := battle.battle_glove_button # 未购买时仍由原生隐藏。
	_states(glove)
	for label: Label in [shovel.get_node(^"Label"),glove.get_node(^"ShortcutKey")]: # 按键文字沿用键位。
		label.add_theme_stylebox_override("normal",_flat(Color("112f38dc"),Color("c9cd91")))
		_type(label)
	var menu := battle.get_node(^"CanvasLayerUI/All_UI/MainGameMenuButton") as BaseButton # 唯一暂停入口。
	_button(menu)
	Enamel.make(menu,Enamel.Kind.PAUSE)
	var speed := battle.get_node(^"CanvasLayerUI/All_UI/BattleSpeedButton") as Button # 保留倍速切换时的高亮。
	_states(speed)
	speed.add_theme_font_override("font",FACE)
	for key: StringName in [&"font_color",&"font_hover_color",&"font_pressed_color",&"font_hover_pressed_color",&"font_focus_color"]: # 不改文字含义。
		speed.add_theme_color_override(key,Color("fff6cf"))

## [param target] 的选中状态由原生设置，主题区分启用、禁用与悬停。
func _states(target: Button) -> void:
	for state: StringName in [&"normal",&"hover",&"disabled",&"pressed",&"hover_pressed",&"focus"]: # 对应原生 GUI 状态。
		var selected := state in [&"pressed",&"hover_pressed"] # 倍速开启或拿起手套。
		var tint := Color("337f69ed") if selected else Color("113d3fe2") # 深色托底。
		if state==&"hover":
			tint = Color("225853ef")
		elif state==&"disabled":
			tint = Color("344949ca")
		var plate := _flat(tint,Color("fff1bb") if selected else Color("c0c998")) # 使状态变化也能靠明度辨认。
		plate.set_corner_radius_all(17)
		target.add_theme_stylebox_override(state,plate)

## [param button] 继续使用原生的按下效果和声音。
func _button(button: BaseButton) -> void:
	var panel := button.get_node(^"Panel") as Panel # 空出面板原有底图。
	panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	_shine(button,_back(panel,2))
	_type(button.get_node(^"Label"))

## 在原有头像和等级后加镜框，已穿戴的限定框继续完整显示。
func _profile() -> void:
	var profile := battle.battle_profile_hud as Control # 宿主决定是否显示档案。
	if not is_instance_valid(profile) or battle._battle_hud_skin!=null:
		return
	for child: Node in profile.get_children(): # 只变更本帧里默认的面板。
		if child is Panel:
			child.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
			_back(child,3)
			Enamel.make(child,Enamel.Kind.PORTRAIT)
	var username := profile.get_node_or_null(^"PlayerName") as Label # 保留玩家名字及原有技能热区。
	if username!=null:
		username.add_theme_stylebox_override("normal",_flat(Color("133336c2"),Color("c1cd8c")))
		_type(username)
		if not Global.save_service.is_current_profile_loaded():
			username.text = "旅人" if Global.localization.get_locale()=="zh_CN" else "Traveler"

## 不修改波次值、旗帜引用和原生追赶。宽度与原始进度从右到左的布局一一对应。
func _meter() -> void:
	var meter := battle.get_node_or_null(^"CanvasLayerUI/LevelInfo/WaveProgressRoot/FlagProgressBar") as FlagProgressBar # 部分战场没有常规波次。
	if meter==null:
		return
	for child: Node in meter.get_children(): # 只隐藏图案；原有数据节点仍逐帧追赶。
		if child is CanvasItem:
			child.modulate.a = 0.
	_back(meter,4,Rect2(-5.,0.,169.,28.))
	Enamel.make(meter,Enamel.Kind.JOURNEY)
	if is_instance_valid(meter.mobile_caption):
		var caption := meter.mobile_caption # 由原刷怪管理器写入「波次 n / N」，图形仅补充实际进度位置。
		var slot := caption.get_parent() as TextureRect # 复用已清空的手机铭牌。
		slot.modulate.a = 1.
		meter.move_child(slot,-1)
		caption.add_theme_stylebox_override("normal",_flat(Color("102f39ef"),Color("aabe98")))
		_type(caption,Color("fff1b6"))

## 复用原音量条与暂停因素。暂停时显示所处波次与当前曲名，根据 [param chart] 标明是回航海图还是回主菜单。
func _pause(chart: bool) -> void:
	var pause := battle.get_node(^"CanvasLayerUI/All_UI/BattlePauseMenu") as BattlePauseMenu # 仅替换暂停皮肤。
	var shade := pause.get_node_or_null(^"PauseShade") as ColorRect # 触屏保留已有适配及拦截，避免重复遮罩。
	if shade==null:
		shade = ColorRect.new()
		shade.name = "Shade"
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shade.position = -pause.position
		shade.size = Vector2(1066.,600.)
		pause.add_child(shade)
	shade.color = Color(.015,.074,.083,.34)
	pause.texture = null
	_back(pause,5)
	pause.move_child(shade,0)
	Enamel.make(pause,Enamel.Kind.CORNER)
	var where := _caption(pause,35. if Global.mobile.enabled else 74.,Global.mobile.font_size(19,19,21),Color("ecd69c")) # 阶段和波次使用原生编号。
	var now := _caption(pause,60. if Global.mobile.enabled else 103.,Global.mobile.font_size(18,17,19),Color("fffae7")) # 暂停时可查看曲名。
	pause.visibility_changed.connect(_chapter.bind(pause,where,now))
	_outings(pause)
	for child: Node in pause.get_node(^"Audio").get_children(): # 主题和静音值由原生设置决定。
		if child is Label:
			_type(child)
		elif child is HSlider:
			var track := _flat(Color("153637"),Color("b4b583")) # 音量槽。
			track.content_margin_bottom = 5.
			var bead := _thumb() # 音量条的珠玉把手。
			child.add_theme_icon_override("grabber",bead)
			child.add_theme_icon_override("grabber_highlight",bead)
			child.add_theme_stylebox_override("slider",track)
			child.add_theme_stylebox_override("grabber_area",_flat(Color("c0df9a")))
			child.add_theme_stylebox_override("grabber_area_highlight",_flat(Color("fff5bf")))
	for button: BaseButton in pause.get_node(^"Actions").get_children(): # 重新开始、返回的原生事务。
		_button(button)
	if not chart and battle.preview_return_scene=="res://scenes/main/01StartMenuCoastal.tscn":
		pause.get_node(^"Actions/ExitButton/Label").text = "返回主菜单" if Global.localization.get_locale()=="zh_CN" else "Main menu"
	var unpause := pause.get_node(^"Return") as TextureButton # 保留返回操作，控件热区对应新托盘大小。
	unpause.ignore_texture_size = true
	unpause.texture_click_mask = null
	unpause.texture_normal = null
	unpause.texture_pressed = null
	unpause.set_anchors_preset(Control.PRESET_TOP_LEFT)
	unpause.position = Vector2(65.,385.)
	unpause.size = Vector2(282.,64.)
	_shine(unpause,_back(unpause,2))
	var resume := unpause.get_node(^"Label") as Label # 放在完整的按钮范围内。
	resume.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resume.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	resume.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	resume.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resume.add_theme_font_size_override("font_size",Global.mobile.font_size(29,31,38))
	_type(resume,Color("fff1b6"))

## 创建 [param parent] 内名为 [param tag] 的按键。[param bounds] 为逻辑点击范围，[param title] 是对应语言的短文案。
## 返回复用玻璃底托的原生按钮，键盘操作由观景自己的快捷键处理。
func _option(parent: Node, tag: String, bounds: Rect2, title: String) -> TextureButton:
	var button := TextureButton.new() # 触摸热区完整保留，外沿的光晕也可以点击。
	button.name = tag
	button.position = bounds.position
	button.size = bounds.size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(button)
	_shine(button,_back(button,2))
	var label := _caption(button,.0,Global.mobile.font_size(17,18,20),Color("ffefba")) # 在片内居中，不拦截按钮输入。
	label.position = Vector2.ZERO
	label.size = bounds.size
	label.text = title
	return button

## 在 [param pause] 中接入原生暂停下的观赏模式，战斗时只保留暂停入口。
func _outings(pause: BattlePauseMenu) -> void:
	var stream := battle.get_node(^"SunlitStream") as Stream # 镜头与输入共用一个导演。
	var cn := Global.localization.get_locale()=="zh_CN" # 只读取玩家当前使用的语言。
	var area := Rect2(115.,89.,182.,47.) if Global.mobile.enabled else Rect2(128.,136.,156.,37.) # 给移动端更高的音乐滑杆留出整行位置。
	var entry := _option(pause,"Watch",area,"沿溪观景" if cn else "Watch stream") # 水面独立运行，保留暂停权。
	var guide := Control.new() # 两颗轻触按键，在手指松开一段时间后退到角落。
	guide.name = "Lookout"
	guide.size = Vector2(197.,44.)
	guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide.hide()
	stream.cinema.front.add_child(guide)
	var sky := _option(guide,"Sky",Rect2(0.,0.,105.,44.),"换天色" if cn else "Day / dusk") # 独立在昼与暮之间交替。
	var back := _option(guide,"Moor",Rect2(112.,0.,85.,44.),"返回" if cn else "Back") # 回原来的暂停页面。
	entry.pressed.connect(stream.visit.bind(pause,guide))
	sky.pressed.connect(_evening.bind(stream))
	back.pressed.connect(stream.moor)
	Global.mobile.layout_changed.connect(_position_guide.bind(guide))
	_position_guide(guide)

## 不让 [param guide] 覆盖刘海与屏幕圆角。
func _position_guide(guide: Control) -> void:
	var edge := Global.mobile.safe_rect(14.) # 实际逻辑坐标。
	guide.position = Vector2(edge.end.x-guide.size.x,edge.position.y)

## 仅在 [param stream] 的独立观景中允许改变时段，不改变战斗波数。
func _evening(stream: Stream) -> void:
	if stream.visiting and not stream.returning:
		stream.score.listen(not stream.score.evening)

## 在 [param pause] 上添加一行不参与拾取的文字，返回标签。位置 [param y] 和字号 [param height] 用逻辑像素，[param tint] 为文字颜色。
func _caption(pause: Control, y: float, height: int, tint: Color) -> Label:
	var line := Label.new() # 标题区与两侧叶片错开。
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.position = Vector2(18.,y)
	line.size = Vector2(376.,28.)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size",height)
	_type(line,tint)
	pause.add_child(line)
	return line

## [param pause] 打开时读取真实进度并写入 [param where] 与 [param now]，收起时停止刷新。
func _chapter(pause: Control, where: Label, now: Label) -> void:
	if not pause.visible or not is_instance_valid(battle.zombie_manager):
		return
	var chapter := AdventureSession.get_active_phase(battle.game_para) # 与实际音乐使用同一阶段。
	var dusk := chapter!=null and chapter.kind==StagePhaseDefinition.Kind.NIGHTMARE # 后半航程。
	var waves := battle.zombie_manager.zombie_wave_manager # 首波之前是 -1。
	var cn := Global.localization.get_locale()=="zh_CN" # 支持原有英文界面。
	var title := ("噩梦" if dusk else "普通") if cn else ("Nightmare" if dusk else "Normal") # 简短的阶段名。
	var n := clampi(waves.curr_wave+1,0,waves.max_wave) # 暂无敌人时仍保留已经走过的距离。
	where.text = "%s   ·   %02d / %02d" % [title,n,waves.max_wave]
	now.text = "L'Heure Bleue" if dusk else "Drifting Over a Summer Stream"

## 只识别本局续战控制器刚刚建立的确认窗 [param child]，其它菜单的对话框继续由原宿主处理。
func _at_fork(child: Node) -> void:
	if is_instance_valid(battle.adventure_continuation) and child==battle.adventure_continuation.dialog:
		child.ready.connect(_invitation.bind(child),CONNECT_ONE_SHOT)

## [param dialog] 仍然拥有原生确认、取消、快捷键、焦点和防连点。告知正式续战的钥匙费用，保留原生失败提示。
func _invitation(dialog: Control) -> void:
	if not AdventureSession.error_message.is_empty():
		return
	var panel: Control = dialog.get(&"_canvas") as Control # 在原来的安全区和模态开合层里调整局部排版。
	var accept: Button = dialog.get(&"_confirm_button") as Button # 保留原按钮连接。
	if panel==null or accept==null:
		return
	var cn := Global.localization.get_locale()=="zh_CN" # 两种语言排版宽度相同。
	var next := AdventureStageCatalog.find_phase(AdventureSession.active_stage,StagePhaseDefinition.Kind.NIGHTMARE) # 阶段配置决定实际波数。
	if next==null or next.wave_profile==null:
		return
	for node: Node in dialog.get_children(): # 仍由原有遮罩和开合动效负责交互。
		if node is ColorRect:
			node.color = Color(.009,.036,.09,.27)
	var center := panel.size*.5 # 不改变原有适配比例与窗口中心。
	var card := Rect2(center-Vector2(209.,102.),Vector2(418.,204.)) # 让水面保留在选择左右。
	for child: Node in panel.get_children(): # 只处理这一张双按钮、无标题的原生确认窗。
		if child is NinePatchRect:
			child.hide()
		elif child is Label:
			child.position = card.position+Vector2(8.,55.)
			child.size = Vector2(402.,32.)
			child.text = "天色渐晚，还要往下游漂吗？" if cn else "Shall we drift on into the evening?"
			child.add_theme_font_size_override("font_size",21 if cn else 18)
			_type(child)
		elif child is Button:
			var onward := child==accept # 焦点仍默认停在安全的结束按钮上。
			child.text = ("进入噩梦" if cn else "Nightmare") if onward else ("在此靠岸" if cn else "End voyage")
			child.position = card.position+Vector2(44. if onward else 219.,134.)
			child.size = Vector2(155.,45.)
			_water_button(child,onward)
		elif child is TextureButton:
			child.texture_normal = null
			child.texture_pressed = null
			child.texture_hover = null
			child.position = card.end-Vector2(50.,191.)
			child.size = Vector2(39.,39.)
			_shine(child,_back(child,2))
			var glyph := Node2D.new() # 叉号需绘制在玻璃底托上方。
			child.add_child(glyph)
			glyph.draw.connect(_close_cross.bind(glyph,child))
	var plate := Control.new() # 承接枝叶纹饰，不参与原按钮的拾取与键盘循环。
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.position = card.position
	plate.size = card.size
	panel.add_child(plate)
	panel.move_child(plate,0)
	_back(plate,5)
	Enamel.make(plate,Enamel.Kind.FORK)
	var line := _caption(plate,88.,15,Color("d1e9c0")) # 直接告知续战的代价与布局变化。
	line.size.x = card.size.x-36.
	var terms := "保留阵地  ·  消耗 1 把浮光噩梦钥匙  ·  %d 波" if cn else "Keep plants  ·  1 nightmare key  ·  %d waves" # 费用在正式确认前可见。
	if AdventureSession.is_stage_preview:
		terms = "保留当前阵地   ·   下游还有 %d 波" if cn else "Keep your plants   ·   %d waves ahead"
	line.text = terms % next.wave_profile.wave_count

## [param button] 保留确定或取消的原生状态，[param onward] 区分向下游的蓝色和靠岸的松石色。
func _water_button(button: Button, onward: bool) -> void:
	button.add_theme_constant_override("outline_size",0)
	button.add_theme_font_override("font",FACE)
	button.add_theme_font_size_override("font_size",19)
	var tint := Color("23476c") if onward else Color("205357") # 用颜色区分阶段。
	for state: String in ["normal","hover","pressed","disabled","focus"]: # 键盘焦点使用独立的亮边。
		var style := _flat(tint,Color("adc8a5")) # 按钮外沿。
		style.set_corner_radius_all(23)
		if state=="focus":
			style.bg_color = Color.TRANSPARENT
			style.border_color = Color("ffdc86")
			style.set_border_width_all(2)
		elif state=="hover":
			style.bg_color = tint.lightened(.137)
		elif state=="pressed":
			style.bg_color = tint.darkened(.26)
		button.add_theme_stylebox_override(state,style)

## 用 [param button] 的局部坐标在 [param glyph] 画两根细银线，保持原按钮的取消含义和可访问名称。
func _close_cross(glyph: Node2D, button: TextureButton) -> void:
	for side: float in [-1.,1.]: # 左、右斜线。
		var arm := Vector2(5.7,5.7*side) # 端点偏移。
		glyph.draw_line(button.size*.5-arm,button.size*.5+arm,Color("f4f1c3"),1.6,true)

## 滑块把手使用可缩放的蜜色玻璃径向渐变。
func _thumb() -> GradientTexture2D:
	var paint := Gradient.new() # 中心高光、暗面与外侧包边。
	paint.offsets = PackedFloat32Array([0.,.19,.57,.73,.80,.88,.966,1.])
	paint.colors = PackedColorArray([Color.WHITE,Color("fffed3"),Color("f0c168"),Color("9d6e29"),Color("fffabe"),Color("f9e999"),Color("174349"),Color("17434900")])
	var thumb := GradientTexture2D.new() # 原有音量条的拖动把手。
	thumb.width = 18
	thumb.height = 18
	thumb.fill = GradientTexture2D.FILL_RADIAL
	thumb.fill_from = Vector2(.5,.5)
	thumb.fill_to = Vector2(1.,.5)
	thumb.gradient = paint
	return thumb

## 拾取钱币时仍飞向原来的金币位置。
func _credit() -> void:
	var bank := battle.coin_bank_label # 只在实际收取时短暂显示。
	if not is_instance_valid(bank):
		return
	var panel := bank.get_node(^"TextureRect") as TextureRect # 原生吸附点的底托。
	panel.material = _glass(2,panel.size)
	panel.draw.connect(_coin.bind(panel,bank.marker_2d_coin_target.position))
	_type(bank.label_coin_value,Color("ffedac"))

## 绘制 [param plate] 的小铜币，中心是 [param center]。
func _coin(plate: TextureRect, center: Vector2) -> void:
	plate.draw_circle(center,9.,Color("c68228"),true,-1.,true)
	plate.draw_arc(center,9.,0.,TAU,30,Color("fff2ac"),1.77,true)
	plate.draw_rect(Rect2(center-Vector2(2.3,2.3),Vector2(4.6,4.6)),Color("764014"))

## [param child] 由原生掉落管理器生成。先完成原有的下落和回弹，再让持久奖励靠岸。
func _rain_drop(child: Node) -> void:
	if not is_instance_valid(child) or not child is BattlePickup or child.tween==null or child.is_get:
		return
	if child is Coin and not child.first_clear_claim_id.is_empty():
		child.tween.finished.connect(_eddy.bind(child),CONNECT_ONE_SHOT)
	elif child is MaterialPickup and child.exist_time==.0 and not child.settled_reward:
		child.tween.finished.connect(_scroll.bind(child),CONNECT_ONE_SHOT)

## [param item] 是未入账的旗帜波卷轴。沿左岸的空处停留，拾取、吸附与胜利结算仍听原来的回调。
func _scroll(item: MaterialPickup) -> void:
	if not is_instance_valid(item) or item.is_get or item.is_queued_for_deletion():
		return
	var goal := Vector2(46.+7.*sin(float(recipes)*1.8),223.+float(recipes)*49.) # 左上角预留给角色技能。
	recipes += 1
	_drift(item,goal,.764)

## 将 [param coin] 引向下缘和两岸。第一批留出五行种植区，继续到暮色时避开角色技能与奖杯。
func _eddy(coin: Coin) -> void:
	if not is_instance_valid(coin) or coin.is_get or coin.is_queued_for_deletion():
		return
	var i := landed_coins # 按落水先后定位置，不接管面额、奖励和存档。
	landed_coins += 1
	var end: Vector2 # 下方弧线和边缘散开的两簇钱币。
	if i<28:
		var x := 33.+float((i*9)%28)*28.6 # 交错靠岸，留出进度条。
		end = Vector2(x,566.+7.*sin(x*.009)+3.*sin(x*.038))
	else:
		var left := i%2==0 # 两岸各可盛放十七枚。
		var j := (i-28)>>1 # 各边由远及近。
		var rank := float(j%9) # 内外交错半拍。
		var inset := (32. if j<9 else 59.)+5.7*sin(rank*.93) # 靠近草叶时也留在可点击范围。
		end = Vector2(52.+inset if left else 1066.-inset,(241. if left else 124.)+rank*33.+(16. if j>=9 else .0))
	_drift(coin,end,.628)

## 让 [param pickup] 随波漂向逻辑坐标 [param destination]，缩至 [param ratio] 倍。点击会立即把位移权还给钱包。
func _drift(pickup: BattlePickup, destination: Vector2, ratio: float) -> void:
	var screen := get_viewport().get_visible_rect() # 位置由掉落层的画布变换投到可用屏幕。
	var from := pickup.get_global_transform_with_canvas().origin # 回弹后停下来的实际位置。
	var end := screen.position+screen.size*(destination/Vector2(1066.,600.)) # 换算到本帧画布。
	var middle := from.lerp(end,.58)+Vector2((end.x-from.x)*.21,37.) # 先顺流下摆再横向靠岸。
	var scale_from := pickup.scale # 不改投币时的原生尺寸。
	var drift := pickup.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true) # 首通入场在续战暂停期间。
	drift.tween_method(func(t: float) -> void:
		if pickup.is_get or pickup.is_queued_for_deletion():
			return
		var here := from.bezier_interpolate(from.lerp(middle,.73),middle,end,t) # 被点中后再不覆盖飞往钱包的坐标。
		pickup.global_position = pickup.get_canvas_transform().affine_inverse()*here
		pickup.scale = scale_from*lerpf(1.,ratio,smoothstep(.0,.81,t))
		pickup.modulate.a = 1.-.135*smoothstep(.56,1.,t)
	, .0,1.,1.37).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
