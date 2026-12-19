extends Node
class_name ConfigService

## 配置服务：只负责 config.ini 的读写、保存当前设置、并对外提供配置值
## 运行态逻辑请直接通过 Global.config_service/<var> 与 <signal> 获取

signal signal_change_display_plant_HP_label(value: bool)
signal signal_change_display_zombie_HP_label(value: bool)
signal signal_change_card_slot_top_mouse_focus
signal signal_fog_is_static
## 子弹无目标时追踪鼠标
signal signal_track_bullet_mouse
## 战斗快捷键已更新，设置窗口和战斗栏可刷新键帽。
signal tool_shortcuts_changed
## 可选装饰性特效的兼容开关；运行时组件按需回退为原生贴图。
signal optional_rendering_changed(disabled: bool)
## 仅角色技能 Cut-in 的显示偏好，不参与战斗结算。
signal skill_cut_in_changed(disabled: bool)

@onready var user_manager: UserManager = %UserManager

const CURRENT_CONFIG_FILE := "config.ini"
## 铲子所用的 InputMap 动作。
const SHOVEL_ACTION := &"ShortcutKeys_Shovel"
## 手套所用的 InputMap 动作。
const GLOVE_ACTION := &"ShortcutKeys_Glove"
## 角色主动技能的 InputMap 动作，按三个技能槽的顺序排列。
const SKILL_ACTIONS: Array[StringName] = [
	&"ShortcutKeys_CharacterSkill",
	&"ShortcutKeys_CharacterSkill2",
	&"ShortcutKeys_CharacterSkill3",
]
## 战斗暂停和继续共用的 InputMap 动作。
const PAUSE_ACTION := &"ShortcutKeys_Pause"
## 切换战斗倍速的 InputMap 动作，在配置服务初始化时注册。
const BATTLE_SPEED_ACTION := &"ShortcutKeys_BattleSpeed"
## 可编辑的战斗动作及其存档字段。铲子和手套沿用项目内的默认键。
const TOOL_SHORTCUTS := {
	SHOVEL_ACTION: {"config_key": "shovel"},
	GLOVE_ACTION: {"config_key": "glove"},
	SKILL_ACTIONS[0]: {"config_key": "character_skill_1", "default_key": KEY_A},
	SKILL_ACTIONS[1]: {"config_key": "character_skill_2", "default_key": KEY_S},
	SKILL_ACTIONS[2]: {"config_key": "character_skill_3", "default_key": KEY_D},
	PAUSE_ACTION: {"config_key": "pause", "default_key": KEY_SPACE},
	BATTLE_SPEED_ACTION: {"config_key": "battle_speed", "default_key": KEY_SHIFT},
}

## 各研究页签的工作槽选择，随玩家配置加载并保存。
var _research_selections: Dictionary = {}
## 选择是非经济偏好，允许短合并；记录所属路径，不跨用户写入。
var _research_pending_path := ""
var _research_save_timer: Timer
## 玩家独立的兼容模式，不影响出战数值、物品、棋盘与存档。
var optional_rendering_disabled: bool = false
## 旧玩家及新玩家默认保留角色技能演出。
var skill_cut_in_disabled: bool = false
## 手动八秒自测的最后状态；running 表示未正常结束，并非已确认原生崩溃。
var _render_probe_state: String = "not_run"

## 用户选项（持久化字段）

var display_plant_HP_label := false:
	set(value):
		if display_plant_HP_label == value:
			return
		display_plant_HP_label = value
		signal_change_display_plant_HP_label.emit(display_plant_HP_label)

var display_zombie_HP_label := false:
	set(value):
		if display_zombie_HP_label == value:
			return
		display_zombie_HP_label = value
		signal_change_display_zombie_HP_label.emit(display_zombie_HP_label)

var card_slot_top_mouse_focus := false:
	set(value):
		if card_slot_top_mouse_focus == value:
			return
		card_slot_top_mouse_focus = value
		signal_change_card_slot_top_mouse_focus.emit()

var fog_is_static := false:
	set(value):
		if fog_is_static == value:
			return
		fog_is_static = value
		signal_fog_is_static.emit()

var plant_be_shovel_front := true

