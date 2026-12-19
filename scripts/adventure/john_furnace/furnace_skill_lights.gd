## 场景独占的技能光租约池；复用平台合成材质和两份演员材质，不改变战斗状态。
extends Node
## GPU 固定槽数；两名角色各四源能够同时完整保留。
const MAX_LIGHTS := 8
## CPU 侧最多容纳八名光源拥有者，拒绝挤掉仍有效的已有租约。
const MAX_OWNERS := 8
## 每个 owner 的有效光源上限，防止特效密度改变环境开销。
const MAX_PER_OWNER := 4
## 不再更新的源在半秒游戏时间后失效；暂停时租约与演出一起冻结。
const LEASE_SECONDS := 0.5
## 乔的默认银蓝光；后续角色可提交自己的紫色或琥珀色。
const DEFAULT_COLOR := Color(0.25, 0.7, 1.0)
## 现存Boss材质的弱接收者登记，不属于渲染节点或全局缓存。
const Receivers = preload("res://scripts/adventure/john_furnace/furnace_skill_receivers.gd")
## 同场固定接收者表，负责发布外来光与注销，不强持有角色或材质。
var _receivers: Receivers = Receivers.new()
## 最终八槽各自的源拥有者，64位身份不上传GPU，不把有符号ID转成浮点。
var _source_owners: PackedInt64Array = PackedInt64Array()
## owner id -> 有界源数组、颜色/场压和剩余租期；不保存角色强引用。
var _leases: Dictionary = {}
## 仅引用本场原有三份共享材质，不创建或复制材质。
var _materials: Array[ShaderMaterial] = []
## 固定长度世界光源缓冲，Vector4(x, y, radius, gain)。
var _source_buffer: Array[Vector4] = []
## 固定长度颜色/场压缓冲，Vector4(red, green, blue, strain)。
var _tint_buffer: Array[Vector4] = []
## 同一帧的多个角色更新合并到一次延迟上传。
var _publish_pending := false

## [param composite] 为现有平台合成器；[param actor_materials] 为原有两份演员材质。
func configure(composite: ShaderMaterial, actor_materials: Array[ShaderMaterial]) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_materials.clear()
	if composite != null:
		_materials.append(composite)
	for material: ShaderMaterial in actor_materials: # 只接受既有材质引用并去重。
		if material != null and material not in _materials:
			_materials.append(material)
	_source_buffer.resize(MAX_LIGHTS)
	_tint_buffer.resize(MAX_LIGHTS)
	_source_owners.resize(MAX_LIGHTS)
	_publish()

## [param receiver]接收既有[param materials]的外来光；[param source_owner_id]只排除自己的光。
func register_receiver(receiver: Node, materials: Array[ShaderMaterial], source_owner_id: int = 0) -> void:
	var game: Node = get_parent().get_parent() # 必须属于当前真实场景，不能跨场注册资源。
	if not is_instance_valid(game) or not is_instance_valid(receiver) or not game.is_ancestor_of(receiver): return
	_receivers.register_receiver(receiver, materials, source_owner_id)
	_queue_publish()

## [param receiver_id]是登记节点身份，重复撤回无副作用。
func unregister_receiver(receiver_id: int) -> void:
	_receivers.unregister_receiver(receiver_id)

## [param owner_id] 必须是本场存活节点；[param sources] 使用世界像素，不接受 UV。
## [param strain] 限于 0～1；[param color] 只取 RGB，alpha 不作为开关，不覆盖约翰旧通道。
func set_sources(owner_id: int, sources: Array[Vector4], strain: float = 0.0, color: Color = DEFAULT_COLOR) -> void:
	var source_node := instance_from_id(owner_id) as Node if owner_id != 0 else null # 身份不延长对象寿命。
	var game := get_parent().get_parent() # helper -> FurnaceDirector -> 已有 MainGame。
	if not is_instance_valid(game) or not _owner_alive(source_node) or not game.is_ancestor_of(source_node):
		clear_sources(owner_id)
		return
	if sources.is_empty():
		clear_sources(owner_id)
		return
	if not _leases.has(owner_id) and _leases.size() >= MAX_OWNERS:
		return
	var valid: Array[Vector4] = [] # 最多四项的小型 CPU 值数组。
	for source_index: int in range(mini(sources.size(), MAX_PER_OWNER)): # CPU 也严格只检查四项。
		var source := sources[source_index] # 无效数值不传进 GPU，零强度不占用槽位。
		if not source.is_finite() or source.z <= 0.0 or source.w <= 0.0:
			continue
		valid.append(Vector4(source.x, source.y, clampf(source.z, 1.0, 1800.0), minf(source.w, 4.0)))
	if valid.is_empty():
		clear_sources(owner_id)
		return
	var safe_color := color # 拒绝非有限颜色，避免一个 owner 污染共享材质。
	if not is_finite(color.r) or not is_finite(color.g) or not is_finite(color.b):
		safe_color = DEFAULT_COLOR
	var tint := Vector4(clampf(safe_color.r, 0.0, 1.0), clampf(safe_color.g, 0.0, 1.0), clampf(safe_color.b, 0.0, 1.0), clampf(strain, 0.0, 1.0) if is_finite(strain) else 0.0) # RGB 与局部场压同槽。
	_leases[owner_id] = {"sources": valid, "tint": tint, "life": LEASE_SECONDS}
	_queue_publish()

