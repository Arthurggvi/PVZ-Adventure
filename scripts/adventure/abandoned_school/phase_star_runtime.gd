## 集中晨星执行器：原生物理服务器负责真实接触顺序，单宿主推进与回收。
extends Node

const Flight=preload("res://scripts/adventure/abandoned_school/phase_star_flight.gd")
const Payload=preload("res://scripts/bullet/repeater_star_payload.gd")
const Art=preload("res://scripts/adventure/abandoned_school/phase_star_art.gd")
const Compatibility=preload("res://scripts/adventure/abandoned_school/phase_star_compatibility.gd")
const Trails=preload("res://scripts/fx/repeater/repeater_shared_trails.gd")
const Param=Bullet000NormBase.E_InitParasAttr
const Resolver=preload("res://scripts/adventure/abandoned_school/phase_star_hit_resolver.gd")
## 本场可选择观察数据弹的唯一层，脱离测试容器仍可独立执行。
var _projectile_layer: ProjectileRuntime
var _game: MainGameManager
var _lease: PhaseBattleLease
var _art: Art
var _shape: Shape2D
var _shape_pose: Transform2D
var _speed: float
var _distance: float
var _compat:=Compatibility.new()
var _live: Array[Flight]=[]
var _pending: Array[Payload]=[]
var _serial: int=0
var _scheduled: bool=false
var _frozen: bool=true
var _frame: int=0
var admitted: int=0
var hit_count: int=0
var fallback_count: int=0
var expired: int=0

func configure(game: MainGameManager,lease: PhaseBattleLease) -> void:
	_game=game
	_lease=lease
	lease.invalidated.connect(clear)
	var sample: BulletLinear000Base=(load(RepeaterProjectileFactory.STAR_PATH) as PackedScene).instantiate()
	_speed=sample.speed
	_distance=sample.max_distance
	var collider:=sample.get_node("Area2DAttack/CollisionShape2D") as CollisionShape2D
	_shape=collider.shape
	_shape_pose=(collider.get_parent() as Area2D).transform*collider.transform
	_compat.configure(game,(_shape_pose*_shape.get_rect()).size.length()*0.5)
	_art=Art.new()
	_art.name=&"SchoolStarBatches"
	_art.configure(sample.get_node("Body/BulletBody"),sample.get_node("BulletShadow"))
	var container: Node = game.get_node("%Bullets") # 战场父节点可能还未 ready。
	_projectile_layer = container as ProjectileRuntime
	if _projectile_layer != null:
		_projectile_layer.register_data_source(_append_visible)
	container.add_child.call_deferred(_art)
	sample.free()

func count() -> int:
	return _live.size()

func set_exposure_material(value: ShaderMaterial) -> void:
	_art.set_exposure_material(value)

## 派生事件冻结后统一延迟发布，原生工厂不再创建即将入树的中间子树。
func submit(data: Payload) -> bool:
	if data==null or not data.can_compact() or not _lease.is_active(_lease.generation):
		return false
	_pending.append(data)
	if not _scheduled:
		_scheduled=true
		_publish_pending.call_deferred()
	return true

func _publish_pending() -> void:
	_scheduled=false
	var batch: Array[Payload]=_pending
	_pending=[]
	if not _lease.is_active(_lease.generation) or not is_instance_valid(_game.bullets):
		return
	_compat.refresh()
	var world: Transform2D=_game.bullets.global_transform
	for data: Payload in batch:
		if not data.source_active():
			continue
		var point: Vector2=world*data.parameters[Param.Position]
		var heading: Vector2=world.basis_xform(data.parameters[Param.Direction]).normalized()
		if _compat.requires_native(point,point+heading*_distance):
			_native(data)
			continue
		_serial+=1
		var flight:=Flight.new()
		flight.configure(data,_serial,world,_distance,_lease.generation)
		flight.area=PhysicsServer2D.area_create()
		PhysicsServer2D.area_add_shape(flight.area,_shape.get_rid(),_shape_pose)
		PhysicsServer2D.area_set_collision_layer(flight.area,0)
		PhysicsServer2D.area_set_collision_mask(flight.area,0 if _frozen else 513)
		PhysicsServer2D.area_set_area_monitor_callback(flight.area,_contact.bind(flight))
		PhysicsServer2D.area_set_transform(flight.area,Transform2D(world.x,world.y,point))
		PhysicsServer2D.area_set_space(flight.area,_game.bullets.get_world_2d().space)
		var trails: Node2D=Trails.for_game(_game)
		flight.trail=trails.add_data(data.kind(),data.generation,data.color_index,_serial,point,flight.depth())
		_live.append(flight)
		admitted+=1
	_art.request(_live)

