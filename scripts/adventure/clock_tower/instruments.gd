## 钟楼的珐琅仪表。只换本局原生控件的图集切片，选卡、冷却、实付和热区仍由原控件处理。
extends Node

## 独立候选页外框。
const Locker := preload("res://scripts/adventure/clock_tower/locker.gd")
## 由刻度尺、三种卡框和工具座组成的小图集。
const ATLAS := preload("res://assets/adventure/clock_tower/instruments.svg")
## 菜单沿用原生中文字体。
const LETTERS := preload("res://assets/fonts/方正少儿_GBK.ttf")
## 文字与滚轮刻度同色。
const IVORY := Color("fff0c3")
## 星盘暗部。
const BLUE := Color("102438")
## 黄铜边线。
const GILT := Color("dba865")
## 波次铭牌跟随原生开波信号。
var gauge: Label
## 当前战场。
var game: MainGameManager
## 选卡结束后使用的三种卡框。
var faces: Array[AtlasTexture] = []
## 普通战斗卡栏已按本局复制的九切样式。
var bank: StyleBoxTexture
## 是否已完成首次实战的常驻控件换肤。
var installed := false

## 绑定 [param battle] 的原生流程。选卡与临时卡片共享本场底色。
func setup(battle: MainGameManager) -> void:
	game = battle
	for i: int in range(3): # 普通、紫卡、模仿卡。
		faces.append(_slice(Rect2(i*108,96,100,140)))
	EventBus.subscribe("main_game_progress_update",_on_phase)
	game.card_manager.canvas_layer_card_slot_front.child_entered_tree.connect(_on_new_card)
	game.canvas_layer_ui.child_entered_tree.connect(_on_panel)

## 解除流程订阅，局内资源随战斗树释放。
func _exit_tree() -> void:
	EventBus.unsubscribe("main_game_progress_update",_on_phase)

## [param progress] 为原生战斗进度，换层后重新取得新加入的卡牌。
func _on_phase(progress: MainGameManager.E_MainGameProgress) -> void:
	if Global.main_game!=game:
		return
	if progress==MainGameManager.E_MainGameProgress.MAIN_GAME:
		_enter()


## 截取 [param bounds] 对应的原生像素区域，边界滤波不越过当前图块。
func _slice(bounds: Rect2) -> AtlasTexture:
	var texture := AtlasTexture.new() # 引用纹理，不另复制像素。
	texture.atlas = ATLAS
	texture.region = bounds
	texture.filter_clip = true
	return texture

## 只在原生分页完成后装饰候选卡和当前场景私有卡栏。
func prepare() -> void:
	var rack := game.card_manager.card_slot_norm # 直接预览也可能跳过候选页。
	if is_instance_valid(rack) and game.game_para.can_choosed_card:
		Locker.dress(rack.card_slot_candidate,faces)
	_enter()

## 控件常驻样式，保留各自的内容边距。
func _enter() -> void:
	var slots := game.card_manager.card_slot_battle # 同一局已独占的九切样式。
	if not is_instance_valid(slots):
		return
	bank = slots.get_theme_stylebox("panel") as StyleBoxTexture
	if bank==null:
		return
	bank.texture = _slice(Rect2(0,0,446,87))
	slots.curr_sun_value.add_theme_color_override("font_color",IVORY)
	var empty := _slice(Rect2(324,96,50,70)) # 保留空位的最小尺寸。
	for slot: Node in slots.get_node("CardUiList").get_children(): # 包括可能被翻页隐藏的格位。
		if slot is TextureRect:
			slot.texture = empty
	for card: Card in slots.curr_cards: # 本局正式出战卡。
		_frame(card)
	for card: Card in game.card_manager.curr_temp_cards: # 入场时已存在的临时卡。
		_frame(card)
	if not installed:
		_console()
		installed = true

## [param panel] 中的旅途提示在进入场景后才绘制正文，等它生成完毕再调色。
func _on_panel(panel: Node) -> void:
	if panel is AdventureJourneyTip:
		_tint_tip.call_deferred(weakref(panel))

## [param handle] 是短提示的弱引用。已撤销的提示不再处理，已打开的保留原有热区和点击行为。
func _tint_tip(handle: WeakRef) -> void:
	var tip := handle.get_ref() as AdventureJourneyTip # 只修改当前战场里的独立纸张样式。
	if not is_instance_valid(tip) or tip.is_queued_for_deletion():
		return
	var paper := tip.get_theme_stylebox("panel").duplicate() as StyleBoxFlat # 继承教学提示的边距。
	if paper != null:
		paper.bg_color = Color("102438f6")
		paper.border_color = GILT
		tip.add_theme_stylebox_override("panel",paper)
	for line: Node in tip.find_children("*","Label",true,false): # 保留正文位置，略微收拢字号。
		line.add_theme_color_override("font_color",IVORY)
		line.add_theme_font_size_override("font_size",18)
	for button: Node in tip.find_children("*","Button",true,false): # 关闭键和可选的操作键。
		button.add_theme_stylebox_override("normal",_trim(Color("224655")))
		button.add_theme_stylebox_override("hover",_trim(Color("30596c")))
		button.add_theme_color_override("font_color",IVORY)

