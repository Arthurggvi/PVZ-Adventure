## 四技能录制内的资源验收；逐帧记录真实渲染监视器，不把录片速度当实时帧率。
extends RefCounted

## 一 MiB 的字节数，所有输出显存数据用同一单位。
const MIB := 1048576.0
## 创建约翰前的场景资源基线。
var baseline := Vector3.ZERO
## 整段录制的纹理、视频、CPU 帧处理峰值。
var peak := Vector3.ZERO
## 当前动作的相同三项峰值。
var action_peak := Vector3.ZERO
## 基线中的实际渲染视口数量；新技能不应另建全屏渲染目标。
var viewports := 0
## 基线中的绘制调用数，仅用于观察。
var draw_calls := 0.0
## 动作期间最高绘制调用数，显示程序化特效成本。
var draw_peak := 0.0

## 返回纹理 MiB、总视频 MiB、CPU 处理毫秒；最后一项不能代表 GPU 完整耗时。
func snapshot() -> Vector3:
	return Vector3(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MIB, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MIB, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)

## [param tree] 提供真实节点树；仅边界点遍历，避免给逐帧验收加负担。
func viewport_count(tree: SceneTree) -> int:
	return tree.root.find_children("*", "SubViewport", true, false).size()

## [param tree] 为正式场景树。在约翰创建前设置唯一基线。
func begin(tree: SceneTree) -> void:
	baseline = snapshot()
	peak = baseline
	viewports = viewport_count(tree)
	draw_calls = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	print("JOHN_BASELINE texture_mib=", baseline.x, " video_mib=", baseline.y, " subviewports=", viewports, " draws=", draw_calls)

## [param label] 标识新动作；仅重置当前动作峰值，保留整段最大值。
func start_action(label: StringName) -> void:
	action_peak = snapshot()
	draw_peak = 0.0
	print("JOHN_MEMORY_ACTION_BEGIN ", label, " texture_mib=", action_peak.x, " video_mib=", action_peak.y)

## 逐帧采样现有引擎监视器，不创建纹理或资源。
func sample() -> void:
	var current := snapshot() # 当前帧的真实资源读数。
	peak = Vector3(maxf(peak.x, current.x), maxf(peak.y, current.y), maxf(peak.z, current.z))
	action_peak = Vector3(maxf(action_peak.x, current.x), maxf(action_peak.y, current.y), maxf(action_peak.z, current.z))
	draw_peak = maxf(draw_peak, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))

## [param label]、[param tree] 在动作结束时核对视口预算并输出峰值。
func report_action(label: StringName, tree: SceneTree) -> void:
	assert(viewport_count(tree) == viewports, "New skill must reuse existing furnace render targets")
	print("JOHN_MEMORY_ACTION_END ", label, " texture_peak_mib=", action_peak.x, " video_peak_mib=", action_peak.y, " cpu_peak_ms=", action_peak.z, " draw_peak=", draw_peak)

## [param tree] 在释放约翰并等待渲染提交后检查纹理驻留与视口回收。
func finish(tree: SceneTree) -> void:
	var final := snapshot() # 延迟释放后的读数，环境可在运行中有小幅变化。
	assert(viewport_count(tree) == viewports, "Viewport count must return to scene baseline")
	assert(final.x <= baseline.x + 4.0, "John textures remained resident after deletion")
	print("JOHN_MEMORY_FINAL texture_mib=", final.x, " video_mib=", final.y, " texture_delta_mib=", final.x - baseline.x, " peak_texture_delta_mib=", peak.x - baseline.x, " peak_video_delta_mib=", peak.y - baseline.y)
