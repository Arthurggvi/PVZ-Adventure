## Boss 档案。概览先呈现阶段特性，技能说明、按需演示和轶事各有独立阅读位置。
extends Control

## 沿用阶段名、技能名及正文的翻译入口。
const BossText = preload("res://scripts/localization/boss_text.gd")
## 正式遭遇与各阶段技能的只读目录。
const Data = preload("res://scripts/adventure/ui/boss_almanac_data.gd")
## 作者的独立静态肖像及目录用取景。
const BossArt = preload("res://scripts/adventure/ui/boss_portrait_art.gd")
## 与战斗血条一致的静态肖像。
const BossPortrait = preload("res://scripts/ui/boss_portrait.gd")
## 图鉴共用的排版与低干扰配色。
const Style = preload("res://scripts/adventure/ui/almanac_style.gd")
## 激活时才装配的纯视觉独立舞台。
const Preview = preload("res://scripts/adventure/ui/boss_almanac_preview.gd")
## 名称下方的只读身份，不参与战斗判定。
const ROLES: Dictionary[int, String] = {
	Data.GENERAL: "军旗统领 · 冲锋压阵",
	Data.DUKE: "亡灵乐师 · 墓碑复生",
	Data.CITY_HEART: "不日城 · 五色聚光灯",
	Data.LANTERN: "古海守护神",
	Data.SAVIOR: "教堂 · 亡影复生",
	Data.CAILLEACH: "边境雪山 · 噩梦",
	Data.SKY_DUKE: "花园飞艇 · 空军指挥官",
	Data.JOHN: "熔炉 · 重型火力",
	Data.JOE: "熔炉 · 工程师",
	Data.DIVA: "今夜马戏团 · 首席主持人",
	Data.ETERNITY: "钟楼 · 第十三刻",
}

## 创建页之前由宿主指定的稳定编号。
var type_id: int = Data.GENERAL
## 当前首领准备完成的纯视觉依赖。
var prepared_resources: Array[Resource] = []
## 当前查看阶段。
var _phase := 1
## 当前条目的生命、阶段与阶段机制参数。
var _info: Dictionary = {}
## 由于阶段影响技能表，按当前阶段重新读取。
var _skills: Array[Dictionary] = []
## 新阶段仍包含旧技能时保留其选择。
var _selected_skill := ""
## 当前技能行，-1 表示此阶段没有选中技能。
var _skill_index := -1
## 当前阅读页签。
var _page: StringName = &"overview"
## 每页用原生按钮提示焦点和阅读位置。
var _tabs: Dictionary[StringName, Button] = {}
## 三个独立的阅读页面。
var _pages: Dictionary[StringName, Control] = {}
## 保留切换的两个阶段入口。
var _phase_buttons: Array[Button] = []
## 实时反映已选阶段的称谓。
var _title: Label
## 当前阶段的实际行动间隔。
var _interval: Label
## 凯莱赫按实际配置展示的阶段减伤。
var _cailleach_reduction: Label
## 概览的机制资料组；栏头和自然段随阶段更新。
var _trait: VBoxContainer
## 左列技能目录。
var _skill_grid: VBoxContainer
## 当前技能按钮；阶段切换时重建。
var _skill_buttons: Array[Button] = []
## 单个技能说明的滚动区。
var _effect_scroll: ScrollContainer
## 当前技能的完整标题。
var _effect_title: Label
## 规则正文，默认使用完整阅读区。
var _effect: Label
## 仅有动作时才显示播放按钮。
var _play: Button
## 主动查看当前阶段的待机演出。
var _idle: Button
## 从演示回到技能说明，焦点可以继续阅读。
var _back_to_text: Button
## 演示期间才显示简短边界说明。
var _demo_note: Label
## 与其他预览一致的哑光舞台承托。
var _stage_frame: Panel
## 只在主动播放期间持有的子视口。
var _preview: Preview
## 用于分辨当前舞台是在显示技能还是待机。
var _playing_idle := false

