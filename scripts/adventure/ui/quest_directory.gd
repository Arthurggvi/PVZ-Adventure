## 任务目录的纯展示层：分类、状态、选择与折叠，不读取或写入玩家存档。
extends "res://scripts/adventure/ui/quest_directory_skin.gd"

## 本地化仅用于展示，不改写原始身份及规则。
const QuestText = preload("res://scripts/localization/quest_text.gd")

var _rows: Dictionary = {}
var _sections: Dictionary = {}
var _selected_id := ""

## 更新任务行，保留未变化的控件与滚动位置。
func rebuild(tasks: Array[Dictionary], groups: Array, expanded: Dictionary, selected: String, on_select: Callable) -> void:
	add_theme_constant_override("separation", 10)
	_prepare_styles()
	var by_group: Dictionary = {}
	var current: Dictionary = {}
	for task: Dictionary in tasks:
		current[str(task.id)] = task
		if not by_group.has(task.group):
			by_group[task.group] = []
		by_group[task.group].append(task)
	# 仅移除失效记录或展示状态变化的行。
	for id: String in _rows.keys():
		var entry: Dictionary = _rows[id]
		var task: Dictionary = current.get(id, {})
		if task.is_empty() or task.title != entry.title or task.status != entry.status or task.get("choice_pending", false) != entry.pending:
			var row: Button = entry.button
			row.get_parent().remove_child(row)
			row.queue_free()
			_rows.erase(id)
	for group: String in _sections.keys():
		if group not in groups:
			var section: VBoxContainer = _sections[group].section
			remove_child(section)
			section.queue_free()
			_sections.erase(group)
	for index: int in groups.size():
		var group: String = groups[index]
		if not _sections.has(group):
			_add_group(group, expanded)
		var entry: Dictionary = _sections[group]
		var section: VBoxContainer = entry.section
		if section.get_index() != index:
			move_child(section, index)
		var members: Array = by_group.get(group, [])
		_update_group(entry, members, expanded, group)
		var entries: VBoxContainer = entry.entries
		for i: int in members.size():
			var task: Dictionary = members[i]
			var id: String = task.id
			if not _rows.has(id):
				_add_row(entries, task, on_select)
			var row: Button = _rows[id].button
			if row.get_parent() != entries:
				row.reparent(entries, false)
			if row.get_index() != i:
				entries.move_child(row, i)
	select(selected)

## 切换选择时只更新新旧两行。
func select(id: String) -> void:
	if id == _selected_id:
		return
	_style_row(_selected_id, false)
	_selected_id = id
	_style_row(id, true)

func _style_row(id: String, selected: bool) -> void:
	if not _rows.has(id):
		return
	var row: Button = _rows[id].button
	var styles: Dictionary = _styles["selected" if selected else "row"]
	for state: String in styles:
		row.add_theme_stylebox_override(state, styles[state])

## 每组只创建一次，在原控件更新数量和折叠状态。
func _add_group(group: String, expanded: Dictionary) -> void:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 2)
	add_child(section)
	var header := _button(QuestText.group_caption(group), GROUP_HEIGHT)
	for state: String in _styles.header:
		header.add_theme_stylebox_override(state, _styles.header[state])
	section.add_child(header)
	var line := _content(header, 9, 9)
	var color: Color = ARCHIVE if QuestText.group_id(group) == "completed" else MUTED
	line.add_child(_glyph(QuestText.group_id(group), color))
	line.add_child(_label(QuestText.group_caption(group), 20, color))
	var rule := ColorRect.new()
	rule.color = RULE
	rule.custom_minimum_size.y = 1
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(rule)
	var count := _label("", 17, color)
	line.add_child(count)
	var arrow := _glyph("arrow", color)
	line.add_child(arrow)
	var entries := VBoxContainer.new()
	entries.add_theme_constant_override("separation", 1)
	section.add_child(entries)
	_sections[group] = {"section": section, "header": header, "count": count,
		"arrow": arrow, "entries": entries, "color": color}
	header.pressed.connect(func():
		expanded[group] = not entries.visible
		entries.visible = expanded[group]
		arrow.set_meta("expanded", entries.visible)
		arrow.queue_redraw()
		if entries.visible:
			entries.modulate.a = 0.0
			entries.create_tween().tween_property(entries, "modulate:a", 1.0, 0.15)
		SoundManager.play_other_SFX(&"tap"))

func _update_group(entry: Dictionary, members: Array, expanded: Dictionary, group: String) -> void:
	var disabled: bool = members.is_empty()
	var ready := 0
	for task: Dictionary in members:
		if task.status == "complete":
			ready += 1
	var header: Button = entry.header
	var count: Label = entry.count
	var entries: VBoxContainer = entry.entries
	var arrow: Control = entry.arrow
	header.disabled = disabled
	count.visible = not disabled
	count.text = Global.localization.format_text("quest.group.claimable_count", "{count} 可领", {"count": ready}) if ready > 0 else str(members.size())
	count.add_theme_color_override("font_color", CLAIM if ready > 0 else entry.color)
	var unfolded: bool = not disabled and bool(expanded.get(group, false))
	entries.visible = unfolded
	arrow.visible = not disabled
	if not arrow.has_meta("expanded") or arrow.get_meta("expanded") != unfolded:
		arrow.set_meta("expanded", unfolded)
		arrow.queue_redraw()

## 标题与奖励状态分别占据弹性及固定区域，长标题省略但可在详情阅读全文。
func _add_row(parent: VBoxContainer, task: Dictionary, on_select: Callable) -> void:
	var row := _button(str(task.title), ROW_HEIGHT)
	parent.add_child(row)
	var content := _content(row, 24, 10)
	var claimed: bool = task.status == "claimed"
	var title := _label(str(task.title), 23, ARCHIVE if claimed else INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	content.add_child(title)
	if task.status == "complete":
		content.add_child(_glyph("gift", CLAIM))
		content.add_child(_label(Global.localization.text("quest.status.claimable", "可领取"), 17, CLAIM))
	elif task.get("choice_pending", false):
		content.add_child(_label(Global.localization.revision_text("ui.adventure.ui.quest_directory._add_row", "待选书"), 17, CLAIM))
	elif claimed:
		content.add_child(_glyph("check", ARCHIVE))
	row.pressed.connect(on_select.bind(str(task.id)))
	_rows[str(task.id)] = {"button": row, "title": task.title, "status": task.status, "pending": task.get("choice_pending", false)}
	_style_row(str(task.id), str(task.id) == _selected_id)


## 展开后将 [param id] 的真实行滚入目录，不模拟点击或领奖。
func reveal(id: String) -> void:
	if _rows.has(id) and get_parent() is ScrollContainer:
		get_parent().ensure_control_visible.call_deferred(_rows[id].button)
