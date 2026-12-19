## 双Boss快照的外来光核对：只读现存登记和材质参数，不渲染、不扫描树、不改产品状态。
extends RefCounted
## 与正式光池相同的八槽；连同零尾部比较，避免残留光被有效计数掩盖。
const SLOTS: int = 8

## [param game]是已有战场；返回可写JSON的CPU参数证据，发布排队时不作匹配结论。
static func capture(game: Node) -> Dictionary:
	var result: Dictionary = {"available": false, "pending": false, "checked": false, "receivers": [], "checked_materials": 0, "all_materials_match": null} # 不保存节点或材质引用。
	if not is_instance_valid(game): return result
	var director: Node = game.get_node_or_null(^"FurnaceDirector") # 精确路径一次读取，不搜索演员树。
	var pool: Node = director.get("_skill_lights") as Node if director != null else null # 原场景唯一的发布者。
	if pool == null: return result
	result.available = true; result.pending = bool(pool.get("_publish_pending"))
	if result.pending: return result
	var registry: RefCounted = pool.get("_receivers") as RefCounted # 仅持有当前调用期，不跨快照续命。
	var owners: PackedInt64Array = pool.get("_source_owners") # 保留64位身份，不经过浮点比较。
	var sources: Array = _vectors(pool.get("_source_buffer")) # 已发布源的世界坐标、半径与强度。
	var tints: Array = _vectors(pool.get("_tint_buffer")) # 同槽RGB与场压，不与其它owner串色。
	if registry == null or owners.size() != SLOTS or sources.size() != SLOTS or tints.size() != SLOTS:
		result.reason = "published_buffers_unavailable"; return result
	var records: Dictionary = registry.get("_records") # 正式有界登记表，不补建接收者。
	var owner_ids: Array[String] = [] # JSON字符串保留完整64位ID。
	var published_count: int = 0 # 非零身份为原发布数组中的有效槽。
	for owner_id: int in owners: # 读取固定八槽，包括空尾部。
		owner_ids.append(str(owner_id)); published_count += int(owner_id != 0)
	result.pool = {"source_owner_ids": owner_ids, "sources": sources, "tints": tints, "count": published_count}
	result.checked = true; result.receiver_count = records.size()
	var matched: bool = true # 只在实际检查到材质后才能报告成功。
	for identity: int in records: # 原表最多24个接收者，快照结束不保留对象。
		var state: Dictionary = _receiver(identity, records[identity], owners, sources, tints) # 当前组与同一发布批次比较。
		result.receivers.append(state); result.checked_materials += int(state.live_material_count)
		for material_state: Dictionary in state.materials: # 一组最多八份既有材质。
			matched = matched and bool(material_state.matches)
	result.all_materials_match = matched if result.checked_materials > 0 else null
	return result

## [param identity]/[param record]取自原登记；[param owners]/[param sources]/[param tints]来自同一已发布八槽。
## 返回本组路径、排除身份、现存材质数量及逐材质比较；不修改弱引用或任何shader参数。
static func _receiver(identity: int, record: Dictionary, owners: PackedInt64Array, sources: Array, tints: Array) -> Dictionary:
	var receiver: Node = (record.owner as WeakRef).get_ref() as Node # 仅临时解引用；已释放的节点仍如实报告。
	var excluded: int = int(record.excluded) # 来源身份不一定等于接收节点身份。
	var expected_sources: Array = [] # 按原八槽顺序压紧外来光，随后补零。
	var expected_tints: Array = [] # 颜色与光位置一同选择，比较完整场压分量。
	var slots: Array[int] = [] # 记录来自全场哪几槽，便于对照原始来源与颜色。
	for index: int in SLOTS: # 不从未入选的租约另补光，严格使用已发布预算。
		if owners[index] == 0 or (excluded != 0 and owners[index] == excluded): continue
		slots.append(index); expected_sources.append(sources[index]); expected_tints.append(tints[index])
	while expected_sources.size() < SLOTS:
		expected_sources.append([0.0, 0.0, 0.0, 0.0]); expected_tints.append([0.0, 0.0, 0.0, 0.0])
	var state: Dictionary = {"receiver_id": str(identity), "path": str(receiver.get_path()) if is_instance_valid(receiver) and receiver.is_inside_tree() else "",
		"excluded_source_id": str(excluded), "owner_alive": is_instance_valid(receiver) and receiver.is_inside_tree() and not receiver.is_queued_for_deletion(),
		"expected_pool_slots": slots, "expected_count": slots.size(), "live_material_count": 0, "materials": []} # 只含值，不让验收延长角色生命周期。
	for reference: WeakRef in record.materials: # 原登记的弱材质，不创建或复制材质。
		var target: ShaderMaterial = reference.get_ref() as ShaderMaterial # 已释放的材质不读，数量保留实际值。
		if target == null: continue
		var count: Variant = target.get_shader_parameter("furnace_skill_count") # 读取真实参数；缺失时null不会被当成零。
		var actual_sources: Array = _vectors(target.get_shader_parameter("furnace_skill_sources")) # 同时检查清空后的尾槽。
		var actual_tints: Array = _vectors(target.get_shader_parameter("furnace_skill_tints")) # 防止源正确但颜色仍沿用上一招。
		var material_state: Dictionary = {"material_id": str(target.get_instance_id()), "shader": target.shader.resource_path if target.shader != null else "",
			"furnace_skill_count": count, "count_matches": count is int and count == slots.size(),
			"sources_match": actual_sources == expected_sources, "tints_match": actual_tints == expected_tints} # 比较CPU参数值，不冒充GPU像素读回。
		material_state.matches = material_state.count_matches and material_state.sources_match and material_state.tints_match
		if not material_state.matches:
			material_state.actual_sources = actual_sources; material_state.actual_tints = actual_tints
		state.materials.append(material_state); state.live_material_count += 1
	return state

## [param values]允许Godot返回普通或Packed向量数组；转为JSON数值列表，错误类型不伪装成零。
static func _vectors(values: Variant) -> Array:
	var result: Array = [] # 快照局部副本，绝不写入正式数组或shader缓存。
	if not (values is Array or values is PackedVector4Array): return result
	for item: Variant in values: # 原池和shader参数均应为Vector4数组。
		if not item is Vector4: return []
		var vector: Vector4 = item # 保留四分量原值，不截断精度或做容差放宽。
		result.append([vector.x, vector.y, vector.z, vector.w])
	return result
