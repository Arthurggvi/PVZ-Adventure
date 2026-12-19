## 镁光灯的残像。每株植物仅有一份倒数，跟随本株换位，不占用生产、硬控、变速和受击开关。
extends Node2D

## 相机和返场节目使用同一个停火时钟。重拍取更晚的到期时刻。
const KEY := &"FlashAfterimage"
## 只禁用主动攻击和独立索敌组件。
const FLAG := ComponentNormBase.E_IsEnableFactor.AttackSilence
## 四角小闪光的轮廓，过曝后逐个缩回。
const POINTS := [Vector2.UP,Vector2(.24,-.23),Vector2.RIGHT,Vector2(.24,.23),
	Vector2.DOWN,Vector2(-.24,.23),Vector2.LEFT,Vector2(-.24,-.23)]
## 目标植物。失去宿主时一同离场。
var _subject: Plant000Base
## 剩余游戏秒数。行动时钟停止也不延长闪光。
var _left := 0.0
## 仅供小星星的动画采样，不用于结算。
var _age := 0.0
## 与父组件无关的检测器和有统一恢复入口的武器。
var _guns: Array[ComponentNormBase] = []
## 是否处在有效停火期，净化光环能在曝光中途使停火暂时失效。
var _shut := false

## [param plant] 在曝光瞬间必须可以受到控制。[param seconds] 是战斗秒数。返回是否登记成功。
static func expose(plant: Plant000Base, seconds: float) -> bool:
	if not is_instance_valid(plant) or not plant.combat_target_active():
		return false
	var after = plant.get_node_or_null(NodePath(KEY)) # 多台相机同时取景时也只有一个到期事件。
	seconds = Character000Base.ControlSettlement.soft(plant, seconds, after._left if after != null else 0.0)
	if seconds <= 0.0:
		return false
	if after==null:
		after = new()
		after.name = KEY
		after._subject = plant
		after.process_mode = Node.PROCESS_MODE_PAUSABLE
		after.z_as_relative = false
		after.z_index = 269
		after.hide()
		plant.add_child(after)
		after._collect(plant)
		plant.negative_effect_suppression_changed.connect(after._clean)
		plant.signal_character_death.connect(after._finish,CONNECT_ONE_SHOT)
	after._age = 0.0
	after._left = seconds
	after._clean(plant.negative_effects_suppressed())
	return true

## [param branch] 沿场景所属关系查找。攻击组件会关掉自身检测器，不能重复操作。
func _collect(branch: Node) -> void:
	for child: Node in branch.get_children(): # 支架上的另一株、后来附着的效果各自独立。
		if child is Character000Base or child.owner!=_subject:
			continue
		if child is AttackComponentBase or child is MagnetComponent or child is DetectComponent:
			_guns.append(child)
		elif child.get_child_count()>0:
			_collect(child)

## [param suppressed] 改变时刷新动作许可，保留原本的睡眠、冻结和相位门控。
func _clean(suppressed: bool) -> void:
	var active := not suppressed and _left>0.0 and not _subject.is_death # 先同步出手帧，再通知组件重查。
	if active==_shut:
		return
	_shut = active
	visible = active and not _subject.is_floor_companion()
	_subject.attack_silenced = active
	_subject.refresh_phase_behavior()
	for gun: ComponentNormBase in _guns: # 临时组件可能在到期前被换掉。
		if is_instance_valid(gun) and gun.is_inside_tree():
			gun.change_is_enabling(not active,FLAG)
	queue_redraw()

## [param delta] 受游戏暂停和加速控制，不受植物攻速影响。
func _physics_process(delta: float) -> void:
	_left -= delta
	_age += delta
	if _left<=.00001 or _subject.is_death:
		_finish()
	elif _shut:
		queue_redraw()

## 本株死亡时不唤醒剩余组件。自然到期时先摘除旧实例，允许同帧再曝光。
func _finish() -> void:
	if is_queued_for_deletion():
		return
	_left = 0.0
	if _subject.negative_effect_suppression_changed.is_connected(_clean):
		_subject.negative_effect_suppression_changed.disconnect(_clean)
	if not _subject.is_death and not _subject.is_queued_for_deletion():
		_clean(true)
	hide()
	name = &"FadedAfterimage"
	queue_free()

## 两颗小星的明暗反转对应左右眼，最后一刻一起消失。
func _draw() -> void:
	for side: int in [-1,1]: # 绕过头顶，避开正中的血条。
		var beat := 4.4*_age # 左右各一圈多。
		var p := Vector2(side*17.0*cos(beat),-65+4.8*side*sin(beat)) # 图形跟着植物移动。
		var size := (7.3+side*1.8*sin(beat))*smoothstep(0.0,.26,_left) # 到期落暗。
		draw_set_transform(p,side*.19)
		for rim: int in 2: # 深色外轮廓让雪白的灯芯在阳光下也能看清。
			var poly := PackedVector2Array() # 一笔八顶点。
			for v: Vector2 in POINTS: # 四条长臂，四个短内角。
				poly.append(v*Vector2(.76,1.12)*(size+(2 if rim==0 else 0)))
			draw_colored_polygon(poly,Color("321430") if rim==0 else (Color("ffec77") if side<0 else Color("8dffef")))
	draw_set_transform(Vector2.ZERO)
