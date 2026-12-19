## 浮光的原生水战场。海图进入时使用真实卡组、掉落和通关记录，只有编辑器单独运行使用无存档的固定卡组。
extends MainGameManager

## 战场专用的免槽睡莲。只在已验收背包选卡且没带睡莲时借出，费用、冷却与普通睡莲相同。
class LoanLily extends AdventureResearchBattleEffects:
	## [param _snapshot] 始终是临时卡，没有库存 UID 或可保存的转职。
	func selection_slot_cost(_snapshot: Dictionary) -> int:
		return 0

## 睡莲参与正常种植事务，但不能写入本次冒险的库存选卡。
const LILY := CharacterRegistry.PlantType.P017LilyPad
## 溪面运动与镜头事件。
const Stream := preload("res://scripts/adventure/sunlit_stream/stream.gd")
## 本关的物理连接。
const Link := preload("res://scripts/adventure/sunlit_stream/waterline.gd")
## 真实投影与水面事件。
@onready var stream: Stream = $SunlitStream
## 当前场景内的信号桥。
@onready var waterline: Link = $Waterline
## 对当前场景生效的战斗界面。
const Hud := preload("res://scripts/adventure/sunlit_stream/hud.gd")
## 防止菜单重复退出同一局。
var _leaving := false
## 中途退出时恢复原菜单所需的局部快照。
var _paused_menu := false
## 只归还本镜头自己接管的暂停状态。
var _pause_taken := false
## 备战到结算只使用一套本地主题和菜单信号。
var canopy: Hud
## 只有进入真实选卡流程才创建这组待机演员。
var shallows: Panel

## 单次转场批次为可能使用的借卡准备模板与植物依赖，不改变全局卡牌目录。
static func get_initial_resource_paths() -> PackedStringArray:
	var references: Array[ResourceCardReference] = [ResourceCardReference.create(ResourceCardReference.CardType.Plant,LILY)] # 独立于玩家背包。
	return AllCards.get_resource_paths(references)

## 单独运行战场沿用正式编队，只有这种入口才跳过选卡与存档。
func set_game_para() -> void:
	if game_para==null and Global.game_para==null:
		var stage := AdventureStageRegistry.resolve(AdventureStageRegistry.SUNLIT_STREAM) # 独立预览不污染关卡私有模板。
		var phase := AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NORMAL) # 同一关卡的上游阶段。
		game_para = AdventureBattleEnvironmentAdapter.build(stage,phase)
		if game_para!=null:
			game_para.look_show_zombie = false
			game_para.can_choosed_card = false
			for plant: int in [LILY,1,2,3,21,15,16,36]: # 睡莲、常规种植、爆炸与唤醒。
				game_para.prechosen_cards.append(ResourceCardReference.create(ResourceCardReference.CardType.Plant,plant))
			preview_return_scene = stage.return_scene
			preview_stage = stage
	super()

## 只在选卡提交后补足承托。玩家带来的任一睡莲（含转职）优先，原有 UID 和先后次序都不动。
func _lend_pad() -> void:
	var bank := card_manager.card_slot_battle # 预演的固定睡莲也在这里检查。
	for selected: Card in bank.curr_cards: # 不占库存名额，不复制玩家的转职能力。
		if selected.card_reference.content_id==LILY:
			return
	var card: Card = AllCards.create_card(ResourceCardReference.create(ResourceCardReference.CardType.Plant,LILY),Card.CardContext.Selection) # 由卡栏接管生命周期。
	var loan := PlantCardInstance.new() # 临时 UID 不参与本次挑战审计，不能写入玩家资产。
	loan.uid = AdventureBattleAdapter.TEMPORARY_SOURCE_UID
	loan.plant_type = LILY
	card.plant_spawn_profile = PlantSpawnProfile.create(loan.to_dict(),LoanLily.new())
	var slot := bank.append_card(card) # 既有免槽翻页也适用于满栏和超长阵容。
	if slot==null:
		card.free()
		push_error("浮光未能装配本局睡莲。")
		return
	slot.add_child(card)
	card.position = Vector2.ZERO
	bank.set_loan_columns(1)
	bank.reveal_slot(slot)

## 子管理器已就绪、真实棋盘已装配，先监听放置和接水再初始化关卡。
func _ready() -> void:
	if board!=null and board.configured:
		waterline.install(self,stream)
		if game_para.look_show_zombie:
			stream.prepare_bank()
	await super()

## 试玩仍按真实装备装配头像和触屏技能。把档案的首次技能引导留给正式冒险，不在这里打断镜头或写入教学进度。
func _setup_character_skill_runtime() -> void:
	super()
	if preview_stage!=null:
		var tutorial := get_node_or_null(^"CharacterSkillGuide") as CharacterSkillGuide # 原版引导尚未取得暂停与输入。
		if tutorial!=null:
			tutorial.process_mode = Node.PROCESS_MODE_DISABLED
			tutorial.queue_free()

## 本场随露珠落水启乐。阻止父场景的短暂选卡曲和后续普通曲从全局播放器漏进来。
func is_battle_music_cut() -> bool:
	return true

## 场景确认就绪后再淡出城镇曲。等待加载或遇到切场失败时保留原来的音乐。
func _init_game_BGM() -> void:
	stream.score.cast_off()
	if game_para.look_show_zombie:
		stream.score.flow()
		_install_canopy()
		shallows = preload("res://scripts/adventure/sunlit_stream/school.gd").new()
		shallows.name = "Shallows"
		add_child(shallows)
		shallows.install(zombie_manager,stream,waterline.glass,canopy.prepare_cards())

