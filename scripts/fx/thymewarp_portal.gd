## 原版传送圈的分层播放器。挂在仍在运行的战场上，不受被传送角色的透明度、朝向和暂停影响。
extends RefCounted

## 普通体型的双向传送动作。
const NORMAL := preload("res://scenes/fx/thymewarp_zombie.tscn")
## 巨人的光圈直径及扫光高度来自独立源动作。
const GIANT := preload("res://scenes/fx/thymewarp_gargantuar.tscn")
## 两种体型每个方向均有 35 个离散姿态。
const FRAME_COUNT := 35
## 原生角色脚点，移动棋盘上不缓存绝对坐标。
var _anchor: Zombie000Base
## 只管理本光圈的分层场景。
var _rig: Node2D
## 手动采样，不再开独立的动作时钟。
var _player: AnimationPlayer
## 上次提交的源帧，物理高帧率下跳过重复寻帧。
var _frame := -1

## [param host] 是本次施法的战场节点，[param zombie] 决定体型和脚点，[param action] 指定传出或传入。
func _init(host: Node2D, zombie: Zombie000Base, action: StringName) -> void:
	_anchor = zombie
	_rig = (GIANT if zombie is Zombie024Gargantuar else NORMAL).instantiate() as Node2D
	host.add_child(_rig)
	_player = _rig.get_node(^"AnimationPlayer")
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_player.play(action)
	sample(0.0)

## [param progress] 为当前传送段归一化进度，源帧不做线性补间。
func sample(progress: float) -> void:
	if not is_instance_valid(_rig) or _rig.is_queued_for_deletion():
		return
	if not is_instance_valid(_anchor) or _anchor.is_death or not _anchor.is_inside_tree():
		close()
		return
	_rig.global_position = _anchor.global_position
	var frame := clampi(floori(progress * FRAME_COUNT), 0, FRAME_COUNT - 1) # 取离散帧的内部时刻。
	if frame != _frame:
		_frame = frame
		_player.seek((float(frame) + 0.5) * _player.current_animation_length / FRAME_COUNT, true)

## 出场光圈先于整个场结束，此时就可回收节点。
func close() -> void:
	if is_instance_valid(_rig):
		_rig.queue_free()
