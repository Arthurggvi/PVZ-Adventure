## 正式战场的潜水员验证：真实角色装配、敌人、友方受击灯条与原生明灯落物。
extends Node

## 独立测试目录标识。
const MARKER := "diver-review-user"
## 录制的技能等级。
var _rank: int = 1
## 当前正式战场及原生运行时。
var _battle: MainGameManager
var _runtime: CharacterSkillRuntime
## 本次观察的普通僵尸。
var _actors: Array[Zombie000Base] = []
## 已真实提交的主动槽。
var _commits: Array[int] = []

## 换场后保留观察入口及限时失败门禁。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(90.0,true,false,true).timeout.connect(func(): push_error("DIVER TIMEOUT"); get_tree().quit(1))
	_run.call_deferred()

## 创建隔离档案，使用正式选卡与技能运行时。
func _run() -> void:
	assert(OS.get_user_data_dir().contains(MARKER))
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--rank="):
			_rank = clampi(int(argument.trim_prefix("--rank=")),1,7)
	Global.save_service.stop_autosave()
	var username: String = "diver-preview-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var equipment := PlayerEquipmentService.new(state.equipment)
	var uid: String = equipment.grant(&"glass_sea_diver_bubble")
	assert(not uid.is_empty() and equipment.equip(uid))
	for spec: Dictionary in CharacterSkillRoster.skills_for(&"glass_sea_diver_bubble"):
		while state.character_skills.rank_for(spec) < _rank:
			assert(state.character_skills.advance(spec) > 0)
		var info: Dictionary = CharacterSkillCatalog.presentation(spec,_rank,CharacterSkillCatalog.original_for(&"glass_sea_diver_bubble"))
		assert(not info.is_empty())
		print("DIVER RANK ",_rank," ",info)
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot.uid))
	assert(Global.adventure_inventory.set_deck(selected))
	assert(AdventureSession.enter_stage(1),AdventureSession.error_message)
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	_battle = Global.main_game
	while _battle.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not _battle.card_manager.is_norm_appeared:
		await get_tree().process_frame
	var chooser: CardSlotNorm = _battle.card_manager.card_slot_norm
	for card_uid: String in state.selected_card_uids:
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(card_uid)
		assert(candidate != null)
		candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while _battle.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	await _wait(1.3)
	_battle.zombie_manager.zombie_wave_manager.suspend_advancement(&"diver_review")
	_runtime = _battle.character_skill_runtime
	for slot: int in range(3):
		var definition: CharacterSkillDefinition = _runtime.definition(slot)
		assert(definition != null and definition.rank == _rank)
		assert(is_equal_approx(definition.cooldown_seconds,CharacterSkillRoster.rank_value(110.0,80.0,_rank)))
		_runtime._actives[slot].remaining = 0.0 # 仅录制跳过初始冷却，施放仍走原生入口。
		_runtime.state_changed.emit(slot)
	_runtime.cast_committed.connect(func(slot: int, _definition: CharacterSkillDefinition): _commits.append(slot))
	Global.config_service.display_zombie_HP_label = true
	await _spawn_actors([4,6,7])
	_check_cold()
	print("DIVER CAPTURE START frame=",Engine.get_process_frames())
	print("DIVER CAST slot=0 frame=",Engine.get_process_frames())
	assert(_runtime.try_activate(0))
	await _wait(5.0)
	await _spawn_actors([6,7,8])
	print("DIVER CAST slot=1 frame=",Engine.get_process_frames())
	assert(_runtime.try_activate(1))
	await _wait(3.0)
	var rods: Array[GlassSeaDiverFriendlyRod] = []
	for node: Node in get_tree().get_nodes_in_group(FriendlyBattleBarrier.GROUP):
		if node is GlassSeaDiverFriendlyRod:
			rods.append(node)
	assert(rods.size() == roundi(CharacterSkillRoster.rank_value(2.0,7.0,_rank)))
	for rod: GlassSeaDiverFriendlyRod in rods:
		assert(rod.rod is MingLanternRod and rod.rod.is_show and rod.rod.is_planted)
		assert(rod.cell.row_col.y >= _battle.board.extent.y-3)
		assert(rod.hp_component.max_hp == roundi(CharacterSkillRoster.rank_value(3000.0,6000.0,_rank)))
		assert(rod.is_intercepting() and not rod.is_in_group(EnemyStructureBase.GROUP))
	var first: GlassSeaDiverFriendlyRod = rods[0]
	var attacker: Zombie000Base = _battle.zombie_manager.create_skill_zombie(CharacterRegistry.ZombieType.Z005Bucket,first.lane,first.global_position.x+22.0,&"elite")
	assert(is_instance_valid(attacker))
	_actors.append(attacker)
	await _wait(0.45)
	assert(first.can_intercept(attacker))
	var before_hp: int = first.hp_component.curr_hp
	first.be_zombie_eat(100,attacker)
	assert(first.hp_component.curr_hp < before_hp)
	var before: int = _actor_hp()
	first.be_zombie_eat(first.hp_component.curr_hp+100,attacker)
	await _wait(0.4)
	assert(not is_instance_valid(first) and _actor_hp() < before, "Bite death must explode")
	print("DIVER PASS rods count=",rods.size()," bite death damage=",before-_actor_hp())
	await _wait(11.0)
	assert(get_tree().get_nodes_in_group(FriendlyBattleBarrier.GROUP).is_empty(),"Remaining rods did not expire")
	print("DIVER PASS fuse cleanup")
	await _spawn_actors([4,5,6,7])
	before = _actor_hp()
	print("DIVER CAST slot=2 frame=",Engine.get_process_frames())
	assert(_runtime.try_activate(2))
	await _wait(4.5)
	assert(_actor_hp() < before)
	assert(_commits == [0,1,2])
	print("DIVER PASS anchor damage=",before-_actor_hp())
	print("DIVER CAPTURE END frame=",Engine.get_process_frames())
	_check_boss()
	print("DIVER CAPTURE PASS rank=",_rank)
	get_tree().quit(0)