##追踪子弹无目标时跟随标
var track_bullet_mouse := false:
	set(value):
		if track_bullet_mouse == value:
			return
		track_bullet_mouse = value
		signal_track_bullet_mouse.emit()


## 允许直接启动的关卡使用默认战斗键位，加载玩家配置后再应用自定义绑定。
func _ready() -> void:
	_apply_tool_shortcuts(_default_tool_shortcuts())
	_research_save_timer = Timer.new()
	_research_save_timer.one_shot = true
	_research_save_timer.wait_time = 0.35
	_research_save_timer.ignore_time_scale = true
	_research_save_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_research_save_timer)
	_research_save_timer.timeout.connect(flush_research_selection)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and _research_save_timer != null:
		flush_research_selection()

func _get_config_path() -> String:
	if user_manager == null or user_manager.curr_user_name.is_empty():
		return ""
	return "user://" + user_manager.curr_user_name + "/" + CURRENT_CONFIG_FILE

## 加载当前玩家配置。旧配置缺少研究室选择或快捷键时使用默认值。
func load_and_apply_config() -> void:
	# 正常切档先由 UserManager 刷新旧路径；异常切换也不得把旧记录写入新档。
	flush_research_selection()
	_research_pending_path = ""
	_research_save_timer.stop()
	_research_selections = {}
	optional_rendering_disabled = false
	skill_cut_in_disabled = false
	_render_probe_state = "not_run"
	var path := _get_config_path() # 当前玩家独立的配置路径。
	var config := ConfigFile.new() # 配置不存在时读取各项默认值。
	if path.is_empty():
		Global.mobile.restore(config)
		skill_cut_in_changed.emit(false)
		optional_rendering_changed.emit(false) # 退出用户时及时恢复默认显示策略。
		_load_tool_shortcuts(config)
		return

	# config 不存在时 load 的返回值可能非 OK，此时仍使用默认值应用（不报错可提升兼容性）
	config.load(path)
	Global.mobile.restore(config)
	var selections: Variant = config.get_value("research", "selections", {}) # 选择记录为可选配置项。
	if selections is Dictionary:
		_research_selections = selections

	# 音量设置
	SoundManager.set_volume(SoundManager.Bus.MASTER, config.get_value("audio", "master", 1.0))
	SoundManager.set_volume(SoundManager.Bus.BGM, config.get_value("audio", "bgm", 0.5))
	SoundManager.set_volume(SoundManager.Bus.SFX, config.get_value("audio", "sfx", 0.5))

	# 用户选项控制台
	display_plant_HP_label = config.get_value("user_control", "display_plant_HP_label", false)
	display_zombie_HP_label = config.get_value("user_control", "display_zombie_HP_label", false)
	card_slot_top_mouse_focus = config.get_value("user_control", "card_slot_top_mouse_focus", false)
	fog_is_static = config.get_value("user_control", "fog_is_static", false)
	plant_be_shovel_front = config.get_value("user_control", "plant_be_shovel_front", true)
	track_bullet_mouse = config.get_value("user_control", "track_bullet_mouse", false)
	var disabled: Variant = config.get_value("graphics", "disable_optional_rendering", false)
	optional_rendering_disabled = disabled if disabled is bool else false
	var cut_in_disabled: Variant = config.get_value("graphics", "disable_skill_cut_in", false)
	skill_cut_in_disabled = cut_in_disabled if cut_in_disabled is bool else false
	skill_cut_in_changed.emit(skill_cut_in_disabled)
	var probe: Variant = config.get_value("graphics", "render_probe_state", "not_run")
	_render_probe_state = probe if probe is String and probe in ["not_run", "running", "passed", "canceled"] else "not_run"
	optional_rendering_changed.emit(optional_rendering_disabled)

	_load_tool_shortcuts(config)
	EventBus.push_event("on_config_update")

