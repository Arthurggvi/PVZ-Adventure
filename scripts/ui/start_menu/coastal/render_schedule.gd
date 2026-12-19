## 城镇视口的唯一调度器。视口在树上按消费方 → 输入嵌套，在渲染时按相反顺序绘制。
extends RefCounted

## 按依赖顺序登记。窗光已并入 RELIGHT，其余编号继续用于对照既有诊断。
enum Layer { RELIGHT, ENTRY = 2, LAND_WIND, HARBOR }
## 失效原因可累积到下一次提交，便于核对重复更新和恢复行为。
enum Cause { INITIAL = 1, TIME = 2, MOTION = 4, HIGHLIGHT = 8, GUIDE = 16,
	EFFECTS = 32, SWITCH = 64, RESUME = 128, INPUT = 256, PREVIEW = 512, CLOCK_JUMP = 1024 }

## 每个视口的请求、提交与完成世代。只引用上游编号。
class Stage:
	## 本级的渲染目标，由宿主的节点树释放。
	var view: SubViewport
	## 当前实际采样的上游；-1 为直接采样贴图。
	var input := -1
	## 最近一次调度所依赖的上游世代。
	var input_generation := 0
	## 是否参与当前图，完全透传的高亮不会调度。
	var needed := true
	## 待绘制内容的世代，初始化时必须绘制。
	var dirty := 1
	## 当前绘制帧提交的世代，0 表示无提交。
	var submitted := 0
	## 已经由 frame_post_draw 确认的世代。
	var completed := 0
	## 尚未提交及最近一次提交的失效原因位集。
	var reasons: int = Cause.INITIAL
	## 最近一次上屏使用的失效原因位集。
	var last_reasons := 0
	## 实际绘制提交数，用于验收。
	var updates := 0

## 登记顺序即合法拓扑顺序，输入不得依赖下游。
var _stages: Dictionary[int, Stage] = {}
## 集中控制渲染调度，无需暂停 SceneTree。
var active := true

## 把 [param view] 交给 [param layer]，调用方按拓扑顺序登记。
func add(layer: int, view: SubViewport) -> void:
	assert(not _stages.has(layer) and (_stages.is_empty() or layer > _stages.keys().back()))
	var stage := Stage.new() # 只在视口构建时登记一次。
	stage.view = view
	_stages[layer] = stage

## [param layer] 绑定 [param input] 并设置 [param needed]；-1 表示本级只读原始素材。
func route(layer: int, input: int, needed := true) -> void:
	assert(input == -1 or (input < layer and _stages.has(input)))
	var stage: Stage = _stages[layer] # 透传、启停或重新选择输入时必须重画。
	if stage.input == input and stage.needed == needed:
		return
	stage.input = input
	stage.needed = needed
	stage.input_generation = 0
	invalidate(layer, Cause.INPUT)

## 合并 [param layer] 的待提交 [param cause]；同一绘制帧至多调度一次。
func invalidate(layer: int, cause: int) -> void:
	var stage: Stage = _stages[layer] # 世代与帧号无关。
	stage.dirty += 1
	stage.reasons |= cause

## 返回 [param layer] 尚未提交的原因位集，持久视口用它决定本帧的覆写范围。
func pending_reasons(layer: int) -> int:
	return _stages[layer].reasons

## 全图应用 [param cause]。旁路级在下一次真正启用时消化失效。
func invalidate_all(cause: int) -> void:
	for layer: int in _stages: # 各视口保持自己的完成世代。
		invalidate(layer, cause)

## 在 frame_pre_draw 提交待绘制视口。同帧上游已排在下游之前。
func prepare() -> void:
	if not active:
		return
	for layer: int in _stages: # 按登记顺序得到同帧要消费的输入世代。
		var stage: Stage = _stages[layer] # 稳定级保持 UPDATE_DISABLED。
		if not stage.needed:
			continue
		if stage.input != -1:
			var source: Stage = _stages[stage.input] # 输入已经完成或将在本帧先绘制。
			var generation := maxi(source.completed, source.submitted) # 0 表示输入还未可用。
			if generation == 0:
				continue
			if generation != stage.input_generation:
				invalidate(layer, Cause.INPUT)
				stage.input_generation = generation
		if stage.dirty != stage.completed:
			stage.view.render_target_update_mode = SubViewport.UPDATE_ONCE
			stage.submitted = stage.dirty
			stage.last_reasons = stage.reasons
			stage.reasons = 0

## frame_post_draw 确认提交完成，由调用方据此打开首次揭幕。
func complete() -> void:
	for stage: Stage in _stages.values(): # 不从 CPU 读取任何 GPU 纹理数据。
		if stage.submitted == 0:
			continue
		stage.completed = stage.submitted
		stage.submitted = 0
		stage.updates += 1
		stage.view.render_target_update_mode = SubViewport.UPDATE_DISABLED

## [param enabled] 为窗口是否可绘制；停用时立即解除所有视口的更新请求。
func set_active(enabled: bool) -> void:
	active = enabled
	if not enabled:
		for stage: Stage in _stages.values(): # 最小化后不保留已布置的绘制请求。
			if stage.submitted != 0:
				stage.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
				stage.reasons |= stage.last_reasons
				stage.submitted = 0

## 返回最终视口是否存在真正绘制过的画面。
func has_output() -> bool:
	return (_stages[Layer.HARBOR] as Stage).completed > 0

## 返回各实际视口的输入、尺寸、启用状态、世代及提交次数，用于关联引擎采样。
func snapshot() -> Dictionary:
	var state := {} # 复制统计值，外部无法改变图的状态。
	for layer: int in _stages: # 用正式层名关联引擎采样。
		var stage: Stage = _stages[layer] # 只读取 CPU 侧记录。
		state[Layer.find_key(layer)] = {"input": stage.input, "size": stage.view.size, "needed": stage.needed, "dirty": stage.dirty,
			"completed": stage.completed, "pending_reasons": stage.reasons,
			"last_reasons": stage.last_reasons, "updates": stage.updates}
	return state
