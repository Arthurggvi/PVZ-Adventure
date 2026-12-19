## 立绘与经验条下方的技能图标条。悬停或确认后共用同一张提示卡。
extends Control

## 角色页技能图标的可访问名称使用同一展示接口。
const SkillText = preload("res://scripts/localization/skill_text.gd")

## 复用现有技能图和通用图章。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 角色锁态和效果图章共用研究所的符号。
const Glyph = preload("res://scripts/adventure/ui/research_growth_glyph.gd")
## 悬停卡沿用工具栏的深底铜边。
const HoverTip = preload("res://scripts/adventure/ui/hover_tip_skin.gd")
## 已有的锁定灰度着色器只作用于图案，角锁保留金色。
const LOCKED_SHADER = preload("res://shaders/adventure/locked_stage.gdshader")
## 每个技能图标的方形交互范围，单位为设计像素。
const SLOT_SIZE: float = 38.0
## 所有相邻图标共用的间距。
const SLOT_GAP: float = 8.0
## 主动使用铜色方框，被动使用圆润的苔绿框。
const ACTIVE_RADIUS: int = 8
## 被动框的圆角半径，图标尺寸与主动相同。
const PASSIVE_RADIUS: int = 13
## 内容区宽度，长技能说明在此宽度内排版。
const TIP_WIDTH: float = 326.0
## 指针掠过时不立刻打开提示。
const HOVER_DELAY: float = 0.28

## 一个可聚焦的技能图标，锁徽位于缩略图右下角。
class Slot:
	## 键鼠和触屏共用的入口。
	var button: Button
	## 有原图时显示的缩略图。
	var icon: TextureRect
	## 通用技能的备选图章。
	var glyph: ResearchGrowthGlyph
	## 未学习时可辨认的锁徽。
	var lock: ResearchGrowthGlyph
	## 此位置当前绑定的独立技能资源。
	var definition: CharacterSkillDefinition
	## 来自角色档案的等级，0 表示未解锁。
	var rank: int = 0

## 装备或试穿立绘对应的角色 ID。
var _character_id: StringName
## 当前角色的有序技能定义。
var _specs: Array[Dictionary] = []
## 五个图标始终复用。
var _slots: Array[Slot] = []
## 本页五个图标共用的灰度材质。
var _locked_material: ShaderMaterial
## 唯一的悬停等待计时器。
var _hover: Timer
## 当前等待或显示的图标。-1 表示没有提示。
var _target: int = -1
## 点按后让提示持续到下一次操作，支持触屏。
var _pinned: bool = false
## 仅在交互时显示的技能提示。
var _tip: PanelContainer
## 提示里的完整技能名。
var _tip_title: Label
## 提示里的类型、等级或解锁状态及冷却。
var _tip_status: Label
## 提示里的真实效果说明。
var _tip_body: Label

## 构建图标与唯一的提示节点，不占用立绘或经验的位置。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(false)
	_locked_material = ShaderMaterial.new()
	_locked_material.shader = LOCKED_SHADER
	var active_normal: StyleBoxFlat = _slot_style(Color("4d3b2b"), Color("aa8456"), ACTIVE_RADIUS) # 暖铜呼应经验条。
	var active_hover: StyleBoxFlat = _slot_style(Color("633f27"), Color("e5c28a"), ACTIVE_RADIUS) # 主动交互时提亮铜边。
	var active_focus: StyleBoxFlat = _slot_style(Color.TRANSPARENT, Color("ffdc9a"), ACTIVE_RADIUS) # 焦点只描边。
	var passive_normal: StyleBoxFlat = _slot_style(Color("354334"), Color("789067"), PASSIVE_RADIUS) # 苔绿圆边区分被动。
	var passive_hover: StyleBoxFlat = _slot_style(Color("40513a"), Color("b3cc9f"), PASSIVE_RADIUS) # 被动交互时提亮绿边。
	var passive_focus: StyleBoxFlat = _slot_style(Color.TRANSPARENT, Color("cce4b2"), PASSIVE_RADIUS) # 焦点沿用被动轮廓。
	var span: float = SLOT_SIZE * CharacterSkillRoster.SKILL_COUNT \
		+ SLOT_GAP * (CharacterSkillRoster.SKILL_COUNT - 1) # 整排图标按同一间距在卡片底部居中。
	var start: float = (size.x - span) * 0.5 # 从卡片中心等量向两侧展开。
	for index: int in CharacterSkillRoster.SKILL_COUNT: # 角色目录按三个主动、两个被动排列。
		var slot := Slot.new() # 同一组节点服务所有角色。
		slot.button = Button.new()
		slot.button.size = Vector2.ONE * SLOT_SIZE
		slot.button.position.x = start + index * (SLOT_SIZE + SLOT_GAP)
		var passive: bool = index >= CharacterSkillRoster.ACTIVE_COUNT # 类别只改变底框的形状和色泽。
		var hover: StyleBoxFlat = passive_hover if passive else active_hover # 按下和悬停沿用同一类高亮。
		slot.button.focus_mode = Control.FOCUS_ALL
		slot.button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		slot.button.add_theme_stylebox_override("normal", passive_normal if passive else active_normal)
		slot.button.add_theme_stylebox_override("hover", hover)
		slot.button.add_theme_stylebox_override("pressed", hover)
		slot.button.add_theme_stylebox_override("focus", passive_focus if passive else active_focus)
		if not Global.mobile.enabled:
			slot.button.mouse_entered.connect(_queue_hint.bind(index))
			slot.button.mouse_exited.connect(_leave.bind(index))
		slot.button.pressed.connect(_toggle_hint.bind(index))
		add_child(slot.button)
		slot.icon = Art.image(slot.button, "", Vector2(3, 3), Vector2(32, 32))
		slot.glyph = Glyph.mount(slot.button, Rect2(5, 5, 28, 28), Glyph.Kind.STAR, Color("e0ba79"))
		slot.lock = Glyph.mount(slot.button, Rect2(22, 22, 15, 15), Glyph.Kind.LOCK, Color("f0d39f"))
		slot.lock.name = "SkillLock"
		_slots.append(slot)
	_build_hint()
	_hover = Timer.new()
	_hover.one_shot = true
	_hover.ignore_time_scale = true
	_hover.wait_time = HOVER_DELAY
	add_child(_hover)
	_hover.timeout.connect(_show_hint)
	visibility_changed.connect(dismiss_hint)
	get_window().focus_exited.connect(dismiss_hint)

