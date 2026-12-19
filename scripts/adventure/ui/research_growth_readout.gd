## 选中技能的铜面印章、等级刻度和数值预览。长说明由明确的详情按钮展开。
extends Control

## 指标文字在查找两档数值之后翻译，不改变匹配键或实际读数。
const SkillText = preload("res://scripts/localization/skill_text.gd")

## 羊皮纸和文字沿用研究所的视觉入口。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 技能、触发和读数使用同一套图章。
const Glyph = preload("res://scripts/adventure/ui/research_growth_glyph.gd")
## 当前和下一等级的共用刻度。
const RankTrack = preload("res://scripts/adventure/ui/research_growth_rank_track.gd")
## 游戏原生滚动与铜色滚动条共用的内容组件。
const ContentScroll = preload("res://scripts/ui/content_scroll.gd")
## 说明标题与当前值的深墨，保证羊皮纸上的对比度。
const INK := Color("382719")
## 下一档数值使用更深的绿，方向同时以实体箭头表示。
const NEXT_INK := Color("284a30")
## 读数铭牌与信息栏两侧的距离，单位为设计像素。
const METRIC_INSET: float = 23.0
## 在数值之前给指标图章预留的设计宽度。
const METRIC_ICON_ZONE: float = 67.0
## 指标名称所在的独立列宽。
const METRIC_NAME_WIDTH: float = 95.0
## 最后一个数值与铜框右沿之间的留白。
const METRIC_RIGHT_PAD: float = 15.0
## 比较时给箭头留出中槽，让两个文字栏等宽。
const METRIC_COMPARE_GAP: float = 36.0
## 一个数值成分占用的设计行高。
const METRIC_LINE_HEIGHT: float = 46.0
## 铭牌内侧上下边距。
const METRIC_VERTICAL_PAD: float = 8.0
## 效果铭牌与冷却铭牌的间距。
const METRIC_ROW_GAP: float = 12.0
## 短读数使用的最大字号，长读数只在同一个成分对内等比收小。
const METRIC_FONT_SIZE: int = 39
## 目录没有量化指标时的只读空值。
const NO_METRICS: Dictionary[String, String] = {}

## 同一指标的名字、当前值和下一档值共享一条基线。
class MetricLine:
	## 指标名称，来自目录或主动效果的读数键。
	var heading: Label
	## 当前档位的已格式化数值。
	var before: Label
	## 下一档位的已格式化数值。
	var after: Label

## 以图标和数字表达同一指标的当前和下一值。
class Metric:
	## 同一效果的所有成分共用一块铜边底槽。
	var root: Panel
	## 指标类型，如冷却或治疗。
	var symbol: ResearchGrowthGlyph
	## 过渡箭头。
	var arrow: ResearchGrowthGlyph
	## 指标名称与两侧数值节点，换选时复用。
	var lines: Array[MetricLine] = []

## 标题仍给不熟悉图章的玩家一个很短的落点。
var _heading: Label
## 可通过键盘、手柄或触摸打开完整说明。
var _details_button: Button
## 详情按钮上在信息和关闭之间切换的图章。
var _details_mark: ResearchGrowthGlyph
## 默认打开的视觉预览层。
var _visual: Control
## 主图章的压纹底座。
var _plate: Control
## 原技能的小图标。
var _icon: TextureRect
## 新技能的类型图章。
var _glyph: ResearchGrowthGlyph
## 被动触发时机的小徽记。
var _trigger: ResearchGrowthGlyph
## 当前及下一等级。
var _track: RankTrack
## 当前状态列名，满级时居中于整块读数区域。
var _before_caption: Label
## 待取得的等级列名，仅在存在升级目标时显示。
var _after_caption: Label
## 量化信息超出可见高度时仍能在原位继续阅读。
var _metric_scroll: ScrollContainer
## 所有铭牌共用的滚动内容坐标系。
var _metric_rows: Control
## 效果和冷却各占一块铭牌，按实际成分数叠放。
var _metrics: Array[Metric] = []
## 显式展开的文字详情层。
var _details: ScrollContainer
## 按宽度自动换行的完整原始说明。
var _body: Label
## 铜盘随当前角色变换的辅色。
var _tone: Color = Color("d9aa65")
## 当前技能入场或详情切换的单次补间。
var _transition: Tween