## [param node] 若为新临时卡，等其独立场景完成初始化再换框。
func _on_new_card(node: Node) -> void:
	if bank and node is Card:
		_frame.call_deferred(node)

## [param card] 的牌框由真实类型选定，进度遮罩和费用数值始终保留。
func _frame(card: Card) -> void:
	if bank==null or not is_instance_valid(card) or not card.is_node_ready():
		return
	card.card_bg.texture = faces[card.curr_card_gb]
	card.cost.add_theme_color_override("font_color",IVORY)

## 工具按钮、菜单、头像、波次尺使用当前场景私有的样式。
func _console() -> void:
	var tools := game.card_slot_root.ui_shovel # 图集保持 70 × 72。
	var glove := game.battle_glove_button # 可选工具由原生流程控制显示。
	tools.texture = _slice(Rect2(382,96,70,72))
	for cap: Label in [tools.get_node("Label"),glove.get_node("ShortcutKey")]: # 键帽保留原文。
		cap.add_theme_stylebox_override("normal",_trim(BLUE))
		cap.add_theme_color_override("font_color",IVORY)
	var ui := game.get_node("CanvasLayerUI/All_UI") # 当前战场的常驻入口。
	var menu := StyleBoxTexture.new() # 菜单正文、点击与暂停行为不变。
	menu.texture = _slice(Rect2(0,244,102,40))
	ui.get_node("MainGameMenuButton/Panel").add_theme_stylebox_override("panel",menu)
	_letters(ui.get_node("MainGameMenuButton/Label"))
	var speed := ui.get_node("BattleSpeedButton") as Button # 变速按钮使用高亮状态。
	for state: StringName in [&"normal",&"hover",&"pressed",&"hover_pressed",&"disabled"]: # 仅更换原控件的视觉状态。
		var active := state==&"hover" or state==&"pressed" or state==&"hover_pressed" # 激活时反射冷光。
		var button := StyleBoxTexture.new() # 每种状态独立调色。
		button.texture = tools.texture
		if active:
			button.modulate_color = Color(1.19,1.28,1.33)
		elif state==&"disabled":
			button.modulate_color = Color(.62,.67,.69)
		glove.add_theme_stylebox_override(state,button)
		speed.add_theme_stylebox_override(state,_trim(Color("285365") if active else BLUE))
	speed.add_theme_font_override("font",LETTERS)
	for key: StringName in [&"font_color",&"font_pressed_color",&"font_hover_color",&"font_focus_color"]: # 按钮字色。
		speed.add_theme_color_override(key,IVORY)
	var profile := game.battle_profile_hud as Control # 有档案皮肤时尊重玩家的已选外观。
	if is_instance_valid(profile) and game._battle_hud_skin==null:
		for panel: Node in profile.get_children(): # 原生背景面板。
			if panel is Panel:
				panel.add_theme_stylebox_override("panel",_trim(Color("0a1b2be6")))
		var name_label := profile.get_node_or_null("PlayerName") as Label # 原生玩家名。
		if name_label:
			name_label.add_theme_stylebox_override("normal",_trim(BLUE))
			_letters(name_label)
	var wave := game.get_node("CanvasLayerUI/LevelInfo/WaveProgressRoot/FlagProgressBar/TextureProgressBar") as TextureProgressBar # 旗帜仍跟随原生波次。
	wave.texture_under = _slice(Rect2(324,178,158,27))
	wave.texture_progress = _slice(Rect2(324,205,158,27))
	var mobile: Label = game.zombie_manager.zombie_wave_manager.flag_progress_bar.mobile_caption # 与普通战场共用真实波号。
	if is_instance_valid(mobile):
		mobile.add_theme_stylebox_override("normal", _trim(BLUE))
		_letters(mobile)
		return
	var legend := wave.get_parent().get_node("TextureRect") as TextureRect # 原位图标签保留布局，改成实时读数。
	legend.self_modulate.a = 0.
	gauge = Label.new()
	gauge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gauge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge.add_theme_font_size_override("font_size",14)
	gauge.add_theme_stylebox_override("normal",_trim(BLUE))
	_letters(gauge)
	legend.add_child(gauge)
	gauge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gauge.offset_top = -3.
	game.zombie_manager.zombie_wave_manager.signal_wave_refresh.connect(_wave_mark)
	_wave_mark(false)

## [param _last] 由原生末波信号提供。使用已接纳的波次写入进度表，重新进入阶段后自动换量程。
func _wave_mark(_last: bool) -> void:
	var waves := game.zombie_manager.zombie_wave_manager # 计数从零开始，首波前保持零。
	gauge.text = "%02d / %02d" % [waves.curr_wave+1,waves.max_wave]

## 给现有 [param label] 使用中性中文字体，去掉原版位图色。
func _letters(label: Label) -> void:
	label.add_theme_font_override("font",LETTERS)
	label.add_theme_color_override("font_color",IVORY)
	label.add_theme_color_override("font_shadow_color",BLUE)
	label.add_theme_constant_override("outline_size",0)
	label.add_theme_constant_override("shadow_outline_size",0)

## [param enamel] 为按钮底釉，黄铜只留一圈细边。
func _trim(enamel: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new() # 不修改共享主题。
	style.bg_color = enamel
	style.border_color = GILT
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	return style
