## 不夜城专用的原生战斗换肤与界面让景；不复制任何战斗控件或状态。
extends Node

## 本关界面贴图所在目录。
const ART := "res://assets/adventure/midnight_city/ui/"
## 可见性独立于反光和材质处理，暂停或关闭特效时仍维护操作入口。
const VisibilityController := preload("res://scripts/adventure/midnight_city/midnight_city_hud_visibility.gd")
## 本关专用的透明度控制器，不重排或替换原生控件。
var _visibility: VisibilityController
## 现有中文字体，避免原版预着色位图字形破坏城市字色。
const UI_FONT := preload("res://assets/fonts/方正少儿_GBK.ttf")
## 唯一的宿主，随不夜城场景释放。
var _battle: MainGameManager
## 本场资源，普通关卡不加载。
var _textures: Dictionary = {}
## 每次进入实战前保存候选卡原样；弱引用允许临时卡正常销毁。
var _cards: Dictionary = {}
## 原生卡栏拥有独立 StyleBoxTexture，翻页边距仍由原生卡槽控制。
var _bank_style: StyleBoxTexture
var _original_bank: Texture2D
var _sun: Label
var _original_sun_color: Color
var _placeholders: Array[TextureRect] = []
var _placeholder_texture: Texture2D
## 一张不接受输入的边缘反射图层，不覆盖战斗信息。
var _reflection: ColorRect
var _reflection_material: ShaderMaterial
var _world: Node
var _sample_clock := 0.0
var _light := Color(0.68, 0.77, 0.91, 1.0)
var _light_target := Color(0.68, 0.77, 0.91, 1.0)
var _strength := 0.0
var _strength_target := 0.0
var _active := false
## 工具、头像与波次外观只需在本场首次交战时安装。
var _static_skinned := false

## [param battle] 为当前场景。先订阅流程，再由宿主进行正常初始化。
func setup(battle: MainGameManager) -> void:
	_battle = battle
	_visibility = VisibilityController.new()
	_visibility.name = &"Visibility"
	add_child(_visibility)
	_visibility.setup(battle)
	for key: String in ["seed_bank", "card_normal", "card_purple", "card_imitater", "empty_slot", "tool_bank", "wave_meter"]:
		var texture := load(ART + key + ".png") as Texture2D
		if texture == null:
			push_error("Midnight City HUD missing texture: " + key)
			return
		_textures[key] = texture
	_world = battle.get_node_or_null("CanvasLayerBG/MidnightCityEnvironment/PhysicalWorld")
	EventBus.subscribe("main_game_progress_update", _on_progress)
	battle.card_manager.canvas_layer_card_slot_front.child_entered_tree.connect(_on_temp_card_entered)
	set_process(false)

## 备战与重选使用原生卡面，实战入场时切换当前实例。
func _on_progress(progress: MainGameManager.E_MainGameProgress) -> void:
	if not is_instance_valid(_battle) or Global.main_game != _battle:
		return
	if progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
		_apply()
	elif _active:
		_restore_cards()

## 使用原生真实卡栏的贴图与控件，不动布局、热区或计时。
func _apply() -> void:
	if _active:
		return
	var slots: CardSlotBattle = _battle.card_manager.card_slot_battle
	if not is_instance_valid(slots):
		return
	_bank_style = slots.get_theme_stylebox("panel") as StyleBoxTexture
	if _bank_style == null:
		return
	_active = true
	_original_bank = _bank_style.texture
	_bank_style.texture = _textures["seed_bank"]
	_sun = slots.curr_sun_value
	_original_sun_color = _sun.get_theme_color("font_color")
	_sun.add_theme_color_override("font_color", Color("f8e0a6"))
	for node: Node in slots.get_node("CardUiList").get_children():
		if node is TextureRect:
			var placeholder := node as TextureRect
			if _placeholders.is_empty():
				_placeholder_texture = placeholder.texture
			_placeholders.append(placeholder)
			placeholder.texture = _textures["empty_slot"]
	for card: Card in slots.curr_cards:
		_skin_card(card)
	for card: Card in _battle.card_manager.curr_temp_cards:
		_skin_card(card)
	if not _static_skinned:
		_skin_tools()
		_skin_profile()
		_skin_wave()
		_skin_menu_entry()
		_skin_credit()
		_static_skinned = true
	_make_reflection(slots)
	set_process(true)

