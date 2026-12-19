## 原生资源载入能力边界；不以屏蔽诊断代替线程安全。
extends RefCounted

const NATIVE_EXTENSIONS: Array[String] = ["png", "jpg", "jpeg", "webp", "exr", "svg", "ogg", "wav", "mp3", "ttf", "otf", "ttc", "woff", "woff2"]

## Android 继续使用已验收分帧策略；Dummy 4.7.x 的 RID owner 不支持跨线程创建。
## 上游 godot#124139 / #121958，切换引擎版本时需重新验收此能力边界。
static func allows_native(force_frame: bool = false) -> bool:
	return not force_frame and not OS.has_feature("android") and DisplayServer.get_name() != "headless" \
		and RenderingServer.get_current_rendering_driver_name() != "dummy"

## 不允许场景、脚本和资源容器进入原生工作线程。
static func is_native_asset(path: String) -> bool:
	return NATIVE_EXTENSIONS.has(path.get_extension().to_lower())