## [param cols] 指定正式棋盘上的敌人列；保持真实血池和受击框。
func _spawn_actors(cols: Array) -> void:
	for actor: Zombie000Base in _actors:
		if is_instance_valid(actor) and not actor.is_death:
			actor.queue_free()
	_actors.clear()
	await get_tree().process_frame
	for row: int in range(_battle.board.extent.x):
		for col: int in cols:
			var cell: PlantCell = _battle.board.cell_at(Vector2i(row,col))
			if cell == null:
				continue
			var actor: Zombie000Base = _battle.zombie_manager.create_skill_zombie(CharacterRegistry.ZombieType.Z005Bucket,row,cell.get_spawn_global_position().x,&"elite")
			assert(is_instance_valid(actor))
			actor.move_component.set_move_rate_source(get_instance_id(),0.0)
			_actors.append(actor)
	await _wait(0.45)

## 验证寒冰弹真实直击和普通弹不受加成。
func _check_cold() -> void:
	var target: Zombie000Base = _actors[0]
	var scale: float = CharacterSkillRoster.rank_value(1.05,1.5,_rank)
	for kind: BulletRegistry.BulletType in [BulletRegistry.BulletType.Bullet002PeaSnow,BulletRegistry.BulletType.Bullet001Pea]:
		var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(kind)
		var bullet: Bullet000NormBase = scene.instantiate()
		bullet.init_bullet({Bullet000NormBase.E_InitParasAttr.BulletLane:target.lane,Bullet000NormBase.E_InitParasAttr.Position:_battle.bullets.to_local(target.global_position)})
		_battle.bullets.add_child(bullet)
		var raw: int = bullet.attack_value
		bullet.attack_once(target)
		assert(bullet.last_impact_damage == roundi(raw*(scale if kind == BulletRegistry.BulletType.Bullet002PeaSnow else 1.0)))
	print("DIVER PASS cold projectile multiplier=",scale)

## 通过真实Boss原生生命结算验证海灵倍率。
func _check_boss() -> void:
	var boss: ZB000Base = _battle.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB002BlackGeneral)
	assert(is_instance_valid(boss))
	var expected: float = CharacterSkillRoster.rank_value(0.05,0.50,_rank)
	assert(is_equal_approx(CharacterSkillRuntime.boss_vulnerability_for(boss),expected))
	print("DIVER PASS boss multiplier=",expected)

## 本场观察的真实存活血池。
func _actor_hp() -> int:
	var total: int = 0
	for actor: Zombie000Base in _actors:
		if is_instance_valid(actor) and not actor.is_death:
			total += int(actor.hp_component.get_all_hp())
	return total

## [param seconds] 为游戏秒。
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout
