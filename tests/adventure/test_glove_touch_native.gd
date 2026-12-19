## 真实棋盘、手套、指针及搬移回归。只在隔离档案运行，不修改玩家存档。
extends Node
const Extra=preload("res://tests/adventure/glove_touch_extra_cases.gd")
var _game: MainGameManager
var _hand: HandManager
var _glove: RefCounted
var _failures: int=0
var _moves: int=0

func _ready() -> void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _check(ok: bool,label: String) -> bool:
	if ok: print("PASS ",label)
	else:
		_failures+=1
		push_error("FAIL "+label)
	return ok

func _run() -> void:
	if not _check(OS.get_user_data_dir().to_lower().contains("glove-touch-audit"),"isolated user directory"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String="glove-touch-"+str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"profile setup"):
		get_tree().quit(2)
		return
	var level: ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/adventure_03_pool.tres").duplicate(true)
	level.is_day=false
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	level.start_sun=50000
	level.prechosen_cards=[ResourceCardReference.create(ResourceCardReference.CardType.Plant,CharacterRegistry.PlantType.P001PeaShooterSingle)]
	Global.game_para=level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame02Back.tscn")==OK,"native scene"):
		get_tree().quit(2)
		return
	for i: int in 600:
		await get_tree().physics_frame
		_game=Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME: break
	if not _check(is_instance_valid(_game) and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME,"battle ready"):
		get_tree().quit(2)
		return
	_hand=_game.hand_manager
	_glove=_hand.hm_item.glove
	_game.board.plant_relocated.connect(func(): _moves+=1)
	var a: PlantCell=_game.board.cell_at(Vector2i(0,2))
	var b: PlantCell=_game.board.cell_at(Vector2i(0,3))
	var c: PlantCell=_game.board.cell_at(Vector2i(0,4))
	var d: PlantCell=_game.board.cell_at(Vector2i(1,4))
	var plant: Plant000Base=_create(a,CharacterRegistry.PlantType.P001PeaShooterSingle)
	var occupied: Plant000Base=_create(c,CharacterRegistry.PlantType.P001PeaShooterSingle)
	if not _check(is_instance_valid(plant) and is_instance_valid(occupied),"real plants"):
		get_tree().quit(1)
		return
	await get_tree().process_frame
	_arm()
	_tap(a)
	_check(_glove.selected==plant and plant.plant_cell==a and not _game.battle_glove_button.disabled,"first touch selects without move or cooldown")
	_check(not _hand.hm_item._real_glove.visible and _glove._preview._sources[0].visible and _hand.hm_item._highlighted_plant==plant,"touch source marker, no cursor obstruction")
	await _capture("selected")
	_tap(c)
	_check(_glove.selected==plant and plant.plant_cell==a and _moves==0 and not _game.battle_glove_button.disabled,"invalid occupied target retains selection")
	_tap(b)
	_check(plant.plant_cell==b and _moves==1 and _game.battle_glove_button.disabled and not _hand.is_holding_glove(),"second tap moves exactly once and starts cooldown")
	# Wait via actual battle clock, never force-enable the tool.
	await _cooldown()
	_check(not _game.battle_glove_button.disabled,"cooldown recovers")
	_arm()
	_mouse(_point(b),true)
	_motion(_point(d))
	_check(_glove._preview._targets[0].visible and _glove._preview._carry.visible,"drag shows actual target and snapped ghost")
	await _capture("drag")
	_mouse(_point(d),false)
	_check(plant.plant_cell==d and _moves==2,"drag moves once")
	await _cooldown()
	_arm()
	_mouse(_point(d),true)
	_mouse(_point(d),false,true)
	_check(_glove.selected==null and plant.plant_cell==d and _moves==2,"cancelled first press does not select or move")
	_tap(d)
	_mouse(_point(a),true)
	_mouse(_point(a),false,true)
	_check(_glove.selected==plant and plant.plant_cell==d and _moves==2,"cancelled target retains prior selection")
	# Simulate release over a different tile within tap slop, using the real press/release adapter.
	var transform: Transform2D=a.get_global_transform_with_canvas()
	var edge: Vector2=transform*Vector2(a.size.x-1.5,a.size.y*.5)
	var edge_end: Vector2=edge+Vector2(3,0)
	var inverse: Transform2D=_game.get_canvas_transform().affine_inverse()
	print("EDGE_TEST press=",edge," cell=",_game.board.pick_cell(inverse*edge)," end=",edge_end," cell=",_game.board.pick_cell(inverse*edge_end)," expected=",a)
	_check(_game.board.pick_cell(inverse*edge)==a,"edge starts inside intended tile")
	_mouse(edge,true)
	_mouse(edge_end,false)
	_check(plant.plant_cell==a and _moves==3,"tap drift cannot relocate to adjacent tile")
	await _cooldown()
	var shell: Plant000Base=_create(a,CharacterRegistry.PlantType.P031Pumpkin)
	_check(is_instance_valid(shell),"real same-cell shell")
	_arm()
	_tap(a)
	_check(_glove.selected==plant,"normal plant is default in stacked cell")
	_tap(a)
	_check(_glove.selected==shell,"repeat source tap switches to shell")
	_tap(b)
	_check(shell.plant_cell==b and plant.plant_cell==a and _moves==4,"only selected layer moved")
	await _cooldown()
	_arm()
	_tap(a)
	_hand.cancel_glove()
	_check(not _hand.is_holding_glove() and _glove.selected==null and plant.plant_cell==a and _moves==4,"explicit cancel preserves original")
	await Extra.run(self,a,d,plant)
	print("GLOVE_TOUCH_NATIVE failures=",_failures," moves=",_moves)
	get_tree().quit(int(_failures>0))

func _capture(label: String) -> void:
	if DisplayServer.get_name()=="headless": return
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			var folder: String=arg.trim_prefix("--out=")
			DirAccess.make_dir_recursive_absolute(folder)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(folder.path_join(label+".png"))

func _cooldown() -> void:
	Engine.time_scale=4.0
	await get_tree().create_timer(5.2).timeout
	Engine.time_scale=1.0

func _create(cell: PlantCell,species: CharacterRegistry.PlantType) -> Plant000Base:
	return cell.create_plant(species,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)

## 测试原生战场没有冒险购买上下文，直接启用同一手持入口；不改变生产解锁规则。
func _arm() -> void:
	_game.battle_glove_button.show()
	_hand.curr_hm_status=HandManager.E_HandManagerStatus.Item
	_hand.hm_item.click_glove()

func _point(cell: PlantCell) -> Vector2:
	return cell.get_global_transform_with_canvas()*(cell.size*.5)

func _tap(cell: PlantCell) -> void:
	_mouse(_point(cell),true)
	_mouse(_point(cell),false)

func _mouse(point: Vector2,pressed: bool,canceled: bool=false,device: int=InputEvent.DEVICE_ID_EMULATION) -> void:
	var event:=InputEventMouseButton.new()
	event.device=device
	event.position=point
	event.global_position=point
	event.button_index=MOUSE_BUTTON_LEFT
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed=pressed
	event.canceled=canceled
	get_viewport().push_input(event,true)

func _motion(point: Vector2) -> void:
	var event:=InputEventMouseMotion.new()
	event.device=InputEvent.DEVICE_ID_EMULATION
	event.position=point
	event.global_position=point
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(event,true)
