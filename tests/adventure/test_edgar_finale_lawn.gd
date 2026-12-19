## 草坪纵向切片验收：独立档案、实际战场与原生状态机；仅在两个检查点施加测试伤害。
extends Node

const Route = preload("res://scripts/adventure/finale/finale_route.gd")
const P = CharacterRegistry.PlantType
var _tree: SceneTree
var _game: MainGameManager
var _policy: EdgarFinalePolicy
var _doctor: ZB001Doctor
var _states: Dictionary = {}
var _supports: Dictionary = {}
var _max_population: int = 0
var _natural_damage: int = 0
var _previous_hp: int = 400000
var _half_forced := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tree = get_tree()
	_run.call_deferred()

func _run() -> void:
	if not OS.get_user_data_dir().to_lower().contains("finale-lawn"):
		_fail("isolated finale-lawn profile required")
		return
	Global.save_service.stop_autosave()
	seed(12052026)
	# Re-enter the genuine route through the same policy/phase contract as summit transfer.
	var initial: ResourceLevelData = EdgarFinalePolicy.begin()
	_policy = initial.battle_policy as EdgarFinalePolicy
	_policy._index = 1
	var route: Dictionary = Route.build(1,_policy._deck,_policy._capacity,1800)
	var level: ResourceLevelData = route.level
	level.battle_policy = _policy
	_policy._context.phase = route.phase
	Global.game_para = level
	_tree.current_scene = null
	if _tree.change_scene_to_file(route.scene)!=OK:
		_fail("lawn route could not open")
		return
	var deadline: int = Time.get_ticks_msec()+45000
	while Time.get_ticks_msec()<deadline:
		await _tree.process_frame
		_game = Global.main_game
		if not is_instance_valid(_game) or not _game.is_inside_tree():
			continue
		var conversation: Node = _game.get_node_or_null("FinaleLawnCombat/FinaleLawnArrival/FinaleDialogue/NativeConversation") # 推进两句落地对白后才会进入现有草坪验收。
		if is_instance_valid(conversation) and not conversation.closing:
			conversation.request_advance()
		if is_instance_valid(_policy._lawn) and _policy._lawn._active and _policy._gate.has_doctor():
			_doctor = _policy._gate.doctor()
			break
	if not is_instance_valid(_doctor):
		_fail("lawn never opened")
		return
	var old_id: int = _game.get_instance_id()
	_build_formation()
	print("FINALE_LAWN_FIXTURE_START frame=",Engine.get_process_frames())
	deadline = Time.get_ticks_msec()+90000
	while Time.get_ticks_msec()<deadline:
		await _tree.process_frame
		if not is_instance_valid(_game) or _game.get_instance_id()!=old_id or _policy._index!=1:
			break
		var lawn: Node = _policy._lawn
		if not is_instance_valid(lawn) or _policy._switching:
			continue
		_sample()
		if lawn._elapsed>=22.0 and not _half_forced:
			_half_forced=true
			_damage_to(379900)
			print("FINALE_LAWN_TEST_MID frame=",Engine.get_process_frames()," hp=",_doctor.hp_component.curr_hp)
		if lawn._elapsed>=42.0:
			print("FINALE_LAWN_COMBAT_REPORT natural_damage=",_natural_damage,
				" batches=",lawn.batches_started," authored_spawns=",lawn.spawned_count,
				" max_population=",_max_population," states=",_states.keys()," support=",_supports)
			if lawn.batches_started<3 or lawn.spawned_count<15 or _max_population>32 \
					or _supports.size()!=4 or not _states.has(&"HeadSkill") or not _states.has(&"Spawn"):
				_fail("lawn combat checks did not pass")
				return
			_damage_to(360000)
			print("FINALE_LAWN_TEST_EXIT frame=",Engine.get_process_frames())
			break
	if _policy._index!=1:
		_fail("lawn advanced before sample completed")
		return
	deadline = Time.get_ticks_msec()+45000
	while Time.get_ticks_msec()<deadline:
		await _tree.process_frame
		var game: MainGameManager = Global.main_game
		if not is_instance_valid(game) or not game.is_inside_tree() or game.get_instance_id()==old_id:
			continue
		if _policy._index==2 and not _tree.paused and game.card_manager.curr_temp_cards.size()>=2:
			var doctor: ZB001Doctor = _policy._gate.doctor()
			if not is_instance_valid(doctor) or doctor.hp_component.curr_hp!=360000:
				_fail("camp carried HP not 360000")
				return
			print("FINALE_LAWN_CAMP_LANDED frame=",Engine.get_process_frames()," hp=",doctor.hp_component.curr_hp,
				" support=",game.card_manager.curr_temp_cards.size())
			await _tree.create_timer(4.5,false).timeout
			print("FINALE_LAWN_TEST_DONE")
			_tree.quit(0)
			return
	_fail("camp handoff timed out")