## 从 [param character_id] 与只读等级快照 [param progress] 更新角色的全部图标。
func present(character_id: StringName, progress: CharacterSkillProgress) -> void:
	var changed: bool = _character_id != character_id # 换角色时关闭上一套技能的提示。
	if changed:
		dismiss_hint()
		_character_id = character_id
		_specs = CharacterSkillRoster.skills_for(character_id)
	var count: int = _specs.size()
	var span: float = SLOT_SIZE * count + SLOT_GAP * maxi(0, count - 1)
	var start: float = (size.x - span) * 0.5
	var starter: CharacterSkillDefinition = CharacterSkillCatalog.original_for(character_id) if changed else null # 仅切角色加载定义。
	for index: int in _slots.size(): # 目录之外的位置隐藏，未解锁的实际技能仍可查阅。
		var slot: Slot = _slots[index] # 五个常驻按钮分别持有自己的显示资源。
		slot.button.visible = index < count
		if not slot.button.visible:
			slot.definition = null
			slot.icon.texture = null
			slot.rank = 0
			continue
		slot.button.position.x = start + index * (SLOT_SIZE + SLOT_GAP)
		var spec: Dictionary = _specs[index] # 角色目录中的正式技能身份。
		var rank: int = progress.rank_for(spec) # 初始技能在旧档也是已解锁。
		if changed:
			slot.definition = CharacterSkillCatalog.authored_for(spec, starter)
			slot.button.name = "PlayerSkill_%s" % spec.id
			slot.button.accessibility_name = SkillText.display_name(str(spec.id), slot.definition.display_name if slot.definition != null else str(spec.get("name", "技能")))
			slot.icon.texture = CharacterSkillCatalog.preview_icon(spec, slot.definition)
			slot.icon.visible = slot.icon.texture != null
			slot.glyph.visible = not slot.icon.visible
		if not changed and slot.rank == rank:
			continue
		slot.rank = rank
		var locked: bool = rank == 0 # 未学用暗图与角锁共同表示。
		slot.lock.visible = locked
		slot.icon.material = _locked_material if locked else null
		slot.glyph.material = slot.icon.material
		slot.glyph.set_glyph(Glyph.for_effect(spec.effect), Color("e0ba79"))
		slot.button.accessibility_description = _status(spec, rank)
		if _target == index and _tip.visible:
			_show_hint()

## 角色没有登记技能时，外层可以隐藏整排图标。
func has_skills() -> bool:
	return not _specs.is_empty()

## 关闭提示及待触发的悬停。返回当前是否有提示被收起。
func dismiss_hint() -> bool:
	var was_visible: bool = _tip.visible # 页面用返回值决定是否还需要关闭窗口。
	_hover.stop()
	_tip.hide()
	_target = -1
	_pinned = false
	set_process_input(false)
	return was_visible