## 返回战斗动作 [param action] 的键帽文字，键盘按当前布局显示，鼠标侧键显示为 M4 或 M5。
func get_tool_shortcut_label(action: StringName) -> String:
	var code := _get_tool_shortcut(action) # InputMap 中实际生效的绑定编码。
	if is_tool_shortcut_mouse_button(code):
		return "M4" if code == MOUSE_BUTTON_XBUTTON1 else "M5"
	if code == KEY_SPACE:
		return "空格"
	var physical_key := code as Key # 键盘绑定沿用物理键位。
	var label := physical_key # 无界面进程以物理键位作为显示文字。
	if DisplayServer.get_name() != "headless":
		label = DisplayServer.keyboard_get_keycode_from_physical(physical_key)
	return OS.get_keycode_string(label if label != KEY_NONE else physical_key)

## 将战斗动作 [param action] 绑定到 [param code] 指定的物理键或鼠标侧键，冲突时返回错误。
func set_tool_shortcut(action: StringName, code: int) -> Error:
	var bindings: Dictionary[StringName, int] = _current_tool_shortcuts() # 根据实际生效的绑定检查冲突。
	if not bindings.has(action) or not _is_supported_tool_shortcut(code, action):
		return ERR_INVALID_PARAMETER
	for other: StringName in bindings: # 同一按键只允许绑定一项战斗动作。
		if other != action and bindings[other] == code:
			return ERR_ALREADY_IN_USE
	bindings[action] = code
	return _save_tool_shortcuts(bindings)

## 恢复全部战斗快捷键的默认键位，返回保存结果。
func reset_tool_shortcuts() -> Error:
	return _save_tool_shortcuts(_default_tool_shortcuts())

## [param code] 是两枚可绑定的鼠标侧键之一时返回 true，其编号与支持的键盘键码不重叠。
static func is_tool_shortcut_mouse_button(code: int) -> bool:
	return code == MOUSE_BUTTON_XBUTTON1 or code == MOUSE_BUTTON_XBUTTON2

## 返回绑定编码 [param code] 是否允许用于 [param action]。空格供暂停使用，Shift 供倍速使用。
func _is_supported_tool_shortcut(code: int, action: StringName) -> bool:
	return is_tool_shortcut_mouse_button(code) or (code >= KEY_A and code <= KEY_Z) \
		or (code >= KEY_F1 and code <= KEY_F12) or (action == PAUSE_ACTION and code == KEY_SPACE) \
		or (action == BATTLE_SPEED_ACTION and code == KEY_SHIFT)

## 返回 [param action] 当前的物理键码或鼠标侧键编号，未知动作返回 KEY_NONE。
func _get_tool_shortcut(action: StringName) -> int:
	if InputMap.has_action(action):
		var events: Array[InputEvent] = InputMap.action_get_events(action) # 每个战斗动作只保留一个快捷键事件。
		if not events.is_empty():
			if events[0] is InputEventKey:
				return (events[0] as InputEventKey).physical_keycode
			if events[0] is InputEventMouseButton:
				return (events[0] as InputEventMouseButton).button_index
	return _default_tool_shortcut(action) if TOOL_SHORTCUTS.has(action) else KEY_NONE

## 返回已知 [param action] 的默认键位。铲子和手套的默认键从项目输入映射读取。
func _default_tool_shortcut(action: StringName) -> int:
	var shortcut: Dictionary = TOOL_SHORTCUTS[action] # 技能、暂停和倍速由配置表指定默认键。
	if shortcut.has("default_key"):
		return shortcut.default_key
	var binding: InputEventKey = ProjectSettings.get_setting("input/%s" % action)["events"][0] # 项目内的铲子或手套键。
	return binding.physical_keycode

## 返回全部动作的默认键位，供直接启动关卡和恢复默认使用。
func _default_tool_shortcuts() -> Dictionary[StringName, int]:
	var bindings: Dictionary[StringName, int] = {} # 动作到默认键码的映射。
	for action: StringName in TOOL_SHORTCUTS: # 配置表列出的每个可编辑动作。
		bindings[action] = _default_tool_shortcut(action)
	return bindings

## 返回当前战斗绑定的副本，供检查冲突和写盘失败时恢复。
func _current_tool_shortcuts() -> Dictionary[StringName, int]:
	var bindings: Dictionary[StringName, int] = {} # 动作到实际生效键码的映射。
	for action: StringName in TOOL_SHORTCUTS: # 统一覆盖设置页支持的每个动作。
		bindings[action] = _get_tool_shortcut(action)
	return bindings

