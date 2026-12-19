## 桌面设置栏中的独立导出按钮：使用系统保存窗口写出当前玩家的真实存档。
extends Button
class_name DesktopSaveExportButton

## 写文件的唯一入口，隔离桌面平台操作与设置窗口布局。
const Writer = preload("res://scripts/adventure/player/desktop_save_export_writer.gd")

## 初始化为设置栏顶部的小操作按钮，复用现成的木纹按钮主题。
func _ready() -> void:
	text = Global.localization.revision_text("ui.ui.desktop_save_export_button._ready", "导出存档")
	theme_type_variation = &"Keycap"
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	accessibility_name = Global.localization.revision_text("ui.ui.desktop_save_export_button._ready", "导出当前玩家存档文件")
	tooltip_text = Global.localization.revision_text("ui.ui.desktop_save_export_button._ready", "将当前冒险版存档保存到电脑")
	pressed.connect(_open_save_dialog)

## 保存当前玩家进度并冻结单次导出的原始字节，然后交由文件选择器决定位置。
func _open_save_dialog() -> void:
	if Global.save_service == null:
		_show_result("无当前存档")
		return
	var captured: Dictionary = SaveExportSnapshot.capture() # 复核己方提交摘要后冻结，所有平台共用同一入口。
	if captured.is_empty():
		_show_result("先进入存档")
		return
	var snapshot: PackedByteArray = captured.bytes # 文件选择器等待期间保持同一份原字节。
	var picker := FileDialog.new() # 使用系统提供的文件保存对话框。
	picker.title = "保存冒险版存档"
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	picker.filters = PackedStringArray(["*.json ; JSON 存档"])
	picker.use_native_dialog = true
	var stamp: String = Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "_") # 文件名仅使用本机时间。
	picker.current_file = "PVZAdventure_" + stamp + ".json"
	picker.file_selected.connect(_write_selected.bind(picker, snapshot))
	picker.canceled.connect(picker.queue_free)
	add_child(picker)
	picker.popup_centered(Vector2i(740, 480))

## 对 [param destination] 校验最终路径，关闭 [param picker] 后把独立的 [param snapshot] 导出。
func _write_selected(destination: String, picker: FileDialog, snapshot: PackedByteArray) -> void:
	picker.queue_free()
	var target: String = Writer.external_target(destination) # 自动扩展名与实际落盘共用同一规则。
	if target.is_empty():
		_show_result("请选择游戏数据目录之外的位置")
		return
	_show_result("导出中…")
	var success: bool = Writer.write_snapshot(target, snapshot) # 完整写入并校验后才算成功。
	_show_result("导出成功" if success else "导出失败")

## 保留按钮功能，反馈只占原按钮的一行，不增加技术对话框。
func _show_result(message: String) -> void:
	text = message