## [param owner_id] 只归还自己的槽位，不重置其它角色、旧 John 字段或环境时钟。
func clear_sources(owner_id: int) -> void:
	if _leases.erase(owner_id):
		_queue_publish()

## [param source_node] 必须仍处于当前树且没有排队删除；表现子节点也核对上级角色的死亡状态。
## 返回是否允许继续持有视觉租约，不修改生命或战斗状态。
func _owner_alive(source_node: Node) -> bool:
	if not is_instance_valid(source_node) or not source_node.is_inside_tree() or source_node.is_queued_for_deletion():
		return false
	var ancestor := source_node # 只沿当前 owner 的父链查找，不扫描演员集合。
	while ancestor != null:
		if ancestor is Character000Base:
			return not (ancestor as Character000Base).is_death
		ancestor = ancestor.get_parent()
	return true

## [param delta] 仅用于清理漏释放的表现租约，不推动动作或任何战斗数值。
func _process(delta: float) -> void:
	_receivers.prune() # 即使当前没有任何技能源，已删除接收者也及时撤回。
	for owner_id: int in _leases.keys(): # 固定八个 owner 上限，可安全边检查边删除。
		var record: Dictionary = _leases[owner_id] # 本角色租期，不影响其它角色。
		record.life -= maxf(delta, 0.0)
		var source_node := instance_from_id(owner_id) as Node # 已删除实例自动失效。
		if record.life <= 0.0 or not _owner_alive(source_node):
			clear_sources(owner_id)

## 在当前帧所有角色提交之后统一上传；多次调用不会叠加任务。
func _queue_publish() -> void:
	if not _publish_pending:
		_publish_pending = true
		_publish.call_deferred()

## 每轮先给各 owner 一个源，之后再给下一源，避免多角色互相完全遮蔽。
func _publish() -> void:
	_publish_pending = false
	_source_buffer.fill(Vector4.ZERO)
	_tint_buffer.fill(Vector4.ZERO)
	_source_owners.fill(0)
	var count := 0 # 本帧最终上传的有效光数，不超过八。
	for source_index: int in range(MAX_PER_OWNER): # 同序源轮流入池，两个 owner 各四源全保留。
		for owner_id: int in _leases: # Dictionary 保持登记顺序，不按帧随机重排。
			var record: Dictionary = _leases[owner_id] # 当前 owner 的有限候选。
			var sources: Array[Vector4] = record.sources # 只读记录中的值数组。
			if source_index < sources.size() and count < MAX_LIGHTS:
				_source_buffer[count] = sources[source_index]
				_tint_buffer[count] = record.tint
				_source_owners[count] = owner_id
				count += 1
	for material: ShaderMaterial in _materials: # 固定三份共享材质，不扫描演员、不复制纹理。
		material.set_shader_parameter("furnace_skill_sources", _source_buffer)
		material.set_shader_parameter("furnace_skill_tints", _tint_buffer)
		material.set_shader_parameter("furnace_skill_count", count)
	_receivers.publish(_source_buffer, _tint_buffer, _source_owners, count)

## 场景退出先将自身通道归零，再断开材质引用；不接触任何其它光源字段。
func _exit_tree() -> void:
	_receivers.clear()
	_leases.clear()
	_publish()
	_materials.clear()