## 构建静态版式。位置使用传入的独立信息栏宽高。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heading = Art.label(self, "", Vector2(13, 6), Vector2(size.x - 94.0, 64), 40, INK)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_details_button = Button.new()
	_details_button.name = "GrowthSkillDetails"
	_details_button.position = Vector2(size.x - 73.0, 13.0)
	_details_button.size = Vector2(56, 54)
	if Global.mobile.enabled:
		_details_button.size = Vector2(74, 70)
		_details_button.position = Vector2(size.x - 84, 4)
	_details_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus"]: # 圆形铜框与研究所问号按钮相呼应。
		var face := StyleBoxFlat.new() # 各态独立配色，键盘聚焦也有高亮。
		face.set_corner_radius_all(25)
		face.set_border_width_all(2)
		face.bg_color = Color("553922") if state == &"normal" else Color("745131")
		face.border_color = Color("e0ae67") if state == &"normal" else Color("fff1ac")
		_details_button.add_theme_stylebox_override(state, face)
	_details_button.pressed.connect(_toggle_details)
	add_child(_details_button)
	_details_mark = Glyph.mount(_details_button, Rect2(16, 14, 42, 42) if Global.mobile.enabled else Rect2(10, 9, 36, 36), Glyph.Kind.INFO)
	_visual = Control.new()
	_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visual.size = size
	add_child(_visual)
	_plate = Control.new()
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.draw.connect(_draw_plate)
	_plate.size = size
	_visual.add_child(_plate)
	var emblem := Rect2(Vector2(size.x * 0.5 - 68.0, 123.0), Vector2(136, 136)) # 同一中心显示原技能或作用图章。
	_icon = Art.image(_visual, "", emblem.position, emblem.size)
	_glyph = Glyph.mount(_visual, emblem, Glyph.Kind.STAR)
	_trigger = Glyph.mount(_visual, Rect2(size.x - 104.0, 245, 48, 48), Glyph.Kind.SHIELD)
	_track = RankTrack.new()
	_track.position = Vector2(43, 304)
	_track.size = Vector2(size.x - 86.0, 68)
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visual.add_child(_track)
	_before_caption = _build_metric_label(_visual, 22, Color("64462e"))
	_after_caption = _build_metric_label(_visual, 22, NEXT_INK)
	_metric_scroll = ContentScroll.new()
	_metric_scroll.position = Vector2(METRIC_INSET, _track.position.y + _track.size.y + 39.0)
	_visual.add_child(_metric_scroll)
	var scrollbar_width: float = _metric_scroll.get_v_scroll_bar().get_combined_minimum_size().x # 预留原生滚动条宽度，两列不会因显示滚动条而移位。
	_metric_scroll.size = Vector2(_metric_panel_width() + scrollbar_width, size.y - _metric_scroll.position.y - 5.0)
	_metric_rows = Control.new()
	_metric_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_metric_rows.custom_minimum_size.x = _metric_panel_width()
	_metric_scroll.add_child(_metric_rows)
	_metrics.append(_build_metric())
	_metrics.append(_build_metric())
	_details = ContentScroll.new() if Global.mobile.enabled else ScrollContainer.new()
	_details.position = Vector2(18, 88)
	_details.size = size - Vector2(36, 115)
	_details.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_details)
	_body = Art.label(_details, "", Vector2.ZERO, Vector2.ZERO, 30, INK)
	if Global.mobile.enabled:
		_body.add_theme_font_size_override("font_size", Global.mobile.font_size(30, 31, 41))
	_body.clip_text = false
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.custom_minimum_size.x = _details.size.x - 22.0
	_set_details(false)