func set_frozen(value: bool) -> void:
	if _frozen==value:
		return
	_frozen=value
	for flight: Flight in _live:
		if flight.active:
			PhysicsServer2D.area_set_collision_mask(flight.area,0 if value else 513)
	_art.set_frozen(value,_live)

func advance(delta: float) -> void:
	_art.advance_fade(delta)
	if _frozen or _live.is_empty() or not _lease.is_active(_lease.generation):
		return
	_compat.refresh()
	var world: Transform2D=_game.bullets.global_transform
	_frame+=1
	var write: int=0
	for flight: Flight in _live:
		if not flight.active:
			continue
		if not flight.payload.source_active():
			_retire(flight)
			continue
		var previous: float=flight.age
		flight.age+=delta
		var movement: Vector2=flight.direction*_speed*(Payload.distance_units(flight.age)-Payload.distance_units(previous))
		var point: Vector2=world*flight.position
		var end: Vector2=world*(flight.position+movement)
		if _compat.requires_native(point,end+world.basis_xform(flight.direction).normalized()*64):
			flight.age=previous
			_handoff(flight)
			continue
		flight.position+=movement
		if flight.age>=8.0 or end.distance_squared_to(flight.origin)>flight.distance*flight.distance:
			expired+=1
			_retire(flight)
			continue
		PhysicsServer2D.area_set_transform(flight.area,Transform2D(world.x,world.y,end))
		flight.trail.move_data(end,delta)
		if _frame%2==0:
			flight.sample()
		_live[write]=flight
		write+=1
	_live.resize(write)
	_art.request(_live)

## 引擎原生 area_entered：同一枚独立星只消费一个合法目标，出生目标排除不改变。
func _contact(status: int,_rid: RID,instance_id: int,_other_shape: int,_self_shape: int,flight: Flight) -> void:
	if status!=0 or instance_id<=0 or not flight.active or _frozen or not _lease.is_active(flight.ticket) or not BattlePhasePolicy.execution_open(_game):
		return
	if not flight.payload.source_active():
		return
	var area:=instance_from_id(instance_id) as Area2D
	var target:=area.owner as Zombie000Base if is_instance_valid(area) else null
	if not is_instance_valid(target) or target.is_death or target.is_queued_for_deletion() or not target.phase_allows_hit() or target.get_instance_id()==flight.payload.birth_target_id:
		return
	if not is_instance_valid(target.hurt_box_component) or not target.hurt_box_component.can_be_hit() or (target.curr_be_attack_status&flight.states)==0:
		return
	var data: Payload=flight.payload
	var point: Vector2=_game.bullets.to_global(flight.position)
	_retire(flight) # 先注销本枚身份；伤害信号可同步清场或生成派生。
	hit_count+=1
	Resolver.resolve(data,target,point,flight.direction,flight.depth(),_game)

func _native(data: Payload) -> void:
	var star: Bullet000NormBase=data.instantiate_native()
	if star!=null:
		star.call("attach_to_battle")
		fallback_count+=1

func _handoff(flight: Flight) -> void:
	var data: Payload=flight.payload
	data.parameters[Param.Position]=flight.position
	var star: Bullet000NormBase=data.instantiate_native()
	if star!=null:
		ProjectileRuntime.inherit_identity(flight, star)
		star.set("_age",flight.age)
		star.call("attach_to_battle")
		if star.is_inside_tree():
			star.start_world_position=flight.origin
			star.start_pos=flight.local_origin
			star.body.rotation=flight.rotation()
			fallback_count+=1
	_retire(flight)

func _retire(flight: Flight) -> void:
	if not flight.active:
		return
	flight.active=false
	ProjectileRuntime.retire_data(flight)
	if flight.trail!=null:
		flight.trail.retire_data()
	if flight.area.is_valid():
		PhysicsServer2D.free_rid.call_deferred(flight.area)
		flight.area=RID()

func clear() -> void:
	_pending.clear()
	for flight: Flight in _live:
		_retire(flight)
	_live.clear()
	if is_instance_valid(_art):
		_art.clear()

## 按实际发布顺序向 [param output] 追加仅用于显示的身份，最多 [param limit] 条。
func _append_visible(output: Array[ProjectileRuntime.Handle], limit: int) -> void:
	for flight: Flight in _live: # 已消费的物理区立即退出，清理 RID 可延迟。
		if flight.active:
			var handle := ProjectileRuntime.track(_projectile_layer, flight) # 仅实际被界面查询时分配。
			if not output.has(handle):
				output.append(handle)
				if output.size() >= limit:
					return

func _exit_tree() -> void:
	if is_instance_valid(_projectile_layer):
		_projectile_layer.unregister_data_source(_append_visible)
	clear()
