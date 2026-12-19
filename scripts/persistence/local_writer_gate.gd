## 桌面正式实例共用回环端口；源码自动化在独立数据目录中互斥。
extends RefCounted

## 所有官方桌面安装共用此回环端口；占用时禁止改用备用端口。
const PORT := 43871
## 占用期间保留唯一强引用，异常退出时由操作系统收回。
static var _listener: TCPServer
## 仅当本进程独占测试数据目录时记录锁目录；放在 user:// 外，避免混入玩家索引。
static var _test_lock := ""
## Android 不申请联网权限，沿用应用自身进程边界。
static var _android_session := false

## 在 Global 入树、子节点启动前调用，返回当前进程是否已独占写入资格。失败时不等待或切换锁。
static func acquire() -> bool:
	if held():
		return true
	if OS.has_feature("android"):
		_android_session = true
		return true
	# 在尝试正式端口前分流。导出包忽略测试环境，普通 F5 也始终使用正式端口。
	if OS.has_feature("editor"):
		var data := OS.get_data_dir().replace("\\", "/").simplify_path() # 只根据实际数据根分流，项目路径和无头模式均不能授权。
		if OS.has_environment("PVZ_TEST_USER_ROOT"):
			var declared := OS.get_environment("PVZ_TEST_USER_ROOT").replace("\\", "/").simplify_path() # 外部工具单独声明的隔离目录。
			if declared != data or data.get_file() != "pvz-test-user":
				push_error("PVZ_TEST_USER_ROOT 与实际测试数据根不符，已拒绝写入。")
				return false
		if data.get_file().to_lower() == "pvz-test-user" or _is_review_directory(data):
			return _acquire_test_directory(data)
	var candidate := TCPServer.new() # 未取得端口时不保留候选句柄。
	if candidate.listen(PORT, "127.0.0.1") != OK:
		return false
	_listener = candidate
	return true

## 兼容将 [param data] 重定向到工程内或工程旁 _review 子目录的旧脚本，避免误认玩家路径中的同名目录。
static func _is_review_directory(data: String) -> bool:
	var project := ProjectSettings.globalize_path("res://").replace("\\", "/").simplify_path().trim_suffix("/") # 当前工程的绝对路径。
	if OS.has_feature("windows"):
		project = project.to_lower()
		data = data.to_lower()
	return data.begins_with(project.path_join("_review/")) or data.begins_with(project.get_base_dir().path_join("_review/"))

## 在专用数据根 [param root] 中独占测试写入资格。重定向失效或目录已占用时立即拒绝，不回退到正式端口。
static func _acquire_test_directory(root: String) -> bool:
	var user := OS.get_user_data_dir().replace("\\", "/").simplify_path() # 实际玩家目录也必须属于该根。
	if not root.is_absolute_path() or not user.begins_with(root + "/"):
		push_error("实际存档不在测试数据目录内，已拒绝写入。")
		return false
	var lock := root.path_join(".pvz-writer") # 非递归创建；同一目录只有第一个进程能够成功。
	if DirAccess.make_dir_absolute(lock) != OK:
		push_error("无法独占测试目录，请为每个进程创建新的隔离目录。")
		return false
	_test_lock = lock
	return true

## 返回当前进程是否拥有业务写入资格；查询不会隐式取得资格。
static func held() -> bool:
	return _android_session or not _test_lock.is_empty() or (_listener != null and _listener.is_listening())

## 在最后一个持久化服务退出并排空写入后主动释放。
static func release() -> void:
	if not _test_lock.is_empty():
		if DirAccess.remove_absolute(_test_lock) != OK:
			push_warning("测试写入锁未能清理，请勿复用本次隔离目录。")
		_test_lock = ""
	if _listener != null:
		_listener.stop()
		_listener = null
	_android_session = false
