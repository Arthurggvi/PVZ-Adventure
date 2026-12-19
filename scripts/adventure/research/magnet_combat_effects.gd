## 引力、转化和弹弓共享正式棋盘、伤害和护甲入口。
extends RefCounted

## 真正结算后才显示对应回执。
const FieldVisual=preload("res://scripts/adventure/research/magnet_field_visual.gd")

## 每件成功吸取独立触发同格伤害与抛飞；重抛由现有韧性/位移合成。
static func gravity(shot:RepeaterShotContext,cells:Array[PlantCell],rule:Dictionary)->void:
	for cell:PlantCell in cells:
		if not shot.is_active() or not CharacterSkillTargetQuery.is_live_grid_cell(shot.board,cell):
			continue
		var lane:int=cell.combat_lane
		var rows:Array=shot.game.zombie_manager.all_zombies_2d
		if lane<0 or lane>=rows.size():
			continue
		var seen:Dictionary[int,bool]={}
		for zombie:Variant in rows[lane].duplicate():
			if not shot.is_active():
				return
			if not eligible(zombie) or CharacterSkillTargetQuery.grid_target_cell(shot.board,zombie)!=cell:
				continue
			var identity:int=zombie.get_instance_id()
			if seen.has(identity):
				continue
			seen[identity]=true
			var pitch:Vector2=shot.pitch_at(zombie.global_position,lane)
			zombie.move_component.apply_forced_displacement(Vector2(pitch.x*float(rule.distance),0),0.38,pitch.y*0.43)
			hit(shot,zombie,int(rule.damage),true)
		if not seen.is_empty() and DisplayServer.get_name()!="headless":
			LargeFusionDust.emit_ground(shot.game,cell.get_spawn_global_position(),0.65,LargeFusionDust.Kind.IMPACT)
			FieldVisual.burst(shot,&"gravity",cell.get_spawn_global_position()+Vector2(0,-14),Vector2.RIGHT,lane)

## 前方普通植物优先；没有普通层时使用实际活体层，不重复发放同一批耐久。
static func grant_front(shot:RepeaterShotContext,plant:Plant000Base,amount:int)->void:
	var cell:PlantCell=shot.board.right_of(plant.plant_cell)
	if not CharacterSkillTargetQuery.is_live_grid_cell(shot.board,cell):
		return
	var plants:Array[Plant000Base]=cell.living_plants()
	var normal:Plant000Base=cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm)
	if is_instance_valid(normal) and plants.has(normal):
		plants.erase(normal)
		plants.push_front(normal)
	for target:Plant000Base in plants:
		if target.is_hypno:
			continue
		var hp:=target.hp_component as HpComponentPlant
		if hp!=null:
			var added:int=hp.grant_bonus_armor(amount) # 只有实际授予成功才展示鳞片收束。
			if added>0:
				FieldVisual.burst(shot,&"armor",target.global_position,Vector2.UP,target.lane)
			return

static func eligible(target:Variant)->bool:
	return is_instance_valid(target) and CombatExplosion.can_hit_plant_blast(target,-1,-1,63) and (not target is Zombie000Base or not target.retiring_from_battle)

## 同行及相邻两行选最近真实可受击目标。
static func throw_target(shot:RepeaterShotContext,source:Plant000Base)->Character000Base:
	var best:Character000Base
	var best_score:float=INF
	var rows:Array=shot.game.zombie_manager.all_zombies_2d
	for lane:int in range(maxi(0,source.lane-1),mini(rows.size(),source.lane+2)):
		for zombie:Variant in rows[lane]:
			if not eligible(zombie):
				continue
			var score:float=source.global_position.distance_squared_to(zombie.global_position)
			if score<best_score:
				best=zombie
				best_score=score
	for boss:ZB000Base in shot.game.zombie_manager.get_living_bosses():
		if not eligible(boss):
			continue
		var cell:PlantCell=CharacterSkillTargetQuery.grid_target_cell(shot.board,boss)
		if cell==null or absi(cell.combat_lane-source.lane)>1:
			continue
		var score:float=source.global_position.distance_squared_to(boss.global_position)
		if score<best_score:
			best=boss
			best_score=score
	return best

## 固定伤害输入，保留现有防具及减伤结算，不重复乘卡牌伤害倍率。
static func hit(shot:RepeaterShotContext,target:Character000Base,damage:int,area:bool)->void:
	if damage<=0 or not shot.is_active() or not eligible(target):
		return
	var scope:=CombatHitScope.new()
	scope.attacker_id=shot.source_id
	if area:
		scope.hit_tags=CombatHitScope.HitTag.AREA
	var point:Vector2=target.hurt_box_component.global_position # 死亡前冻结实际碰撞位置。
	var lane:int=target.lane
	var receipt:Dictionary={}
	target.be_attacked_bullet(damage,BulletRegistry.AttackMode.Norm,false,false,0,-1,receipt,scope)
	if not area and int(receipt.get("actual_loss",0))>0:
		FieldVisual.burst(shot,&"impact",point,Vector2.RIGHT,maxi(0,lane))
	var casualty:=receipt.get("casualty") as Character000Base
	if is_instance_valid(casualty) and casualty.is_death:
		shot.on_kill(casualty)