## 根据已校验的 [param offer]、当前技能的独立 [param definition] 与 [param tone] 投影当前和下一等级。
## [param changed] 为 true 时快速换页，并关闭上一技能的长说明。
func present(offer: Dictionary, definition: CharacterSkillDefinition, tone: Color, changed: bool) -> void:
	visible = offer.has("spec")
	if not visible:
		return
	var spec: Dictionary = offer.spec # 技能机制使用既有目录枚举，所有数值仍来自真实报价。
	var rank: int = offer.rank # 0 表示未学习，效果预览使用下一等级。
	var next: int = offer.next_rank # 满级时等于当前等级。
	var current: Dictionary = CharacterSkillCatalog.presentation(spec, rank, definition) # 完整说明与等级冷却。
	var later: Dictionary = CharacterSkillCatalog.presentation(spec, next, definition) # 与实际将取得的等级一致。
	var passive: bool = spec.trigger != CharacterSkillRoster.Trigger.ACTIVE # 影响类型及触发图章。
	_tone = tone
	_heading.text = str(current.get("name", ""))
	_icon.texture = CharacterSkillCatalog.preview_icon(spec, definition)
	_icon.visible = _icon.texture != null
	_glyph.visible = not _icon.visible
	_glyph.set_glyph(Glyph.for_effect(spec.effect), tone.lerp(Color("fff1b6"), 0.38))
	_trigger.visible = passive
	_trigger.set_glyph(_trigger_glyph(spec.trigger), Color("d0edb5"))
	if changed:
		_track.clear_flash()
	_track.present(rank, next)
	var row: int = 0 # 剩余铭牌依次承接效果量和主动冷却。
	var row_top: float = 0.0 # 以滚动区域的顶端作为首块铭牌的起点。
	var compare: bool = next > rank # 满级同一档合成一列，未学习仍与可获得的第一级比较。
	var current_amount: Dictionary[String, String] = current.get("metrics", NO_METRICS) # 目录提供当前档的具名量化效果。
	var next_amount: Dictionary[String, String] = later.get("metrics", NO_METRICS) # 下一档用同一组名称与当前配对。
	if not current_amount.is_empty() or (compare and not next_amount.is_empty()):
		row_top = _set_metric(_metrics[row], Glyph.for_effect(spec.effect), current_amount, next_amount, rank > 0, compare, row_top)
		row += 1
	if not passive and current.has("cooldown"):
		var current_clock: Dictionary[String, String] = {"冷却": _seconds(current.cooldown)} # 冷却同样作为具名读数。
		var next_clock: Dictionary[String, String] = {"冷却": _seconds(later.cooldown)} # 源为同一等级目录。
		row_top = _set_metric(_metrics[row], Glyph.Kind.CLOCK, current_clock, next_clock, rank > 0, compare, row_top)
		row += 1
	for unused: int in range(row, _metrics.size()): # 没有读数的旧技能只显示实际存在的铭牌。
		_metrics[unused].root.hide()
	_present_metric_captions(rank, compare, row > 0)
	_metric_scroll.visible = row > 0
	_metric_rows.custom_minimum_size.y = maxf(0.0, row_top - METRIC_ROW_GAP)
	if changed:
		_metric_scroll.scroll_vertical = 0
	var timing: String = _trigger_description(spec.trigger) # 辅助说明和可访问提示保留完整语义。
	var rank_desc: String = "未学习。效果预览为 1 级。" if rank == 0 else "第 %d 级，共 %d 级。" % [rank, CharacterSkillRoster.MAX_RANK]
	var description: String = str(current.get("description", "")) # 初始技能按资源保存完整原文。
	var currency: String = str(ItemRegistry.get_item_definition(offer.crystal_id).get("name", "")) # 详情保留材料身份。
	var notes := PackedStringArray([rank_desc, description]) # 常态界面优先易读，完整数值面向主动查询。
	if not passive and current.has("cooldown"):
		notes.append(_clock_note(current.cooldown, later.cooldown, rank, next))
	notes.append("可在天梯商店兑换%s。" % currency)
	_body.text = "\n\n".join(notes)
	_details_button.accessibility_description = "%s。%s%s" % [_heading.text, rank_desc, timing]
	_plate.queue_redraw()
	if changed:
		_set_details(false)
		_reveal(_visual)

## 有说明展开时返回 true，并恢复当前技能的图形预览和按钮焦点。
func close_details() -> bool:
	if not visible or not _details.visible:
		return false
	_set_details(false)
	_reveal(_visual)
	_details_button.grab_focus()
	return true

## 通知当前刻度，成功时点亮刚获得的等级。
func emphasize_gain() -> void:
	_track.light_latest()

