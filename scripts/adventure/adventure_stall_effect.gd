## 非寒冷迟缓的唯一目标侧状态。每个敌人只持有一份计时与独立速度因子。
## 火焰、寒冷、树脂、韧性仍由现有的公共速度合成处理。
extends Node

const NODE_NAME: StringName = &"AdventureStall"
## 非寒冷迟缓的行动速度倍率，保留70%原速。
const RATE: float = 0.7
const SCRIPT_PATH: String = "res://scripts/adventure/adventure_stall_effect.gd"
const VISUAL: PackedScene = preload("res://scenes/bullet/pokra_stall_visual.tscn")
const Query = preload("res://scripts/battle/plant_target_query.gd")
var _visual: Node2D
var _visual_player: AnimationPlayer

var _target: Zombie000Base
var _battle: RepeaterShotContext
var _remaining: float = 0.0

## [param seconds] 为游戏秒，[param battle] 为离手时冻结的战场身份。
## 由 AdventurePlantNegativeEffects 登记调用；刷新同一状态，不叠加倍率。
static func apply_to(target: Zombie000Base, seconds: float, battle: RepeaterShotContext) -> bool:
	if not Character000Base.ControlSettlement.eligible(target) or target.is_hypno \
			or battle == null or not battle.is_active() or not battle.game.is_ancestor_of(target):
		return false
	var node: Node = target.get_node_or_null(NodePath(NODE_NAME)) # 同一目标的非寒冷迟缓共用时钟。
	if is_instance_valid(node) and node._battle != null and not node._battle.is_same_battle():
		node.clear()
	seconds = Character000Base.ControlSettlement.soft(target, seconds, node._remaining if node != null else 0.0)
	if seconds <= 0.0:
		return false
	if node == null:
		node = load(SCRIPT_PATH).new()
		node.name = NODE_NAME
		node._target = target
		target.add_child(node)
	node._battle = battle
	node._remaining = seconds
	node.set_physics_process(true)
	if not is_equal_approx(target.influence_speed_factors.get(Character000Base.E_Influence_Speed_Factor.StallSlow,1.0),RATE):
		target.update_speed_factor(RATE,Character000Base.E_Influence_Speed_Factor.StallSlow)
	node._sync_visual(true)
	return true

func _ready() -> void:
	_target.signal_character_death.connect(clear)
	_target.signal_character_be_hypno.connect(clear)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_target) or _target.is_death or _target.is_hypno or _target.is_queued_for_deletion() \
			or _battle == null or not _battle.is_same_battle():
		clear()
		return
	if not _battle.is_active() or not BattlePhasePolicy.execution_open(_battle.game):
		_sync_visual(not _target.negative_effects_suppressed())
		return
	if not _target.can_receive_control_effects():
		clear()
		return
	_remaining -= delta
	if _remaining <= 0.0:
		clear()
	else:
		_sync_visual(not _target.negative_effects_suppressed())

## 原版紫色雾丝以真实受击中心初始化，随后作为身体子节点随姿态、抬升、缩放自然移动。
## 状态刷新不重新播放；只创建一次单层原始透明裁片。
func _sync_visual(active: bool) -> void:
	if not is_instance_valid(_target) or not is_instance_valid(_target.body):
		return
	active = active and _remaining > 0.0 and _target.body.show_status_tints
	if not active:
		if is_instance_valid(_visual) and _visual.visible:
			_visual.hide()
			_visual_player.pause()
		return
	if not is_instance_valid(_visual):
		var rect: Rect2 = Query.bounds(_target)
		if not rect.has_area():
			return
		_visual = VISUAL.instantiate() as Node2D
		_visual.name = &"PokraStallVisual"
		_target.body.add_child(_visual)
		_visual.global_position = rect.get_center()
		var scale_factor: float = clampf(rect.size.y / 100.0,0.5,1.45)
		_visual.global_scale = Vector2.ONE * scale_factor
		_visual.z_index = 3
		_visual.modulate = Color(1.0,1.0,1.0,0.58)
		_visual.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_visual_player = _visual.get_node(^"AnimationPlayer")
		_visual_player.play(&"idle")
	elif not _visual.visible:
		_visual.show()
		_visual_player.play(&"idle")

## 可重入地撤销本状态；保留冷冻、眩晕及所有其他来源。
func clear() -> void:
	_remaining = 0.0
	set_physics_process(false)
	if is_instance_valid(_visual):
		_visual.hide()
		_visual.queue_free()
	_visual = null
	_visual_player = null
	if is_instance_valid(_target):
		_target.update_speed_factor(1.0,Character000Base.E_Influence_Speed_Factor.StallSlow)

func _exit_tree() -> void:
	# 原生换行重挂不结束持续状态；真正离开时撤销。
	if is_instance_valid(_target) and not _target.is_changing_lane:
		clear()
