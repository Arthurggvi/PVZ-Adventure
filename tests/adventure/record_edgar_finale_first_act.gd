## 第一幕图形验收：正式山巅战斗触发半血，录制真实导演与草坪接续。
extends Node

const Route = preload("res://scripts/adventure/finale/finale_route.gd")
var _tree: SceneTree
var _game: MainGameManager
var _doctor: ZB001Doctor
## 当前录像点击的演员实例，切幕时重新开始计时。
var _speaker_id: int = 0
var _line: int = -1
## 当前句实际展示的演出秒数，让 30 和 60 FPS 录像保留相同的阅读时间。
var _line_seconds := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tree = get_tree()
	_run.call_deferred()

func _run() -> void:
	print("FINALE_CAPTURE_PROFILE ",OS.get_user_data_dir())
	if not OS.get_user_data_dir().to_lower().contains("finale-first-act"):
		_fail("capture requires isolated profile")
		return
	Global.save_service.stop_autosave()
	_tree.current_scene = null
	if _tree.change_scene_to_file(Route.SUMMIT)!=OK:
		_fail("summit unavailable")
		return
	for frame: int in range(3600):
		await _tree.process_frame
		_game=Global.main_game
		if not is_instance_valid(_game) or not _game.is_inside_tree():
			continue
		_advance_native_dialogue(_game)
		if _game.main_game_progress!=MainGameManager.E_MainGameProgress.MAIN_GAME:
			continue
		for member: ZB000Base in _game.zombie_manager.get_living_bosses():
			if member is ZB001Doctor and member.is_node_ready():
				_doctor=member
				break
		if is_instance_valid(_doctor):
			break
	if not is_instance_valid(_doctor):
		_fail("doctor did not enter")
		return
	var slots: CardSlotBattle=_game.card_manager.card_slot_battle
	slots.sun_value=1750
	# Plant a credible arrangement on the normal summit grid, only for recording.
	for row:int in range(5):
		_plant(row,0,CharacterRegistry.PlantType.P002SunFlower)
		_plant(row,2,CharacterRegistry.PlantType.P008PeaShooterDouble)
		if row%2==0:
			_plant(row,3,CharacterRegistry.PlantType.P023TorchWood)
		else:
			_plant(row,4,CharacterRegistry.PlantType.P004WallNut)
	var old_id:int=_game.get_instance_id()
	await _tree.create_timer(3.5,false).timeout
	print("FINALE_CAPTURE_TRIGGER frame=",Engine.get_process_frames())
	_doctor.hp_component.apply_unblocked_loss(_doctor.hp_component.curr_hp-200000,
		BulletRegistry.AttackMode.Norm,false,false,false)
	for frame:int in range(3600):
		await _tree.process_frame
		var game: MainGameManager=Global.main_game
		if is_instance_valid(game):
			_advance_native_dialogue(game)
		if not is_instance_valid(game) or game.get_instance_id()==old_id or not game.is_inside_tree():
			continue
		var policy:=game.game_para.battle_policy as EdgarFinalePolicy
		if policy==null or policy._index!=1 or _tree.paused:
			continue
		if game.card_manager.curr_temp_cards.size()>=2:
			print("FINALE_CAPTURE_LANDED frame=",Engine.get_process_frames()," cards=",game.card_manager.curr_temp_cards.size())
			await _tree.create_timer(4.0,false).timeout
			print("FINALE_CAPTURE_DONE")
			# 草坪试玩结束后卸下演员，再让混音线程释放最后一帧持有的音乐与投掷音。
			_tree.unload_current_scene()
			SoundManager.stop_music()
			SoundManager.bgm_play.stream = null
			for player: AudioStreamPlayer in SoundManager.sfx_bullet_pool: # 本次独立录制进程中的战斗声部。
				player.stop()
			await _tree.create_timer(0.35).timeout
			_tree.quit(0)
			return
	_fail("lawn support did not arrive")

func _plant(row:int,column:int,species:CharacterRegistry.PlantType) -> void:
	var cell:PlantCell=_game.board.cell_at(Vector2i(row,column))
	if cell!=null:
		cell.create_plant(species,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)

func _fail(message:String) -> void:
	push_error("FINALE_CAPTURE_FAILED "+message)
	_tree.quit(1)

## 录制时按可读停顿推进 [param game] 的开幕、半血或草坪原生对白。
func _advance_native_dialogue(game: MainGameManager) -> void:
	var actor := game.canvas_layer_ui.get_node_or_null("CrazyDave") as CrazyDave # 开幕是战场原生戴夫入口。
	if not is_instance_valid(actor):
		var conversation: Node = game.get_node_or_null("FinaleFirstAct/FinaleActScreen/FinaleDialogue/NativeConversation") # 半血对话。
		if not is_instance_valid(conversation):
			conversation = game.get_node_or_null("FinaleLawnCombat/FinaleLawnArrival/FinaleDialogue/NativeConversation")
		if is_instance_valid(conversation) and not conversation.closing:
			actor = conversation.actor
	if not is_instance_valid(actor) or not actor.dave_dialog_mouse_press_panel.visible:
		return
	var current: int = actor.curr_talk_id - 1 # 同一原生演员按顺序播放的零基句子编号。
	if current < 0:
		return
	if _speaker_id != actor.get_instance_id() or _line != current:
		_speaker_id = actor.get_instance_id()
		_line = current
		_line_seconds = 0.0
		print("FINALE_CAPTURE_LINE frame=", Engine.get_process_frames(), " text=",
			actor.dialog_resource.dialog_detail_list[current].text)
	_line_seconds += get_process_delta_time()
	var line: CrazyDaveDialogDetailResource = actor.dialog_resource.dialog_detail_list[_line] # 以本句长度安排阅读节奏。
	if _line_seconds >= maxf(1.8, 1.0 + line.text.length() * 0.065):
		actor.dave_dialog_mouse_press_panel.request_advance()
