## 状态档案先讲作用与适用范围，示例演示由玩家主动启动。
extends Control

## 保留图鉴原有的状态名称和规则翻译。
const BuffText = preload("res://scripts/localization/buff_text.gd")
## 状态条目的唯一展示目录。
const Data = preload("res://scripts/adventure/ui/buff_almanac_data.gd")
## 图鉴各页共用正文和控件层级。
const Style = preload("res://scripts/adventure/ui/almanac_style.gd")
## 以独立子视口呈现示例，不接入战斗或存档。
const Preview = preload("res://scripts/adventure/ui/buff_almanac_preview.gd")

## 由图鉴宿主传入的临时目录编号。
var type_id := 0
## 当前详情持有的准备依赖；切换条目时随页面回收。
var prepared_resources: Array[Resource] = []
## 当前条目的规则与演示快照。
var _entry: Dictionary = {}
## 打开时首先展示的状态规则区。
var _reading: ScrollContainer
## 玩家切入后才可使用的演示区。
var _demo: Control
## 说明页签用于同步真实选择态。
var _read_tab: Button
## 演示页签用于同步真实选择态。
var _demo_tab: Button
## 演示区的安静底面及活动视口。
var _stage: Panel
## 本次演示对象，切回说明时彻底释放。
var _preview: Preview
## 播放按钮在首次播放后提供重播。
var _play: Button
## 演示曾启动时提供停止。
var _stop_button: Button
## 演示是否正在播放的简短反馈。
var _playback_hint: Label

## 建立名称、类别、说明与演示两个层级，默认没有移动内容。
func _ready() -> void:
	size = Style.DETAIL_SIZE
	_entry = Data.profile(type_id)
	if _entry.is_empty():
		Style.label(self, Rect2(0, 3, 900, 60), Global.localization.text("buff.ui.unavailable", "该效果暂无资料"), Style.SECTION_SIZE, Style.MUTED)
		return
	Style.header(self, BuffText.field(_entry, "title", str(_entry.title)), BuffText.field(_entry, "category", str(_entry.category)), Style.BUFF_ACCENT)
	_read_tab = Style.tab(self, Rect2(0, Style.TAB_Y, 146, 41), Global.localization.text("buff.ui.overview", "效果说明"), _open_page.bind(false), Style.BUFF_ACCENT)
	_demo_tab = Style.tab(self, Rect2(157, Style.TAB_Y, 146, 41), Global.localization.text("buff.ui.preview", "效果演示"), _open_page.bind(true), Style.BUFF_ACCENT)
	_build_description()
	_build_demo()
	_show_demo(false)

## 有正文才能完成首阅；非法目录编号只会显示不可用提示。
func has_readable_details() -> bool:
	return _reading != null

## 摘要和读数并排，所有状态的具体条目都沿同一主题列向下扫读。
func _build_description() -> void:
	_reading = Style.scroll(self, Style.CONTENT)
	var contents: VBoxContainer = Style.reading_column(_reading, 26) # 摘要和规则面之间留出段距，组内用行线扫读。
	var stats: Dictionary = _entry.get("stats", {}) # 数值直接取状态目录。
	var summary: String = BuffText.field(_entry, "summary", str(_entry.get("summary", ""))) # 不以数字槽替代完整效果说明。
	if stats.is_empty():
		Style.prose(contents, summary, Style.BODY_SIZE + 1)
	else:
		var fields: int = mini(3, stats.size()) # 现有条目通常有两到三个读数；更多时自然加行。
		var split: Array[VBoxContainer] = Style.reading_split(contents, 460 if fields == 3 else Style.ASIDE_WIDTH) # 三项读数使用更宽的旁栏。
		Style.prose(split[0], summary, Style.BODY_SIZE + 1)
		var values: GridContainer = Style.metric_grid(split[1], fields) # 列的阅读次序与数据顺序一致。
		for key: String in stats: # 保留每个数值的语义和来源字段。
			Style.metric(values, BuffText.field(_entry, "stat.label", key), BuffText.field(_entry, "stat.value", str(stats[key])))
	var groups: Array = _entry.get("effects", []) # 免疫、叠加和触发等规则各有真实的主题。
	var unheaded: VBoxContainer # 末尾无栏头的组可以接上来源，列宽和分隔线保持一致。
	for group: Dictionary in groups: # 通用资料分组直接展开，保留有实际语义的分组。
		var options: Dictionary = group.get("options", {}) # 空名称表示正文独立成段。
		if options.is_empty():
			continue
		var title: String = str(group.get("title", "")).strip_edges() # 「规则与边界」是资料分类字段，页面已显示更具体的名称。
		var section_title: String = "" if title.is_empty() or title == "规则与边界" else BuffText.field(_entry, "group.title", title) # 有实际内容的栏目保留自己的名称。
		var rules: VBoxContainer = Style.section(contents, section_title, Style.BUFF_ACCENT) # 有无栏头都使用同一套行线和列界线。
		unheaded = rules if section_title.is_empty() else null
		for heading: String in options: # 翻译和换行仅用于阅读，战斗状态由原规则执行。
			var topic: String = BuffText.field(_entry, "rule.heading", heading) if not heading.is_empty() else "" # 没有具体主题时不画空白标题列。
			Style.prose(Style.topic(rules, topic, Style.BUFF_ACCENT), BuffText.field(_entry, "rule.body", str(options[heading])))
	var sources: String = str(_entry.get("sources", "")).strip_edges() # 来源位于规则之后。
	if not sources.is_empty():
		var records: VBoxContainer = unheaded if is_instance_valid(unheaded) else Style.section(contents, "", Style.BUFF_ACCENT) # 来源与有具体栏名的规则组分开。
		var origin: VBoxContainer = Style.topic(records, Global.localization.text("buff.ui.sources", "常见来源"), Style.BUFF_ACCENT) # 来源沿同一列对齐。
		Style.prose(origin, BuffText.field(_entry, "sources", sources), Style.META_SIZE + 1, Style.MUTED)