## 创建图标上方的提示卡。只有提示出现时才显示文字。
func _build_hint() -> void:
	_tip = HoverTip.panel(11.0)
	_tip.name = "PlayerSkillHint"
	_tip.z_index = 6
	add_child(_tip)
	var column := VBoxContainer.new() # 正文自动换行，整体高度随当前技能说明变化。
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = TIP_WIDTH
	column.add_theme_constant_override("separation", 5)
	_tip.add_child(column)
	_tip_title = _tip_label(column, 21, Color("ffe4ae"))
	_tip_status = _tip_label(column, 16, Color("ddc08d"))
	_tip_body = _tip_label(column, 18, HoverTip.TEXT_COLOR)
	_tip.resized.connect(_place_hint)
	_tip.hide()

## 在 [param parent] 创建 [param point_size] 号、[param ink] 色的换行说明。
static func _tip_label(parent: VBoxContainer, point_size: int, ink: Color) -> Label:
	var label := Label.new() # 提示不拦截底层鼠标。
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 提示隐藏时也按最终列宽测量换行，避免首次显示被撑高。
	label.custom_maximum_size.x = TIP_WIDTH
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", point_size)
	label.add_theme_color_override("font_color", ink)
	parent.add_child(label)
	return label

## 指针进入 [param index] 的图标后，延迟打开对应提示。
func _queue_hint(index: int) -> void:
	if _pinned and _target == index:
		return
	dismiss_hint()
	_target = index
	_hover.start()

## 指针移出 [param index] 时，收起只由悬停触发的提示。
func _leave(index: int) -> void:
	if _target == index and not _pinned:
		dismiss_hint()

## 点按或键盘确认 [param index] 时即刻开合相同提示。
func _toggle_hint(index: int) -> void:
	if _pinned and _target == index:
		dismiss_hint()
		return
	dismiss_hint()
	_target = index
	_pinned = true
	set_process_input(true)
	_show_hint()

## [param event] 点到其他区域时收起已固定的提示，仍允许底层接收该操作。
func _input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed():
		var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position # 点击转换为图标条的坐标。
		if not _slots[_target].button.get_rect().has_point(point):
			dismiss_hint()

## 从当前技能的真实等级生成提示，未解锁时显示一级效果。
func _show_hint() -> void:
	if _target < 0 or _target >= _specs.size() or not is_visible_in_tree():
		dismiss_hint()
		return
	var spec: Dictionary = _specs[_target] # 提示与图标共享目录条目。
	var slot: Slot = _slots[_target] # 使用当前实存等级和定义。
	var detail: Dictionary = CharacterSkillCatalog.presentation(spec, slot.rank, slot.definition) # 目录负责未解锁的一级预览。
	_tip_title.text = slot.button.accessibility_name
	_tip_status.text = _status(spec, slot.rank)
	var cooldown: float = detail.get("cooldown", 0.0) # 被动和无冷却效果只显示状态。
	if cooldown > 0.0:
		_tip_status.text += Global.localization.revision_text("ui.adventure.ui.player_character_skills._show_hint", " · 冷却 %s 秒") % String.num(cooldown, 2).trim_suffix(".0")
	_tip_body.text = str(detail.get("description", ""))
	if Global.mobile.enabled:
		# 点击仅查看技能。复用目录已经解析的等级、冷却和说明，没有额外的技能触发入口。
		Global.mobile.reading.show_text(self, _tip_title.text, (_tip_status.text + "\n\n" + _tip_body.text).strip_edges())
		dismiss_hint()
		return
	_tip_body.visible = not _tip_body.text.is_empty()
	_tip.reset_size()
	_tip.show()
	_place_hint()

## 将提示放在当前图标上方，并限制在左卡的横向范围。
func _place_hint() -> void:
	if _target < 0 or not _tip.visible:
		return
	var anchor: float = _slots[_target].button.get_rect().get_center().x # 以图标中心向上对齐。
	_tip.position = Vector2(clampf(anchor - _tip.size.x * 0.5, 0.0, maxf(0.0, size.x - _tip.size.x)),
		-_tip.size.y - 8.0)

## [param spec] 的类型与 [param rank] 的档案状态只出现在提示和可访问描述中。
static func _status(spec: Dictionary, rank: int) -> String:
	var kind: String = "主动" if spec.trigger == CharacterSkillRoster.Trigger.ACTIVE else "被动" # 类型来自角色目录。
	if spec.get("growth") == CharacterSkillRoster.Growth.FIXED:
		return "%s · 固定技能" % kind
	if spec.get("growth") == CharacterSkillRoster.Growth.VICTORY:
		return "%s · %d 级 · 胜场成长" % [kind, rank]
	return "%s · %s" % [kind, "未解锁 · 1 级预览" if rank == 0 else "%d 级" % rank]

## 用 [param fill]、[param rim] 和 [param radius] 制作同类图标共用的底框或焦点框。
static func _slot_style(fill: Color, rim: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new() # 铜边底板由五个图标共享。
	style.bg_color = fill
	style.border_color = rim
	style.set_corner_radius_all(radius)
	style.set_border_width_all(1)
	return style
