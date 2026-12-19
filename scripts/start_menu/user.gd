extends Control
class_name User

const ONE_USER_BUTTON = preload("uid://5yk8fhfwgwo0")

@onready var v_box_container: VBoxContainer = $Panel/PanelContainer/ScrollContainer/VBoxContainer
@onready var button_create: Button = $Panel/PanelContainer/ScrollContainer/VBoxContainer/ButtonCreate
@onready var panel_create_new_user: PanelCreateNewUser = $PanelCreateNewUser
@onready var dialog_create_user: Dialog = $Panel/DialogCreateUser
@onready var dialog_choose_null: Dialog = $Panel/DialogChooseNull
@onready var dialog_error: DialogError = $DialogError
@onready var panel_rename_user: PanleRenameUser = $PanelRenameUser
@onready var dialog_confirm_del: DialogConfirm = $DialogConfirmDel

@onready var texture_button_rename: PVZButtonBase = $Panel/HBoxContainer/TextureButtonRename
@onready var texture_button_ok: PVZButtonBase = $Panel/HBoxContainer/TextureButtonOk
@onready var texture_button_del: PVZButtonBase = $Panel/HBoxContainer/TextureButtonDel
@onready var texture_button_cancel: PVZButtonBase = $Panel/HBoxContainer/TextureButtonCancel

## 所有用户名的button
var all_user_button:Array[OneUserButton] = []
## 当前选择的用户button
var curr_user_button:OneUserButton

## 手机档案适配仅在选择器在场期间有效。
var _phone: Node

