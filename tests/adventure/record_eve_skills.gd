## 正式战场的伊芙验证：真实星弹、落星、手势及首刀计时。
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
var _crosses: int = 0
var _twins: int = 0
var _last_targets: PackedInt64Array = []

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
	for slot: int in range(3):
		var definition: CharacterSkillDefinition = _runtime.definition(slot)
		assert(definition != null and definition.rank == _rank)
		assert(is_equal_approx(definition.cooldown_seconds,CharacterSkillRoster.rank_value(120.0,90.0,_rank)))
	_runtime.cast_committed.connect(func(slot: int, _definition: CharacterSkillDefinition): _commits.append(slot))
	_runtime.eve_meteor_impact.connect(_on_meteor)
	_runtime.eve_slice_committed.connect(_on_cut)
	assert(is_equal_approx(_runtime.eve_charm_chance(),CharacterSkillRoster.rank_value(0.05,0.5,_rank)))
	_runtime._actives[0].remaining=0.0
	_runtime.state_changed.emit(0)
	Global.config_service.display_zombie_HP_label=false
	# 保留技能主动自身的魅惑，额外概率单独在真实受击验证。
	var charm_chance: float = _runtime.eve_charm_chance() # 留存该等级的真实被动概率。
	_runtime._eve_charm_chance=0.0
	await _spawn()
	print("EVE CAPTURE START frame=",Engine.get_process_frames())
	print("EVE CROSS CAST frame=", Engine.get_process_frames())
	assert(_runtime.try_activate(1))
	var meteor: Node = _find_cast("eve_meteor_cast.gd")
	assert(is_instance_valid(meteor) and meteor._shots.size()==roundi(CharacterSkillRoster.rank_value(4.0,7.0,_rank)))
	await _wait(3.4)
	assert(_crosses==roundi(CharacterSkillRoster.rank_value(4.0,7.0,_rank)))
	print("EVE PASS cross casts count=",_crosses)
	await _spawn()
	var focus: Zombie000Base = _actors[6]
	var host: Node2D = _battle.bombs
	var point: Vector2 = host.get_global_transform_with_canvas()*host.to_local(ElectricPeaFlightQuery.target_position(focus))
	var start: Vector2 = point-Vector2(46.0,0.0)
	var finish: Vector2 = point+Vector2(46.0,0.0)
	var duration: float = CharacterSkillRoster.rank_value(3.0,6.0,_rank)
	print("EVE CHART CAST frame=", Engine.get_process_frames())
	assert(_runtime.try_activate(2))
	await _wait(1.5)
	var window: Node = _runtime._eve_slice
	assert(is_instance_valid(window) and window._ready_to_cut)
	var edge: ColorRect = window._vignette # 观察真实战斗画布上的边缘提示。
	assert(edge.is_visible_in_tree() and edge.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(edge.size.is_equal_approx(get_viewport().get_visible_rect().size))
	var ready_power: float = edge._energy # 待命能量固定，不消费真实时长。
	print("EVE BORDER READY frame=", Engine.get_process_frames(), " power=", ready_power)
	# 等待超过整段时长，仍为满时长待命。
	await _wait(duration+0.3)
	assert(is_instance_valid(window) and not window._timing and is_equal_approx(window._remaining,duration))
	assert(is_equal_approx(edge._energy, ready_power) and ready_power > 0.0 and ready_power < 0.35)
	# 点按与轻微手抖不出刀；扫过空地可以看到刀光，但仍保持待命。
	_button(start,true)
	_button(start,false)
	_button(start,true)
	_move(start+Vector2(3.0,0.0),true)
	_button(start+Vector2(3.0,0.0),false)
	var empty_start: Vector2 = start - Vector2(210.0, 0.0) # 靠左的无敌人草坪。
	var empty_end: Vector2 = empty_start + Vector2(72.0, 0.0) # 足以触发真实挥动的空路径。
	_button(empty_start,true)
	_move(empty_end,true)
	_button(empty_end,false)
	assert(not window._timing and _cuts==0 and is_equal_approx(window._remaining,duration))
	# 已有卡牌选择仍可使用，切割不夺走原输入。
	var card: Card = _battle.card_manager.card_slot_battle.curr_cards[0] # 正式卡槽的第一张卡。
	_battle.card_manager.card_slot_battle.sun_value=2000
	card.set_card_cool_end()
	card.judge_sun_enough(2000)
	_battle.hand_manager._click_card(card)
	assert(_battle.hand_manager.has_active_board_action())
	_button(start,true)
	_move(finish,true)
	_button(finish,false)
	assert(not window._timing and _cuts==0)
	_battle.hand_manager.curr_hm_status=HandManager.E_HandManagerStatus.Null
	print("EVE FIRST SWIPE frame=", Engine.get_process_frames())
	# 首次移动紧接按下，中间没有一帧，既验证移除长按也验证快速扫过真实受击框。
	_move(start,false)
	var hover: Control = get_viewport().gui_get_hovered_control() # 失败时标明起点经过的真实控件。
	_button(start,true)
	var opened: bool = window._stroke_open # 不插入等待或改写输入状态。
	_move(finish,true)
	assert(_cuts==1 and window._timing and is_equal_approx(window._remaining,duration),
		"Immediate mouse swipe failed: opened=%s count=%d hover=%s" % [opened, _cuts, hover.get_path() if is_instance_valid(hover) else NodePath()])
	assert(_last_targets.has(focus.get_instance_id()))
	assert(window._cuts==roundi(duration*6)-1 and window._contacts_left==roundi(duration*20)-1)
	_move(start,true)
	assert(_cuts==1, "The same enemy was cut twice in one stroke")
	_button(start,false)
	print("EVE PASS immediate mouse swipe starts clock at full duration=",duration," hit IDs=",_last_targets)
	await _wait(0.32)
	assert(window._remaining<duration and window._remaining>duration-0.6)
	var peak: float = edge._energy # 首次真实划中后强光展开。
	assert(peak > 0.82 and peak > ready_power)
	print("EVE BORDER STRONG frame=", Engine.get_process_frames(), " power=", peak)
	# 加入第二指前未完成划动，取消本次候选；不接管原有双指手势。
	var emulate: bool = Input.emulate_mouse_from_touch # 另一路验证原始触碰，无需模拟鼠标。
	Input.emulate_mouse_from_touch = false
	_touch(4,start,true)
	_touch(9,finish,true)
	_drag(4,finish)
	_touch(4,finish,false)
	_touch(9,finish,false)
	assert(_cuts==1)
	# 原始触碰按下后立即移动，也必须命中且与鼠标共用预算。
	_touch(4,finish,true)
	_drag(4,start)
	assert(_cuts==2, "Immediate screen drag did not commit through the pointer router")
	assert(window._cuts==roundi(duration*6)-2 and _last_targets.has(focus.get_instance_id()))
	_touch(4,start,false)
	Input.emulate_mouse_from_touch = emulate
	await _wait(0.32)
	# 正式手机路由还可能同步收到模拟鼠标；整次手势只有一笔命中。
	Input.emulate_mouse_from_touch = true
	_touch(0,start,true)
	_button(start,true,InputEvent.DEVICE_ID_EMULATION)
	_drag(0,finish)
	_move(finish,true,InputEvent.DEVICE_ID_EMULATION)
	_touch(0,finish,false)
	_button(finish,false,InputEvent.DEVICE_ID_EMULATION)
	assert(_cuts==3, "Touch and emulated mouse did not share one stroke")
	Input.emulate_mouse_from_touch = emulate
	# 一笔扫过同一行的几个真目标，共享一刀名额与承伤去重。
	await _wait(0.25)
	var right_actor: Zombie000Base = _actors[8] # 与首刀敌人在同一行。
	var far_tip: Vector2 = host.get_global_transform_with_canvas() * host.to_local(ElectricPeaFlightQuery.target_position(right_actor)) + Vector2(32.0, 0.0)
	var before_sweep: int = window._contacts_left # 检查这一笔消耗的实际总命中数。
	_button(start, true)
	for step: int in range(1, 15): # 录到刀锋真实沿手势移动的逐帧轨迹。
		_move(start.lerp(far_tip, float(step) / 14.0), true)
		await get_tree().process_frame
	_button(far_tip, false)
	assert(before_sweep - window._contacts_left >= 2 and window._cuts == roundi(duration * 6) - 4,
		"One long swipe did not hit multiple enemies with one cut")
	print("EVE PASS one swipe through multiple enemies; contacts=", before_sweep - window._contacts_left)
	# 使用等级的真实概率，仅为预览选一枚会成功触发的随机种子。
	var dawn_cell: PlantCell = _battle.board.cell_at(Vector2i(2, 2)) # 与其他目标错开的试斩点。
	var dawn_target: Zombie000Base = _battle.zombie_manager.create_skill_zombie(CharacterRegistry.ZombieType.Z005Bucket,
		2, dawn_cell.get_spawn_global_position().x) # 普通铁桶僵尸能承受满级一刀且仍可合法转阵营。
	assert(is_instance_valid(dawn_target))
	dawn_target.move_component.set_move_rate_source(get_instance_id(), 0.0)
	await _wait(0.12) # 等实体受击框完成原生物理登记。
	_runtime._eve_charm_chance = charm_chance
	var sample := RandomNumberGenerator.new() # 只复现真实概率命中的一条路径。
	var visual_seed: int = 1 # 从可复现种子序列中找真实概率范围内的样本。
	sample.seed = visual_seed
	while sample.randf() >= charm_chance:
		visual_seed += 1
		assert(visual_seed < 1024)
		sample.seed = visual_seed
	window._hits._random.seed = visual_seed
	var dawn_point: Vector2 = host.get_global_transform_with_canvas() * host.to_local(ElectricPeaFlightQuery.target_position(dawn_target)) # 判定仍走同一个输入口。
	_move(dawn_point - Vector2(47.0, 11.0), false)
	var dawn_hp: int = dawn_target.hp_component.curr_hp # 用于识别是否真正进入原生承伤事务。
	var dawn_hover: Control = get_viewport().gui_get_hovered_control() # 记录实际投影处的原生控件。
	_button(dawn_point - Vector2(47.0, 11.0), true)
	var dawn_open: bool = window._stroke_open # 保留第一次按下的判定。
	_move(dawn_point + Vector2(44.0, 11.0), true)
	_button(dawn_point + Vector2(44.0, 11.0), false)
	var dawn_fx: bool = is_instance_valid(_find_cast("eve_dawn_star_visual.gd")) # 可视节点只应由真实转换产生。
	assert(dawn_target.is_hypno and dawn_fx,
		"Dawn Star failed: opened=%s hp=%d to %d hypno=%s fx=%s seed=%d hover=%s touched=%s target=%d" % [
			dawn_open, dawn_hp, dawn_target.hp_component.curr_hp, dawn_target.is_hypno, dawn_fx, visual_seed,
			dawn_hover.get_path() if is_instance_valid(dawn_hover) else NodePath(), window._hits._touched, dawn_target.get_instance_id()])
	print("EVE PASS Dawn Star converted the actual contact frame=", Engine.get_process_frames(), " chance=", charm_chance)
	var old_count: int = _cuts # 到期后只允许原有棋盘操作。
	await _wait(maxf(0.0, window._remaining - duration * 0.20))
	assert(edge.is_visible_in_tree() and edge._energy < peak * 0.45 and edge._energy > 0.05)
	assert(absf(float(edge.material.get_shader_parameter(&"reserve")) - window._remaining / duration) < 0.03)
	print("EVE BORDER LOW frame=", Engine.get_process_frames(), " power=", edge._energy)
	await _wait(window._remaining + 0.44)
	assert(not _runtime.has_eve_slice() and not is_instance_valid(edge))
	# 已结束窗口不会消费下一次普通输入。
	_button(start,true)
	_button(start,false)
	assert(_cuts==old_count)
	assert(_twins>0)
	assert(_commits==[1,2])
	print("EVE PASS mouse and touch swipes, no duplicate, empty ground, card selection, multi-touch, expiry; twins=",_twins)
	print("EVE CAPTURE END frame=",Engine.get_process_frames())
	# 录制段从新演出起步，北极星的地面冰效留在独立验证帧。
	assert(_runtime.try_activate(0))
	var star: Node = _find_cast("eve_aurora_starfall.gd")
	assert(is_instance_valid(star) and star._shots.size()==roundi(CharacterSkillRoster.rank_value(4.0,7.0,_rank)))
	assert(is_equal_approx(star._slow_seconds,CharacterSkillRoster.rank_value(3.0,6.0,_rank)))
	assert(is_equal_approx(star._charm_chance,CharacterSkillRoster.rank_value(0.3,0.9,_rank)))
	assert(_commits==[1,2,0])
	print("EVE PASS unchanged first-skill assembly")
	print("EVE CAPTURE PASS rank=",_rank)
	get_tree().quit(0)

func _on_meteor(center: PlantCell,cells: Array[PlantCell],split: bool) -> void:
	if split:
		_twins+=1
		print("EVE TWIN CONTACT frame=", Engine.get_process_frames())
	else:
		_crosses+=1
		print("EVE CROSS IMPACT frame=", Engine.get_process_frames())
		assert(cells.has(center) and cells.size()<=9)
		for cell: PlantCell in cells:
			var delta: Vector2i=cell.row_col-center.row_col
			assert((delta.x==0 or delta.y==0) and maxi(absi(delta.x),absi(delta.y))<=2)

func _on_cut(_path: PackedVector2Array,targets: PackedInt64Array,_remaining: int) -> void:
	_cuts+=1
	_last_targets=targets

func _find_cast(file: String) -> Node:
	for child: Node in _battle.bombs.get_children():
		if child.get_script()!=null and str(child.get_script().resource_path).ends_with(file):
			return child
	return null

func _spawn() -> void:
	for actor: Zombie000Base in _actors:
		if is_instance_valid(actor) and not actor.is_death:
			actor.queue_free()
	_actors.clear()
	await get_tree().process_frame
	for row: int in range(_battle.board.extent.x):
		for col: int in [4,6,8]:
			var cell: PlantCell=_battle.board.cell_at(Vector2i(row,col))
			var zombie: Zombie000Base=_battle.zombie_manager.create_skill_zombie(CharacterRegistry.ZombieType.Z005Bucket,row,cell.get_spawn_global_position().x,&"elite")
			assert(is_instance_valid(zombie))
			zombie.move_component.set_move_rate_source(get_instance_id(),0.0)
			_actors.append(zombie)
	await _wait(0.35)

func _button(point: Vector2,pressed: bool,device: int = 0) -> void:
	var event:=InputEventMouseButton.new() # 指针事件经过正式视口入口。
	event.device=device
	event.position=point
	event.global_position=point
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=pressed
	get_viewport().push_input(event,true)

func _move(point: Vector2,pressed: bool,device: int = 0) -> void:
	var event:=InputEventMouseMotion.new() # 指针事件经过正式视口入口。
	event.device=device
	event.position=point
	event.global_position=point
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	get_viewport().push_input(event,true)

func _touch(index: int,point: Vector2,pressed: bool) -> void:
	var event:=InputEventScreenTouch.new()
	event.index=index
	event.position=point
	event.pressed=pressed
	get_viewport().push_input(event,true)

## [param index] 是原始触点 ID，[param point] 是同一触点的新视口位置。
func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new() # 不合成鼠标移动，单独覆盖物理触点入口。
	event.index = index
	event.position = point
	get_viewport().push_input(event, true)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout
