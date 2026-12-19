## 图鉴详情承载区；一般角色入口把能力、进阶规则和外观演示拆成独立阅读页。
extends Control

## 共用的字级、分组、滚动与焦点样式。
const Style = preload("res://scripts/adventure/ui/almanac_style.gd")
## 角色主动播放待机时才展示原环境底图。
const GroundArt = preload("res://scripts/adventure/ui/almanac_ground_art.gd")
## 植物与僵尸的只读图鉴数据。
const Data = preload("res://scripts/adventure/ui/almanac_data.gd")
## 原生待机和静态卡面共用入口。
const Preview = preload("res://scripts/adventure/ui/almanac_preview.gd")
## Boss 详情与状态详情保留自身业务语义。
const BossDetail = preload("res://scripts/adventure/ui/boss_almanac_detail.gd")
## 状态详情从规则入口接通按需演示。
const BuffDetail = preload("res://scripts/adventure/ui/buff_almanac_detail.gd")
## 外观页的原生取景尺寸，位于阅读区中央。
const STAGE := Rect2(319, 6, 392, 353)

## 当前一般角色的类别，切换物种时重设页签。
var _character_kind := ""
## 当前条目的稳定编号。
var _character_id := 0
## 当前角色的查看阶级。
var _tier := 1
## 同一角色改看阶级时保留所读的页签。
var _page: StringName = &"overview"
## 当前角色的页签及内容区。
var _tabs: Dictionary[StringName, Button] = {}
## 各页独立拥有阅读位置。
var _pages: Dictionary[StringName, Control] = {}
## 已准备的当前角色资源，随选择释放；播放时可直接复用。
var _prepared: Array[Resource] = []
## 外观页唯一的取景画框，只挂载当前模式的内容。
var _appearance_frame: Panel
## 当前画框是否已经装配待机演示。
var _playing_idle := false
## 外观页中播放、停止的同一操作按钮。
var _motion: Button

## 清理旧内容并在统一位置给出反馈。
func show_loading() -> void:
	_clear()
	Style.label(self, Rect2(0, 12, Style.DETAIL_SIZE.x, 58), Global.localization.text("almanac.loading", "正在加载…"),
			Style.SECTION_SIZE, Style.MUTED, true)

## 显示已准备的 [param kind]、[param type_id]、[param tier]。
## [param loaded] 为 false 时提示重试；[param resources] 来自窗口自己的资源批次。
## 只有实际装配了可阅读正文才返回 true。
func show_entry(kind: String, type_id: int, tier: int, loaded: bool = true, resources: Array = []) -> bool:
	_clear()
	if type_id == 0:
		_character_id = 0
		Style.label(self, Rect2(0, 12, Style.DETAIL_SIZE.x, 58), Global.localization.text("almanac.select_entry", "选择条目后查看详情"),
				Style.SECTION_SIZE, Style.MUTED)
		return false
	if not loaded:
		Style.label(self, Rect2(0, 12, Style.DETAIL_SIZE.x, 58), Global.localization.text("almanac.retry", "暂时无法加载，请再次点击当前条目重试。"),
				Style.BODY_SIZE, Style.MUTED)
		return false
	if kind == "boss":
		_character_kind = ""
		var page := BossDetail.new() # 详情只拥有这一名首领的准备资源。
		page.type_id = type_id
		page.prepared_resources.assign(resources)
		add_child(page)
		return page.has_readable_details()
	elif kind == "buff":
		_character_kind = ""
		var page := BuffDetail.new() # 状态说明与演示共享当前快照。
		page.type_id = type_id
		page.prepared_resources.assign(resources)
		add_child(page)
		return page.has_readable_details()
	else:
		if _character_kind != kind or _character_id != type_id:
			_page = &"overview"
		_character_kind = kind
		_character_id = type_id
		_tier = tier
		_prepared.assign(resources)
		_draw_character()
	return true

## 清除旧预览及其资源引用；不丢失同一物种的页签选择。
func _clear() -> void:
	Style.clear(self)
	_tabs.clear()
	_pages.clear()
	_prepared.clear()
	_appearance_frame = null
	_playing_idle = false
	_motion = null