## 创建可容纳多个成分的数值铭牌。选中技能时再决定其高度和内容。
func _build_metric() -> Metric:
	var metric := Metric.new() # 同一效果的成分共享图章和箭头。
	metric.root = Panel.new()
	metric.root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_metric_rows.add_child(metric.root)
	var border := StyleBoxFlat.new() # 内容的纹理仍主要由底下的羊皮纸提供。
	border.bg_color = Color("4d351e20")
	border.border_color = Color("92683b7c")
	border.set_corner_radius_all(18)
	border.set_border_width_all(2)
	metric.root.add_theme_stylebox_override("panel", border)
	metric.symbol = Glyph.mount(metric.root, Rect2(13, 0, 42, 42), Glyph.Kind.CLOCK, Color("ffe1a4"))
	metric.arrow = Glyph.mount(metric.root, Rect2(0, 0, 34, 34), Glyph.Kind.CHEVRON, Color("d2a251"))
	return metric

## 为 [param parent] 建立使用 [param font_size] 和 [param ink] 的居中读数文字。
func _build_metric_label(parent: Control, font_size: int, ink: Color) -> Label:
	var label: Label = Art.label(parent, "", Vector2.ZERO, Vector2.ZERO, font_size, ink) # 沿用羊皮纸文字的阴影与颜色。
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.clip_text = false
	return label

## 以 [param rank]、[param compare] 命名共用列，只有 [param shown] 为真时显示。
func _present_metric_captions(rank: int, compare: bool, shown: bool) -> void:
	var column: float = _metric_column_width(compare) # 和铭牌的数值使用完全相同的栏宽。
	var left: float = METRIC_INSET + METRIC_ICON_ZONE + METRIC_NAME_WIDTH # 列名对齐数值，指标名另占一列。
	var top: float = _track.position.y + _track.size.y + 5.0 # 贴近刻度下沿并留出到铭牌的间距。
	_before_caption.text = (Global.localization.revision_text("ui.adventure.ui.research_growth_readout._present_metric_captions", "未学习") if rank == 0 else Global.localization.revision_text("ui.adventure.ui.research_growth_readout._present_metric_captions", "当前")) if compare else Global.localization.revision_text("ui.adventure.ui.research_growth_readout._present_metric_captions", "满级")
	_before_caption.position = Vector2(left, top)
	_before_caption.size = Vector2(column, 26.0)
	_before_caption.visible = shown
	_after_caption.text = Global.localization.revision_text("ui.adventure.ui.research_growth_readout._present_metric_captions", "第 1 级") if rank == 0 else Global.localization.revision_text("ui.adventure.ui.research_growth_readout._present_metric_captions", "下一级")
	_after_caption.position = Vector2(left + column + METRIC_COMPARE_GAP, top)
	_after_caption.size = Vector2(column, 26.0)
	_after_caption.visible = shown and compare

## 由 [param compare] 决定是等宽的两列，还是占据整个读数区域的一列。
func _metric_column_width(compare: bool) -> float:
	var span: float = _metric_panel_width() - METRIC_ICON_ZONE - METRIC_NAME_WIDTH - METRIC_RIGHT_PAD # 铜框内不占名称和图章的宽度。
	return (span - METRIC_COMPARE_GAP) * 0.5 if compare else span

## 返回与滚动条可见性无关的铜框设计宽度。
func _metric_panel_width() -> float:
	return size.x - METRIC_INSET * 2.0