## 管理器装配完成后才能读取本局卡槽。独立预演没有选卡镜头，延迟到实际出发时再布置。
func _install_canopy() -> void:
	if canopy!=null:
		return
	canopy = Hud.new()
	canopy.name = "CanopyHUD"
	add_child(canopy)
	canopy.install(self,stream.optics.reflection.get_texture(),preview_stage==null)

## 原生续战会在演出后刷新曲目。[param track] 已由镜头按阶段接管，重复通知不会重播开头。
func _play_battle_bgm(track: AudioStream) -> void:
	stream.score.follow(AdventureSession.get_active_phase(game_para),track)

## 开场只替换第一段红字，不提前触发首波保护计时。
func main_game_start() -> void:
	if stream.shot==Stream.Shot.WAIT:
		main_game_progress = E_MainGameProgress.PREPARE
		var entry := get_node_or_null(^"SceneTransition") # 使用项目自带的揭幕时机。
		if entry!=null and entry.busy:
			await entry.revealed
		if not is_inside_tree() or is_queued_for_deletion():
			return
		_lend_pad()
		if shallows!=null:
			shallows.depart()
		_install_canopy()
		canopy.ready_cards()
		stream.start()
		await stream.arrived
	if is_inside_tree() and not is_queued_for_deletion():
		super()

## 沿用 [param node] 从最后一次清场位置飞向 [param target_pos] 的 [param duration] 秒抛物线，奖杯先落叶，点收才向花心推镜。
func throw_to(node: Node2D, target_pos: Vector2, duration: float = 1.0) -> void:
	super(node,target_pos,duration)
	if node is Trophy:
		waterline.catch_trophy(node,duration)
		node.trophy_button.pressed.connect(_flower.bind(node),CONNECT_ONE_SHOT)

## [param trophy] 的原生按钮已接管掉落物与结算。在同一张叶子上开花，不让原版白屏打断镜头。
func _flower(trophy: Trophy) -> void:
	if stream.shot!=Stream.Shot.LIVE or not trophy.trophy_button.disabled:
		return
	trophy.glow.self_modulate.a = 0.
	trophy.all_rays.modulate.a = .16
	var pin := trophy.get_global_transform_with_canvas().origin+Vector2(0.,28.) # 半空收取时使用此刻正下方的水面。
	stream.finish(pin,true)

## 领取奖杯后由原生收取事务发出。快进会先完成收取，等这一镜走完再沿原有胜利路径返回。
func win_main_game() -> void:
	if _round_end_claimed and stream.shot==Stream.Shot.CLOSING and stream.bright:
		await stream.departed
		if not is_inside_tree() or get_tree().current_scene!=self or _leaving:
			return
	super()

## 原生失败裁定已接纳 [param zombie]，镜头在其脚下落水，最后留给原生预览退出或战败事务接手。
func _play_breach_presentation(zombie: Zombie000Base) -> void:
	if stream.shot==Stream.Shot.LIVE:
		var foot := zombie.shadow.global_position if is_instance_valid(zombie.shadow) else zombie.global_position # 贴水拍摄时用脚底的触水位置。
		stream.finish(get_canvas_transform()*foot,false)
		await stream.departed

## 从菜单离开时独占收场。已有暂停由原流程持有。
func _lock() -> void:
	if not TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.AdventureContinue):
		_pause_taken = true
		TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.AdventureContinue)

## 回到本场景才需要释放暂停。成功换场由统一提交回调复位。
func _unlock() -> void:
	if _pause_taken:
		_pause_taken = false
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.AdventureContinue)

## [param restart] 为真时直接重启预览；正式关卡由暂停菜单走本局会话。两种离场都先让溪流收镜。
func leave_battle_preview(restart: bool = false) -> void:
	if restart:
		super(true)
	else:
		close_stream()

## 菜单退出或单独预览结束，等花开以后才向统一过渡器提交回程。
func close_stream() -> void:
	if _leaving or not is_inside_tree() or is_queued_for_deletion() or $SceneTransition.busy:
		return
	if stream.shot in [Stream.Shot.CLOSING,Stream.Shot.RETURNING]:
		return
	_leaving = true
	var menu := %BattlePauseMenu as BattlePauseMenu # 切换失败时原有菜单仍然可用。
	_paused_menu = menu.visible
	if main_game_progress==E_MainGameProgress.MAIN_GAME and stream.shot==Stream.Shot.LIVE:
		_lock()
		menu.hide()
		stream.finish(Vector2(584.,351.),true)
		await stream.departed
	if not is_inside_tree() or is_queued_for_deletion():
		return
	$SceneTransition.transition_failed.connect(_recover,CONNECT_ONE_SHOT)
	if preview_stage!=null:
		super.leave_battle_preview(false)
	else:
		AdventureSession.abandon_battle()
	if not $SceneTransition.busy and _leaving:
		$SceneTransition.transition_failed.disconnect(_recover)
		_recover()

## 统一切换拒收或加载失败时，先撤掉离场幕，再放回操作区。原生失守仍保持失败锁，可从菜单重试。
func _recover() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if stream.shot==Stream.Shot.HELD:
		stream.resume_view()
		await stream.restored
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if _paused_menu or TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.GameOver):
		%BattlePauseMenu.show()
	_unlock()
	if _round_end_claimed and stream.bright and not _paused_menu:
		%BattlePauseMenu._set_menu_open(true)
	_leaving = false