## 当前物种有一个主标题，正文、阶级效果与外观分开阅读。
func _draw_character() -> void:
	var info: Dictionary = Data.detail(_character_kind, _character_id, _tier) # 只读当前阶的能力和数值。
	var title: String = Data.character_name(_character_kind, _character_id) # 完整名称来自图鉴目录。
	Style.header(self, title, "", Style.accent_for(_character_kind))
	_add_page(&"overview", Global.localization.text("almanac.character.overview", "能力与属性"), 0, 158)
	_add_page(&"effects", Global.localization.text("almanac.character.effects", "阶级效果"), 168, 136)
	_add_page(&"appearance", Global.localization.text("almanac.character.appearance", "外观"), 314, 102)
	_build_overview(info)
	_build_effects(info.effects)
	_build_appearance()
	_show_page(_page)

## 以 [param id] 建立 [param caption] 页签，横向位置和宽度由 [param x]、[param width] 指定。
func _add_page(id: StringName, caption: String, x: float, width: float) -> void:
	_tabs[id] = Style.tab(self, Rect2(x, Style.TAB_Y, width, 41), caption, _open_page.bind(id), Style.accent_for(_character_kind))
	if Global.mobile.enabled:
		var button: Button = _tabs[id] # 为阶级条让出右侧，两组选择都使用完整行高。
		button.position = Vector2(roundf(x * 1.32), Style.TAB_Y - 13)
		button.size = Vector2(roundf(width * 1.32), 62)
		button.add_theme_font_size_override("font_size", mini(30, roundi(24 * Global.mobile.text_scale)))
	var page := Control.new() # 一个内容区只有在被选中时处理其中输入。
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(page)
	page.position = Style.CONTENT.position
	page.size = Style.CONTENT.size
	_pages[id] = page

## [param id] 对应用户主动选择的页签。
func _open_page(id: StringName) -> void:
	_show_page(id)
	SoundManager.play_other_SFX(&"tap")

## 选中 [param id]，离开外观页时释放待机演示并恢复静态肖像。
func _show_page(id: StringName) -> void:
	if id != &"appearance" and _playing_idle:
		_show_appearance(false)
	_page = id
	for key: StringName in _pages: # 隐藏页中的按钮不会加入焦点遍历。
		_pages[key].visible = key == id
		_tabs[key].set_pressed_no_signal(key == id)

## 首屏用主列呈现 [param info] 的描述和基础特性，外观与属性在共用旁栏。
func _build_overview(info: Dictionary) -> void:
	var page: Control = _pages[&"overview"] # 默认阅读页只带静态缩略图。
	var scroll: ScrollContainer = Style.scroll(page, Rect2(Vector2.ZERO, Style.CONTENT.size)) # 较长资料与数值共用一个滚动面。
	var split: Array[VBoxContainer] = Style.reading_split(Style.reading_column(scroll)) # 与 Boss 概览一致的阅读列和旁栏。
	var accent: Color = Style.accent_for(_character_kind) # 只让本类别的阅读锚点和肖像区域用章色。
	var records: VBoxContainer = Style.section(split[0], "", accent) # 摘要和特性由行线区分，并与右侧数值对齐。
	Style.prose(Style.topic(records, "", accent), str(info.summary), Style.BODY_SIZE + 1)
	for key: String in info.traits: # 保留原始参数显示顺序。
		Style.prose(Style.topic(records, key, accent, 140), str(info.traits[key]))
	var art: Control = Style.art_mount(split[1], accent) # 复用档案肖像的有色衬面与裁切区域。
	Preview.draw_thumbnail(art, _character_kind, _character_id, Rect2(10, 10, 198, 198), _tier)
	var stats: GridContainer = Style.metric_grid(split[1]) # 读数与对应的属性在同一槽位内。
	for key: String in info.stats: # 保留真实倍率、数值与单位。
		Style.metric(stats, key, str(info.stats[key]))