## 在 [param top] 为 [param metric] 填入 [param symbol] 与具名 [param before]。
## [param learned] 为假时左列占位，[param compare] 为真时按名称接入 [param after]。
## 返回下一块铭牌在滚动内容中的起点。
func _set_metric(metric: Metric, symbol: Glyph.Kind, before: Dictionary[String, String], after: Dictionary[String, String],
		learned: bool, compare: bool, top: float) -> float:
	var names: Array[String] = [] # 保留当前档的目录顺序，附上仅下一档出现的指标。
	names.assign(before.keys())
	if compare:
		for metric_name: String in after: # 次序改变时仍由稳定的名称配对。
			if not before.has(metric_name):
				names.append(metric_name)
	var column: float = _metric_column_width(compare) # 当前和下一级使用同一有效宽度。
	var left: float = METRIC_ICON_ZONE + METRIC_NAME_WIDTH # 名称之后才是当前档数值。
	var right: float = left + column + METRIC_COMPARE_GAP # 下一栏与中间箭头之间有固定间隔。
	metric.root.position.y = top
	metric.root.size = Vector2(_metric_panel_width(), METRIC_LINE_HEIGHT * names.size() + METRIC_VERTICAL_PAD * 2.0)
	metric.symbol.position.y = (metric.root.size.y - metric.symbol.size.y) * 0.5
	metric.symbol.set_glyph(symbol, Color("ffe1a4"))
	metric.arrow.position = Vector2(left + column + (METRIC_COMPARE_GAP - metric.arrow.size.x) * 0.5,
		(metric.root.size.y - metric.arrow.size.y) * 0.5)
	metric.arrow.visible = compare
	while metric.lines.size() < names.size():
		var line := MetricLine.new() # 三个标签属于同一行，复用时一起换值和隐藏。
		line.heading = _build_metric_label(metric.root, 22, Color("64462e"))
		line.heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		line.before = _build_metric_label(metric.root, METRIC_FONT_SIZE, INK)
		line.after = _build_metric_label(metric.root, METRIC_FONT_SIZE, NEXT_INK)
		metric.lines.append(line)
	for i: int in names.size(): # 一项指标的两个数值始终位于同一行、同字号。
		var metric_name: String = names[i] # 同时用于标签和对两侧源数值的查询。
		var now: String = before.get(metric_name, "—") if learned else "—" # 未学或此档缺少指标时占位。
		var later: String = after.get(metric_name, "—") if compare else "" # 满级的唯一定值不受下一档宽度影响。
		var line: MetricLine = metric.lines[i] # 名称与两侧的读数节点。
		var face: Font = line.before.get_theme_font("font") # 使用实际皮肤字体测量宽度。
		var font_size: int = _metric_font_size(face, now, later, column) # 同时量两侧，避免各自缩放造成层级错位。
		var metric_caption: String = SkillText.metric_caption(metric_name) # 仅用于排字，前后档仍使用同一原始指标键。
		var heading_size: int = _metric_font_size(face, metric_caption, "", METRIC_NAME_WIDTH, 22) # 名称列也能按内容收小。
		var y: float = METRIC_VERTICAL_PAD + METRIC_LINE_HEIGHT * i # 各成分逐行叠放。
		_place_metric_value(line.heading, metric_caption, heading_size, Rect2(METRIC_ICON_ZONE, y, METRIC_NAME_WIDTH, METRIC_LINE_HEIGHT))
		_place_metric_value(line.before, now, font_size, Rect2(left, y, column, METRIC_LINE_HEIGHT))
		if compare:
			_place_metric_value(line.after, later, font_size, Rect2(right, y, column, METRIC_LINE_HEIGHT))
		else:
			line.after.hide()
	for i: int in range(names.size(), metric.lines.size()): # 复用节点时隐藏上一技能多出的指标。
		metric.lines[i].heading.hide()
		metric.lines[i].before.hide()
		metric.lines[i].after.hide()
	metric.root.show()
	return top + metric.root.size.y + METRIC_ROW_GAP

## 将 [param label] 放进 [param bounds]，用已验过宽度的 [param font_size] 显示 [param value]。
static func _place_metric_value(label: Label, value: String, font_size: int, bounds: Rect2) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.text = value
	label.position = bounds.position
	label.size = bounds.size
	label.show()