## 建立稳定的标题和阶段开关；默认页没有特效和移动演示。
func _ready() -> void:
	size = Style.DETAIL_SIZE
	_info = Data.profile(type_id)
	var title: String = BossText.phase_name(type_id, 1, str(_info.get("title", Data.title_for(type_id)))) # 首屏和切换阶段使用相同翻译来源。
	var role: String = ROLES.get(type_id, "") # 只读身份与战斗配置分开。
	_title = Style.header(self, title, BossText.caption(type_id, "role", role))
	if not Data.has_battle_details(type_id, _info):
		Style.label(self, Rect2(4, Style.CONTENT.position.y, 900, 44), Data.DETAILS_UNAVAILABLE, Style.BODY_SIZE, Style.MUTED)
		return
	for phase: int in range(1, 3): # 阶段开关独立于当前阅读页签。
		var caption: String = Global.localization.text("boss.ui.phase.one", "一阶段") if phase == 1 else Global.localization.text("boss.ui.phase.two", "二阶段") # 短操作名便于扫读。
		var button: Button = Style.button(self, Rect2(741 + (phase - 1) * 148, Style.TAB_Y, 141, 41), caption, _choose_phase.bind(phase), true) # 右侧独立阶段开关与页签同行。
		_phase_buttons.append(button)
	_add_page(&"overview", Global.localization.text("boss.ui.overview", "概览"), 0, 111)
	_add_page(&"skills", Global.localization.text("boss.ui.skills_mechanics", "技能与机制"), 121, 169)
	_add_page(&"story", Global.localization.text("boss.ui.story", "轶事"), 300, 111)
	_build_overview()
	_build_skills()
	_build_story()
	_release_battle_scene()
	_rebuild_phase()
	_show_page(&"overview")

## 资料缺失时只展示提示，不算完成首阅。
func has_readable_details() -> bool:
	return _tabs.has(&"overview")

## 新建 [param id] 对应的 [param caption] 页签；[param x] 和 [param width] 固定其导航位置。
func _add_page(id: StringName, caption: String, x: float, width: float) -> void:
	_tabs[id] = Style.tab(self, Rect2(x, Style.TAB_Y, width, 41), caption, _open_page.bind(id))
	var content := Control.new() # 选中的页独立管理正文和演示。
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	content.position = Style.CONTENT.position
	content.size = Style.CONTENT.size
	_pages[id] = content

## 阶段说明使用独立正文列，肖像与关键数值同栏，共享一个连续滚动面。
func _build_overview() -> void:
	var page: Control = _pages[&"overview"] # 概览为首屏默认页。
	var scroll: ScrollContainer = Style.scroll(page, Rect2(Vector2.ZERO, Style.CONTENT.size)) # 通篇只需要一个滚动区。
	var split: Array[VBoxContainer] = Style.reading_split(Style.reading_column(scroll)) # 肖像与数据固定宽度，正文形成较短阅读行。
	_trait = Style.column(split[0], 20)
	var art: Control = Style.art_mount(split[1], Style.ACCENT) # 铜色暗面托住肖像，与绿灰数值栏区分。
	var portrait := BossPortrait.new() # 原角色色只出现在画中，不侵入文字层级。
	art.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var texture: Texture2D = _info.get("portrait") as Texture2D # 只取当前角色的独立肖像。
	portrait.present(type_id, texture if texture != null else BossArt.texture_for(type_id))
	var facts: GridContainer = Style.metric_grid(split[1]) # 数值可单独扫读，仍保留明确的单位和条件。
	Style.metric(facts, Global.localization.text("boss.ui.health", "最大生命"), String.num_int64(int(_info.health)), true)
	var transition: String = str(_info.get("transition_text", "生命 %s %s%%" % ["≤" if _info.inclusive else "<",
			String.num(float(_info.threshold) * 100.0, 1).trim_suffix(".0")])) # 保留各 Boss 的实际转换条件。
	Style.metric(facts, Global.localization.text("boss.ui.transition", "阶段转换"), BossText.caption(type_id, "transition", transition))
	var interval_caption: String = Global.localization.text("boss.ui.random_interval", "随机行动间隔") if type_id in [Data.CAILLEACH, Data.SKY_DUKE] else Global.localization.text("boss.ui.interval", "行动间隔") # 随机与固定间隔保留不同含义。
	_interval = Style.metric(facts, interval_caption, "")
	_add_specific_facts(facts)

