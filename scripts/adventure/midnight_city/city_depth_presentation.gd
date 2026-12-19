## Stage-owned render-only perspective. RenderingServer canvas transforms
## are separate from scene/physics transforms. Apply after native animation
## and physics updates, preserving native shaders, pose, hitboxes and damage.
extends Node
const Deck := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")
var _battle: MainGameManager
## 按进入战局的先后保存节点编号，不持有弹体或额外分配弱引用。
var _entries: Dictionary[int, bool] = {}
## 记录最后一帧实际改写的画布项编号，离场还原时再解析对象，不逐帧分配弱引用。
var _rendered: Array[int] = []
## 每行的透视比例只取决于固定甲板几何，保留双精度以便和原投影一致。
var _scales := PackedFloat64Array()
## 各行踏板门槛的屏幕横坐标，角色翻越只读实际脚点与此门槛。
var _gates := PackedFloat64Array()
var _registered:=0
## [param lane] 是实际接驳行，[param foot] 为角色落点，[param landed] 区分起落。
signal boarding(lane: int,foot: Vector2,landed: bool)
## 已经越过踏板的脚步只在着地帧发一次信号。
var _landed: Dictionary = {}
## 等待、翻越、已通过。仅保留仍在场的角色编号，避免死亡或换行重播。
var _latch: Dictionary = {}
## 受战斗暂停和倍率约束的时钟，供弹跳与缓冲取样。
var _tick: float = 0.0

## 为 [param battle] 初始化本局透视表并监听原生实体。固定甲板不随镜头行程移动。
func configure(battle: MainGameManager) -> void:
	_battle=battle
	_scales.resize(Deck.ROWS)
	_gates.resize(Deck.ROWS)
	for row: int in range(Deck.ROWS): # 甲板的原生行号。
		_scales[row] = Deck.visual_scale(row)
		_gates[row] = Deck.project(Deck.local_to_world(Vector2(Deck.RAIDER_FRONT_X+.68, Deck.lane_local_z(row)))).x
	get_tree().node_added.connect(_on_node_added)
	RenderingServer.frame_pre_draw.connect(_submit)
	for child: Node in battle.bullets.get_children():
		_on_node_added(child)
	for cell: PlantCell in battle.board.cells():
		if is_instance_valid(cell.tombstone):
			register_entity(cell.tombstone)

func _on_node_added(node: Node) -> void:
	if node is Bullet000Base or node is TombStone:
		if is_instance_valid(_battle) and _battle.is_ancestor_of(node):
			register_entity(node)

func register_entity(node: Node2D) -> void:
	if not is_instance_valid(node):
		return
	var id:=node.get_instance_id()
	if _entries.has(id):
		return
	_entries[id] = true
	_registered+=1

## [param delta] 为原生战斗时间，不取渲染墙钟。
func _process(delta: float) -> void:
	_tick += delta


## [param actor] 到达本行接驳铰链才越过金属门槛，返回弧线高度、前倾角与落地压缩。
## 只对实际从右侧驶来的地面行者生效，召唤、Boss 传送、试选展示均保持原动作。
func _step_over(actor: Zombie000Base) -> Vector3:
	var id := actor.get_instance_id() # 与透视表共用的索引。
	var row := actor.lane # 真实甲板行号。
	if row < 0 or row >= Deck.ROWS or actor.is_show or actor.is_death or actor.is_hypno or actor.is_vehicle():
		return Vector3.ZERO
	var x := actor.global_position.x # 使用世界脚点，不读动画偏移。
	if not _latch.has(id):
		_latch[id] = -1.0 if x >= 1330.0 and actor.init_be_attack_status == Zombie000Base.E_BeAttackStatusZombie.IsNorm else -2.0
	var started: float = _latch[id] # 负值表示尚未开锁或已经通过。
	if started == -2.0:
		return Vector3.ZERO
	var gate := _gates[row] # 从舱内起跳。
	if started < 0.0:
		if x > gate:
			return Vector3.ZERO
		if x < gate-78.0 or actor.is_attack or actor.is_body_up_from_ground or actor.is_changing_lane:
			_latch[id] = -2.0
			return Vector3.ZERO
		_latch[id] = _tick
		boarding.emit(row,actor.global_position,false)
		started = _tick
	var phase := (_tick-started)/.76 # 脚跟在 0.75 处着地。
	if phase>=.75 and not _landed.has(id):
		_landed[id]=true
		boarding.emit(row,actor.global_position,true)
	if phase >= 1.0 or actor.is_attack:
		_latch[id] = -2.0
		return Vector3.ZERO
	var leap := clampf((phase-.13)/.62,0.,1.) # 匀加速弧线。
	var lift := leap*(1.-leap)*4.0 # 顶点位于腾空中点。
	var squat := maxf(0.,1.-absf(phase-.125)*8.)*.084+maxf(0.,1.-absf(phase-.806)*6.1)*.147 # 腿部承重。
	return Vector3(lift*32.0, .154*sin(leap*TAU)+squat*.61,squat)