## 按 [param face] 的实际宽度返回 [param now]、[param later] 同时容纳于 [param column] 的最大字号。
## [param preferred] 是当前文字层级使用的标准字号。
static func _metric_font_size(face: Font, now: String, later: String, column: float, preferred: int = METRIC_FONT_SIZE) -> int:
	for font_size: int in range(preferred, 0, -1): # 优先保留大数字；中文、标点和数字由同一字体测量。
		var current_width: float = face.get_string_size(now, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x # 当前值的排版宽度。
		var next_width: float = face.get_string_size(later, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x # 下一档同成分的排版宽度。
		if maxf(current_width, next_width) <= column - 6.0:
			return font_size
	return 1

## 将 [param seconds] 转换为简短的游戏秒读数。
static func _seconds(seconds: float) -> String:
	return String.num(seconds, 1).trim_suffix(".0") + "s"

## 完整说明保留 [param current] 和 [param later] 的百分之一秒精度。
## [param rank]、[param next] 区分未学、可升及满级。
static func _clock_note(current: float, later: float, rank: int, next: int) -> String:
	var now: String = String.num(current, 2) # 显式详情不使用图形行的一位小数。
	var after: String = String.num(later, 2) # 同一等级目录的下一档冷却。
	if rank == 0:
		return "学会后冷却 %s 秒。" % after
	return "冷却 %s → %s 秒。" % [now, after] if next > rank else "冷却 %s 秒。" % now

## 根据 [param trigger] 选择三种可辨认的被动触发徽章。
static func _trigger_glyph(trigger: CharacterSkillRoster.Trigger) -> Glyph.Kind:
	match trigger:
		CharacterSkillRoster.Trigger.START:
			return Glyph.Kind.FLAG
		CharacterSkillRoster.Trigger.CAST:
			return Glyph.Kind.BOLT
		CharacterSkillRoster.Trigger.PERSISTENT:
			return Glyph.Kind.STAR
		CharacterSkillRoster.Trigger.PERIODIC:
			return Glyph.Kind.CLOCK
	return Glyph.Kind.CLOCK

## 用简短文字补足 [param trigger] 的无障碍语义。
static func _trigger_description(trigger: CharacterSkillRoster.Trigger) -> String:
	match trigger:
		CharacterSkillRoster.Trigger.START:
			return "触发时机为本场开战。"
		CharacterSkillRoster.Trigger.CAST:
			return "触发时机为成功施放主动技能。"
		CharacterSkillRoster.Trigger.COOLDOWN:
			return "持续影响主动技能冷却。"
		CharacterSkillRoster.Trigger.PERSISTENT:
			return "学习后在该角色出战时持续生效。"
		CharacterSkillRoster.Trigger.PERIODIC:
			return "学习后按战斗时间定期生效。"
	return ""

## 由原生详情按钮切换长说明，不改变当前报价。
func _toggle_details() -> void:
	SoundManager.play_other_SFX(&"tap")
	_set_details(not _details.visible)
	_reveal(_details if _details.visible else _visual)

## [param shown] 为 true 时显示说明，保留标题和返回按钮。
func _set_details(shown: bool) -> void:
	_details.visible = shown
	_visual.visible = not shown
	_details_mark.set_glyph(Glyph.Kind.CROSS if shown else Glyph.Kind.INFO, Color("ffe4a9"))
	_details_button.tooltip_text = Global.localization.revision_text("ui.adventure.ui.research_growth_readout._set_details", "关闭说明") if shown else Global.localization.revision_text("ui.adventure.ui.research_growth_readout._set_details", "技能说明")
	_details_button.accessibility_name = _details_button.tooltip_text
	_details.scroll_vertical = 0

## 以短促的浮入显示 [param layer]，连续切换时替换旧动画。
func _reveal(layer: Control) -> void:
	if _transition != null:
		_transition.kill()
	layer.modulate.a = 0.53
	_transition = create_tween()
	_transition.tween_property(layer, "modulate:a", 1.0, 0.19).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## 画出黄铜铭牌圆座与刻度底线，动作时机小章与选中技能共色。
func _draw_plate() -> void:
	var center := Vector2(size.x * 0.5, 191) # 和实际技能图标同心。
	var brass: Color = _tone.lerp(Color("be8d4b"), 0.50) # 饰面与角色色相呼应。
	_plate.draw_line(Vector2(27, 78), Vector2(size.x - 27, 78), Color("986c427c"), 2.0, true)
	_plate.draw_circle(center + Vector2(0, 8), 103, Color("57412463"), true, -1.0, true)
	_plate.draw_circle(center, 102, Color("6e4829"), true, -1.0, true)
	_plate.draw_circle(center, 93, Color("383c30"), true, -1.0, true)
	_plate.draw_circle(center, 82, Color("464537"), true, -1.0, true)
	_plate.draw_arc(center, 98, 0.0, TAU, 64, brass, 5.0, true)
	_plate.draw_arc(center, 88, PI * 1.03, PI * 1.97, 40, Color(brass, 0.58), 2.0, true)
	for i: int in range(4): # 圆座的四颗铜铆钉跟随圆弧暖光。
		var at := center + Vector2.UP.rotated(PI * (float(i) * 0.5 + 0.25)) * 98.0 # 固定四向。
		_plate.draw_circle(at, 2.8, Color("ffdfa0"), true, -1.0, true)
	if _trigger.visible:
		var at: Vector2 = _trigger.position + _trigger.size * 0.5 # 被动触发徽章的深色底。
		_plate.draw_circle(at, 28, Color("414d38"), true, -1.0, true)
		_plate.draw_arc(at, 28, 0.0, TAU, 28, Color("bdae6e"), 2.4, true)