## 追加首领在 [param facts] 中真正适用的战斗项目。
func _add_specific_facts(facts: GridContainer) -> void:
	if type_id == Data.LANTERN:
		Style.metric(facts, Global.localization.text("boss.ui.zombie_damage", "对僵尸伤害"), "50%")
	elif type_id == Data.SAVIOR:
		Style.metric(facts, Global.localization.text("boss.ui.position", "本体站位"), Global.localization.text("boss.ui.lane_three", "第 3 行"))
	elif type_id == Data.SKY_DUKE:
		Style.metric(facts, Global.localization.text("boss.ui.position", "本体站位"), Global.localization.text("boss.ui.middle_lane", "中路末列 · 三格"))
	elif type_id == Data.DIVA:
		Style.metric(facts, Global.localization.text("boss.ui.encounter_type", "遭遇类型"), "今夜嘉年华 · 深夜场")
	elif type_id == Data.ETERNITY:
		Style.metric(facts, Global.localization.text("boss.ui.encounter_type", "遭遇类型"), BossText.caption(type_id, "encounter", "钟楼 · 噩梦"))
	elif type_id == Data.CITY_HEART:
		Style.metric(facts, Global.localization.text("boss.ui.encounter_type", "遭遇类型"), BossText.caption(type_id, "encounter", "不日城 · 噩梦"))
	elif Data.Furnace.includes(type_id):
		Style.metric(facts, Global.localization.text("boss.ui.encounter_type", "遭遇类型"), Global.localization.text("boss.ui.furnace_nightmare", "熔炉 · 噩梦"))
	elif type_id == Data.CAILLEACH:
		_cailleach_reduction = Style.metric(facts, Global.localization.text("boss.ui.reduction", "常驻减伤"), "")
		Style.metric(facts, Global.localization.text("boss.ui.ash_reduction", "灰烬额外减伤"), "50%")
	else:
		var speed: String = String.num(float(_info.config.lane_change_speed), 1).trim_suffix(".0") # 沿用战斗配置的换行速度。
		Style.metric(facts, Global.localization.text("boss.ui.lane_speed", "换行速度"), speed + " " + Global.localization.text("boss.ui.pixels_per_second", "像素/秒"))

## 技能目录和长说明可分别滚动，播放按钮明确区分阅读和演示。
func _build_skills() -> void:
	var page: Control = _pages[&"skills"] # 独立技能阅读页。
	var list: ScrollContainer = Style.scroll(page, Rect2(0, 0, 283, Style.CONTENT.size.y), false) # 键盘焦点由技能按钮逐项承接。
	_skill_grid = Style.column(list, 8)
	Style.divider(page, Rect2(306, 4, 2, Style.CONTENT.size.y - 31), Style.PAPER.lerp(Style.ACCENT, 0.27))
	var content := Control.new() # 明确分隔选择列和单篇技能说明。
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(content)
	content.position = Vector2(335, 0)
	content.size = Vector2(695, Style.CONTENT.size.y)
	_effect_title = Style.label(content, Rect2(4, 0, 672, 50), "", 34, Style.TITLE_INK, true)
	_effect_scroll = Style.scroll(content, Rect2(0, 71, 668, 373))
	var records: VBoxContainer = Style.section(Style.reading_column(_effect_scroll), "") # 技能名称下方是一眼能定位的说明区。
	_effect = Style.paragraph(Style.topic(records, "", Style.ACCENT), "")
	_play = Style.button(content, Rect2(4, 468, 178, 48), Global.localization.text("boss.ui.play", "播放演示"), _play_selected)
	if type_id != Data.CAILLEACH:
		_idle = Style.button(content, Rect2(198, 468, 170, 48), Global.localization.text("boss.ui.watch_idle", "待机演示"), _show_idle)
	_back_to_text = Style.button(content, Rect2(385, 468, 180, 48), Global.localization.text("boss.ui.back_to_text", "返回说明"), _return_to_text)
	_stage_frame = Style.panel(content, Rect2(4, 71, 406, 316), Style.INDEX) # 视口边缘不挤压其他说明。
	_stage_frame.clip_contents = true
	_demo_note = Style.label(content, Rect2(441, 75, 218, 276),
			Global.localization.text("boss.ui.motion_note", "这里演示本体动作，技能效果与数值以说明为准。") if type_id in [Data.DIVA, Data.CITY_HEART, Data.ETERNITY] or Data.Furnace.includes(type_id) else "",
			Style.META_SIZE, Style.MUTED)
	_demo_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_demo_note.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_demo_note.add_theme_constant_override(&"line_spacing", 8)
	_set_demonstrating(false)

## 轶事沿用原文段落，使用较短阅读行宽和完整滚动空间。
func _build_story() -> void:
	var page: Control = _pages[&"story"] # 叙事不再和技能说明同时显示。
	var scroll: ScrollContainer = Style.scroll(page, Rect2(0, 0, 736, Style.CONTENT.size.y)) # 诗句和较长人物轶事可完整通过。
	var story: String = BossText.story(type_id, Data.story_for(type_id)).strip_edges() # 保留来源中的段落和换行。
	var records: VBoxContainer = Style.section(Style.reading_column(scroll), "") # 清楚的页边保留自由叙事的段落格式。
	Style.paragraph(Style.topic(records, "", Style.ACCENT), story if not story.is_empty() else Global.localization.text("boss.story.empty", "暂无轶事。"))

