## 原版大蒜基础属性、逐物种真实啃食、厌恶时间及冻结中断回归。
extends "res://tests/adventure/test_garlic_base.gd"

const Z=CharacterRegistry.ZombieType
const F=Character000Base.E_Influence_Speed_Factor
const Rules=preload("res://scripts/character/zombie/garlic_classic_chew.gd")
const FacePath="res://assets/reanim/Zombie_head_grossout.png"

func _run()->void:
	if not _check(OS.get_user_data_dir().contains("garlic-original-audit"),"isolated save"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	seed(371026)
	_profile_table()
	if await _open_board():
		for entry:Array in [[Z.Z001Norm,20,2],[Z.Z002Flag,20,2],[Z.Z003Cone,20,2],[Z.Z005Bucket,20,2],[Z.Z007ScreenDoor,20,2],[Z.Z006Paper,32,2],[Z.Z008Football,16,2],[Z.Z016Jackbox,44,2],[Z.Z022Ladder,32,2],[Z.Z025Imp,48,2],[Z.Z1001BobsledSingle,40,2],[Z.Z001Norm,20,0],[Z.Z001Norm,20,4]]:
			await _trial(int(entry[0]),int(entry[1]),int(entry[2]))
		await _last_bite()
		await _pumpkin()
		await _freeze_interrupt()
		await _chilled()
	print("GARLIC_CLASSIC_RESULT=", "PASS" if _failures==0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

## 同一原版动画计数公式逐一核对全部有啃食能力物种。
func _profile_table()->void:
	var expected:Dictionary={1:20,2:20,3:20,4:56,5:20,6:32,7:20,8:16,9:16,10:16,11:20,12:72,14:40,15:20,16:44,17:20,18:28,19:20,20:24,22:32,25:48,1001:40}
	for kind:int in expected:
		var profile:Array=Rules.PROFILES[kind] # 原版实际帧数、帧率、首闭颌和出水时间。
		var time:int=1+ceili(float(profile[0])/float(profile[1])*float(profile[2])*100.0)+int(profile[3])
		_check(ceili(float(time)/4.0)*4==expected[kind],"source timing profile "+str(kind))

func _native(row:int,col:int)->Plant037Garlic:
	_card.battle_card_data={}
	_card.plant_spawn_profile=null
	_card.set_card_cool_end()
	_card.judge_card_ready()
	var sun:int=_game.card_manager.card_slot_battle.sun_value
	_game.hand_manager._click_card(_card)
	var placed:bool=_game.hand_manager.hm_character.click_cell(_at(row,col))
	_game.hand_manager._cancel_selection()
	_check(placed,"native card")
	var plant:=_at(row,col).plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant037Garlic
	_check(plant.hp_component.max_hp==400 and sun-_game.card_manager.card_slot_battle.sun_value==50 and is_equal_approx(_card._cool_timer,7.5),"base stats")
	return plant

func _approach(row:int,col:int,kind:int)->Zombie000Base:
	var z:=_enemy(row,col+1,kind)
	z.global_position.x-=42.0
	z.attack_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
	z.move_component.update_move_factor(false,MoveComponent.E_MoveFactor.IsDisable)
	return z

func _trial(kind:int,expected:int,row:int)->void:
	var plant:=_native(row,3)
	var z:=_approach(row,3,kind)
	var reaction:int=-1
	var change:int=-1
	var end:int=-1
	var damage:int=-1
	var face_seen:bool=false
	for i:int in range(420):
		await get_tree().physics_frame
		if not is_instance_valid(plant) or not is_instance_valid(z):
			break
		if reaction<0 and z.has_garlic_reaction():
			reaction=i
			damage=400-plant.hp_component.curr_hp
		if z.has_garlic_reaction() and z._garlic_reaction._gross!=null:
			face_seen=true
		if change<0 and z.lane!=row:
			change=i
		if change>=0 and not z.has_garlic_reaction() and not z.move_component._forced_motions.has(MoveComponent.E_ForcedMotion.LaneShift):
			end=i
			break
	var delay:int=102 if kind in Rules.FACE_TYPES else 13
	_check(reaction>=0 and change>=0 and end>=0,"native redirection "+str(kind))
	_check(damage==expected,"bite loss "+str(kind))
	_check(abs(change-reaction-delay)<=1,"reaction delay "+str(kind))
	_check(plant.hp_component.curr_hp==400-expected,"no damage during yuck "+str(kind))
	_check(abs(z.lane-row)==1 and (row!=0 or z.lane==1) and (row!=4 or z.lane==3),"adjacent lane")
	if kind in Rules.FACE_TYPES:
		_check(face_seen,"original face texture "+str(kind))
	print("CLASSIC kind=",kind," damage=",damage," reaction_frames=",change-reaction," end=",end-reaction," face=",face_seen)
	await _clear()

func _last_bite()->void:
	var plant:=_native(2,3)
	plant.hp_component.curr_hp=20
	var z:=_approach(2,3,Z.Z001Norm)
	var ref:WeakRef=weakref(plant)
	await _frames(260)
	_check((ref.get_ref()==null or ref.get_ref().is_death) and z.lane==2 and not z.has_garlic_reaction(),"last bite no redirection")
	await _clear()

func _pumpkin()->void:
	var plant:=_native(2,3)
	var shell:Plant000Base=_at(2,3).create_plant(CharacterRegistry.PlantType.P031Pumpkin,false,false)
	var z:=_approach(2,3,Z.Z001Norm)
	await _frames(190)
	_check(plant.hp_component.curr_hp==400 and z.lane==2 and shell.hp_component.curr_hp<shell.hp_component.max_hp,"pumpkin prevents garlic")
	await _clear()

func _freeze_interrupt()->void:
	var plant:=_native(2,3)
	var z:=_approach(2,3,Z.Z001Norm)
	_check(await _until(func():return z.has_garlic_reaction(),180),"yuck started")
	z.apply_ice_freeze_control(2.0,0.0)
	await _frames(100)
	_check(z.lane==2 and z.is_cold_frozen() and z.has_garlic_reaction(),"freeze pauses reaction")
	_check(await _until(func():return z.lane!=2,180),"resumed after thaw")
	await _frames(10)
	var point:Vector2=z.global_position
	z.apply_ice_freeze_control(1.0,0.0)
	await _frames(30)
	_check(z.global_position.distance_to(point)<1.0,"freeze pauses actual lane displacement")
	_check(await _until(func():return not z.has_garlic_reaction(),180),"reaction completes after thaw")
	await _clear()

func _chilled()->void:
	var plant:=_native(2,3)
	var z:=_approach(2,3,Z.Z001Norm)
	z.be_ice_decelerate(10.0)
	_check(await _until(func():return z.has_garlic_reaction(),180),"chilled bite")
	_check(plant.hp_component.curr_hp==380,"chilled normal same total bite loss")
	await _clear()