## [param card] 必须是真实卡片；保留原生 CardBg 的裁切、角色缩略图、星徽和遮罩数值。
func _skin_card(card: Card) -> void:
	if not is_instance_valid(card) or not card.is_node_ready() or _cards.has(card.get_instance_id()):
		return
	var mask := card.get_node("ProgressBar") as ProgressBar
	_cards[card.get_instance_id()] = {
		"node": weakref(card), "texture": card.card_bg.texture,
		"cost": card.cost.get_theme_color("font_color"),
		"background": mask.get_theme_stylebox("background"),
		"fill": mask.get_theme_stylebox("fill"),
	}
	var key := "card_normal"
	match card.curr_card_gb:
		CardBase.E_CardBg.CB02Purple:
			key = "card_purple"
		CardBase.E_CardBg.CB03Gray:
			key = "card_imitater"
	card.card_bg.texture = _textures[key]
	card.cost.add_theme_color_override("font_color", Color("f5e7c9"))
	# 原生不可用与冷却的可见性、数值和方向均不变。
	mask.add_theme_stylebox_override("background", _flat(Color(0.025,0.05,0.08,0.48)))
	mask.add_theme_stylebox_override("fill", _flat(Color(0.04,0.10,0.15,0.34)))

## 临时卡仍使用原生前景画布；待 _ready 初始化完成后仅换皮。
func _on_temp_card_entered(node: Node) -> void:
	if _active and node is Card:
		_skin_temp.call_deferred(weakref(node))

func _skin_temp(ref: WeakRef) -> void:
	if not _active:
		return
	for id: int in _cards.keys():
		if not is_instance_valid((_cards[id]["node"] as WeakRef).get_ref()):
			_cards.erase(id)
	var card := ref.get_ref() as Card
	if is_instance_valid(card):
		_skin_card(card)

## 恢复进入选卡前的原始资源；不碰卡片身份、冷却、费用与槽位。
func _restore_cards() -> void:
	_active = false
	set_process(false)
	if is_instance_valid(_reflection):
		_reflection.hide()
	if _bank_style != null:
		_bank_style.texture = _original_bank
	if is_instance_valid(_sun):
		_sun.add_theme_color_override("font_color", _original_sun_color)
	for placeholder: TextureRect in _placeholders:
		if is_instance_valid(placeholder):
			placeholder.texture = _placeholder_texture
	_placeholders.clear()
	for state: Dictionary in _cards.values():
		var card := (state["node"] as WeakRef).get_ref() as Card
		if not is_instance_valid(card):
			continue
		card.card_bg.texture = state["texture"]
		card.cost.add_theme_color_override("font_color", state["cost"])
		var mask := card.get_node("ProgressBar") as ProgressBar
		mask.add_theme_stylebox_override("background", state["background"])
		mask.add_theme_stylebox_override("fill", state["fill"])
	_cards.clear()

## 工具始终保留已有的图标、键帽、触摸和选中逻辑。
func _skin_tools() -> void:
	var shovel := _battle.card_slot_root.ui_shovel
	shovel.texture = _textures["tool_bank"]
	var glove := _battle.battle_glove_button
	var normal := StyleBoxTexture.new()
	normal.texture = _textures["tool_bank"]
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var style := normal.duplicate() as StyleBoxTexture
		if state == &"hover":
			style.modulate_color = Color(1.20,1.28,1.30)
		elif state == &"pressed" or state == &"hover_pressed":
			style.modulate_color = Color(0.92,1.30,1.34)
		elif state == &"disabled":
			style.modulate_color = Color(0.68,0.73,0.79)
		glove.add_theme_stylebox_override(state, style)
	for label: Label in [shovel.get_node("Label"), glove.get_node("ShortcutKey")]:
		label.add_theme_stylebox_override("normal", _flat(Color("162530"),Color("728b95")))
		label.add_theme_color_override("font_color",Color("d8e5e6"))