## 完成原生控件的本地化后再同步手机按钮文案。
func _ready() -> void:
	# 仅英文启动时绑定场景自带的固定文案，原版场景与动态状态保持不变。
	if Global.localization.get_locale() != "zh_CN":
		if get_node_or_null("Panel/Label") != null and get_node("Panel/Label").text == "你叫啥？":
			get_node("Panel/Label").text = Global.localization.revision_text("scene.ui.profile_selector.Panel.Label.text", "你叫啥？")
		if get_node_or_null("Panel/PanelContainer/ScrollContainer/VBoxContainer/ButtonCreate/Label") != null and get_node("Panel/PanelContainer/ScrollContainer/VBoxContainer/ButtonCreate/Label").text == "（建立一位新用户）":
			get_node("Panel/PanelContainer/ScrollContainer/VBoxContainer/ButtonCreate/Label").text = Global.localization.revision_text("scene.ui.profile_selector.Panel.PanelContainer.ScrollContainer.VBoxContainer.ButtonCreate.Label.text", "（建立一位新用户）")
		if get_node_or_null("Panel/HBoxContainer/TextureButtonRename/Label") != null and get_node("Panel/HBoxContainer/TextureButtonRename/Label").text == "重命名":
			get_node("Panel/HBoxContainer/TextureButtonRename/Label").text = Global.localization.revision_text("scene.ui.profile_selector.Panel.HBoxContainer.TextureButtonRename.Label.text", "重命名")
		if get_node_or_null("Panel/HBoxContainer/TextureButtonOk/Label") != null and get_node("Panel/HBoxContainer/TextureButtonOk/Label").text == "好":
			get_node("Panel/HBoxContainer/TextureButtonOk/Label").text = Global.localization.revision_text("scene.ui.profile_selector.Panel.HBoxContainer.TextureButtonOk.Label.text", "好")
		if get_node_or_null("Panel/HBoxContainer/TextureButtonDel/Label") != null and get_node("Panel/HBoxContainer/TextureButtonDel/Label").text == "删除":
			get_node("Panel/HBoxContainer/TextureButtonDel/Label").text = Global.localization.revision_text("scene.ui.profile_selector.Panel.HBoxContainer.TextureButtonDel.Label.text", "删除")
		if get_node_or_null("Panel/HBoxContainer/TextureButtonCancel/Label") != null and get_node("Panel/HBoxContainer/TextureButtonCancel/Label").text == "取消":
			get_node("Panel/HBoxContainer/TextureButtonCancel/Label").text = Global.localization.revision_text("scene.ui.profile_selector.Panel.HBoxContainer.TextureButtonCancel.Label.text", "取消")
		if get_node_or_null("Panel/DialogCreateUser/Label") != null and get_node("Panel/DialogCreateUser/Label").text == "请选择一个用户，\n并点击“好”":
			get_node("Panel/DialogCreateUser/Label").text = Global.localization.revision_text("scene.ui.profile_selector.Panel.DialogCreateUser.Label.text", "请选择一个用户，\n并点击“好”")
		if get_node_or_null("Panel/DialogChooseNull/Label") != null and get_node("Panel/DialogChooseNull/Label").text == "请选择一个用户":
			get_node("Panel/DialogChooseNull/Label").text = Global.localization.revision_text("scene.ui.profile_selector.Panel.DialogChooseNull.Label.text", "请选择一个用户")
		if get_node_or_null("PanelCreateNewUser/Label") != null and get_node("PanelCreateNewUser/Label").text == "新用户":
			get_node("PanelCreateNewUser/Label").text = Global.localization.revision_text("scene.ui.profile_selector.PanelCreateNewUser.Label.text", "新用户")
		if get_node_or_null("PanelCreateNewUser/Label2") != null and get_node("PanelCreateNewUser/Label2").text == "请输入你的名字：":
			get_node("PanelCreateNewUser/Label2").text = Global.localization.revision_text("scene.ui.profile_selector.PanelCreateNewUser.Label2.text", "请输入你的名字：")
		if get_node_or_null("PanelCreateNewUser/HBoxContainer/ButtonOK/Label") != null and get_node("PanelCreateNewUser/HBoxContainer/ButtonOK/Label").text == "好":
			get_node("PanelCreateNewUser/HBoxContainer/ButtonOK/Label").text = Global.localization.revision_text("scene.ui.profile_selector.PanelCreateNewUser.HBoxContainer.ButtonOK.Label.text", "好")
		if get_node_or_null("PanelCreateNewUser/HBoxContainer/ButtonCancel/Label") != null and get_node("PanelCreateNewUser/HBoxContainer/ButtonCancel/Label").text == "取消":
			get_node("PanelCreateNewUser/HBoxContainer/ButtonCancel/Label").text = Global.localization.revision_text("scene.ui.profile_selector.PanelCreateNewUser.HBoxContainer.ButtonCancel.Label.text", "取消")
		if get_node_or_null("PanelCreateNewUser/DialogError/Label") != null and get_node("PanelCreateNewUser/DialogError/Label").text == "用户名不能为空":
			get_node("PanelCreateNewUser/DialogError/Label").text = Global.localization.revision_text("scene.ui.profile_selector.PanelCreateNewUser.DialogError.Label.text", "用户名不能为空")
		if get_node_or_null("PanelRenameUser/Label") != null and get_node("PanelRenameUser/Label").text == "新用户":
			get_node("PanelRenameUser/Label").text = Global.localization.revision_text("scene.ui.profile_selector.PanelRenameUser.Label.text", "新用户")
		if get_node_or_null("PanelRenameUser/Label2") != null and get_node("PanelRenameUser/Label2").text == "请输入你的名字：":
			get_node("PanelRenameUser/Label2").text = Global.localization.revision_text("scene.ui.profile_selector.PanelRenameUser.Label2.text", "请输入你的名字：")
		if get_node_or_null("PanelRenameUser/HBoxContainer/ButtonOK/Label") != null and get_node("PanelRenameUser/HBoxContainer/ButtonOK/Label").text == "好":
			get_node("PanelRenameUser/HBoxContainer/ButtonOK/Label").text = Global.localization.revision_text("scene.ui.profile_selector.PanelRenameUser.HBoxContainer.ButtonOK.Label.text", "好")
		if get_node_or_null("PanelRenameUser/HBoxContainer/ButtonCancel/Label") != null and get_node("PanelRenameUser/HBoxContainer/ButtonCancel/Label").text == "取消":
			get_node("PanelRenameUser/HBoxContainer/ButtonCancel/Label").text = Global.localization.revision_text("scene.ui.profile_selector.PanelRenameUser.HBoxContainer.ButtonCancel.Label.text", "取消")
		if get_node_or_null("PanelRenameUser/DialogError/Label") != null and get_node("PanelRenameUser/DialogError/Label").text == "用户名不能为空":
			get_node("PanelRenameUser/DialogError/Label").text = Global.localization.revision_text("scene.ui.profile_selector.PanelRenameUser.DialogError.Label.text", "用户名不能为空")
		if get_node_or_null("DialogError/Label") != null and get_node("DialogError/Label").text == "用户名不能为空":
			get_node("DialogError/Label").text = Global.localization.revision_text("scene.ui.profile_selector.DialogError.Label.text", "用户名不能为空")
	if Global.mobile.enabled:
		_phone = preload("res://scripts/ui/mobile/mobile_profiles.gd").new()
		add_child(_phone)
		_phone.setup(self)
		Global.mobile.layout_changed.connect(_fit_mobile)
		visibility_changed.connect(_fit_mobile)
	create_curr_all_user_button()
	Global.user_manager.signal_users_update.connect(update_curr_user_button)
	button_create.pressed.connect(_on_button_create_pressed)

	texture_button_rename.pressed.connect(_on_button_rename_pressed)
	texture_button_ok.pressed.connect(_on_button_ok_pressed)
	texture_button_del.pressed.connect(_on_button_del_pressed)
	texture_button_cancel.pressed.connect(_on_button_cancel_pressed)

	dialog_confirm_del.confirmed.connect(_on_delete_confirmed)

