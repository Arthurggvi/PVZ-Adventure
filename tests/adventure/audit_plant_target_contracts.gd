## 第四轮反向验收：真实飞艇、独立存档。生产代码不改动。
extends "res://tests/adventure/test_plant_target_routes.gd"

const Geometry = preload("res://scripts/battle/plant_shot_geometry.gd")
const FlagScene = preload("res://scenes/character/zombie_boss/black_general_flag_entity.tscn")

func _run() -> void:
	seed(20261206)
	if not await _open():
		get_tree().quit(2)
		return
	_game._toggle_battle_speed()
	await _muzzle_overlap(8)
	await _muzzle_overlap(9)
	await _short_edge(9)
	await _short_edge(11)
	await _star_barrier()
	await _structure_publication()
	print("TARGET_CONTRACT_AUDIT_RESULT failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _awake(plant: Plant000Base) -> void:
	if is_instance_valid(plant.sleep_component):
		plant.sleep_component.set_awake_source(get_instance_id(),true)

## 贴脸目标的真实形状仍覆盖植株根节点，但已经落在所有前向炮口之后。
func _muzzle_overlap(species: int) -> void:
	_pin(Vector2i(0,4))
	var plant: Plant000Base = _plant(species,Vector2i(0,4))
	if not is_instance_valid(plant):
		_check(false,"muzzle fixture "+str(species))
		return
	_awake(plant)
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletBase
	var enemy: Zombie000Base = _spawn(1,plant.lane,plant.global_position.x)
	await _steps(12)
	enemy.global_position.x += plant.global_position.x+1.0-Query.bounds(enemy).end.x
	await _steps(8)
	var origin: Vector2=weapon.markers_2d_bullet[0].global_position
	var rect: Rect2=Query.bounds(enemy)
	var hp: int=enemy.hp_component.curr_hp
	var shots: Array[int]=[0]
	weapon.signal_shoot_bullet.connect(func():shots[0]+=1)
	print("MUZZLE_FIX species=",species," root=",plant.global_position," mouth=",origin," rect=",rect," gate=",weapon.is_attack_res)
	await _steps(300)
	print("MUZZLE_RESULT species=",species," shots=",shots[0]," damage=",hp-enemy.hp_component.curr_hp," gate=",weapon.is_attack_res)
	# 若实际开火却全程无法命中，此方向许可不成立；仍允许源株原版接触语义。
	_check(not weapon.is_attack_res or enemy.hp_component.curr_hp<hp,"no unreachable repeated shot species="+str(species))
	await _clear(plant,[enemy])

## 不改变弹体的距离、伤害或形状。仅在隔离对照中临时放宽根节点检测上限，证明实际弹道能否到达。
func _short_edge(species: int) -> void:
	_pin(Vector2i(0,0))
	var plant: Plant000Base=_plant(species,Vector2i(0,0))
	if not is_instance_valid(plant):
		_check(false,"short fixture "+str(species))
		return
	_awake(plant)
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletBase
	var reach: float=weapon.detect_component.active_reach
	var enemy: Zombie000Base=_spawn(1,plant.lane,plant.global_position.x+reach)
	await _steps(12)
	enemy.global_position.x += plant.global_position.x+reach+8.0-Query.bounds(enemy).position.x
	await _steps(10)
	var hp: int=enemy.hp_component.curr_hp
	var before_gate: bool=weapon.is_attack_res
	var origin: Vector2=weapon.markers_2d_bullet[0].global_position
	var rect: Rect2=Query.bounds(enemy)
	var scene: PackedScene=Global.bullet_registry.get_bullet_scenes(weapon.attack_bullet_type)
	var sample := scene.instantiate() as Bullet000NormBase
	var projectile_reach: float=sample.max_distance
	var probe := sample.get_node("Area2DAttack/CollisionShape2D") as CollisionShape2D
	var reachable: bool=Routes.intersects(enemy,origin,origin+Vector2.RIGHT*projectile_reach,probe.shape)
	sample.free()
	await _steps(180)
	var native_damage: int=hp-enemy.hp_component.curr_hp
	# 生产发射时钟与弹体不变，单独调整检测范围用于对照，不写入生产配置。
	weapon.detect_component.configure_active_scope(DetectComponent.ActiveQuery.Scope.LANE_FORWARD,reach+40.0)
	await _steps(180)
	var control_damage: int=hp-enemy.hp_component.curr_hp-native_damage
	print("SHORT_EDGE species=",species," reach=",reach," projectile=",projectile_reach," root=",plant.global_position," muzzle=",origin," rect=",rect," reachable=",reachable," native_gate=",before_gate," native_damage=",native_damage," control_damage=",control_damage)
	_check(not reachable or (before_gate and native_damage>0),"root reach agrees with physical projectile species="+str(species))
	await _clear(plant,[enemy])

## 同一目标和炮口，安装真实战场临时屏障后星角无法出射；撤销屏障后必须恢复。
func _star_barrier() -> void:
	_pin(Vector2i(0,0))
	var plant: Plant000Base=_plant(30,Vector2i(0,0))
	if not is_instance_valid(plant):
		_check(false,"star fixture")
		return
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletBase
	var enemy: Zombie000Base=_spawn(1,plant.lane,plant.global_position.x+500.0)
	var x: float=plant.global_position.x+220.0
	var barrier_id: int=get_instance_id()
	var polygon:=PackedVector2Array([Vector2(x,-1000),Vector2(x+35,-1000),Vector2(x+35,1500),Vector2(x,1500)])
	_check(_game.board.set_projectile_obstacle_source(barrier_id,polygon),"real temporary barrier installed")
	await _steps(12)
	var hp: int=enemy.hp_component.curr_hp
	var shots: Array[int]=[0]
	weapon.signal_shoot_bullet.connect(func():shots[0]+=1)
	var blocked_gate: bool=weapon.is_attack_res
	await _steps(240)
	var blocked_shots: int=shots[0]
	var blocked_damage: int=hp-enemy.hp_component.curr_hp
	_game.board.clear_projectile_obstacle_source(barrier_id)
	await _steps(240)
	print("STAR_BARRIER gate=",blocked_gate," blocked_shots=",blocked_shots," blocked_damage=",blocked_damage," open_shots=",shots[0]-blocked_shots," open_damage=",hp-enemy.hp_component.curr_hp-blocked_damage)
	_check(not blocked_gate or blocked_shots>0,"star gate corresponds to executable route")
	_check(shots[0]>blocked_shots and enemy.hp_component.curr_hp<hp,"star resumes actual damage after barrier removal")
	await _clear(plant,[enemy])

## 在已经查询名册的物理步内加入真实敌方旗帜，不依赖下一次物理步或手动刷新生产索引。
func _structure_publication() -> void:
	_pin(Vector2i(0,0))
	var plant: Plant000Base=_plant(8,Vector2i(0,0))
	if not is_instance_valid(plant):
		_check(false,"structure fixture")
		return
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletBase
	await _steps(12)
	var before: int=_game.plant_target_query.field(_game).size()
	var flag: BlackGeneralFlag=FlagScene.instantiate() as BlackGeneralFlag
	flag.lane=plant.lane
	var at: Vector2=_game.zombie_manager.all_zombie_rows[flag.lane].zombie_create_position.global_position
	at.x=plant.global_position.x+140.0
	flag.position=_game.items.to_local(at)
	_game.items.add_child(flag)
	var legal: bool=Query.eligible(flag,1)
	var same: bool=weapon.detect_component.active_candidates().has(flag)
	var field_same: bool=_game.plant_target_query.field(_game).has(flag)
	await _steps(1)
	var later: bool=weapon.detect_component.active_candidates().has(flag)
	print("STRUCTURE_PUBLICATION before=",before," legal=",legal," same_step_field=",field_same," same_step_lane=",same," next_step=",later)
	_check(legal and later,"real flag registered")
	_check(same and field_same,"same-step structure publication")
	flag.queue_free()
	await _clear(plant,[])
