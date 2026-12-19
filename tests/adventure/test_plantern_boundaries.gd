## 路灯花的多来源、原生状态和致命事件回归。
extends "res://tests/adventure/test_plantern_promotions.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("plantern-audit"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	seed(26031)
	if await _open_board():
		if OS.get_cmdline_user_args().has("--record-preview"):
			await _preview()
		else:
			_catalog_check()
			await _defense()
			await _offense()
			await _overlap()
			await _blast_death()
			await _sacrifice_crush()
			await _dot_suppression()
			await _relocation()
			await _routes()
	print("PLANTERN_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 两盏灯的状态应独立存在；最后一个离场才恢复已登记的状态。
func _overlap() -> void:
	var a := _lamp(2,3,[1,3,4,7])
	var b := _lamp(2,5,[1,3,4,7])
	var wall := _wall(2,4,10000,5000)
	var zombie := _spawn(_at(1,4),10000)
	zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	zombie.hp_component.apply_degradation(0.12)
	await _frames(15)
	_check(wall._negative_effect_suppression_sources.size() == 2, "two independent purifiers")
	_check(is_equal_approx(zombie.hp_component.total_degradation_fraction(),0.3),"overlap contemplation does not stack")
	Neg.apply(wall,Neg.Kind.NULLIFICATION,567)
	Neg.apply(wall,Neg.Kind.ICE_FREEZE,567,20.0)
	_check(wall.has_stored_freeze() and not wall.is_cold_frozen(),"overlap stored freeze")
	a.be_shovel_kill()
	await _frames(10)
	_check(wall.negative_effects_suppressed() and wall._negative_effect_suppression_sources.size()==1,"one lamp removed")
	_check(is_equal_approx(zombie.hp_component.total_degradation_fraction(),0.3),"remaining lamp degradation")
	b.be_shovel_kill()
	await _frames(10)
	_check(not wall.negative_effects_suppressed() and wall.is_cold_frozen() and wall.process_mode==Node.PROCESS_MODE_DISABLED,"last lamp removed")
	_check(is_equal_approx(zombie.hp_component.total_degradation_fraction(),0.12),"permanent degradation preserved")
	await _clear()

## 一次爆炸杀死加护灯时，同次已覆盖植物仍应幸存，下一次爆炸不再有保护。
func _blast_death() -> void:
	var lamp := _lamp(2,3,[0,2])
	lamp.hp_component.set_spawn_max_health(1000)
	lamp.hp_component.curr_hp=30
	var a := _wall(2,4,10000,5000)
	var b := _wall(1,3,10000,5000)
	await _frames(8)
	var blast := CombatHitScope.for_plant_attack(null,CombatHitScope.PlantImpact.EXPLOSION)
	_hit(a,800,blast)
	_hit(b,800,blast)
	_check((not is_instance_valid(lamp) or lamp.is_death or lamp.is_queued_for_deletion()) and a.hp_component.curr_hp==5000 and b.hp_component.curr_hp==5000,"dying guard covers whole explosion")
	_hit(b,800,CombatHitScope.for_plant_attack(null,CombatHitScope.PlantImpact.EXPLOSION))
	_check(b.hp_component.curr_hp==4200,"next explosion unprotected")
	await _clear()

## 有两盏献祭灯时，只消耗最近的一盏；原生即死也应进入同一个防护入口。
func _sacrifice_crush() -> void:
	var a := _lamp(2,3,[0,3,4,6])
	var b := _lamp(2,5,[0,3,4,6])
	var wall := _wall(2,4,1000,100)
	await _frames(8)
	wall.be_hit_instantly(CombatHitScope.for_plant_attack(null,CombatHitScope.PlantImpact.CRUSH))
	var live := 0
	for lamp: Variant in [a,b]:
		if is_instance_valid(lamp) and not lamp.is_death and not lamp.is_queued_for_deletion():
			live+=1
	_check(live==1 and wall.hp_component.curr_hp==100 and wall.hp_component.is_damage_immune(),"one sacrifice for instant crush")
	wall.be_hit_instantly(CombatHitScope.for_plant_attack(null,CombatHitScope.PlantImpact.CRUSH))
	_check(not wall.is_death,"immunity protects repeated crush")
	await _frames(320)
	_check(not wall.hp_component.is_damage_immune(),"independent immunity expired")
	await _clear()

## 已施加的灼烧/中毒在净化内仍推进原时钟；移出后不补过去的伤害。
func _dot_suppression() -> void:
	var lamp := _lamp(2,3,[1,3,4,7])
	var wall := _wall(2,4,10000,5000)
	await _frames(10)
	_check(Neg.apply(wall,Neg.Kind.BURN,456,3.0),"burn recorded while purified")
	_check(Neg.apply(wall,Neg.Kind.POISON,456,3.0),"poison recorded while purified")
	await _frames(95)
	_check(wall.hp_component.curr_hp==5000,"periodic damage suppressed")
	var burn := wall.get_node_or_null(NodePath(AdventureBurnEffect.NODE_NAME)) as AdventurePeriodicDamageEffect
	_check(burn!=null and burn.is_effect_active(),"burn retained")
	lamp.be_shovel_kill()
	await _frames(40)
	_check(wall.hp_component.curr_hp<5000 and wall.hp_component.curr_hp>=4200,"remaining dot resumed without backlog")
	await _frames(150)
	var after: int=wall.hp_component.curr_hp
	await _frames(70)
	_check(wall.hp_component.curr_hp==after,"dot expires")
	await _clear()

## 十六种四转链逐一通过真实卡槽种植、原生伤害和光环注册。
func _routes() -> void:
	for mask: int in range(16):
		var choices: Array[int]=[]
		for tier: int in range(4):
			choices.append(tier*2+((mask>>tier)&1))
		var lamp := _lamp(2,3,choices)
		await _frames(8)
		var runtime: Node=_game.get_node_or_null(^"PlanternPromotionRuntime")
		_check(runtime!=null and runtime._lamps.has(lamp.get_instance_id()),"route registered "+str(mask))
		if choices[3]==7:
			_hit(lamp,100000)
			_check(lamp.hp_component.curr_hp==10 and lamp.battle_hidden_from_zombies,"route true form "+str(mask))
		await _clear()
	print("PLANTERN_ROUTES=16")

## 原株换格不应清除已登记的周期状态，离开灯光只恢复其生效值。
func _relocation() -> void:
	var lamp := _lamp(2,3,[1,3,4,7])
	var wall := _wall(2,4,10000,5000)
	await _frames(10)
	Neg.apply(wall,Neg.Kind.POISON,456,5.0)
	Neg.apply(wall,Neg.Kind.BURN,456,5.0)
	await _frames(30)
	_check(wall.plant_cell.relocate_plant(wall,_at(2,8)),"real plant relocation")
	await _frames(15)
	var poison := wall.get_node_or_null(NodePath(AdventurePoisonEffect.NODE_NAME)) as AdventurePeriodicDamageEffect
	_check(not wall.negative_effects_suppressed() and poison!=null and poison.is_effect_active(),"relocation preserves dot")
	await _frames(60)
	_check(wall.hp_component.curr_hp<5000,"dot resumes after relocation")
	await _clear()

## 同一张正式草坪展示两条完整路线；所有受击、冻结、爆炸、碾压和词条均走原生战斗。
func _preview() -> void:
	var wounded := _wall(0,2,5000,2500)
	var rear := _wall(1,1,5000,2600)
	Neg.apply(wounded,Neg.Kind.ICE_FREEZE,111,8.0)
	Neg.apply(wounded,Neg.Kind.BURN,111,8.0)
	print("PREVIEW_START frame=",Engine.get_process_frames())
	await _frames(65)
	var guardian := _lamp(1,2,[0,2,4,7])
	guardian.hp_component.set_spawn_max_health(1000)
	guardian.hp_component.curr_hp=30 # 受伤灯的真形保护测试，爆炸实际将其压至下限。
	var hunter := _lamp(3,6,[1,3,5,6])
	var saved := _wall(4,6,3000,300)
	await _frames(25)
	var z1 := _preview_zombie(3,7,CharacterRegistry.ZombieType.Z001Norm,20000,6.0)
	var z2 := _preview_zombie(4,7,CharacterRegistry.ZombieType.Z005Bucket,20000,17.0)
	var z3 := _preview_zombie(2,7,CharacterRegistry.ZombieType.Z001Norm,20000,2.0)
	# 小丑在真实动画轨道引爆；不调用测试伪爆炸。
	var jack := _preview_zombie(1,3,CharacterRegistry.ZombieType.Z016Jackbox,2000,-12.0) as Zombie016Jackbox
	await _frames(70)
	print("PREVIEW_JACK_TRIGGER frame=",Engine.get_process_frames())
	jack.bomb_component_jackbox.jack_bomb_timer.stop()
	jack._strigger_bomb()
	await _frames(165)
	_check(is_instance_valid(guardian) and guardian.hp_component.curr_hp==10,"native blast leaves true form at 10")
	_check(is_instance_valid(wounded) and is_instance_valid(rear) and not wounded.is_death and not rear.is_death,"native blast protected neighbors")
	# 原生巨人进入第四行目标格附近，索敌及真实锤击由自己的动画完成。
	var giant := _preview_zombie(4,7,CharacterRegistry.ZombieType.Z024Gargantuar,90000,-42.0) as Zombie024Gargantuar
	giant.is_throw_once=true
	giant.move_component.update_move_factor(false,MoveComponent.E_MoveFactor.IsDisable)
	print("PREVIEW_GIANT frame=",Engine.get_process_frames())
	var sacrificed: bool=await _until(func(): return is_instance_valid(saved) and saved.hp_component.is_damage_immune(),300)
	_check(sacrificed,"native gargantuar triggers sacrifice")
	print("PREVIEW_SACRIFICE frame=",Engine.get_process_frames()," result=",sacrificed)
	await _frames(220)
	_check(is_instance_valid(saved) and not saved.is_death,"sacrifice recipient survives during immunity")
	print("PREVIEW_END frame=",Engine.get_process_frames())

## 通过真实生成管理器设置可重复的实战阵容；仍使用原生动画与攻击组件。
func _preview_zombie(row: int,col: int,kind: int,hp: int,offset: float) -> Zombie000Base:
	var cell: PlantCell=_at(row,col)
	var manager: ZombieManager=_game.zombie_manager
	var zombie: Zombie000Base=manager.create_norm_zombie(kind,manager.all_zombie_rows[row],{
		Zombie000Base.E_ZInitAttr.Lane:row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false,
	},cell.get_spawn_global_position()+Vector2(offset,0))
	zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
	zombie.hp_component.set_spawn_max_health(hp)
	zombie.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	return zombie