## 当前选择器以零尺寸中心为锚点，移动时保留主窗与活动编辑框之间的位置。
func _fit_mobile() -> void:
	if not is_visible_in_tree():
		return
	var area := Global.mobile.safe_rect(8) # 横屏挖孔、安全留边和旧画布都由同一服务换算。
	var ratio := minf(Global.mobile.ui_scale * 1.06, minf(area.size.x / 620.0, area.size.y / 540.0)) # 顶部装饰也要完整。
	scale = Vector2.ONE * ratio
	position = area.get_center().round()
	var keyboard_top: float = Global.mobile.keyboard_top() # 使用统一转换后的输入法上沿。
	for edit: LineEdit in [panel_create_new_user.line_edit, panel_rename_user.line_edit]: # 只应有一个编辑框处于焦点。
		if edit.has_focus() and edit.is_visible_in_tree():
			# 输入行 68，往下 112 包含空隙、按钮和底部余量。极矮时优先露出文字，不把触点缩至不可用。
			ratio = minf(ratio, maxf(0.76, (keyboard_top - area.position.y - 12.0) / 180.0))
			scale = Vector2.ONE * ratio
			var line := edit.get_global_rect() # 以本次缩放后的边界避让键盘。
			var offset := minf(0.0, keyboard_top - line.end.y - 112.0 * ratio) # 键盘收起时自然回落到原位。
			position.y += maxf(area.position.y + 6.0 - line.position.y, offset)
			break

## 返回键逐层收起当前提示、确认或编辑框，永不代点删除或确定。
func mobile_back() -> void:
	if is_instance_valid(_phone) and is_instance_valid(_phone.notice):
		_phone.notice.dismiss()
		return
	if dialog_confirm_del.visible:
		dialog_confirm_del._on_cancel_pressed()
		return
	for notice: Dialog in [dialog_error, panel_rename_user.dialog_error, panel_create_new_user.dialog_error,
			dialog_choose_null, dialog_create_user]: # 子对话框的优先级高于档案列表。
		if notice.is_visible_in_tree():
			notice._on_button_pressed()
			return
	if panel_create_new_user.visible:
		panel_create_new_user._on_button_cancel_pressed()
	elif panel_rename_user.visible:
		panel_rename_user._on_button_cancel_pressed()
	else:
		_on_button_cancel_pressed()

## 新增、删除、改名 更新当前用户按钮
func update_curr_user_button():
	var selected := "" # 用户新建或改名成功后保留对应的选择，仍由用户确认切换。
	if is_instance_valid(_phone):
		if panel_create_new_user.visible:
			selected = panel_create_new_user.line_edit.text.strip_edges()
		elif panel_rename_user.visible:
			selected = panel_rename_user.line_edit.text.strip_edges()
	del_curr_all_user_button()
	create_curr_all_user_button()
	if not selected.is_empty():
		for entry: OneUserButton in all_user_button: # 匹配服务已经接纳的最终身份。
			if entry.user_name_on_curr_button == selected:
				_on_choosed_new_user_button(entry)
				v_box_container.get_parent().ensure_control_visible.call_deferred(entry)
				break

