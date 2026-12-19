## 设备时间采样器；只读取平台时钟，不修改系统设置、不联网。
extends RefCounted

## Android 内置 Java 桥；其他平台保持空引用。
var _bridge: Variant
## Android SystemClock 类的缓存，避免反复反射。
var _system_clock: Variant
## 本进程设备开机计数；-1 表示系统不支持或不可读。
var _boot_count: int = -1


## 延迟初始化平台接口；只在时间服务第一次被使用时调用。
func _init() -> void:
	if OS.get_name() != "Android" or not Engine.has_singleton("JavaClassWrapper"):
		return
	_bridge = Engine.get_singleton("JavaClassWrapper")
	_system_clock = _bridge.wrap("android.os.SystemClock")
	if _bridge.get_exception() != null or _system_clock == null:
		_system_clock = null
		return
	if not _system_clock.has_java_method("elapsedRealtime"):
		_system_clock = null
		return
	_boot_count = _read_boot_count()


## 返回一次统一采样，时间单位为毫秒，均不受时区偏移影响。
func sample() -> Dictionary:
	# 设备时间可能不可用；绝不以进程时间冒充设备开机时间。
	var device_ms: int = _read_device_ms()
	# Unix UTC 时间仅是低可信日历观测值。
	var wall_ms: int = int(Time.get_unix_time_from_system() * 1000.0)
	return {"wall_ms": wall_ms, "device_ms": device_ms,
		"boot_count": _boot_count if device_ms >= 0 else -1,
		"session_ms": Time.get_ticks_msec(),
		"desktop_compat": OS.get_name() == "Windows"}


## 获取 Android 包含深度休眠的开机时长；失败返回 -1。
func _read_device_ms() -> int:
	if _system_clock == null:
		return -1
	# Java long 对应 GDScript int，动态调用失败时不得把零作为可信值。
	var value: Variant = _system_clock.elapsedRealtime()
	if _bridge.get_exception() != null or not value is int or value < 0:
		return -1
	return value


## Android API 24+ 的开机计数；仅作为连续性证据，不作为时间本身。
func _read_boot_count() -> int:
	if not Engine.has_singleton("AndroidRuntime"):
		return -1
	# 应用上下文不依赖当前 Activity 的可见性。
	var runtime: Variant = Engine.get_singleton("AndroidRuntime")
	# 4.7 标准模板动态提供 getApplicationContext，发行包中 has_method 即使可调用也返回 false。
	# 上下文只用于读取公开设置，无需申请危险权限。Java 对象继续逐项检查。
	var context: Variant = runtime.getApplicationContext()
	if context == null or _bridge.get_exception() != null or not context.has_java_method("getContentResolver"):
		return -1
	# API 24 以下或 OEM 设备不可读时使用默认值 -1。
	var settings: Variant = _bridge.wrap("android.provider.Settings$Global")
	if _bridge.get_exception() != null or settings == null or not settings.has_java_method("getInt"):
		return -1
	# ContentResolver 由 Android 提供，不访问用户文件。
	var resolver: Variant = context.getContentResolver()
	if _bridge.get_exception() != null or resolver == null:
		return -1
	# 字符串键在 Android API 24 起公开；不可用时不会拒绝启动。
	var value: Variant = settings.getInt(resolver, "boot_count", -1)
	if _bridge.get_exception() != null or not value is int or value < 0:
		return -1
	return value
