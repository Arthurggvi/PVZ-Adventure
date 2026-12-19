## 正式战场的伊芙星图绘制专项录像：通过原始视口输入连续斩切真实受击框。
extends Node

## 独立测试目录标识。
const MARKER := "eve-review-user"
## 录制的技能等级。
var _rank: int = 1
## 当前正式战场及原生运行时。
var _battle: MainGameManager
var _runtime: CharacterSkillRuntime
## 本次观察的普通僵尸。
var _actors: Array[Zombie000Base] = []
## 已真实提交的主动槽。
var _commits: Array[int] = []
## 实际切割与落星事件计数。
var _cuts: int = 0
var _last_targets: PackedInt64Array = []
var _last_total: int = 0
var _loss: int = 0
var _contacts: int = 0
var _probe: Node2D
var _hud: Label
var _window: Node
var _pointer: Vector2
var _held: bool = false

## 换场后保留观察入口及限时失败门禁。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(90.0,true,false,true).timeout.connect(func(): push_error("EVE TIMEOUT"); get_tree().quit(1))
	_run.call_deferred()

## 创建隔离档案，使用正式选卡与技能运行时。
func _run() -> void:
	assert(OS.get_user_data_dir().contains(MARKER))
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--rank="):
			_rank = clampi(int(argument.trim_prefix("--rank=")),1,7)
	Global.save_service.stop_autosave()
	var username: String = "eve-preview-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var equipment := PlayerEquipmentService.new(state.equipment)
	var uid: String = equipment.grant(&"snow_train_conductor_eve")
	assert(not uid.is_empty() and equipment.equip(uid))
	for spec: Dictionary in CharacterSkillRoster.skills_for(&"snow_train_conductor_eve"):
		while state.character_skills.rank_for(spec) < _rank:
			assert(state.character_skills.advance(spec) > 0)
		var info: Dictionary = CharacterSkillCatalog.presentation(spec,_rank,CharacterSkillCatalog.original_for(&"snow_train_conductor_eve"))
		assert(not info.is_empty())
		print("EVE RANK ",_rank," ",info)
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
	_battle.zombie_manager.zombie_wave_manager.suspend_advancement(&"eve_review")
	_runtime = _battle.character_skill_runtime
	_runtime._periodic.clear() # 仅隔离录制：停双子星，排除独立伤害。
	_runtime._eve_charm_chance = 0.0 # 仅隔离录制：关闭魅惑，确保高血量测试目标继续承伤。
	_runtime.eve_slice_committed.connect(_on_cut)
	Global.config_service.display_zombie_HP_label = true
	for col: int in [3,4,5,6]:
		var cell: PlantCell = _battle.board.cell_at(Vector2i(2,col))
		var actor: Zombie000Base = _battle.zombie_manager.create_skill_zombie(CharacterRegistry.ZombieType.Z005Bucket,2,cell.get_spawn_global_position().x,&"tier5")
		assert(is_instance_valid(actor))
		actor.move_component.set_move_rate_source(get_instance_id(),0.0)
		_actors.append(actor)
	await _wait(0.4)
	_last_total = _total_hp()
	var left: Vector2 = _screen_point(_actors[0])-Vector2(80.0,0.0)
	var right: Vector2 = _screen_point(_actors[-1])+Vector2(80.0,0.0)
	_setup_probe()
	print("SLICE CAPTURE START frame=",Engine.get_process_frames()," rank=",_rank," target hp=",_last_total," endpoints=",left,",",right)
	assert(_runtime.try_activate(2))
	await _wait(1.5)
	_window = _runtime._eve_slice
	assert(is_instance_valid(_window) and _window._ready_to_cut)
	var duration: float = CharacterSkillRoster.rank_value(3.0,6.0,_rank)
	var damage: int = roundi(CharacterSkillRoster.rank_value(100.0,200.0,_rank))
	var hp: HpComponentZombie = _actors[0].hp_component as HpComponentZombie
	var per_hit: int = hp.armor1_reduction.reduce_gear(hp.resolve_damage(damage))
	print("SLICE EXPECTED BASE=",damage," after armor=",per_hit)
	await _wait(1.0)
	assert(not _window._timing and is_equal_approx(_window._remaining,duration))
	_move(left,false)
	_button(left,true)
	await _wait(0.25)
	assert(not _window._timing and is_equal_approx(_window._remaining,duration))
	_move(right,true)
	assert(_cuts==1 and _window._timing and is_equal_approx(_window._remaining,duration))
	assert(_last_targets.size()==4,"First swipe did not hit all four genuine targets")
	# Four frames at 30 FPS is 0.133s; alternate full strokes inside the real cooldown gate.
	var endpoint: Vector2 = right
	for i: int in range(1,roundi(duration*6)):
		if not is_instance_valid(_window) or _window._ended:
			break
		await _wait(0.145)
		if not is_instance_valid(_window) or _window._ended:
			break
		endpoint = left if endpoint==right else right
		_move(endpoint,true)
		if _contacts>=roundi(duration*20):
			break
	_button(endpoint,false)
	await _wait(0.3)
	assert(_contacts==roundi(duration*20),"Total hit budget not exhausted")
	assert(_cuts==roundi(duration*20)/4,"Unexpected number of strokes")
	assert(_loss==_contacts*per_hit,"Actual HP loss does not match native armor mitigation")
	assert(not _runtime.has_eve_slice(),"Window remained after cap")
	_hud.text = "录制统计：%d刀  /  %d次命中  /  实际扣血 %d  ·  收益上限已耗尽" % [_cuts,_contacts,_loss]
	print("SLICE CAPTURE PASS rank=",_rank," cuts=",_cuts," contacts=",_contacts," actual_loss=",_loss," expected=",_contacts*per_hit)
	await _wait(1.35)
	print("SLICE CAPTURE END frame=",Engine.get_process_frames())
	get_tree().quit(0)

