## 给已有Boss材质发布其它角色的技能光；只留弱引用，不新建材质、纹理或绘制节点。
extends RefCounted
## 与原共享光池完全相同的八槽，不扩大GPU循环上限。
const SLOTS: int = 8
## 八名源拥有者各最多三组原有姿态材质，足够覆盖待机、过渡与扩展动作。
const MAX_RECEIVERS: int = 24
## 单组最多八份已有材质；Joe两份、John过渡四份均在固定范围内。
const MAX_MATERIALS: int = 8
## receiver实例ID到弱节点、弱材质与一次性分配的上传缓冲。
var _records: Dictionary = {}
## 注销时复用的全零数组，不保留上一角色的场景坐标。
var _zeros: Array[Vector4] = []

## 零缓冲只在本场光池创建时分配。
func _init() -> void:
	_zeros.resize(SLOTS); _zeros.fill(Vector4.ZERO)

## [param receiver]拥有这些现存[param materials]；[param source_owner_id]的自光从上传结果排除。
## 同一receiver重新登记先解除旧材料，不把准备期间的材质引用留到下一招。
func register_receiver(receiver: Node, materials: Array[ShaderMaterial], source_owner_id: int) -> void:
	if not _alive(receiver): return
	var identity: int = receiver.get_instance_id() # 接收者与来源可以是不同节点。
	unregister_receiver(identity)
	if _records.size() >= MAX_RECEIVERS: return
	var references: Array[WeakRef] = [] # 材质仍只由本体/姿态节点强持有。
	var identities: PackedInt64Array = PackedInt64Array() # 登记时去重，不每帧扫描节点树。
	for candidate: ShaderMaterial in materials: # 只在资源绑定边界运行。
		if candidate == null or candidate.get_instance_id() in identities: continue
		identities.append(candidate.get_instance_id()); references.append(weakref(candidate))
		if references.size() >= MAX_MATERIALS: break
	if references.is_empty(): return
	var sources: Array[Vector4] = [] # 当前组固定的外来光位置缓冲。
	var tints: Array[Vector4] = [] # 颜色和场压与源同槽。
	sources.resize(SLOTS); tints.resize(SLOTS)
	sources.fill(Vector4.ZERO); tints.fill(Vector4.ZERO)
	_records[identity] = {"owner": weakref(receiver), "excluded": source_owner_id, "materials": references, "sources": sources, "tints": tints}

## [param identity]仅注销这一组；已经消失的材质无需恢复，也不会被弱引用续命。
func unregister_receiver(identity: int) -> void:
	var record: Dictionary = _records.get(identity, {}) # 同一生命周期重复清理是安全的。
	if record.is_empty(): return
	for reference: WeakRef in record.materials: # 原材质仍存在时立即撤回foreign通道。
		var target: ShaderMaterial = reference.get_ref() as ShaderMaterial # 不强持有跨帧资源。
		if target != null: _upload(target, _zeros, _zeros, 0)
	_records.erase(identity)

## [param sources]/[param tints]/[param owners]是光池本帧已选好的八槽，[param count]是有效前缀。
## 在同一_publish内完成，避免idle读取上一帧或自己灯光重复叠加。
func publish(sources: Array[Vector4], tints: Array[Vector4], owners: PackedInt64Array, count: int) -> void:
	for identity: int in _records.keys(): # 固定接收者上限，可能在本轮安全移除失效项。
		var record: Dictionary = _records[identity] # 缓冲只读写本组，绝不修改全场原八槽。
		var owner: Node = record.owner.get_ref() as Node # 节点删除、排队删除及死亡都不能续租。
		if not _alive(owner):
			unregister_receiver(identity); continue
		var foreign_sources: Array[Vector4] = record.sources # 复用登记时的数组，不逐帧新建。
		var foreign_tints: Array[Vector4] = record.tints # 排除时同时移动颜色，不能把银蓝配成紫色。
		foreign_sources.fill(Vector4.ZERO); foreign_tints.fill(Vector4.ZERO)
		var written: int = 0 # 当前接收者实际可见的外来源数。
		for index: int in mini(count, SLOTS): # 先由原光池公平选源，再排除自身，不另取超预算候选。
			if record.excluded != 0 and owners[index] == record.excluded: continue
			foreign_sources[written] = sources[index]; foreign_tints[written] = tints[index]; written += 1
		var live_materials: int = 0 # 全部弱材质已释放时一并回收登记缓冲。
		for reference: WeakRef in record.materials:
			var target: ShaderMaterial = reference.get_ref() as ShaderMaterial # 本次上传结束即归还局部引用。
			if target == null: continue
			_upload(target, foreign_sources, foreign_tints, written); live_materials += 1
		if live_materials == 0: _records.erase(identity)

## 无源时也清理删除/死亡节点；仅检查有界接收者父链，不扫描演员。
func prune() -> void:
	for identity: int in _records.keys():
		var record: Dictionary = _records[identity] # 保持原scene独占所有权。
		if not _alive(record.owner.get_ref() as Node): unregister_receiver(identity)

## 退出时先清共享参数，再归还全部弱登记和固定CPU缓冲。
func clear() -> void:
	for identity: int in _records.keys(): unregister_receiver(identity)

## [param target]为既有材质；[param sources]/[param tints]不超过八槽，[param count]可为零。
func _upload(target: ShaderMaterial, sources: Array[Vector4], tints: Array[Vector4], count: int) -> void:
	target.set_shader_parameter("furnace_skill_sources", sources)
	target.set_shader_parameter("furnace_skill_tints", tints)
	target.set_shader_parameter("furnace_skill_count", count)

## [param owner]必须仍是本场活节点；只观察角色死亡状态，不改变战斗。
func _alive(owner: Node) -> bool:
	if not is_instance_valid(owner) or not owner.is_inside_tree() or owner.is_queued_for_deletion(): return false
	var ancestor: Node = owner # 沿接收者父链找到真实角色，不能靠source ID正负判断生命期。
	while ancestor != null:
		if ancestor is Character000Base: return not (ancestor as Character000Base).is_death
		ancestor = ancestor.get_parent()
	return true