func _sample() -> void:
	var health: int = _doctor.hp_component.curr_hp
	_natural_damage += maxi(0,_previous_hp-health)
	_previous_hp=health
	_max_population=maxi(_max_population,_game.zombie_manager.curr_zombie_num)
	var state: CharacterState = _doctor.state_machine.current_state
	if state!=null:
		_states[state.name]=true
	for card: Card in _game.card_manager.curr_temp_cards:
		if is_instance_valid(card):
			_supports[card.card_reference.content_id]=card.sun_cost
			if card.sun_cost!=0:
				_fail("temporary support card costs sun")

func _damage_to(target:int) -> void:
	if _doctor.hp_component.curr_hp>target:
		_doctor.hp_component.apply_unblocked_loss(_doctor.hp_component.curr_hp-target,
			BulletRegistry.AttackMode.Norm,false,false,false)
	_previous_hp=_doctor.hp_component.curr_hp

## An actual two-promotion repeater fixture, built from current promotion catalog.
func _profile(species:CharacterRegistry.PlantType,stars:int,promotions:int) -> PlantSpawnProfile:
	var card:=PlantCardInstance.new()
	card.uid=AdventureBattleAdapter.TEMPORARY_SOURCE_UID
	card.plant_type=species
	card.stars=stars
	var ids:Array=AdventurePromotionCatalog.BOOKS.keys()
	ids.sort()
	for rank:int in range(1,promotions+1):
		for id:String in ids:
			var book:Dictionary=AdventurePromotionCatalog.BOOKS[id]
			if int(book.get("plant_type",0))==int(species) and int(book.get("tier",0))==rank \
					and AdventurePromotionCatalog.is_compatible(card,book):
				card.set_promotion(rank,id)
				break
	return AdventureBattleAdapter.profile_for(card.to_dict())

func _build_formation() -> void:
	var pea:PlantSpawnProfile=_profile(P.P008PeaShooterDouble,7,2)
	var sun:PlantSpawnProfile=_profile(P.P002SunFlower,3,0)
	var wall:PlantSpawnProfile=_profile(P.P004WallNut,5,0)
	var torch:PlantSpawnProfile=_profile(P.P023TorchWood,3,0)
	for row:int in range(5):
		_place(row,0,P.P002SunFlower,sun)
		_place(row,1,P.P008PeaShooterDouble,pea)
		_place(row,2,P.P008PeaShooterDouble,pea)
		_place(row,3,P.P023TorchWood,torch)
		_place(row,5,P.P004WallNut,wall)

func _place(row:int,col:int,species:CharacterRegistry.PlantType,profile:PlantSpawnProfile) -> void:
	var cell:PlantCell=_game.board.cell_at(Vector2i(row,col))
	if cell!=null:
		cell.create_plant(species,false,false,false,false,profile,PlantCell.PlacementOrigin.LevelSetup)

func _fail(message:String) -> void:
	push_error("FINALE_LAWN_TEST_FAILED: "+message)
	_tree.quit(1)