## 仅录制辅助，统计来自真实技能信号与实际血池差，不改变战斗输入或表现。
func _setup_probe() -> void:
	var layer:=CanvasLayer.new()
	layer.layer=30
	_battle.add_child(layer)
	_probe=Node2D.new()
	layer.add_child(_probe)
	_probe.draw.connect(_draw_pointer)
	_hud=Label.new()
	_hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_hud.add_theme_font_size_override("font_size",17)
	_hud.add_theme_color_override("font_color",Color.WHITE)
	_hud.add_theme_color_override("font_shadow_color",Color.BLACK)
	_hud.add_theme_constant_override("shadow_offset_x",2)
	_hud.add_theme_constant_override("shadow_offset_y",2)
	_hud.position=Vector2(20,520)
	_hud.text="录制辅助：Lv.%d  ·  0刀  /  0次命中  /  实际扣血 0" % _rank
	layer.add_child(_hud)

func _draw_pointer() -> void:
	if _pointer==Vector2.ZERO:
		return
	_probe.draw_circle(_pointer,8.0,Color(1.0,0.82,0.25,0.45) if _held else Color(1,1,1,0.32))
	_probe.draw_arc(_pointer,10.0,0.0,TAU,24,Color.WHITE,2.0,true)

func _on_cut(_path: PackedVector2Array,targets: PackedInt64Array,_remaining: int) -> void:
	_cuts+=1
	_last_targets=targets
	_contacts+=targets.size()
	var now: int = _total_hp()
	_loss+=_last_total-now
	_last_total=now
	_hud.text="录制辅助：Lv.%d  ·  %d刀  /  %d次命中  /  实际扣血 %d" % [_rank,_cuts,_contacts,_loss]
	print("SLICE CUT ",_cuts," hits=",targets.size()," total=",_contacts," loss=",_loss," remaining=",_window._remaining)

func _screen_point(actor: Zombie000Base) -> Vector2:
	var host: Node2D = _battle.bombs
	return host.get_global_transform_with_canvas()*host.to_local(ElectricPeaFlightQuery.target_position(actor))

func _total_hp() -> int:
	var total: int=0
	for actor: Zombie000Base in _actors:
		if is_instance_valid(actor) and not actor.is_death:
			total+=int(actor.hp_component.get_all_hp())
	return total

func _button(point: Vector2,pressed: bool) -> void:
	_pointer=point
	_held=pressed
	_probe.queue_redraw()
	var event:=InputEventMouseButton.new()
	event.position=point
	event.global_position=point
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=pressed
	get_viewport().push_input(event,true)

func _move(point: Vector2,pressed: bool) -> void:
	_pointer=point
	_probe.queue_redraw()
	var event:=InputEventMouseMotion.new()
	event.position=point
	event.global_position=point
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	get_viewport().push_input(event,true)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout
