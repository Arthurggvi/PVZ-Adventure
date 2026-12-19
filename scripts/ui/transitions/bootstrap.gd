## 冷启动先展示阅读页，确认后才通过统一过渡进入海滨菜单。
## 返回城镇不经过本场景，存档及切场失败也只重试原请求。
extends Control

## 正式城镇菜单的唯一注册入口。
const MAIN_MENU := "res://scenes/main/01StartMenuCoastal.tscn"
## 启动首屏与正式场景共用小型表现，不静态引用城镇或角色场景。
const LoadingPresentation = preload("res://scripts/ui/transitions/loading_presentation.gd")
## 失败时继续保留的首屏表现；请求被接受后由过渡层接管其视觉快照。
var _presentation: Control
## 当前是否有可供玩家重试的失败，不允许在普通启动期重复请求。
var _failed := false
## 唯一加载管线，保持原有成功交接与失败输入恢复契约。
@onready var _transition: CanvasLayer = $SceneTransition

## 图形端从阅读页首次绘制完成开始计时，无头验收只替换绘制屏障。
func _ready() -> void:
	if OS.has_feature("android"):
		print("PVZ startup: bootstrap_ready elapsed_ms=", Time.get_ticks_msec())
	_transition.transition_failed.connect(_show_failure)
	_transition.revealed.connect(_on_revealed)
	var warning: Control = $StartupWarning # 资源只由场景持有，脚本不常驻预载头像。
	warning.confirmed.connect(_request_menu, CONNECT_ONE_SHOT)
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	warning.begin_reading()
	if Global.WriterGate.held() and not Global.profile_start_failed:
		_transition.prefetch_scene(MAIN_MENU)

## 阅读确认与失败重试复用同一入口，预读结果不代替存档检查和切场受理。
func _request_menu() -> void:
	if _transition.busy:
		return
	_failed = false
	if is_instance_valid(_presentation):
		remove_child(_presentation)
		_presentation.queue_free()
	_presentation = LoadingPresentation.new()
	_presentation.name = "LoadingPresentation"
	add_child(_presentation)
	_presentation.disable_action()
	_presentation.configure()
	_presentation.set_content_visible(true, true)
	if not Global.start_profile_services():
		_show_profile_failure()
		return
	if not _transition.change_scene(MAIN_MENU):
		_show_failure()
		return
	_transition.adopt_presentation(_presentation.snapshot())
	_presentation.hide()

## 沿用轻量首屏作为写入门和无效档案的停止点；玩家可重试或显式恢复上次备份。
func _show_profile_failure() -> void:
	_failed = true
	var message: String = Global.localization.text("save.writer_busy", "无法取得存档写入权限。请关闭其他游戏窗口或检查端口占用，然后重试。") # 端口被占用并不等于玩家双开。
	var retry: String = Global.localization.text("startup.retry", "重试") # 默认动作保持原轻量按钮。
	var action: Callable = _request_menu # 此刻不会进入游戏或创建玩家。
	if Global.WriterGate.held():
		message = Global.localization.text("save.login_error", "玩家存档加载失败。请检查存档文件和磁盘空间后重试。")
		var path: String = "user://" + Global.user_manager.curr_user_name + "/" + SaveService.SaveGameFileName + SaveFileStore.BACKUP_SUFFIX # 只允许同一玩家的保护副本。
		if FileAccess.file_exists(path):
			message = Global.localization.text("save.recovery_available", "当前存档无法加载。可恢复上次备份，恢复前的主档将保留副本。")
			retry = Global.localization.text("save.recover_backup", "恢复上次备份")
			action = _recover_backup.bind(path)
	_presentation.show_error(message)
	_presentation.set_action(retry, action)
	_on_revealed()

## 玩家主动选择 [param path] 后执行恢复；失败保留首屏，不覆盖损坏现场。
func _recover_backup(path: String) -> void:
	if Global.save_service.restore_profile_snapshot(path):
		_request_menu()
		return
	_presentation.show_error(Global.localization.text("save.recovery_failed", "备份恢复失败。请保留当前文件，检查磁盘与备份后重试。"))
	_presentation.set_action(Global.localization.text("startup.retry", "重试"), _request_menu)
	_on_revealed()

## 已接受请求后的失败也显示可操作反馈；统一过渡负责恢复输入。
func _show_failure() -> void:
	_failed = true
	_presentation.show_error(Global.localization.text("startup.menu_load_error", "菜单加载失败。"))
	_presentation.set_action(Global.localization.text("startup.retry", "重试"), _request_menu)
	if not _transition.busy:
		_on_revealed()

## 统一过渡完全释放输入后再显示错误并聚焦，避免按钮焦点互相覆盖。
func _on_revealed() -> void:
	if not _failed:
		return
	_presentation.show()
	_presentation.focus_action()

## [param event] 在加载失败且过渡空闲时允许重新请求菜单。
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") and _failed and not _transition.busy:
		_request_menu()
		get_viewport().set_input_as_handled()
