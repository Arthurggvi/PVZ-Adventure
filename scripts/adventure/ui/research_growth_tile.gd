## 角色头像和技能铜章共用可聚焦的实体选项。缩放作用于美术层，点击范围保持稳定。
extends Button

## 共享图章。
const Glyph = preload("res://scripts/adventure/ui/research_growth_glyph.gd")
## 绘制实际等级的七格金钻。
const RankTrack = preload("res://scripts/adventure/ui/research_growth_rank_track.gd")
## 使用研究所原有羊皮纸及头像贴图布局。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 收纳选项的外沿材质。
var _edge := StyleBoxFlat.new()
## 子层持有可缩放的全部美术，按钮本身只处理原生输入。
var _face: Control
## 技能雕刻板的纸面底纹。
var _paper: NinePatchRect
## 插槽里的深色圆形铜座，衬托不同颜色的实物与图章。
var _seal: Control
## 角色头像或原技能图标。
var _art: TextureRect
## 以形状表示新技能用途。
var _symbol: ResearchGrowthGlyph
## 未学习、满级或出战状态以小徽标补充。
var _mark: ResearchGrowthGlyph
## 仅在技能格显示等级。
var _track: RankTrack
## 当前图案的金属高光色。
var _accent: Color = Color("e6b96d")
## 是否为头像选择格。
var _portrait: bool = false
## 外观上的实际学习等级。
var _rank: int = 0
## 当前鼠标或键盘是否指向该项。
var _hover: bool = false
## 按下尚未松开时仅压缩实体表面。
var _holding: bool = false
## 角色目前已装配时有小勾标记。
var _equipped: bool = false
## 点击后仅抬亮当前金属表面。
var _glint: float = 0.0
## 负责悬停、离开和按压的单次补间。
var _response: Tween
## 上一次成功高光的补间。
var _reveal: Tween

## 创建无原生背景的按钮，将各种鼠标和手柄状态投影到同一面板。
func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	toggle_mode = true
	var empty := StyleBoxEmpty.new() # 由自绘底板保持研究所风格。
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]: # 维持原生焦点与点击。
		add_theme_stylebox_override(state, empty)
	_face = Control.new()
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_face)
	_face.draw.connect(_draw_face)
	_edge.set_corner_radius_all(16)
	_edge.set_border_width_all(3)
	_edge.shadow_color = Color("3c281780")
	_edge.shadow_size = 5
	_edge.shadow_offset = Vector2(0, 3)
	_paper = Art.panel(_face, "panels/parchment_ninepatch.png", Vector2.ZERO, Vector2.ZERO, 22)
	_seal = Control.new()
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.add_child(_seal)
	_seal.draw.connect(_draw_seal)
	_art = Art.image(_face, "", Vector2.ZERO, Vector2.ZERO)
	_symbol = Glyph.mount(_face, Rect2(), Glyph.Kind.STAR)
	_mark = Glyph.mount(_face, Rect2(), Glyph.Kind.LOCK)
	_track = RankTrack.new()
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.add_child(_track)
	resized.connect(_layout_face)
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	focus_entered.connect(_update_feedback)
	focus_exited.connect(_update_feedback)
	button_down.connect(_set_holding.bind(true))
	button_up.connect(_set_holding.bind(false))
	_layout_face()

## 用 [param label_text]、[param portrait]、[param tone] 表示已持有角色。
## [param equipped] 通过小勾显示当前出战的角色。
func show_role(label_text: String, portrait: Texture2D, tone: Color, equipped: bool) -> void:
	_portrait = true
	_equipped = equipped
	_accent = tone
	_art.texture = portrait
	tooltip_text = label_text
	accessibility_name = label_text
	accessibility_description = Global.localization.revision_text("ui.adventure.ui.research_growth_tile.show_role", "当前出战角色") if equipped else Global.localization.revision_text("ui.adventure.ui.research_growth_tile.show_role", "查看此角色的技能")
	_publish()

## 用 [param label_text]、[param kind]、[param image]、[param tone] 和 [param rank] 呈现技能。
## [param passive] 用于无障碍提示，主动和被动的颜色由调用方指定。
func show_skill(label_text: String, kind: Glyph.Kind, image: Texture2D, tone: Color, rank: int, passive: bool) -> void:
	_portrait = false
	_accent = tone
	_rank = rank
	_art.texture = image
	_symbol.set_glyph(kind, tone.lerp(Color("ffe9aa"), 0.20) if rank > 0 else Color("bda589"))
	tooltip_text = label_text
	accessibility_name = label_text
	accessibility_description = (Global.localization.revision_text("ui.adventure.ui.research_growth_tile.show_skill", "%s技能，%s") % [Global.localization.revision_text("ui.adventure.ui.research_growth_tile.show_skill", "被动") if passive else Global.localization.revision_text("ui.adventure.ui.research_growth_tile.show_skill", "主动"),
		"未学习" if rank == 0 else "%d 级，共 %d 级" % [rank, CharacterSkillRoster.MAX_RANK]])
	_track.present(rank)
	_publish()

## 同步角色或技能是否被 [param selected]，支持原生按钮组与获取焦点。
func select_visual(selected: bool) -> void:
	if button_pressed != selected:
		set_pressed_no_signal(selected)
	_update_feedback()

## 功能格改绑时移除上一角色的铜光和等级脉冲。
func clear_gain() -> void:
	if _reveal != null:
		_reveal.kill()
		_reveal = null
	_track.clear_flash()
	_set_glint(0.0)

