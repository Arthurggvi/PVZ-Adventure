## 按来源登记植物活动封锁，同时保留受击、铲除和外部移除入口。
extends Node
class_name AdventurePlantNullification

## 每株植物只有一个无效化状态节点。
const NODE_NAME := &"AdventurePlantNullification"
## 限时眩晕独占来源位，普通无效化要求非零来源 ID。
const STUN_SOURCE := 0
## 状态所封锁的植物。
var _plant: Plant000Base
## 各外部来源是否使用黑色外观，最后一个移除时恢复植物。
var _sources: Dictionary[int, bool] = {}
## 眩晕剩余的游戏秒数。植物被封锁时由显式可暂停的计时器继续计时。
var _stun_timer: Timer
## 植物原进程模式。
var _original_process_mode: Node.ProcessMode
## 应用黑色外观前的颜色。
var _original_modulate: Color
## HP 组件在封锁前的进程模式。
var _hp_process_mode: Node.ProcessMode
## 受击框在封锁前的进程模式。
var _hurt_process_mode: Node.ProcessMode
## 承托容器中是另外的植物；底座被封锁时它们继续按各自的状态推进。
var _support_contents: Node2D
## 只在状态实际生效时锁定进程，受光环抑制时保留所有来源及原计时器。
var _locked: bool = false

## 为 [param plant] 登记 [param source_id]；[param darken] 关闭时由该状态自己表现颜色。
static func grant(plant: Plant000Base, source_id: int, darken: bool = true) -> void:
    if not is_instance_valid(plant) or plant.is_death or not plant.can_receive_control_effects():
        return
    _for(plant)._add_source(source_id, darken)

## 使 [param plant] 眩晕 [param seconds] 个战斗秒。返回写入的剩余时长，未延长返回零。
static func grant_stun(plant: Plant000Base, seconds: float) -> float:
    if not Character000Base.ControlSettlement.eligible(plant) or not is_finite(seconds) or seconds <= 0.0:
        return 0.0
    var state: AdventurePlantNullification = _for(plant) # 共享活动封锁的恢复快照，时钟仍随状态清理。
    var previous: float = state._stun_timer.time_left if state._stun_timer != null else 0.0 # 其他无效化来源不参与续时。
    var applied: float = Character000Base.ControlSettlement.hard(plant, seconds, previous) # 统一按较晚截止时间刷新。
    if applied <= 0.0:
        return 0.0
    if state._stun_timer == null:
        state._stun_timer = Timer.new()
        state._stun_timer.one_shot = true
        state._stun_timer.process_mode = Node.PROCESS_MODE_PAUSABLE
        state._stun_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
        state.add_child(state._stun_timer)
        state._stun_timer.timeout.connect(release.bind(plant, STUN_SOURCE, false))
    state._stun_timer.start(applied)
    state._add_source(STUN_SOURCE, false)
    return applied

## 取得 [param plant] 的封锁状态，首次应用时保存恢复值。
static func _for(plant: Plant000Base) -> AdventurePlantNullification:
    var state: AdventurePlantNullification = plant.get_node_or_null( # 同一植物共享恢复快照。
            NodePath(NODE_NAME)) as AdventurePlantNullification
    if state == null:
        state = AdventurePlantNullification.new()
        state.name = NODE_NAME
        plant.add_child(state)
        state._plant = plant
        # 实际锁定由 _update_appearance 根据负面抑制和来源决定，不在状态登记时强制停机。
    return state

## 记录 [param source_id] 的封锁；[param darken] 指明是否使用焦黑外观。
func _add_source(source_id: int, darken: bool) -> void:
    _sources[source_id] = darken
    _update_appearance()

## [param plant] 进入或离开净化光环时只切换锁定，不擦除任何来源或眩晕计时。
static func refresh_suppression(plant: Plant000Base) -> void:
    var state := plant.get_node_or_null(NodePath(NODE_NAME)) as AdventurePlantNullification # 本株已有的状态节点。
    if state != null:
        state._update_appearance()

## [param enabled] 表示状态实际需要锁定；暂时解除时还原组件而保留状态。
func _set_locked(enabled: bool) -> void:
    if _locked == enabled:
        return
    _locked = enabled
    if enabled:
        _original_process_mode = _plant.process_mode
        _original_modulate = _plant.modulate
        _hp_process_mode = _plant.hp_component.process_mode
        _hurt_process_mode = _plant.hurt_box_component.process_mode
        _plant.hp_component.process_mode = Node.PROCESS_MODE_ALWAYS
        _plant.hurt_box_component.process_mode = Node.PROCESS_MODE_ALWAYS
        var support := _plant as Plant000DownBase # 承托层仍独立处理上层植物。
        if support != null and support.down_plant_container.process_mode == Node.PROCESS_MODE_INHERIT:
            _support_contents = support.down_plant_container
            _support_contents.process_mode = Node.PROCESS_MODE_PAUSABLE
        _plant.process_mode = Node.PROCESS_MODE_DISABLED
    else:
        _plant.process_mode = _original_process_mode
        _plant.hp_component.process_mode = _hp_process_mode
        _plant.hurt_box_component.process_mode = _hurt_process_mode
        if is_instance_valid(_support_contents):
            _support_contents.process_mode = Node.PROCESS_MODE_INHERIT
        _support_contents = null
        _plant.modulate = _original_modulate
    var cell: PlantCell = _plant.plant_cell # 只通知该株实际所属的棋盘。
    if is_instance_valid(cell) and is_instance_valid(cell.board):
        cell.board.plant_activity_changed.emit(_plant)

## 无效化使用原有焦黑；眩晕只短暂改变色调。抑制期间保留状态但不应用锁定或染色。
func _update_appearance() -> void:
    _set_locked(not _sources.is_empty() and not _plant.negative_effects_suppressed())
    if not _locked:
        return
    _plant.modulate = _original_modulate
    if _sources.values().has(true):
        _plant.modulate = Color(0, 0, 0, _original_modulate.a)
    elif _sources.has(STUN_SOURCE):
        _plant.modulate *= Color(0.72, 0.61, 0.63, 1.0)

## 移除 [param plant] 的 [param source_id]；[param persistent] 表示解除来源时保留状态。
static func release(plant: Plant000Base, source_id: int, persistent: bool) -> void:
    if not is_instance_valid(plant):
        return
    var state: AdventurePlantNullification = plant.get_node_or_null( # 查找当前有效的封锁记录。
            NodePath(NODE_NAME)) as AdventurePlantNullification
    if state == null:
        return
    if persistent:
        return
    state._sources.erase(source_id)
    if state._sources.is_empty():
        state._restore()
    else:
        state._update_appearance()

## 净化 [param plant] 的全部无效化来源，包括保留的永久来源。
static func purge(plant: Plant000Base) -> void:
    if not is_instance_valid(plant):
        return
    var state := plant.get_node_or_null(NodePath(NODE_NAME)) as AdventurePlantNullification # 只有登记状态持有原模式。
    if state != null:
        state._restore()

## 恢复进程与颜色后立即摘除状态，允许同帧新来源重新登记。
func _restore() -> void:
    _set_locked(false)
    _plant.remove_child(self)
    queue_free()