## 示例页先显示操作和示例边界，打开页签本身不启动动画。
func _build_demo() -> void:
	_demo = Control.new()
	_demo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_demo)
	_demo.position = Style.CONTENT.position
	_demo.size = Style.CONTENT.size
	_stage = Style.panel(_demo, Rect2(6, 4, 436, 346), Style.INDEX)
	_stage.clip_contents = true
	_play = Style.button(_demo, Rect2(500, 21, 178, 50), Global.localization.text("buff.ui.play", "播放演示"), _replay)
	_stop_button = Style.button(_demo, Rect2(695, 21, 178, 50), Global.localization.text("buff.ui.stop", "停止演示"), _stop)
	_stop_button.disabled = true
	_playback_hint = Style.label(_demo, Rect2(502, 105, 475, 42), Global.localization.text("buff.ui.ready", "等待播放"), Style.BODY_SIZE, Style.MUTED)
	var note: Label = Style.label(_demo, Rect2(502, 165, 410, 136),
			Global.localization.text("buff.ui.preview_notice", "演示使用示例数值。实际强度、持续时间和叠加规则请查阅效果说明。"),
			Style.META_SIZE, Style.MUTED) # 必要的示例说明和正文规则分开。
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	note.add_theme_constant_override(&"line_spacing", 8)

## [param show] 来自玩家点击的页签；只有播放键能开始演示。
func _open_page(show: bool) -> void:
	_show_demo(show)
	SoundManager.play_other_SFX(&"tap")

## 用 [param show] 同步页签及可见性；离开演示页释放已经活动的子视口。
func _show_demo(show: bool) -> void:
	_read_tab.set_pressed_no_signal(not show)
	_demo_tab.set_pressed_no_signal(show)
	_reading.visible = not show
	_demo.visible = show
	if not show:
		_clear_preview()

## 只在主动播放或重播时开启当前状态的画面与计时。
func _replay() -> void:
	if not is_instance_valid(_preview):
		_preview = Preview.new()
		_stage.add_child(_preview)
		_preview.position = Vector2(8, 8)
		_preview.show_buff(_entry)
	else:
		_preview.replay()
	_play.text = Global.localization.text("buff.ui.replay", "重新演示")
	_stop_button.disabled = false
	_playback_hint.text = Global.localization.text("buff.ui.playing", "正在演示 · 数值与时长使用示例")
	SoundManager.play_other_SFX(&"tap")

## 停住当前示例画面供查看，不再推进动画或数据。
func _stop() -> void:
	if is_instance_valid(_preview):
		_preview.stop()
		if _stop_button.has_focus():
			_play.grab_focus()
		_stop_button.disabled = true
		_playback_hint.text = Global.localization.text("buff.ui.stopped", "演示已停止 · 点击重新演示播放")
		SoundManager.play_other_SFX(&"tap")

## 结束本次演示，以便回到无动效的正文。
func _clear_preview() -> void:
	if is_instance_valid(_preview):
		_preview.stop()
		_stage.remove_child(_preview)
		_preview.queue_free()
		_preview = null
	_play.text = Global.localization.text("buff.ui.play", "播放演示")
	_stop_button.disabled = true
	_playback_hint.text = Global.localization.text("buff.ui.ready", "等待播放")