## 新等级到账后点亮本刻度，底板内闪过一层铜光。
func emphasize_gain() -> void:
	_track.light_latest()
	if _reveal != null:
		_reveal.kill()
	_set_glint(1.0)
	_reveal = create_tween()
	_reveal.tween_method(_set_glint, 1.0, 0.0, 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## 更新 [param value] 所示的铜框高光。
func _set_glint(value: float) -> void:
	_glint = value
	_face.queue_redraw()
	_seal.queue_redraw()

## 同步 [param active] 鼠标悬停，键盘焦点沿用相同视效。
func _set_hover(active: bool) -> void:
	_hover = active
	_update_feedback()

## [param value] 为按钮是否尚处于按压阶段，松开后按正常悬停比例复位。
func _set_holding(value: bool) -> void:
	_holding = value
	_update_feedback()

## 重新计算交互的缩放与描边，一次手势的动画会替换上一段。
func _update_feedback() -> void:
	if _face == null:
		return
	_face.queue_redraw()
	if _response != null:
		_response.kill()
	var factor: float = 0.96 if _holding else (1.035 if _hover or has_focus() else 1.0) # 缩放只发生在视觉层。
	if _face.scale.is_equal_approx(Vector2.ONE * factor):
		return
	_response = create_tween()
	_response.tween_property(_face, "scale", Vector2.ONE * factor, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## 反映当前学习状态，锁徽、满级勾及出战勾不依赖颜色。
func _publish() -> void:
	_art.visible = _art.texture != null
	_art.self_modulate = Color.WHITE if _portrait or _rank > 0 else Color("a19686")
	_symbol.visible = not _portrait and _art.texture == null
	_track.visible = not _portrait
	_mark.visible = _equipped if _portrait else (_rank == 0 or _rank == CharacterSkillRoster.MAX_RANK)
	var locked: bool = not _portrait and _rank == 0 # 其他可见徽记均为勾。
	_mark.set_glyph(Glyph.Kind.LOCK if locked else Glyph.Kind.CHECK,
		Color("ffe1a5") if locked else Color("ccedaa"))
	_layout_face()
	_update_feedback()

## 精确放置材料层，头像与技能卡共用按钮但采用各自留白。
func _layout_face() -> void:
	if _face == null:
		return
	_face.size = size
	_face.pivot_offset = size * 0.5
	_paper.position = Vector2(6, 6)
	_paper.size = size - Vector2(12, 12)
	_paper.self_modulate = Color("a0805e") if _portrait else Color("dec493")
	_seal.size = size
	_seal.queue_redraw()
	var emblem_size: float = minf(size.x, size.y) * (0.74 if _portrait else 0.39) # 图标有足够辨认面积，刻度在下。
	var upper_center := _emblem_center() # 技能图章同时与卡面上下平衡。
	var bounds := Rect2(upper_center - Vector2.ONE * (emblem_size * 0.5), Vector2.ONE * emblem_size) # 共享位置的两套内容。
	_art.position = bounds.position
	_art.size = bounds.size
	_symbol.position = bounds.position
	_symbol.size = bounds.size
	_mark.position = Vector2(size.x - 43.0, 9.0)
	_mark.size = Vector2(32, 32)
	_track.position = Vector2(17.0, size.y - 42.0)
	_track.size = Vector2(size.x - 34.0, 26.0)
	_face.queue_redraw()

## 画出深木背、铜边和小徽记底；羊皮纸贴图留在插槽中央。
func _draw_face() -> void:
	var strong: bool = button_pressed or has_focus() # 键盘焦点即使未选中也有确定轮廓。
	var rim := Color("ffda88") if button_pressed else Color("bf8e52") # 选中态加厚且更亮。
	if has_focus() or _hover:
		rim = rim.lerp(Color("fff1bd"), 0.26)
	_edge.bg_color = Color("503626")
	_edge.border_color = rim.lerp(Color("fff7cb"), _glint)
	_edge.set_border_width_all(4 if strong else 3)
	_face.draw_style_box(_edge, Rect2(Vector2.ZERO, size))
	if not _portrait:
		var corners: float = 12.0 # 光照定位在金属上下边沿。
		_face.draw_line(Vector2(23, 8), Vector2(size.x - 23, 8), Color(rim, 0.64), 1.5, true)
		_face.draw_circle(Vector2(corners, corners), 2.4, rim, true, -1.0, true)
		_face.draw_circle(Vector2(size.x - corners, corners), 2.4, rim, true, -1.0, true)

## 圆座与头像框共用同一个视觉中心。
func _emblem_center() -> Vector2:
	return Vector2(size.x * 0.5, size.y * (0.52 if _portrait else 0.46))

## 技能使用金属圆座和徽记底色；角色头像用更紧凑的浮雕底。
func _draw_seal() -> void:
	var center: Vector2 = _emblem_center() # 对齐上层图片或图章。
	var radius: float = minf(size.x, size.y) * (0.40 if _portrait else 0.28) # 角色脸部可伸出底座。
	var brass: Color = Color("90744b") if _rank == 0 and not _portrait else _accent.lerp(Color("c8954f"), 0.45)
	_seal.draw_circle(center + Vector2(0, 3), radius + 2.0, Color("4c321c9f"), true, -1.0, true)
	_seal.draw_circle(center, radius, Color("524638") if _portrait else Color("3c3025"), true, -1.0, true)
	_seal.draw_arc(center, radius, 0.0, TAU, 40, brass.lerp(Color("ffefb9"), _glint), 2.6, true)
	_seal.draw_arc(center, radius - 6.0, PI * 1.02, PI * 1.96, 20, Color(brass, 0.46), 1.4, true)
	if _mark.visible:
		var mark_center: Vector2 = _mark.position + _mark.size * 0.5 # 填实徽标底，保持锁扣与勾号清晰。
		_seal.draw_circle(mark_center, 19.0, Color("3d2a20"), true, -1.0, true)
		_seal.draw_arc(mark_center, 18.0, 0.0, TAU, 24, brass, 1.8, true)
