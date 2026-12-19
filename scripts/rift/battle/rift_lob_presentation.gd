## 投手装填视觉适配：沿用原生篮中弹药的动画锚点与遮挡顺序，不修改共享动画。
extends Node2D
class_name RiftLobPresentation

## 基座树内唯一适配器名。
const NODE_NAME: StringName = &"RiftLobPresentation"
## 已审核的原生篮中弹药节点；后续新增投手必须先明确真实锚点。
const CARRIER_PATHS: Array[String] = ["Cabbagepult_cabbage", "Cornpult_kernal", "Melonpult_mellon"]

## 仍由原动画驱动的真实载体；其本体隐藏，保留变换与可见轨道。
var _carrier: Sprite2D
## 原生攻击组件，只读动作状态。
var _attack: AttackComponentBulletPultBase
## 构筑数据与真实取弹选择器；预览不推进游标和随机数。
var _loadouts: RiftBattleLoadouts
var _selector: RiftAmmoSelector
## 本株基座实例身份。
var _uid: String
## 当前篮中纯视觉弹身，不含物理、伤害或发射脚本。
var _visual: Node2D
## 当前显示的静态弹药视觉身份，重复同类弹药不重建。
var _visual_key: String = ""
## 已离手后等待原生动作收尾，避免下一颗提前出现在甩动中的篮子。
var _released: bool = false
## OneShot 原生活跃状态的属性路径。
var _active_path: String

## [param attack] 树外投手攻击组件，返回真实原生装填载体。
static func carrier_for(attack: AttackComponentBulletPultBase) -> Sprite2D:
	if attack == null or not is_instance_valid(attack.owner):
		return null
	var body: Node = attack.owner.get_node_or_null("Body/BodyCorrect") # 原动画分件容器。
	if body == null:
		return null
	for path: String in CARRIER_PATHS: # 只接受真实存在的标准投手锚点。
		var carrier: Sprite2D = body.get_node_or_null(path) as Sprite2D
		if carrier != null:
			return carrier
	return null

## [param attack] 原生投手，[param loadouts] 本场独立配方，[param uid] 卡牌，[param selector] 实际取弹状态。
## 树外挂载纯表现，保留原生篮沿遮挡，不复制动画资源。
static func install(attack: AttackComponentBulletPultBase, loadouts: RiftBattleLoadouts, uid: String, selector: RiftAmmoSelector) -> bool:
	var carrier: Sprite2D = carrier_for(attack) # 本物种真实装填锚点。
	if carrier == null or carrier.texture == null:
		return false
	var view := RiftLobPresentation.new() # 仅此投手拥有的表现节点。
	view.name = NODE_NAME
	view._carrier = carrier
	view._attack = attack
	view._loadouts = loadouts
	view._selector = selector
	view._uid = uid
	view._active_path = str(attack.attack_para).trim_suffix("/request") + "/active"
	var parent: Node = carrier.get_parent() # 与篮中原弹处于同一渲染层级。
	var insert_at: int = carrier.get_index() + 1
	carrier.modulate.a = 0.0 # 原动画写 self_modulate，不覆盖此独立透明度。
	if attack is AttackComponentBulletCorn:
		var butter: Sprite2D = attack.sprite_2d_butter_in_body # 玉米原生第二装填素材同样隐藏。
		if is_instance_valid(butter):
			butter.modulate.a = 0.0
			insert_at = maxi(insert_at, butter.get_index() + 1)
	attack.external_payload_visual = true
	parent.add_child(view)
	parent.move_child(view, insert_at)
	return true

## [param attack] 真实投手的可选已安装表现；其他物种返回空。
static func for_attack(attack: AttackComponentBulletBase) -> RiftLobPresentation:
	if not attack is AttackComponentBulletPultBase or not is_instance_valid(attack.owner):
		return null
	return attack.owner.get_node_or_null("Body/BodyCorrect/" + String(NODE_NAME)) as RiftLobPresentation

## 入树后才订阅实际装备事务；预检不会产生全局订阅。
func _ready() -> void:
	_loadouts.build.equipment_changed.connect(_equipment_changed)
	_refresh_payload()
	_sync_pose()

## [param affected] 原子装备变更所涉及的基座；包括被移走弹药的旧归属。
func _equipment_changed(affected: Array[String]) -> void:
	if _uid in affected and not _released:
		_refresh_payload()
		_sync_pose()

## 返回真实动画帧中原生装填物的中心，不使用旧固定弹口近似。
func release_origin() -> Vector2:
	return _carrier.to_global(_carrier.get_rect().get_center())

## 一次真实离手，包括空发；不允许在原生收尾帧显示下一颗。
func released() -> void:
	_released = true
	hide()

## 下一发的视觉只读预测与真正取弹共用同一函数，装备变化不会重抽随机槽。
func _refresh_payload() -> void:
	var projection: Dictionary=preload("res://scripts/rift/battle/rift_slot_program.gd").project(_loadouts,_uid)
	var plan: Dictionary=RiftAffixCatalog.Magazine.selection(projection.magazine,projection.raw,1)
	var selected: Array[String]=[]
	if plan.is_empty():
		selected=_selector.peek(projection.sequence,1)
	else:
		selected.assign(plan.selected)
	var definition: Dictionary = _loadouts.projectile(selected[0]) if not selected.is_empty() else {}
	var key: String = str(definition.get("bullet", "")) + ":" + str(definition.get("skin", "")) if not definition.is_empty() else ""
	if key == _visual_key:
		return
	_visual_key = key
	if is_instance_valid(_visual):
		remove_child(_visual)
		_visual.queue_free()
		_visual = null
	if definition.is_empty():
		return
	_visual = RiftHeldAmmoArt.create(definition)
	if _visual != null:
		add_child(_visual)

## [param _delta] 不拥有计时状态；只跟随已有 AnimationTree 的实际动作。
func _process(_delta: float) -> void:
	if _released and not bool(_attack.animation_tree.get(_active_path)):
		_released = false
		_refresh_payload()
	_sync_pose()

## 同步真实篮中中心和原生可见轨道。保持弹药原始世界尺寸，不继承篮子形变缩放。
func _sync_pose() -> void:
	if not is_instance_valid(_carrier) or not is_instance_valid(_visual) or _released or not _carrier.visible:
		hide()
		return
	global_transform = Transform2D(_carrier.global_rotation, release_origin())
	modulate.a = _carrier.self_modulate.a # 载体动画透明度同步给子弹画布。
	show()

## 离场与回滚释放订阅，不留下构筑对象持有场景节点的引用。
func _exit_tree() -> void:
	if _loadouts != null and _loadouts.build.equipment_changed.is_connected(_equipment_changed):
		_loadouts.build.equipment_changed.disconnect(_equipment_changed)

## 当前有效槽序规则已改变时刷新实际装填；不会提前显示尚在收尾的下一弹。
func refresh_selection() -> void:
	if not _released:
		_refresh_payload()
		_sync_pose()