## 正文只保留快照。加载临时战斗根的引用不需要随档案长驻。
func _release_battle_scene() -> void:
	var identity: Dictionary = CharacterRegistry.ZombieBossInfo.get(type_id, {}) # 使用原生注册资源路径。
	var path: String = str(identity.get(CharacterRegistry.ZombieBossInfoAttribute.BossScenes, "")) # 纯视觉场景是另一路径。
	for index: int in range(prepared_resources.size() - 1, -1, -1): # 移除式倒序遍历保留其他资源。
		if prepared_resources[index].resource_path == path:
			prepared_resources.remove_at(index)

## 切换到 [param id]，仅点击演示操作才会启动动作。
func _open_page(id: StringName) -> void:
	_show_page(id)
	SoundManager.play_other_SFX(&"tap")

## 同步 [param id] 的焦点态并释放离开的演示。
func _show_page(id: StringName) -> void:
	if id != &"skills":
		_release_demo()
	_page = id
	for key: StringName in _pages: # 同一时刻只呈现一项主要阅读内容。
		_pages[key].visible = key == _page
		_tabs[key].set_pressed_no_signal(key == _page)

## 切换 [param phase]；保留正在查阅的技能或页签，停止旧阶段的动作。
func _choose_phase(phase: int) -> void:
	if phase == _phase:
		_phase_buttons[phase - 1].set_pressed_no_signal(true)
		return
	_phase = phase
	_rebuild_phase()
	SoundManager.play_other_SFX(&"tap")

## 新阶段刷新名称、主要特性和可选技能，不自动演示。
func _rebuild_phase() -> void:
	_release_demo()
	var title_key: String = "phase_two_title" if _phase == 2 else "title" # 称谓从实际档案获取。
	_title.text = BossText.phase_name(type_id, _phase, str(_info[title_key]))
	for index: int in _phase_buttons.size(): # 阶段独立于当前阅读页。
		_phase_buttons[index].set_pressed_no_signal(index + 1 == _phase)
	if type_id == Data.DIVA:
		_interval.text = "随乐句换招"
	else:
		_interval.text = String.num(Data.action_interval(type_id, _info, _phase), 1).trim_suffix(".0") + " " + Global.localization.text("boss.ui.seconds", "秒")
	if is_instance_valid(_cailleach_reduction):
		var scale: float = Data.CAILLEACH_ENCOUNTER.mainline_skill_configuration.phase_two_damage_reduction if _phase == 2 else ZB006Cailleach.damage_reduction_for_phase(1) # 继承主线当前阶段参数。
		_cailleach_reduction.text = "%d%%" % roundi(100.0 * scale)
	Style.clear(_trait)
	var heading: String = BossText.caption(type_id, "trait_title", _phase_trait()) # 使用当前阶段真正生效的特性名。
	var records: VBoxContainer = Style.section(_trait, heading) # 阶段特性以一个有栏头的区块组织。
	var description: String = BossText.passive(type_id, _phase, Data.passive(type_id, _info, _phase)) # 原文段落作为规则分界。
	for block: String in description.split("\n", false): # 保留原有叙述顺序，换行的段落各自占行。
		if not block.strip_edges().is_empty():
			Style.prose(Style.topic(records, "", Style.ACCENT), block)
	_rebuild_skills()

## 概览中的特性标题只表示当前阶段，不重复导航上的阶段字样。
func _phase_trait() -> String:
	match type_id:
		Data.LANTERN: return "黑暗形态" if _phase == 1 else "星空形态"
		Data.SAVIOR: return "在场效果" if _phase == 1 else "同步祷告"
		Data.CAILLEACH: return "冰封"
		Data.CITY_HEART: return "五色聚光灯" if _phase == 1 else "雨中揭面"
		Data.DIVA: return "喝倒彩"
		Data.ETERNITY: return "授时" if _phase == 1 else "失速"
		Data.SKY_DUKE: return "空军增援"
		Data.JOHN, Data.JOE: return "双人作战" if _phase == 1 else ("解除限制" if type_id == Data.JOHN else "应急供能")
		Data.GENERAL: return "军旗压阵" if _phase == 1 else "黑焰冲锋"
	return "墓碑复生" if _phase == 1 else "亡灵狂欢"

