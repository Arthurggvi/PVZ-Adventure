## 实际飞艇：攻击能力扩展、共生撤销、反射和连续移动甲板。
extends "res://tests/adventure/test_plant_target_extensions.gd"

const Routes = preload("res://scripts/battle/plant_projectile_routes.gd")
const Reflector = preload("res://scripts/adventure/research/umbrella_reflection.gd")

func _run() -> void:
	seed(20261206)
	if not await _open():
		get_tree().quit(2)
		return
	_pin(Vector2i(0,0))
	_pin(Vector2i(0,4))
	await _cactus_fan()
	await _scaredy_fan()
	await _shared_fan()
	await _reflection()
	await _moving_deck()
	print("TARGET_ROUTES_RESULT ", "PASS" if _failures == 0 else "FAIL", " failures=",_failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _pin(cell: Vector2i) -> BoardSurface:
	var surface := _game.board.cell_at(cell).get_parent() as BoardSurface
	surface.move_to(surface.definition.origin,0.0)
	return surface

func _cactus_fan() -> void:
	var plant: Plant027Cactus = _plant(27,Vector2i(0,0),_profile(27,[
		"promotion_cactus_pierce","promotion_cactus_shock","promotion_cactus_flood","promotion_cactus_scatter"])) as Plant027Cactus
	if not is_instance_valid(plant):
		_check(false,"cactus fixture")
		return
	var weapon: AttackComponentBulletCactus = plant.attack_component
	var neighbor: Zombie000Base = _spawn(1,1,plant.global_position.x+290.0)
	await _steps(100)
	_check(weapon._volley_count==0 and not weapon.is_attack_res,"cactus cannot earn fan by empty normal shots")
	var local: Zombie000Base = _spawn(1,plant.lane,plant.global_position.x+240.0)
	# 第三轮真实发射提交后撤掉本行靶子；下一轮只能靠散射主动范围获得许可。
	for step: int in 720:
		await get_tree().physics_frame
		if weapon._volley_count>=3:
			break
	_check(weapon._volley_count==3,"three real cactus volleys earned")
	local.queue_free()
	await _steps(6)
	_check(weapon.detect_component.active_candidates(true).is_empty(),"no native cactus target")
	_check(weapon.detect_component.first_active_target()==neighbor,"fourth volley sees actual fan path")
	var hp: int = neighbor.hp_component.curr_hp
	await _steps(250)
	_check(neighbor.hp_component.curr_hp<hp,"fourth volley actual neighbor damage")
	_check(weapon._volley_count==4,"fan consumed once, no free charge")
	await _clear(plant,[neighbor])

func _scaredy_fan() -> void:
	var plant: Plant000Base = _plant(14,Vector2i(0,0),_profile(14,[
		"promotion_scaredy_day_patience","promotion_scaredy_decay_hunger"]))
	if not is_instance_valid(plant):
		_check(false,"scaredy fixture")
		return
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletBase
	var neighbor: Zombie000Base = _spawn(1,1,plant.global_position.x+300.0)
	await _steps(12)
	_check(weapon.detect_component.active_candidates(true).is_empty(),"native scaredy row stays unchanged")
	_check(weapon.is_attack_res and weapon.detect_component.first_active_target()==neighbor,"scaredy scatter enables cross-row fire")
	var hp: int = neighbor.hp_component.curr_hp
	await _steps(240)
	_check(neighbor.hp_component.curr_hp<hp,"scaredy scatter actual neighbor damage")
	await _clear(plant,[neighbor])

func _shared_fan() -> void:
	var giver: Plant000Base = _plant(14,Vector2i(0,0),_profile(14,[
		"promotion_scaredy_day_patience","promotion_scaredy_decay_hunger",
		"promotion_scaredy_colony","promotion_scaredy_humus_symbiosis"]))
	var receiver: Plant000Base = _plant(9,Vector2i(0,1),_profile(9,["promotion_puff_day_patience"]))
	if not is_instance_valid(giver) or not is_instance_valid(receiver):
		_check(false,"symbiosis fixture")
		return
	var source_weapon := giver.get_node("AttackComponent") as AttackComponentBulletBase
	source_weapon.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var weapon := receiver.get_node("AttackComponent") as AttackComponentBulletBase
	var neighbor: Zombie000Base = _spawn(1,1,receiver.global_position.x+410.0)
	await _steps(30)
	_check(weapon.detect_component.active_candidates(true).is_empty(),"short puff has no native target")
	_check(weapon.is_attack_res,"symbiosis installs only extra route")
	var hp: int = neighbor.hp_component.curr_hp
	await _steps(300)
	_check(neighbor.hp_component.curr_hp<hp,"symbiotic puff scatter actual damage")
	giver.be_shovel_kill()
	await _steps(30)
	_check(not weapon.is_attack_res,"symbiotic route revoked with source")
	await _clear(receiver,[neighbor])

func _reflection() -> void:
	var plant: Plant000Base = _plant(CharacterRegistry.PlantType.P029SplitPea,Vector2i(0,4)) # 用后头验证反射路线。
	if not is_instance_valid(plant):
		_check(false,"reverse reflector fixture")
		return
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletSplitPea # 后头使用通道 1。
	weapon.detect_component.ray_area_direction[0] = Vector2.LEFT # 前头也只向后发弹，避免正向直击掩盖反射失败。
	var enemy: Zombie000Base = _spawn(1,plant.lane,plant.global_position.x+220.0)
	await _steps(12)
	_check(not weapon._has_direction_target(1),"rear head refuses forward-only without guard")
	var guard: Plant000Base = _plant(38,Vector2i(0,0),_profile(38,["promotion_umbrella_reflect"]))
	if not is_instance_valid(guard):
		_check(false,"reflector placed")
		return
	await _steps(12)
	_check(weapon._has_direction_target(1) and weapon.reflected_target(1,1)==enemy,"rear head actual reflection route")
	var hp: int = enemy.hp_component.curr_hp
	await _steps(420)
	_check(enemy.hp_component.curr_hp<hp,"split pea reflected damage")
	guard.be_shovel_kill()
	await _steps(12)
	_check(not weapon._has_direction_target(1),"guard removal revokes reverse route")
	await _clear(plant,[enemy])

## 完整16游戏秒平台往返。每行独立固定靶子；记录真实命中而非单纯开火。
func _moving_deck() -> void:
	var surface: BoardSurface = _pin(Vector2i(0,0))
	var plant: Plant000Base = _plant(8,Vector2i(0,0))
	if not is_instance_valid(plant):
		_check(false,"moving deck repeater")
		return
	var targets: Array[Zombie000Base] = []
	for row: int in range(4):
		targets.append(_spawn(41,row,plant.global_position.x+95.0))
	var state: Dictionary = surface.capture_state()
	state.manual=false
	state.elapsed=0.0
	surface.restore_state(state)
	_check(_game._toggle_battle_speed(),"moving deck 3x speed")
	var visited: Dictionary[int,bool] = {}
	for step: int in 960:
		await get_tree().physics_frame
		visited[plant.lane]=true
	_check(visited.size()>=4,"actual full deck crosses four lanes")
	var hits: int = 0
	for target: Zombie000Base in targets:
		if is_instance_valid(target) and target.hp_component.curr_hp<100000:
			hits+=1
	_check(hits==4,"full moving deck damage all four rows; actual "+str(hits))
	_game._reset_battle_speed()
	await _clear(plant,targets)
