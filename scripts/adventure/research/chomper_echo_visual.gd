## 大嘴花残影只镜像原株骨骼/精灵姿态，不拥有生命、索敌、占格或动画方法轨。
extends Node2D

## 原株，仅在本轮咬合期间读取姿态。
var _source: Plant000Base
## 残影所在真实地块，平台移动时跟随其当前基线。
var _cell: PlantCell
## 原株身体的部件容器。
var _source_correct: Node2D
## 残影身体根节点。
var _body: Node2D
## 残影关节容器，与原株同局部坐标。
var _correct: Node2D
## 原始精灵及其无脚本镜像的一一对应关系。
var _pairs: Array[Array] = []
## 残影进出场时间，退出后冻结最后一次咬合姿态。
var _age: float = 0.0
var _exit_age: float = -1.0

## [param source] 为真实大嘴花，[param cell] 为上下邻行同列格；只复制渲染部件。
func configure(source: Plant000Base, cell: PlantCell) -> void:
	_source = source
	_cell = cell
	_source_correct = source.body.get_node("BodyCorrect") as Node2D
	_body = Node2D.new()
	add_child(_body)
	_correct = Node2D.new()
	_body.add_child(_correct)
	for child: Node in _source_correct.get_children(): # 原生关节各自拥有独立的动画变换。
		var sprite := child as Sprite2D # 不复制非渲染节点和游戏逻辑。
		if sprite == null:
			continue
		var copy := sprite.duplicate(0) as Sprite2D # 不复制脚本、连接或子场景实例。
		_correct.add_child(copy)
		_pairs.append([sprite, copy])
	top_level = true
	z_as_relative = false
	modulate = Color(0.91, 0.73, 1.0, 0.0)
	_sync_pose()

## 每个画面帧镜像真实咬合姿态，冻结和全局变速自动与母株同步。
func _process(delta: float) -> void:
	if not is_instance_valid(_source) or _source.is_death or not is_instance_valid(_cell) \
			or not is_instance_valid(_source.plant_cell):
		queue_free()
		return
	if _exit_age >= 0.0:
		_exit_age += delta
		modulate.a = 0.76 * pow(maxf(0.0, 1.0 - _exit_age / 0.16), 2.0)
		if _exit_age >= 0.16:
			queue_free()
		return
	_age += delta
	modulate.a = 0.76 * (1.0 - pow(1.0 - minf(_age / 0.16, 1.0), 3.0))
	_sync_pose()

## 咬合结束即退出，仅保留0.16秒最后姿势消散。
func finish_bite() -> void:
	if _exit_age < 0.0:
		_exit_age = 0.0

## 复制当前部件姿态及纹理，不另建动画播放器或方法调用。
func _sync_pose() -> void:
	z_index = _cell.combat_lane * 50 + 12 # 邻行残影按实际行排序，避免上行覆盖下行实体。
	global_transform = _source.global_transform
	global_position += _cell.get_spawn_global_position() - _source.plant_cell.get_spawn_global_position()
	_body.transform = _source.body.transform
	_body.modulate = _source.body.modulate
	_correct.transform = _source_correct.transform
	for pair: Array in _pairs: # 固定数量的原生大嘴花关节。
		var sprite: Sprite2D = pair[0] # 当前真实动画采样。
		var copy: Sprite2D = pair[1] # 只更新残影渲染。
		copy.transform = sprite.transform
		copy.visible = sprite.visible
		copy.texture = sprite.texture
		copy.offset = sprite.offset
		copy.flip_h = sprite.flip_h
		copy.flip_v = sprite.flip_v
		copy.self_modulate = sprite.self_modulate