## 仅常规头像框换肤，已装备的英灵殿皮肤完整保留。
func _skin_profile() -> void:
	var hud := _battle.battle_profile_hud as Control
	if not is_instance_valid(hud) or _battle._battle_hud_skin != null:
		return
	for child: Node in hud.get_children():
		if child is Panel:
			var p := child as Panel
			var style := p.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
			if style != null:
				style.bg_color = Color(0.055,0.085,0.12,0.92)
				style.border_color = Color(0.40,0.53,0.60,0.80)
				p.add_theme_stylebox_override("panel", style)
	var name_label := hud.get_node_or_null("PlayerName") as Label
	if is_instance_valid(name_label):
		var style := name_label.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		if style != null:
			style.bg_color = Color(0.075,0.12,0.16,0.95)
			style.border_color = Color(0.35,0.47,0.53,0.85)
			name_label.add_theme_stylebox_override("normal",style)
		name_label.add_theme_font_override("font", UI_FONT)
		name_label.add_theme_color_override("font_color",Color("cedce1"))
		name_label.add_theme_color_override("font_shadow_color",Color("14212a"))
		name_label.add_theme_color_override("font_outline_color", Color("101820"))
		name_label.add_theme_constant_override("outline_size", 0)
		name_label.add_theme_constant_override("shadow_outline_size", 0)

## 保留金币原来的计数、收集目标和自动收起时钟，仅为这台车重绘终端。
func _skin_credit() -> void:
	var bank := _battle.coin_bank_label # 战斗内临时浮出的原生余额牌。
	if not is_instance_valid(bank):
		return
	var plate := bank.get_node_or_null(^"TextureRect") as TextureRect # 此面板几何由原场景固定。
	if plate==null:
		return
	var label := bank.label_coin_value # 仍由金币信号直接更新。
	plate.texture=null
	plate.draw.connect(_draw_credit.bind(plate,bank.marker_2d_coin_target.position))
	plate.queue_redraw()
	label.add_theme_font_override("font",UI_FONT)
	label.add_theme_color_override("font_color",Color("ffe1a6"))
	label.add_theme_color_override("font_shadow_color",Color("081623"))
	label.add_theme_color_override("font_outline_color",Color("081623"))
	label.add_theme_constant_override("outline_size",0)
	label.add_theme_constant_override("shadow_outline_size",0)


## [param plate] 绘制电子通行币，[param hub] 与实际拾取吸附点一致。
func _draw_credit(plate: TextureRect,hub: Vector2) -> void:
	var brass := Color("ffd597") # 暖色金属蚀刻和冷色状态条。
	plate.draw_style_box(_flat(Color("071522dc"),Color("486c85c0")),Rect2(Vector2(2,4),plate.size-Vector2(4,5)))
	plate.draw_line(Vector2(39,5),Vector2(83,5),Color("6cf7ff"),1.4,true)
	plate.draw_circle(hub,10.3,Color("713720"),true,-1.,true)
	plate.draw_arc(hub,10.3,.0,TAU,36,brass,1.56,true)
	plate.draw_arc(hub,7.1,PI*.25,PI*1.75,24,brass,1.52,true)
	plate.draw_line(hub-Vector2(2.8,0.),hub+Vector2(6.,0.),brass,1.58,true)


## 仅处理屏幕常驻入口，暂停菜单正文及其状态保持原样。
func _skin_menu_entry() -> void:
	var menu := _battle.get_node_or_null("CanvasLayerUI/All_UI/MainGameMenuButton") as BaseButton
	if menu != null:
		var panel := menu.get_node_or_null("Panel") as Panel
		var label := menu.get_node_or_null("Label") as Label
		if panel != null:
			panel.add_theme_stylebox_override("panel", _flat(Color("20313e"), Color("738d9a")))
		if label != null:
			label.add_theme_font_override("font", UI_FONT)
			label.add_theme_color_override("font_color", Color("e0ebed"))
			label.add_theme_color_override("font_shadow_color", Color("101820"))
			label.add_theme_color_override("font_outline_color", Color("101820"))
			label.add_theme_constant_override("outline_size", 0)
			label.add_theme_constant_override("shadow_outline_size", 0)
	var speed := _battle.get_node_or_null("CanvasLayerUI/All_UI/BattleSpeedButton") as Button
	if speed != null:
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
			var color := Color("243743") if state == &"hover" or state == &"pressed" or state == &"hover_pressed" else Color("15242f")
			speed.add_theme_stylebox_override(state, _flat(color, Color("607f8c")))
		speed.add_theme_font_override("font", UI_FONT)
		for color_key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
			speed.add_theme_color_override(color_key, Color("dce7e9"))