## 删除所有的用户按钮
func del_curr_all_user_button():
	## 删除当前用户button
	for i in range(all_user_button.size()-1, -1, -1):
		var one_user_button:OneUserButton = all_user_button[i]
		all_user_button.erase(one_user_button)
		one_user_button.queue_free()
	curr_user_button = null

## 创建所有的用户按钮
func create_curr_all_user_button():
	if Global.user_manager.all_user_name.is_empty():
		visible = true
		panel_create_new_user.visible = true
		return

	for i in range(Global.user_manager.all_user_name.size()):
		var one_user_button:OneUserButton = ONE_USER_BUTTON.instantiate()
		v_box_container.add_child(one_user_button)
		all_user_button.append(one_user_button)
		one_user_button.set_button_user_name(Global.user_manager.all_user_name[i])
		if Global.mobile.enabled:
			_phone.row(one_user_button, one_user_button.label)
		one_user_button.pressed.connect(_on_choosed_new_user_button.bind(one_user_button))
		if Global.user_manager.curr_user_name == Global.user_manager.all_user_name[i]:
			curr_user_button = one_user_button
			curr_user_button.on_user_be_choosed()
	v_box_container.move_child(button_create, -1)
	if is_instance_valid(_phone):
		_phone.refresh_rows()

## 当点击选择新用户时
func _on_choosed_new_user_button(new_user_button:OneUserButton):
	if curr_user_button != null:
		curr_user_button.on_user_cancel_choosed()
	new_user_button.on_user_be_choosed()
	curr_user_button = new_user_button
	if is_instance_valid(_phone):
		_phone.refresh_rows()

## 点击创建新用户时
func _on_button_create_pressed():
	panel_create_new_user.visible = true

## 点击重命名按钮
func _on_button_rename_pressed():
	if curr_user_button == null:
		dialog_choose_null.visible = true
		return
	if is_instance_valid(_phone):
		panel_rename_user.line_edit.text = curr_user_button.user_name_on_curr_button
		panel_rename_user.line_edit.caret_column = panel_rename_user.line_edit.text.length()
	panel_rename_user.visible = true


## 点击 好 按钮
func _on_button_ok_pressed():
	if curr_user_button == null:
		dialog_choose_null.visible = true
		return
	var target: String = curr_user_button.user_name_on_curr_button
	var previous: String = Global.user_manager.curr_user_name
	if not Global.save_service.can_load_user(target):
		push_error("目标玩家存档无效，已取消切换：" + target)
		return
	if Global.save_service.is_current_profile_loaded() and not Global.save_service.save_now():
		push_error("当前玩家存档失败，已取消切换。")
		return
	if not Global.user_manager.set_current_user(target):
		return
	if not Global.reload_session_for_current_user():
		if not previous.is_empty():
			Global.user_manager.set_current_user(previous)
			Global.reload_session_for_current_user()
		push_error("目标档案加载失败，已取消本次切换。")
		return
	visible = false

## 点击 删除 按钮
func _on_button_del_pressed():
	if curr_user_button == null:
		dialog_choose_null.visible = true
		return

	# 显示确认对话框
	var target: String = curr_user_button.user_name_on_curr_button # 固定本次所选档名，防止延迟确认作用到新选择。
	var message: String = Global.localization.text("profile.delete.confirm", "确定要删除用户 \"%s\" 吗？\n该操作无法撤销！") % target # 桌面和手机使用同一条本地化文本。
	if is_instance_valid(_phone):
		_phone.confirm_delete(target, message)
	else:
		dialog_confirm_del.show_confirm(message)

## 确认删除用户
func _on_delete_confirmed():
	if curr_user_button == null:
		return

	var del_user_res = Global.user_manager.delete_user(curr_user_button.user_name_on_curr_button)

	if del_user_res.is_empty():
		pass
	else:
		dialog_error.update_text(del_user_res)
		dialog_error.visible = true

## 点击取消按钮
func _on_button_cancel_pressed():
	if curr_user_button == null:
		dialog_choose_null.visible = true
		return
	if Global.user_manager.curr_user_name.is_empty():
		dialog_create_user.visible = true
		return
	visible = false
