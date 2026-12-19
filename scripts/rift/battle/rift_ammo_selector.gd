## 单株取弹状态；完整物理槽序包含空槽，选择与攻击时钟独立。
extends RefCounted
class_name RiftAmmoSelector

## 卡实例冻结策略。
var _mode: String
## 下一个物理槽编号。
var _cursor: int=0
## 轮回词条的方向；默认普通正向循环。
var _step: int=1
var _ping_pong: bool=false
## 当前完整遍历编号；随机策略没有遍历边界。
var _cycle: int=0
## 最近一次真实选择各发射位所属遍历编号，-1 表示随机。
var last_cycles: Array[int]=[]
## 每个逻辑发射位对应的实际物理槽索引。
var last_slots: Array[int]=[]
var _last_slot: int=0
## 独立战斗 RNG，不与卡牌发放共享。
var _rng:=RandomNumberGenerator.new()

## [param mode] 实例策略，[param seed_value] 本株种子，[param ping_pong] 是否首尾折返。
func _init(mode: String,seed_value: int,ping_pong: bool=false) -> void:
	assert(RiftFireStrategy.is_valid(mode))
	_mode=mode
	_rng.seed=seed_value
	_ping_pong=ping_pong

## 纯展示样本：独立固定种子的真实选择器生成连续攻击组，不读取或推进战斗状态。
static func preview_groups(mode: String,slot_count: int,emissions: int,groups: int) -> Array[PackedInt32Array]:
	var result: Array[PackedInt32Array]=[]
	if not RiftFireStrategy.is_valid(mode) or slot_count<=0 or emissions<=0:
		return result
	var slots: Array[String]=[]
	slots.resize(slot_count)
	slots.fill("")
	var sample:=RiftAmmoSelector.new(mode,123)
	for index: int in groups:
		sample.select(slots,emissions)
		result.append(PackedInt32Array(sample.last_slots))
	return result

## [param equipped] 完整槽位，[param count] 本轮发射位数量。空位原样返回，不重抽。
func select(equipped: Array[String],count: int) -> Array[String]:
	var result: Array[String]=[]
	last_cycles.clear()
	last_slots.clear()
	if count<=0 or equipped.is_empty():
		return result
	result.resize(count)
	last_cycles.resize(count)
	last_slots.resize(count)
	if _mode==RiftFireStrategy.CONCURRENT:
		last_cycles.fill(_cycle)
		result.fill(_next(equipped))
		last_slots.fill(_last_slot)
	else:
		for index: int in count:
			last_cycles[index]=-1 if _mode==RiftFireStrategy.RANDOM else _cycle
			if _mode==RiftFireStrategy.RANDOM:
				_last_slot=_rng.randi_range(0,equipped.size()-1)
				result[index]=equipped[_last_slot]
			else:
				result[index]=_next(equipped)
			last_slots[index]=_last_slot
	return result

## [param equipped] 有序槽位，[param count] 发射位数量。完整恢复 RNG、游标、方向和遍历元数据。
func peek(equipped: Array[String],count: int) -> Array[String]:
	var state: Vector3i=Vector3i(_cursor,_step,_cycle)
	var rng_state: int=_rng.state
	var metadata: Array[int]=last_cycles.duplicate()
	var physical: Array[int]=last_slots.duplicate()
	var last: int=_last_slot
	var result: Array[String]=select(equipped,count)
	_cursor=state.x
	_step=state.y
	_cycle=state.z
	_rng.state=rng_state
	last_cycles=metadata
	last_slots=physical
	_last_slot=last
	return result

## [param equipped] 固定槽位；折返不重复端点，任何空位照常消费。
func _next(equipped: Array[String]) -> String:
	var index: int=posmod(_cursor,equipped.size())
	_last_slot=index
	var selected: String=equipped[index]
	if _ping_pong and equipped.size()>1:
		var next: int=index+_step
		if next<0 or next>=equipped.size():
			_step=-_step
			_cycle+=1 # 每次首尾边界完成一段遍历。
			next=index+_step
		_cursor=next
	else:
		_cursor=(index+1)%equipped.size()
		if _cursor==0:
			_cycle+=1
	return selected

## 完整有序槽遍历编号；随机发射从不递增。
func cycle_index() -> int:
	return _cycle

## [param enabled] 当前有效轮回词条。战中继承改变后续方向规则，不重抽 RNG 或重置已消费槽位。
func set_ping_pong(enabled: bool) -> void:
	if _ping_pong!=enabled:
		_ping_pong=enabled
		_step=1
