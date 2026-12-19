## 只安装在录制快照中的写入门；严禁安装到正式工程脚本目录。
## 每次录制独占一次性 profile，并持有操作系统分配的回环套接字。
extends RefCounted

## 录制过程绝不申请正式发行版 43871 端口。
const PORT := 0
## 由当前进程持有，退出时由系统回收。
static var _listener: TCPServer

## 校验控制器发放的独立目录及一次性身份；缺失时直接拒绝。
static func acquire() -> bool:
	if held():
		return true
	# 录制控制器创建的绝对目录。
	var root: String = OS.get_environment("PVZ_RECORD_PROFILE_ROOT").replace("\\", "/").simplify_path().trim_suffix("/")
	# 由控制器实际配置 APPDATA/LOCALAPPDATA 后解析出的 user://。
	var actual: String = OS.get_user_data_dir().replace("\\", "/").simplify_path()
	# 每个进程专属的随机授权值。
	var token: String = OS.get_environment("PVZ_RECORD_TOKEN")
	if root.is_empty() or token.length() != 64 or not root.is_absolute_path():
		return false
	if not actual.to_lower().begins_with(root.to_lower() + "/"):
		return false
	if FileAccess.get_file_as_string(root.path_join(".pvz_recording_lease")).strip_edges() != token:
		return false
	# OS 原子分配可用端口；不预测端口，不探测后释放再重绑。
	var candidate := TCPServer.new()
	if candidate.listen(PORT, "127.0.0.1") != OK:
		return false
	_listener = candidate
	print("RECORDING_PROFILE_OK ", actual, " PORT ", candidate.get_local_port())
	return true

## 只查询当前进程的写入资格。
static func held() -> bool:
	return _listener != null and _listener.is_listening()

## 与正式写入门的生命周期接口一致。
static func release() -> void:
	if _listener != null:
		_listener.stop()
		_listener = null