## 保持同一阶段的技能顺序；旧技能不在新阶段时回到首条可读说明。
func _rebuild_skills() -> void:
	Style.clear(_skill_grid)
	_skill_buttons.clear()
	_skills = Data.skills(type_id, _phase, _info)
	_skill_index = -1
	var selected_index := 0 # 进入时展示首条实际技能，而不是默认待机说明。
	for index: int in _skills.size(): # 每条技能独立占一行，选中后说明区显示技能标题。
		var skill: Dictionary = _skills[index] # 顺序与正式数据相同。
		var caption: String = BossText.skill_field(type_id, _phase, skill, "title") # 点击只阅读，不会启动动画。
		var button: Button = Style.button(_skill_grid, Rect2(), caption, _choose_skill.bind(index), true) # 同样的选中状态用于目录和技能。
		button.custom_minimum_size = Vector2(250, 49)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		Style.list_state(button)
		_skill_buttons.append(button)
		if str(skill.id) == _selected_skill:
			selected_index = index
	if _skills.is_empty():
		_selected_skill = ""
		_effect_title.text = ""
		_effect.text = ""
		_effect.accessibility_name = ""
		_set_demonstrating(false)
	else:
		_choose_skill(selected_index, false)

## 选中 [param index] 的技能并显示原文；[param play_sound] 仅控制操作音。
func _choose_skill(index: int, play_sound: bool = true) -> void:
	if index < 0 or index >= _skills.size():
		return
	_skill_index = index
	var skill: Dictionary = _skills[index] # 排版与预览均从同一条资料取值。
	_selected_skill = str(skill.id)
	for i: int in _skill_buttons.size(): # 单一选择通过按钮边缘和底色传达。
		_skill_buttons[i].set_pressed_no_signal(i == index)
	var description: String = BossText.skill_field(type_id, _phase, skill, "description") # 阅读与辅助功能共用同一源文。
	_effect.text = Style.readable_text(description)
	_effect.accessibility_name = description
	_effect_scroll.scroll_vertical = 0
	_release_demo()
	if play_sound:
		SoundManager.play_other_SFX(&"tap")

## 播放已选技能的动作；纯机制条目没有该操作。
func _play_selected() -> void:
	if _skill_index >= 0:
		var skill: Dictionary = _skills[_skill_index] # 播放名称对应当前可见技能。
		if not skill.clips.is_empty():
			_start_demo(skill.clips, skill.id)
			SoundManager.play_other_SFX(&"tap")

## 玩家主动查看当前阶段的待机动作。
func _show_idle() -> void:
	_start_demo([], "")
	SoundManager.play_other_SFX(&"tap")

## 以 [param clips] 与 [param skill_id] 运行当前阶段的纯视觉动作。
func _start_demo(clips: Array[StringName], skill_id: String) -> void:
	if not is_instance_valid(_preview):
		_preview = Preview.new()
		_stage_frame.add_child(_preview)
		_preview.position = Vector2(8, 8)
		_preview.show_boss(type_id, _phase, _info)
	_preview.play_skill(clips, skill_id)
	_playing_idle = skill_id.is_empty()
	_set_demonstrating(true)

## 结束动作并回到相同技能和滚动位置。
func _return_to_text() -> void:
	_release_demo()
	if _play.visible:
		_play.grab_focus()
	else:
		_effect_scroll.grab_focus()
	SoundManager.play_other_SFX(&"tap")

## 在 [param active] 时显示舞台；阅读时把全部列宽还给说明。
func _set_demonstrating(active: bool) -> void:
	var idle_demo: bool = active and _playing_idle # 待机的重播操作始终继续播放待机。
	var skill_title: String = BossText.skill_field(type_id, _phase, _skills[_skill_index], "title") if _skill_index >= 0 else "" # 回到说明后恢复对应的技能名。
	_effect_title.text = Global.localization.text("boss.ui.idle_display", "待机展示") if idle_demo else skill_title
	_effect_scroll.visible = not active
	_stage_frame.visible = active
	_demo_note.visible = active and not _demo_note.text.is_empty()
	_back_to_text.visible = active
	_play.visible = _skill_index >= 0 and not idle_demo and not _skills[_skill_index].clips.is_empty()
	_play.text = Global.localization.text("boss.ui.play_again", "重播演示") if active else Global.localization.text("boss.ui.play", "播放演示")
	if is_instance_valid(_idle):
		_idle.text = Global.localization.text("boss.ui.repeat_idle", "重播待机") if idle_demo else Global.localization.text("boss.ui.watch_idle", "待机演示")

## 关闭活动的子视口，不留下隐藏的动画更新。
func _release_demo() -> void:
	if is_instance_valid(_preview):
		_preview.stop()
		_stage_frame.remove_child(_preview)
		_preview.queue_free()
		_preview = null
	_playing_idle = false
	_set_demonstrating(false)
