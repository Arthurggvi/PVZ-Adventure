## 用有生命周期的 Tween 驱动路线牌；不接触存档、不决定关卡，也没有空闲帧循环。
extends RefCounted
class_name RiftRouteMotion

## 页面节点的弱引用，页面销毁后不会被动画持有。
var _owner: WeakRef
## 每张牌最多持有一个 Tween；完成和取消时都会移除。
var _tweens: Dictionary = {}
## 已进入选中动作的牌，阻止悬停和重复选择打断落桌。
var _committing: Dictionary = {}

## 建立动画宿主；[param owner] 必须是已进入场景树的页面节点。
func _init(owner: Node) -> void:
	_owner = weakref(owner)
	owner.tree_exiting.connect(cancel_all, CONNECT_ONE_SHOT)

## 过渡悬停状态；[param card] 为目标牌，[param base_pose] 为静止姿态，[param amount] 为悬停强度。
func hover(card: RiftRouteCard, base_pose: Dictionary, amount: float) -> void:
	if not is_instance_valid(card):
		return
	# 节点标识用于隔离三张牌的独立悬停过渡。
	var card_id := card.get_instance_id()
	if _committing.has(card_id):
		return
	_stop_tween(card_id)
	# 宿主已离树时不创建失去生命周期的动画。
	var host: Node = _owner.get_ref() as Node
	if not is_instance_valid(host) or not host.is_inside_tree():
		return
	# 当前姿态包含中途被反向悬停的状态，避免回弹跳变。
	var initial := card.get_pose()
	initial["hover"] = card.hover_alpha
	# 目标始终从静止姿态计算，避免重复累计抬高。
	var target := RiftRouteTrajectory.hover_pose(base_pose, amount)
	# Tween 绑定宿主，在页面销毁时由引擎停止。
	var tween := host.create_tween().set_ignore_time_scale(true)
	_tweens[card_id] = tween
	tween.tween_method(_blend.bind(card, initial, target), 0.0, 1.0, 0.23).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_forget.bind(card_id))

## 播放选中动作；[param card] 为目标牌，[param base_pose] 为备用姿态，[param on_impact] 在接触帧回调，[param on_finished] 在回弹收住后回调。
func select(card: RiftRouteCard, base_pose: Dictionary, on_impact: Callable, on_finished: Callable) -> bool:
	if not is_instance_valid(card):
		return false
	# 单牌标识同时作为重复输入锁。
	var card_id := card.get_instance_id()
	if _committing.has(card_id):
		return false
	# 宿主存在且进入场景树后才允许开始动画。
	var host: Node = _owner.get_ref() as Node
	if not is_instance_valid(host) or not host.is_inside_tree():
		return false
	_stop_tween(card_id)
	_committing[card_id] = true
	# 当前姿态覆盖备用静止值，保证从悬停位置连续抬起。
	var origin := RiftRouteProjection.normalized(base_pose)
	origin.merge(card.get_pose(), true)
	origin["hover"] = card.hover_alpha
	# 两段连续采样确保音效回调和首次落桌位于同一 Tween 接缝。
	var tween := host.create_tween().set_ignore_time_scale(true)
	_tweens[card_id] = tween
	tween.tween_method(_sample.bind(card, origin), 0.0, RiftRouteTrajectory.IMPACT_TIME, RiftRouteTrajectory.IMPACT_TIME)
	tween.tween_callback(_notify.bind(on_impact))
	tween.tween_method(_sample.bind(card, origin), RiftRouteTrajectory.IMPACT_TIME,
		RiftRouteTrajectory.IMPACT_TIME + RiftRouteTrajectory.SETTLE_TIME, RiftRouteTrajectory.SETTLE_TIME)
	tween.tween_callback(_finish.bind(card_id, on_finished))
	return true

## 取消某张牌的动画；[param card] 为要释放的牌，不会触发落桌或完成回调。
func cancel(card: RiftRouteCard) -> void:
	if not is_instance_valid(card):
		return
	# 取消后释放该牌输入锁，便于页面重新呈现。
	var card_id := card.get_instance_id()
	_stop_tween(card_id)
	_committing.erase(card_id)

## 页面退出时停止全部动画并释放回调引用。
func cancel_all() -> void:
	# keys 返回独立列表，允许循环中删除字典项。
	for card_id in _tweens.keys():
		_stop_tween(int(card_id))
	_committing.clear()

## 插值悬停姿态；[param fraction] 为过渡比例，[param card] 为目标，[param initial] 与 [param target] 为起止姿态。
func _blend(fraction: float, card: RiftRouteCard, initial: Dictionary, target: Dictionary) -> void:
	if not is_instance_valid(card):
		return
	# 所有姿态字段为数值，尺寸也在统一曲线上保持不变。
	var current := initial.duplicate(true)
	# 逐字段插值不会将上一帧位置重新作为目标累加。
	for field in target:
		current[field] = lerpf(float(initial.get(field, target[field])), float(target[field]), fraction)
	card.set_pose(current)
	card.hover_alpha = float(current.get("hover", 0.0))

## 采样选中曲线；[param elapsed] 为点击后秒数，[param card] 为目标，[param origin] 为点击瞬间姿态。
func _sample(elapsed: float, card: RiftRouteCard, origin: Dictionary) -> void:
	if not is_instance_valid(card):
		return
	# 纯曲线只返回姿态，不进行游戏逻辑提交。
	var current := RiftRouteTrajectory.select_pose(elapsed, origin)
	card.set_pose(current)
	card.hover_alpha = float(current.get("hover", 0.0))

## 停止并忘记 Tween；[param card_id] 为牌的实例标识。
func _stop_tween(card_id: int) -> void:
	# 删除字典引用后再停止，避免回调链持有控制器。
	var tween: Tween = _tweens.get(card_id) as Tween
	_tweens.erase(card_id)
	if tween != null and tween.is_valid():
		tween.kill()

## 忘记正常结束的悬停动画；[param card_id] 为牌的实例标识。
func _forget(card_id: int) -> void:
	_tweens.erase(card_id)

## 完成并解锁；[param card_id] 为牌标识，[param callback] 为页面完成回调。
func _finish(card_id: int, callback: Callable) -> void:
	_tweens.erase(card_id)
	_committing.erase(card_id)
	_notify(callback)

## 仅调用仍有效的外部回调；[param callback] 为宿主传入的动作。
func _notify(callback: Callable) -> void:
	if callback.is_valid():
		callback.call()
