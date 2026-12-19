## 正式主菜单隐藏秘钥。桌面直接键入字母或数字，手机长按右上角打开输入框。
## 不读取其他场景的键盘输入、不拦截普通交互、不改变玩家现有装配。
extends Node

## 主菜单宿主及其现有窗口门禁。
var _menu: Control
## 只保留与已知兑换码开头相符的字符，匹配完成后立即清空。
var _prefix := ""
## 最后一次键入的单调时钟毫秒。
var _last_key: int = 0
## 手机长按的手指 ID，-1 表示没有候选。
var _touch: int = -1
## 长按原始位置，移动时取消。
var _origin: Vector2
## 长按有效时长，实际秒。
var _held: float = 0.0
## 秘钥弹窗仅在隐藏手势后创建。
var _dialog: ConfirmationDialog
## 输入控件随弹窗释放。
var _entry: LineEdit

## [param menu] 为真实正式海滨菜单。
func _init(menu: Control) -> void:
	_menu = menu

func _ready() -> void:
	set_process(false)
	if Global.mobile.enabled:
		Global.mobile.input_interrupted.connect(_cancel_touch)

## 仅在已完成准备的主菜单接受秘钥。
func _allowed() -> bool:
	return is_instance_valid(_menu) and _menu.initialized and get_tree().current_scene == _menu \
		and not _menu._entries_blocked() and not _menu.get_node("SceneTransition").busy \
		and not (is_instance_valid(_dialog) and _dialog.visible)

## [param event] 为未被 UI 消费的物理键盘事件。
func _unhandled_key_input(event: InputEvent) -> void:
	if not _allowed() or not event is InputEventKey or not event.pressed or event.echo:
		return
	var focus: Control = get_viewport().gui_get_focus_owner() # 不从玩家命名等文本框盗取输入。
	if focus is LineEdit or focus is TextEdit:
		return
	if event.keycode == KEY_SHIFT:
		return
	var character: int = event.unicode # 部分桌面输入法只交付字母或数字键码。
	if character == 0 and ((event.keycode >= KEY_A and event.keycode <= KEY_Z) or (event.keycode >= KEY_0 and event.keycode <= KEY_9)):
		character = event.keycode
	if character <= 0 or event.ctrl_pressed or event.meta_pressed or event.alt_pressed:
		_prefix = ""
		return
	var now: int = Time.get_ticks_msec() # 与系统改时无关的输入间隔。
	if now - _last_key > 3000:
		_prefix = ""
	_last_key = now
	_prefix += String.chr(character).to_upper()
	# 输错后仍可直接重新键入，保留最长匹配前缀，包括重复出现的开头字母。
	while not _prefix.is_empty():
		for code: String in PlayerEquipmentService.REDEEM_CODES: # 只有完整匹配才消费最后一个按键。
			if not code.begins_with(_prefix):
				continue
			if code == _prefix:
				_prefix = ""
				get_viewport().set_input_as_handled()
				_redeem(code)
			return
		_prefix = _prefix.substr(1)

## 手机在主菜单右上角长按 1.2 秒；普通点按和滑动不消费。
func _input(event: InputEvent) -> void:
	if not OS.has_feature("android"):
		return
	if event is InputEventScreenTouch:
		if not event.pressed:
			if event.index == _touch:
				_cancel_touch()
			return
		if not _allowed() or _touch >= 0:
			_cancel_touch()
			return
		var size: Vector2 = get_viewport().get_visible_rect().size # 适配刘海屏和横屏比例。
		if event.position.x >= size.x * 0.92 and event.position.y <= size.y * 0.13:
			_touch = event.index
			_origin = event.position
			_held = 0.0
			set_process(true)
	elif event is InputEventScreenDrag and event.index == _touch and event.position.distance_to(_origin) > 22.0:
		_cancel_touch()

func _process(delta: float) -> void:
	if not _allowed() or _touch < 0:
		_cancel_touch()
		return
	_held += delta
	if _held >= 1.2:
		_cancel_touch()
		_open_entry()

func _cancel_touch() -> void:
	_touch = -1
	_held = 0.0
	set_process(false)

## 手机提供可输入字母和数字的虚拟键盘；确认前不产生档案写入。
func _open_entry() -> void:
	if not _allowed():
		return
	if not is_instance_valid(_dialog):
		_dialog = ConfirmationDialog.new()
		_dialog.title = "?"
		_dialog.ok_button_text = Global.localization.revision_text("ui.ui.start_menu.coastal.lilizi_secret_input._open_entry", "确定")
		_dialog.cancel_button_text = Global.localization.revision_text("ui.ui.start_menu.coastal.lilizi_secret_input._open_entry", "取消")
		_dialog.exclusive = true
		add_child(_dialog)
		_entry = LineEdit.new()
		_entry.max_length = PlayerEquipmentService.REDEEM_MAX_LENGTH
		_entry.placeholder_text = Global.localization.revision_text("ui.ui.start_menu.coastal.lilizi_secret_input._open_entry", "输入秘钥")
		_entry.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
		_entry.custom_minimum_size = Vector2(280, 44)
		_dialog.add_child(_entry)
		Global.mobile.style_dialog(_dialog, Vector2(528, 188), false, _entry)
		_dialog.confirmed.connect(func(): _redeem(_entry.text))
		_entry.text_submitted.connect(func(value: String): _dialog.hide(); _redeem(value))
	_entry.clear()
	_dialog.popup_centered(Vector2i(320, 120))
	_entry.grab_focus()

## [param code] 为完整输入；只有已加载档案的准确秘钥才能发放。
func _redeem(code: String) -> void:
	if code.strip_edges().to_upper() not in PlayerEquipmentService.REDEEM_CODES or not is_instance_valid(_menu) or get_tree().current_scene != _menu:
		return
	if not Global.save_service.is_current_profile_loaded():
		_menu.dialogs.show_secret_notice("未选择存档", "请选择存档后重新输入秘钥。")
		return
	var state: AdventureState = Global.global_game_state.adventure_state # 当前加载的真实档案。
	var result := PlayerEquipmentService.redeem_code(code, state, Global.save_service.save_now) # 奖励与领取标记一起保存。
	match result:
		"cafe_granted":
			_menu.dialogs.show_secret_notice("都市人生 · 兑换成功", "全套时装，%d种角色晶石各%d个" % [EquipmentCatalog.CITY_LIFE.size(), PlayerEquipmentService.CITY_LIFE_CRYSTALS])
		"cafe_supplemented":
			_menu.dialogs.show_secret_notice("都市人生 · 补领成功", "时装已补齐，另%d种晶石各%d个" % [EquipmentCatalog.CITY_LIFE.size() - 1, PlayerEquipmentService.CITY_LIFE_CRYSTALS])
		"cafe_claimed":
			_menu.dialogs.show_secret_notice("已兑换", "本存档已领取这份奖励。")
		"granted": _menu.dialogs.show_secret_notice("获得隐藏角色", "狸狸子已进入时装背包。")
		"owned":
			# 重复秘钥不发物品、不改装配。只在已持有角色的当前菜单错换两块原生素材。
			var swap: Script = load("res://scripts/ui/start_menu/coastal/lilizi_menu_swap.gd")
			if not swap.start(_menu):
				_menu.dialogs.show_secret_notice("狸狸子", "该角色已在你的背包中。")
		"failed": _menu.dialogs.show_secret_notice("领取失败", "保存失败或资源不可用，请重试。")