## 将 [param groups] 的当前阶和已获得低阶效果放入完整阅读列。
func _build_effects(groups: Array) -> void:
	var page: Control = _pages[&"effects"] # 长规则可独立滚动。
	var scroll: ScrollContainer = Style.scroll(page, Rect2(0, 0, 951, Style.CONTENT.size.y)) # 短正文和标题保持各自的列宽。
	var contents: VBoxContainer = Style.reading_column(scroll, 26) # 阶级间留白与组内相接的行线形成清晰区别。
	var accent: Color = Style.accent_for(_character_kind) # 与概览的基础特性保持同色。
	if groups.is_empty():
		Style.paragraph(contents, Global.localization.text("almanac.character.no_effects", "本阶没有额外效果。"), Style.BODY_SIZE, Style.MUTED)
		return
	var ordered: Array = groups.duplicate() # 僵尸先读物种特性，再读共通韧性。
	if _character_kind == "zombie":
		ordered.reverse()
	for index: int in ordered.size(): # 植物沿用当前阶至低阶的顺序。
		var entry: Dictionary = ordered[index] # 首个植物资料组对应当前选中的阶级。
		var heading: String = str(entry.title) # 数据已给出阶级或机制名，空标题留给正文。
		var current: bool = _character_kind == "plant" and index == 0 # 更醒目的栏头与上方阶级选择相呼应。
		var group: VBoxContainer = Style.section(contents, heading, accent, current) # 所有分支都收在所属资料组的边线内。
		if entry.options.is_empty():
			Style.paragraph(Style.topic(group, "", accent), Global.localization.text("almanac.character.no_effects", "本阶没有额外效果。"), Style.BODY_SIZE, Style.MUTED)
		for option: String in entry.options: # 每个分支沿用状态说明的主题和正文列。
			var caption: String = str(entry.get("option_titles", {}).get(option, option)) # 翻译的分支名称不替代数据键。
			Style.prose(Style.topic(group, caption, accent), str(entry.options[option]))

## 外观默认展示静态姿态；同一按钮可以启动或停止动画。
func _build_appearance() -> void:
	var page: Control = _pages[&"appearance"] # 画框与播放按钮都随外观页销毁。
	_appearance_frame = Style.panel(page, STAGE, Style.INDEX)
	_appearance_frame.clip_contents = true
	_motion = Style.button(page, Rect2(418, 385, 194, 48), "", _toggle_idle)
	_show_appearance(false)

## 播放或关闭当前角色的纯视觉待机，不影响正文滚动位置。
func _toggle_idle() -> void:
	_show_appearance(not _playing_idle)
	SoundManager.play_other_SFX(&"tap")

## 将画框切到 [param play_idle] 请求的模式，待机装配失败时恢复静态肖像。
func _show_appearance(play_idle: bool) -> void:
	# 当帧摘除旧内容，避免角色内部的绘制层级穿过另一种预览的背景。
	Style.clear(_appearance_frame)
	_playing_idle = play_idle and _draw_idle()
	if _playing_idle:
		_motion.text = Global.localization.text("almanac.character.stop_idle", "停止待机")
		return
	if play_idle:
		Style.clear(_appearance_frame) # 待机装配失败时，画框可能已挂载环境图。
	Preview.draw_thumbnail(_appearance_frame, _character_kind, _character_id, Rect2(42, 24, 308, 296), _tier)
	_motion.text = Global.localization.text("almanac.character.play_idle", "播放待机")

## 向空画框挂载原生背景和待机角色。返回是否成功创建可显示的角色预览。
func _draw_idle() -> bool:
	var scene_bg := TextureRect.new() # 环境图先入树，作为当前角色的底图。
	var tag: String = str(Data.entry(_character_kind, _character_id).get("背景", "Day")) # 原版场景的取景身份。
	scene_bg.texture = GroundArt.CHARACTER_BG_MAP.get(tag, GroundArt.CHARACTER_BG_MAP["Day"])
	scene_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scene_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	scene_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_appearance_frame.add_child(scene_bg)
	scene_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return Preview.draw_idle(_appearance_frame, _character_kind, _character_id, _tier, Rect2(42, 25, 308, 296))
