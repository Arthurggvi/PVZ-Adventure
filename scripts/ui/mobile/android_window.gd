## 安卓窗口的挖孔适配。只调整系统分配给游戏的绘制范围，触摸和遮挡仍交给 Godot。
extends RefCounted

## 标准模板已请求沿短边绘制。安卓 11 至 14 需要显式允许长边挖孔，安卓 15 起由系统处理。
static func allow_cutout() -> void:
	if not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
		return
	var version: Variant = JavaClassWrapper.wrap("android.os.Build$VERSION") # 只使用当前系统上已公开的窗口属性。
	if version == null or version.SDK_INT < 30 or version.SDK_INT >= 35:
		return
	var runtime: Variant = Engine.get_singleton("AndroidRuntime") # 复用标准模板的活动和主线程调度。
	# 标准模板动态提供桥接方法，发行包的 has_method 无法枚举它们。
	var activity: Variant = runtime.getActivity() # 只在这次请求期间持有系统活动。
	var layout: Variant = JavaClassWrapper.wrap("android.view.WindowManager$LayoutParams") # 由安卓提供模式常量。
	if activity == null or layout == null:
		return
	var always: int = layout.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS # 横屏时也允许背景延伸到镜头两旁。
	# 安卓 UI 线程只操作窗口，不访问场景树。系统完成布局后由原有尺寸与安全区通知重排。
	activity.runOnUiThread(runtime.createRunnableFromGodotCallable(func() -> void:
		if activity.isFinishing() or activity.isDestroyed():
			return
		var window: Variant = activity.getWindow() # 当前活动的普通全屏窗口。
		if window == null:
			return
		var params: Variant = window.getAttributes() # 保留模板设置的沉浸模式和输入法行为。
		# 4.7 的 JavaObject 无法直接写入实例字段，使用公开的 Java 字段接口。
		var field: Variant = params.getClass().getField("layoutInDisplayCutoutMode")
		if field == null or field.getInt(params) == always:
			return
		field.setInt(params, always)
		window.setAttributes(params)))
