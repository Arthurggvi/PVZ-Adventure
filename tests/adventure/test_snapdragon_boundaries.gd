## 火龙草真实碰撞、Boss免疫、集中击杀与战局边界回归。
extends "res://tests/adventure/test_snapdragon_promotions.gd"

## 点火几何与运行时使用相同的截面类型。
const BreathColumn = preload("res://scripts/character/plant/snapdragon_breath_column.gd")

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("snapdragon-audit"),"isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _range_cases()
		await _boss_case()
		await _stone_case()
		await _dense_case()
		await _phase_case()
		await _charge_case()
	print("SNAPDRAGON_BOUNDARY_RESULT=","PASS" if _failures==0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _positioned(plant: Dragon,row: int,distance: float,hp: int=10000) -> Zombie000Base:
	var enemy: Zombie000Base=_enemy(row,4,hp)
	var center: Vector2=plant.plant_cell.get_global_rect().get_center()
	var pitch: Vector2=_game.board.local_pitch(plant.plant_cell)
	var desired: float=center.x+distance*pitch.x
	enemy.global_position.x+=desired-AdventureJalapenoFootprint.hit_center(enemy).x
	return enemy

func _range_cases() -> void:
	for route: int in [1,0,9,8]:
		var plant: Dragon=_dragon(2,1,route)
		var n: int=Rules.columns(plant._rules)
		var near: Zombie000Base=_positioned(plant,2,0.8)
		var far: Zombie000Base=_positioned(plant,1,n-0.45)
		var side: Zombie000Base=_positioned(plant,3,1.0)
		var outside: Zombie000Base=_positioned(plant,2,n+0.8)
		var offrow: Zombie000Base=_positioned(plant,0,1.0)
		var behind: Zombie000Base=_positioned(plant,2,-0.8)
		await _frames(5)
		var shot: RepeaterShotContext=RepeaterShotContext.from_plant(plant)
		SnapdragonFlame.launch(shot,plant.plant_cell,1.0,100,plant._rules.duplicate())
		var burst: SnapdragonFlame = null
		for child: Node in _game.bullets.get_children():
			if child is SnapdragonFlame:
				burst=child as SnapdragonFlame
		if _check(burst!=null,"visual burst exists"):
			_check(burst._art._mouth.is_equal_approx(plant._mouth.global_position-burst.global_position),"actual mouth anchor")
			_check(burst._art._lit_columns.size()==1 and burst._art._lit_columns.has(0),"only the first column ignites at release")
			var frames_to_last: int = (n-1)*12+3
			await _frames(frames_to_last)
			_check(is_instance_valid(burst),"visual survives last ignition")
			if is_instance_valid(burst):
				_check_visual_bands(burst,n)
			await _frames(90-frames_to_last)
		else:
			await _frames(90)
		var expected_hp: int = 9885 if (route&8)!=0 else 9845 # 斩戈与血炎的实际直击取整。
		_check(near.hp_component.curr_hp==expected_hp and far.hp_component.curr_hp==expected_hp and side.hp_component.curr_hp==expected_hp,"range three rows once "+str(n)+" actual "+str([near.hp_component.curr_hp,far.hp_component.curr_hp,side.hp_component.curr_hp]))
		_check(outside.hp_component.curr_hp==10000 and offrow.hp_component.curr_hp==10000 and behind.hp_component.curr_hp==10000,"range outside/behind/row "+str(n)+" actual "+str([outside.hp_component.curr_hp,offrow.hp_component.curr_hp,behind.hp_component.curr_hp]))
		await _clear()
	print("SNAPDRAGON_RANGE_CASES=4")

## [param burst] 的每段喷流均从实际点火时刻起沿主行地形绘制；[param columns] 为本次射程。
func _check_visual_bands(burst: SnapdragonFlame, columns: int) -> void:
	var art: Node2D = burst._art # 与本次物理喷流一同创建的绘制节点。
	var lane: int = burst._origin.combat_lane # 喷流的主行。
	_check(art._lit_columns.size()==columns,"one visual segment per ignited column")
	for column: int in range(columns): # 普通草坪的每列都有三个可受击行。
		if not _check(art._lit_columns.has(column),"each struck column has a visual"):
			continue
		var section: BreathColumn = art._lit_columns[column] # 本列实际点火时刻及视觉出口。
		var expected: Dictionary[int,Rect2] = SnapdragonFlame.band_rects(
				_game,burst._origin,burst._shot.cell_pitch.x,burst._facing,column,1) # 真实开放行范围。
		if _check(expected.has(lane) and expected.size()==3,"three open impact bands"):
			var main: Rect2 = expected[lane] # 世界坐标中的主行碰撞带。
			var far_x: float = main.end.x if burst._facing>0.0 else main.position.x # 主行的远端。
			var end := Vector2(far_x,main.get_center().y+art._mouth.y) # 嘴部高度随地形延续。
			_check((burst.global_position+section.outlet).is_equal_approx(end),"visual follows actual impact column")
		_check(absf(section.at-column*SnapdragonFlame.COLUMN_DELAY)<=0.035,"visual ignition timing")
	print("SNAPDRAGON_VISUAL_ALIGNMENT columns=",columns," mouth=",art._mouth)

func _boss_case() -> void:
	var plant: Dragon=_dragon(2,1,8)
	var boss: ZB002BlackGeneral=await _boss(_at(2,4))
	if boss!=null:
		var health: HpComponent=boss.hp_component
		var before: int=health.max_hp
		var current: int=health.curr_hp
		_hit(_effects(plant),boss,400)
		_check(health.max_hp==before and health.curr_hp<current,"real boss normal damage without max loss")
	await _clear()

func _dense_case() -> void:
	var plant: Dragon=_dragon(2,1,4)
	var victims: Array[Zombie000Base]=[]
	for i: int in range(48):
		victims.append(_enemy(2,3,100))
	var survivor: Zombie000Base=_enemy(2,3,1000000)
	await _frames(5)
	var effects: RefCounted=_effects(plant)
	for victim: Zombie000Base in victims:
		_hit(effects,victim,200)
	var queue: Node=_game.bullets.get_node_or_null(NodePath(Wave.NODE_NAME))
	if _check(queue!=null and queue._jobs.size()==48,"48 distinct queued deaths"):
		get_tree().paused=true
		await _frames(3)
		_check(queue._jobs.size()==48,"paused waves do not drain")
		get_tree().paused=false
		var last: int=48
		for frame: int in range(9):
			await _frames(1)
			var pending: int=queue._jobs.size()
			_check(last-pending<=Wave.WAVES_PER_FRAME,"per-frame wave budget")
			last=pending
		_check(last==0 and survivor.hp_component.curr_hp==1000000-48*450,"all 48 waves delivered once; actual "+str(survivor.hp_component.curr_hp))
		print("SNAPDRAGON_DENSE_WAVES=48 max_per_frame=",Wave.WAVES_PER_FRAME," survivor=",survivor.hp_component.curr_hp)
	await _clear()

func _phase_case() -> void:
	var plant: Dragon=_dragon(2,1,4)
	var first: Zombie000Base=_enemy(2,3,100)
	var target: Zombie000Base=_enemy(2,3,10000)
	await _frames(4)
	_hit(_effects(plant),first,200)
	var queue: Node=_game.bullets.get_node_or_null(NodePath(Wave.NODE_NAME))
	var old_round: int=_game.curr_game_round
	_game.curr_game_round+=1
	await _frames(4)
	_check(queue._jobs.is_empty() and target.hp_component.curr_hp==10000,"old-round queued waves discarded")
	_game.curr_game_round=old_round
	await _clear()

func _charge_case() -> void:
	var plant: Dragon=_dragon(2,1,2)
	var target: Zombie000Base=_enemy(2,3,100000)
	await _frames(4)
	var effects: RefCounted=_effects(plant)
	for i: int in range(9):
		_hit(effects,target,100)
	var charge:=target.get_node_or_null("AdventureDetonationChargeEffect") as AdventureDetonationChargeEffect
	_check(charge!=null and charge._points==9.0,"nine charge points")
	_hit(effects,target,100)
	_check(charge._points==0.0,"tenth hit resets charge before detonation")
	await _frames(4)
	_check(target.hp_component.curr_hp<100000-10*155,"real delayed detonation")
	await _clear()

## 真石像按原生石壳换体；冥炎不得削减其中封存的普僵血量或误触发死亡火浪。
func _stone_case() -> void:
	var plant: Dragon=_dragon(2,1,12)
	var cell: PlantCell=_at(2,3)
	var manager: ZombieManager=_game.zombie_manager
	var stone: ZombieStoneStatue=manager.create_norm_zombie(CharacterRegistry.ZombieType.Z028StoneStatue,manager.all_zombie_rows[2],{
		Zombie000Base.E_ZInitAttr.Lane:2,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false,
	},cell.get_spawn_global_position()) as ZombieStoneStatue
	if not _check(is_instance_valid(stone),"spawn stone"):
		await _clear()
		return
	await _frames(5)
	var health: HpComponentStoneStatue=stone.stone_health
	var contained: int=health.contained_body_hp
	var effects: RefCounted=_effects(plant)
	_hit(effects,stone,400)
	_check(health.curr_hp==2600 and health.max_hp==2600 and health.contained_body_hp==contained,"hades only cuts stone shell")
	_hit(effects,stone,5000)
	await _frames(5)
	var released: Array[Zombie000Base]=[]
	for zombie: Zombie000Base in manager.all_zombies_1d:
		if is_instance_valid(zombie) and zombie.zombie_type==CharacterRegistry.ZombieType.Z001Norm and not zombie.is_death:
			released.append(zombie)
	_check(released.size()==1,"stone converted exactly once")
	if released.size()==1:
		_check(released[0].hp_component.max_hp==contained and released[0].hp_component.curr_hp==contained,"contained body maximum preserved")
	_check(_game.bullets.get_node_or_null(NodePath(Wave.NODE_NAME))==null,"stone conversion does not count as a kill")
	await _clear()