## [param item] 以 [param factor] 提交画布比例。[param anchor] 指向角色脚点，缺省时绕自身原点，
## [param step_pose] 只改变画布姿态。每帧从原生变换重算，保留跟踪转向和动画更新。
func _set_render_scale(item: Node2D, factor: float, anchor: Node2D = null, step_pose: Vector3 = Vector3.ZERO) -> void:
	if not item.is_inside_tree():
		return
	var pose := item.transform # 当前帧原生局部姿态，不向节点写回。
	var local_pivot := Vector2.ZERO # 弹体主体通常与父节点同心，无需取得世界坐标再反解。
	if anchor != null or pose.origin != Vector2.ZERO:
		var pivot := anchor.global_position if anchor != null else item.global_position # 角色绕脚点，其余绕自身。
		var parent := item.get_parent() as CanvasItem # 顶层节点直接使用世界坐标。
		local_pivot = parent.get_global_transform().affine_inverse() * pivot if parent != null and not item.top_level else pivot
		pose.origin = local_pivot + (pose.origin - local_pivot) * factor
	pose.x*=factor
	pose.y*=factor
	if step_pose != Vector3.ZERO:
		var spring := Transform2D(step_pose.y,Vector2(1.+step_pose.z*.28,1.-step_pose.z),0.,local_pivot-Vector2(0.,step_pose.x)) # 全程绕足底，不给物理节点写回。
		pose.origin -= local_pivot
		pose = spring * pose
	RenderingServer.canvas_item_set_transform(item.get_canvas_item(),pose)
	_rendered.append(item.get_instance_id())

func _submit() -> void:
	if not is_instance_valid(_battle) or _battle.is_queued_for_deletion():
		return
	_rendered.clear()
	for id: int in _entries.keys(): # 事件回调可能登记新角色，维持本帧开头的顺序。
		var node := instance_from_id(id) as Node2D # 帧内可能已经离场。
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not node.is_inside_tree():
			_landed.erase(id)
			_latch.erase(id)
			_entries.erase(id)
			continue
		if not node.is_node_ready():
			continue
		if node is Character000Base:
			var actor:=node as Character000Base
			var row:=actor.lane
			if actor is Plant000Base and is_instance_valid(actor.plant_cell):
				row=actor.plant_cell.combat_lane
			if row<0 or row>=Deck.ROWS:
				row=Deck.nearest_row(actor.global_position.y)
			var factor := _scales[row] # 与脚点同一行的比例。
			var arc := _step_over(actor as Zombie000Base) if actor is Zombie000Base else Vector3.ZERO # 角色原生动画继续播放。
			if is_instance_valid(actor.body):
				_set_render_scale(actor.body, factor, actor, arc)
			if is_instance_valid(actor.shadow) and (not is_instance_valid(actor.body) or not actor.body.is_ancestor_of(actor.shadow)):
				_set_render_scale(actor.shadow, factor*(1.-arc.x*.009))
		elif node is TombStone:
			var grave:=node as TombStone
			_set_render_scale(grave, _scales[clampi(grave.row_col.x, 0, Deck.ROWS - 1)])
		elif node is Bullet000Base:
			var bullet:=node as Bullet000Base
			var row:=bullet.lane
			if row<0 or row>=Deck.ROWS:
				row=Deck.nearest_row(bullet.bullet_shadow.global_position.y if is_instance_valid(bullet.bullet_shadow) else bullet.global_position.y)
			var factor := _scales[row] # 与脚点同一行的比例。
			if is_instance_valid(bullet.body):
				_set_render_scale(bullet.body, factor)
			if is_instance_valid(bullet.bullet_shadow) and (not is_instance_valid(bullet.body) or not bullet.body.is_ancestor_of(bullet.bullet_shadow)):
				_set_render_scale(bullet.bullet_shadow, factor)

func diagnostics() -> Dictionary:
	return {"registered":_registered,"live":_entries.size(),"render_items":_rendered.size(),
		"row_scales":range(Deck.ROWS).map(func(row: int)->float:return Deck.visual_scale(row))}

func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_submit):
		RenderingServer.frame_pre_draw.disconnect(_submit)
	if get_tree()!=null and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	for id: int in _rendered: # 已随弹体或角色释放的画布项会解析为空。
		var item := instance_from_id(id) as Node2D # 仍在树上的对象需要还原原生变换。
		if is_instance_valid(item) and item.is_inside_tree():
			RenderingServer.canvas_item_set_transform(item.get_canvas_item(),item.transform)
	_latch.clear()
	_landed.clear()
	_entries.clear()
	_rendered.clear()