## 从 [param config] 加载有效且不冲突的绑定，再为缺省动作分配默认键。
## 旧版首槽默认使用 Q。迁移后采用新默认键，新版手动绑定的 Q 仍可读取。
func _load_tool_shortcuts(config: ConfigFile) -> void:
	var bindings: Dictionary[StringName, int] = {} # 先记录档案里有效的键位，优先保留玩家选择。
	var used: Array[int] = [] # 同一输入只分给一个战斗动作。
	for action: StringName in TOOL_SHORTCUTS: # 先读取保存字段，再统一补默认值。
		var field: String = TOOL_SHORTCUTS[action].config_key # 当前动作在 shortcuts 段内的字段。
		var saved: Variant = config.get_value("shortcuts", field, KEY_NONE) # 未保存时交给默认键分配。
		if action == SKILL_ACTIONS[0] and not config.has_section_key("shortcuts", field):
			saved = config.get_value("shortcuts", "character_skill", KEY_Q)
			if saved is int and saved == KEY_Q:
				continue
		if saved is int and _is_supported_tool_shortcut(saved, action) and saved not in used:
			bindings[action] = saved
			used.append(saved)
	for action: StringName in TOOL_SHORTCUTS: # 为缺失、无效或冲突的记录补充键位。
		if bindings.has(action):
			continue
		var code: int = _default_tool_shortcut(action) # 优先使用该动作的默认键。
		if code in used:
			for candidate: int in range(KEY_F1, KEY_F12 + 1): # 用第一个空闲功能键保留旧档的自定义键位。
				if candidate not in used:
					code = candidate
					break
		bindings[action] = code
		used.append(code)
	_apply_tool_shortcuts(bindings)
	tool_shortcuts_changed.emit()

## 将 [param bindings] 应用到 InputMap，每个动作只注册一个键盘或鼠标事件。
func _apply_tool_shortcuts(bindings: Dictionary[StringName, int]) -> void:
	for action: StringName in bindings: # 支持直接启动时动态注册尚未存在的动作。
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var code: int = bindings[action] # 物理键码或鼠标侧键编号。
		var binding: InputEvent # 按绑定编码选择输入设备，不限制具体设备。
		if is_tool_shortcut_mouse_button(code):
			var mouse := InputEventMouseButton.new() # 触发不依赖指针位置。
			mouse.button_index = code as MouseButton
			binding = mouse
		else:
			var key := InputEventKey.new() # 保留工具和技能使用物理键位的约定。
			key.physical_keycode = code as Key
			binding = key
		binding.device = -1
		InputMap.action_erase_events(action)
		InputMap.action_add_event(action, binding)

## 保存 [param bindings] 中的键位。写盘失败时恢复此前所有动作并返回错误。
func _save_tool_shortcuts(bindings: Dictionary[StringName, int]) -> Error:
	var previous: Dictionary[StringName, int] = _current_tool_shortcuts() # 保存失败时按完整快照回滚。
	if previous == bindings:
		return OK
	_apply_tool_shortcuts(bindings)
	var result: Error = save_config() # 沿用该玩家的配置写盘入口。
	if result != OK:
		_apply_tool_shortcuts(previous)
		return result
	tool_shortcuts_changed.emit()
	return OK

## 返回 [param mode] 的选择副本，未保存过该页时返回空字典。
func get_research_selection(mode: String) -> Dictionary:
	var selection: Variant = _research_selections.get(mode, {}) # 外部不能修改配置中存储的副本。
	return selection.duplicate(true) if selection is Dictionary else {}

## 保存当前玩家在 [param mode] 的 [param selection]，空字典移除该页记录。[br]
## 记录未变化时不写盘。
func remember_research_selection(mode: String, selection: Dictionary) -> void:
	var path: String = _get_config_path()
	if path.is_empty() or not Global.WriterGate.held():
		return
	if selection.is_empty():
		if not _research_selections.erase(mode):
			return
	elif _research_selections.get(mode, {}) == selection:
		return
	else:
		_research_selections[mode] = selection.duplicate(true)
	_research_pending_path = path
	if _research_save_timer.is_stopped():
		_research_save_timer.start()