## 替换波次条图集的两张切片，保留实际旗帜、方向、位置、进度追赶与小僵尸。
func _skin_wave() -> void:
	var bar := _battle.get_node_or_null("CanvasLayerUI/LevelInfo/WaveProgressRoot/FlagProgressBar/TextureProgressBar") as TextureProgressBar
	if bar == null:
		return
	var under := bar.texture_under.duplicate() as AtlasTexture
	var fill := bar.texture_progress.duplicate() as AtlasTexture
	if under != null and fill != null:
		under.atlas = _textures["wave_meter"]
		fill.atlas = _textures["wave_meter"]
		bar.texture_under = under
		bar.texture_progress = fill

## 共享原生控件的几何，非 Control 容器中挂边缘反光，避免 PanelContainer 布局重排。
func _make_reflection(slots: Control) -> void:
	if is_instance_valid(_reflection):
		_reflection.show()
		return
	var carrier := Node2D.new()
	carrier.name = &"MidnightHudReflection"
	slots.add_child(carrier)
	slots.move_child(carrier,0)
	_reflection = ColorRect.new()
	_reflection.mouse_filter = Control.MOUSE_FILTER_IGNORE
	carrier.add_child(_reflection)
	_reflection_material = ShaderMaterial.new()
	_reflection_material.shader = preload("res://shaders/adventure/midnight_city/hud_reflection.gdshader")
	_reflection.material = _reflection_material
	slots.resized.connect(_resize_reflection.bind(slots))
	_resize_reflection(slots)

func _resize_reflection(slots: Control) -> void:
	if is_instance_valid(_reflection):
		_reflection.size = slots.size
		_reflection_material.set_shader_parameter("extent",slots.size)

## 以低频率复用城市真实光照场，逐帧平滑仅更新两项材质参数。
func _process(delta: float) -> void:
	if not is_instance_valid(_reflection):
		return
	var reduced: bool = Global.config_service.optional_rendering_disabled
	_reflection.visible = not reduced
	if reduced:
		return
	_sample_clock += delta
	if _sample_clock >= 0.125:
		_sample_clock = fmod(_sample_clock,0.125)
		if is_instance_valid(_world) and _world.has_method("actor_light_sample"):
			var anchor := Vector2(710.0, 540.0)
			if _battle.board != null:
				var cell: PlantCell = _battle.board.cell_at(Vector2i(2,4))
				if is_instance_valid(cell):
					anchor = cell.get_spawn_global_position()
			var sample: Dictionary = _world.call("actor_light_sample",anchor)
			var tone: Color = sample.get("tone",Color.WHITE)
			var peak := maxf(0.001,maxf(tone.r,maxf(tone.g,tone.b)))
			_light_target = Color(tone.r/peak,tone.g/peak,tone.b/peak,1.0)
			_strength_target = clampf((peak-0.35)*0.65+float(sample.get("opacity",0.0))*0.9,0.0,0.75)
	var blend := 1.0-exp(-delta*12.0)
	_light = _light.lerp(_light_target,blend)
	_strength = lerpf(_strength,_strength_target,blend)
	_reflection_material.set_shader_parameter("ambient",_light)
	_reflection_material.set_shader_parameter("strength",_strength)

## [param color] 为表面填充，[param rim] 可选边线，仅供本场原生样式使用。
func _flat(color: Color, rim: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	if rim.a > 0.0:
		style.border_color = rim
		style.set_border_width_all(1)
		style.set_corner_radius_all(3)
	return style