## 正常关闭、切档及配置显式保存均使用同一个写入入口。
func flush_research_selection() -> void:
	if _research_pending_path.is_empty():
		return
	if _research_pending_path != _get_config_path():
		_research_pending_path = ""
		_research_save_timer.stop()
		return
	if save_config() != OK:
		_research_save_timer.start(1.0)

## 即时切换可选渲染；先落盘确认，失败恢复旧选项以免界面状态分裂。
func set_optional_rendering_disabled(disabled: bool) -> Error:
	if optional_rendering_disabled == disabled:
		return OK
	var previous: bool = optional_rendering_disabled
	optional_rendering_disabled = disabled
	var status: Error = save_config()
	if status != OK:
		optional_rendering_disabled = previous
		return status
	optional_rendering_changed.emit(optional_rendering_disabled)
	return OK

## 即时保存角色技能演出偏好；写盘失败则恢复原值，不发送错误状态。
func set_skill_cut_in_disabled(disabled: bool) -> Error:
	if skill_cut_in_disabled == disabled:
		return OK
	var previous := skill_cut_in_disabled
	skill_cut_in_disabled = disabled
	var status := save_config()
	if status != OK:
		skill_cut_in_disabled = previous
		return status
	skill_cut_in_changed.emit(disabled)
	return OK

## 上次自测状态可为 not_run / running / passed / canceled。
func get_render_probe_state() -> String:
	return _render_probe_state

## 自测先同步记录 running，原生崩溃后仍能看见未完成标记。
func set_render_probe_state(next_state: String) -> Error:
	if next_state not in ["not_run", "running", "passed", "canceled"]:
		return ERR_INVALID_PARAMETER
	if _get_config_path().is_empty():
		return ERR_UNCONFIGURED
	var previous: String = _render_probe_state
	_render_probe_state = next_state
	var status: Error = save_config()
	if status != OK:
		_render_probe_state = previous
	return status

## 将当前玩家的设置和已记住的研究室选择写入同一份配置，返回写盘结果。
## 无当前玩家时只应用本次运行的设置。
func save_config() -> Error:
	if not Global.WriterGate.held():
		return ERR_UNAVAILABLE
	var path := _get_config_path() # 没有当前玩家时不写文件。
	if path.is_empty():
		return OK

	var config := ConfigFile.new() # 使用运行态的设置构建完整配置。

	# 音乐相关
	config.set_value("audio", "master", SoundManager.get_volum(SoundManager.Bus.MASTER))
	config.set_value("audio", "bgm", SoundManager.get_volum(SoundManager.Bus.BGM))
	config.set_value("audio", "sfx", SoundManager.get_volum(SoundManager.Bus.SFX))

	# 用户选项控制台相关
	config.set_value("user_control", "display_plant_HP_label", display_plant_HP_label)
	config.set_value("user_control", "display_zombie_HP_label", display_zombie_HP_label)
	config.set_value("user_control", "card_slot_top_mouse_focus", card_slot_top_mouse_focus)
	config.set_value("user_control", "fog_is_static", fog_is_static)
	config.set_value("user_control", "plant_be_shovel_front", plant_be_shovel_front)
	config.set_value("user_control", "track_bullet_mouse", track_bullet_mouse)
	# 兼容开关属于用户配置，不与 JSON 冒险存档或硬件型号绑定。
	config.set_value("graphics", "disable_optional_rendering", optional_rendering_disabled)
	config.set_value("graphics", "disable_skill_cut_in", skill_cut_in_disabled)
	config.set_value("graphics", "render_probe_state", _render_probe_state)
	Global.mobile.store(config)

	for action: StringName in TOOL_SHORTCUTS: # 各字段保存物理键码或鼠标侧键编号。
		config.set_value("shortcuts", TOOL_SHORTCUTS[action].config_key, _get_tool_shortcut(action))

	if not _research_selections.is_empty():
		config.set_value("research", "selections", _research_selections)

	var status: Error = config.save(path)
	if status == OK and _research_pending_path == path:
		_research_pending_path = ""
		if _research_save_timer != null:
			_research_save_timer.stop()
	return status
