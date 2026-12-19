## 今夜嘉年华。复用正式的选卡、战斗、续战与结算，只把剧场和节目控制交给本场的导播。
extends MainGameManager

## 统一的舞台导播接口。
const Director := preload("res://scripts/adventure/carnival/director.gd")
## 战场沿用原生选卡和租约。镜头回位期间只使用公用的分帧资源入口。
const ResourceBatch := preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 与本局首领、角色准备共用每帧的准入额度。
const Preparation := preload("res://scripts/character/zombie_boss/shared/furnace_preparation_budget.gd")
## 演出可能从波次名单外请来的演员。把轻量的旗手放在最后，减轻末帧接装整座剧院的负担。
const GUESTS := [1,3,4,5,6,8,25,52,53,54,55,56,57,58,2]

## 剧院和七名演员的图集。分开两张最大的舞步原画，避免相邻解码时两份临时位图同时驻留。
const STAGE_SHEETS := {
	"cast": [
		"accents", "business", "closeups", "footwork", "inserts", "movement", "overtime", "stage", "stairs",
		"station", "turnaround",
	],
	"house": [
		"almanac", "audience", "bills", "confetti", "curtain", "deck", "plume", "props", "stagehand", "stalls",
		"wings",
	],
	"rush": [
		"skipjack", "applaud", "anchor", "atlas", "barometer", "baton", "bid", "bites", "blackkey", "bleh", "brass", "breach",
		"breakroom", "brides", "brim", "bull", "canopy", "check", "cheese", "citation", "coaster", "curfew", "dam",
		"deadmic", "dirge", "eggs", "eyeline", "fanfare", "fiancee", "fist", "flavor", "flyer", "gasp", "genuine",
		"grandstand", "grimace", "grip", "heels", "honeymoon", "howler", "idol", "impact", "jethro", "lastlaugh",
		"lilies", "loophole", "loupe", "ma", "maskoff", "medal", "negative", "ogler", "ohdear", "onion", "onlookers",
		"paparazzo", "paperboy", "parcel", "payday", "peekaboo", "peekhole", "penny", "pinch", "plush", "polling",
		"popstar", "pulse", "punch", "queasy", "quiet", "readout", "rotary", "roundel", "sayit", "seethe", "seltzer",
		"shufflebar", "small", "splat", "springboard", "squall", "standin", "storm", "tantrum", "title",
		"toothpaste", "trinkets", "undertaker", "valentine", "vault", "verdict", "weeper", "wires", "yourturn",
	],
}
## 丑小狸下场才用的原画。只随有她的压轴一起申领，与开场共用的图集不在此重复。
const FEATURE_SHEETS := [
	"autograph", "cardsharp", "cascade", "catcalls", "cherries", "ears", "farewell", "headfirst", "livemask",
	"malfunction", "matinee", "meltdown", "noapplause", "producer", "punchline", "snatch", "stooge", "tumblerina",
	"vainglory",
]
## 揭幕时切场批次释放临时引用。本局接手贴图，避免演员首跳、爆点和首领登场时重新解码。
var _show_sheets: Array[Texture2D] = []

## 从现有两幕解析物种及乐曲，不将角色场景写入全局常驻。
static func get_initial_resource_paths() -> PackedStringArray:
	var stage := AdventureStageRegistry.resolve(AdventureStageRegistry.CARNIVAL,false) # 只取初始依赖的路径。
	var paths := _stage_paths() # 两幕共用的图集先和曲目一起交给正式切场批次。
	var roster := GUESTS.duplicate() # 特殊节目和原生波次名单去重。
	if stage != null:
		for phase: StagePhaseDefinition in stage.phases: # 普通场与深夜场均不阻塞临场换片。
			if not phase.battle_music_path.is_empty():
				paths.append(phase.battle_music_path)
			if not phase.boss_music_path.is_empty():
				paths.append(phase.boss_music_path)
			for encounter: BossEncounterDefinition in phase.boss_encounters: # 续场不会二次换景，在正式过渡里预热演员。
				var actor: Dictionary = Global.character_registry.ZombieBossInfo.get(encounter.boss_type,{}) # 保留路径，由统一加载器装入。
				var scene: String = actor.get(CharacterRegistry.ZombieBossInfoAttribute.BossScenes,"") # 仅取现役关卡的本体。
				if not scene.is_empty() and not paths.has(scene):
					if encounter.boss_type == CharacterRegistry.ZombieBossType.ZB010ChouXiaoli:
						paths.append_array(_feature_paths())
					paths.append(scene)
			roster.append_array(AdventureStageRoster.zombie_types(phase))
	for species: int in roster: # 仍由正式角色注册表提供场景路径。
		var path: String = Global.character_registry.ZombieInfo[species][CharacterRegistry.ZombieInfoAttribute.ZombieScenes] # 与僵尸工厂同源。
		if not paths.has(path):
			paths.append(path)
	return paths

## 主持人、布景和节目共用的原画路径，不持有图集本身。
static func _stage_paths() -> PackedStringArray:
	var paths := PackedStringArray() # 保持与实际加载的图集同一路径。
	for folder: String in STAGE_SHEETS: # 依次列出常驻表演、布景与近景。
		for sheet: String in STAGE_SHEETS[folder]: # 旧布景和未上场的稿件不会随目录一起装入。
			paths.append("res://assets/adventure/carnival/%s/%s.webp" % [folder, sheet])
	return paths

## 本局包含丑小狸时，申领台下独有的原画和首领的脚本。由原生批次按资源类型分流。
static func _feature_paths() -> PackedStringArray:
	var paths := PackedStringArray() # 与主持台共用一套原画，另列台下动作和压轴特写。
	for sheet: String in FEATURE_SHEETS: # 先准备画面，避免首领场景一次同步解码整套图集。
		paths.append("res://assets/adventure/carnival/rush/%s.webp" % sheet)
	paths.append("res://scripts/character/zombie_boss/carnival/feature.gd")
	paths.append("res://scripts/character/zombie_boss/carnival/revue.gd")
	return paths

## 只接手剧院自身的图集。两幕仍在同一棋盘，退出和重试随旧战场一并释放。
func _keep_show_sheets() -> void:
	if has_meta(&"prepared_resources"):
		for item: Resource in get_meta(&"prepared_resources"): # 不延长卡面、角色场景和其他关卡资源的寿命。
			if item is Texture2D and item.resource_path.begins_with("res://assets/adventure/carnival/"):
				_show_sheets.append(item)
		return
	# 仅 F6 直开没有切场批次。在音乐启动前补全舞台实例以外的后半场原画。
	var pages := _stage_paths() # 本体、银幕和回放用同一份底片。
	pages.append_array(_feature_paths())
	for path: String in pages: # 只取原画，跳过清单中为正式切场分帧的脚本。
		if path.ends_with(".webp"):
			_show_sheets.append(load(path) as Texture2D)

## 直开使用不写存档的普通阶段副本，正式航海入口保留原版选卡和钥匙事务。
func set_game_para() -> void:
	if Global.game_para == null and game_para == null:
		var stage := AdventureStageRegistry.resolve(AdventureStageRegistry.CARNIVAL) # 独立舞台预览。
		if stage != null:
			var phase := AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NORMAL) # 首次从普通场开始。
			if phase != null:
				game_para = AdventureBattleEnvironmentAdapter.build(stage,phase)
				if game_para != null:
					# 直开没有读档和选卡库存，专用试演使用八张原生植物卡。
					game_para.look_show_zombie = false
					game_para.can_choosed_card = false
					game_para.max_choosed_card_num = 8
					for species: int in [2,1,6,8,4,9,3,5]: # 生产、两类射手、减速、防守、蘑菇与两种灰烬。
						game_para.prechosen_cards.append(ResourceCardReference.create(ResourceCardReference.CardType.Plant,species))
					preview_stage = stage
					preview_return_scene = stage.return_scene
	super()

## 先安装实景，再由父类在原场景准备卡槽和回合。
func _ready() -> void:
	_keep_show_sheets()
	(phase_presentation as Director).install(self)
	await super()

## 等原生卡牌按帧预算装好后再印票，不改变档案库存或选卡顺序。
func init_manager() -> void:
	await super()
	if is_inside_tree() and game_para.can_choosed_card:
		(phase_presentation as Director).tickets.casting()

## 选卡确认后由父类照常收牌和回位。两处机位同在台口，利用原有静场先准备已选植物。
func choosed_card_start_game() -> void:
	if main_game_progress==E_MainGameProgress.CHOOSE_CARD:
		_prepare_hand()
	await super()

## 只在候选页退场后借用回位帧。台上开始落针立即收工，未备齐的角色仍由原生种植入口按需取得。
func _prepare_hand() -> void:
	var room := phase_presentation as Director # 用开演状态截止，无须额外的倒计时。
	var picker := card_manager.card_slot_norm.card_slot_candidate # 候选页释放时原生逻辑已经保留了出战卡。
	var paths := PackedStringArray() # 仅取本局实际选卡，模仿卡与原卡复用物种。
	for card: Card in card_manager.card_slot_battle.curr_cards: # 不预建战斗实例，首株仍走原生工厂。
		var ref := card.card_reference # 玩家已确认的卡引用。
		if ref==null or ref.card_type!=ResourceCardReference.CardType.Plant:
			continue
		var info: Dictionary = CharacterRegistry.PlantInfo.get(ref.content_id,{}) # 原生注册表是唯一场景来源。
		var scene: String = info.get(CharacterRegistry.PlantInfoAttribute.PlantScenes,"") # 同一场景只请求一次。
		if not scene.is_empty() and not paths.has(scene):
			paths.append(scene)
	if paths.is_empty():
		return
	var batch := ResourceBatch.new() # 这批仅跨选卡退场与相机回位，不能延长片头。
	if batch.start(paths)!=OK:
		batch.abandon()
		return
	tree_exiting.connect(batch.abandon,CONNECT_ONE_SHOT)
	while batch.is_running():
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion() or Global.main_game!=self:
			break
		if main_game_progress!=E_MainGameProgress.PREPARE or not is_instance_valid(room) or room.opened:
			break
		if is_instance_valid(picker) and not picker.adventure_candidates.is_empty():
			continue
		batch.poll(Preparation.current(self),&"carnival_cards") # 单帧最多接纳一个新的根场景。
	if is_inside_tree() and not is_queued_for_deletion() and Global.main_game==self:
		var prepared: Array[Resource] = [] # 若慢盘未及备齐全手，也留下已完成的场景。
		for path: String in paths: # 查询现有结果，不在开幕帧同步补读。
			var packed := batch.get_resource(path) # 缺席的路径交还原生角色工厂。
			if packed is PackedScene:
				prepared.append(packed)
		if not prepared.is_empty():
			Global.character_registry.retain_prepared_battle(self,prepared)
	if tree_exiting.is_connected(batch.abandon):
		tree_exiting.disconnect(batch.abandon)
	batch.abandon()

## 入场揭幕后才开始正式开幕，重选卡不重播整场。原生第一波保护仍从可种植时计时。
func main_game_start() -> void:
	var director := phase_presentation as Director # 本场唯一的导演。
	if not director.opened:
		main_game_progress = E_MainGameProgress.PREPARE
		var entry := get_node_or_null(^"SceneTransition") # 直开时也沿用场景原生揭幕。
		if entry != null and entry.busy:
			await entry.revealed
		if not is_inside_tree() or is_queued_for_deletion():
			return
		if game_para.look_show_zombie:
			zombie_manager.delete_prepare_show_zombies()
		await director.open_show()
	if is_inside_tree() and not is_queued_for_deletion():
		super()

## [param stream] 是原生战况选出的曲目。压轴的唱针从登记到退场只启动一次，保留钢琴弱起和切分。
func _play_battle_bgm(stream: AudioStream) -> void:
	var director := phase_presentation as Director # 解除压轴时交还主线的选曲。
	if is_instance_valid(director) and is_instance_valid(director.finale) and director.band.needle.sheet!=null:
		return
	super(stream)

## 原生失败只有一次。[param zombie] 交给父类认领、暂停、演出和结算。这里只在返回地图遭拒时重新露出原场景。
func on_zombie_go_home(zombie: Zombie000Base) -> void:
	if main_game_progress!=E_MainGameProgress.MAIN_GAME:
		return
	await super(zombie)
	if not is_inside_tree() or get_tree().current_scene!=self or main_game_progress!=E_MainGameProgress.GAME_OVER:
		return
	_watch_departure()

## 接受离场的地图仍有可能加载失败。成功时连接随本场销毁，失败时再启用单独的返图重试。
func _watch_departure() -> void:
	if $SceneTransition.busy:
		$SceneTransition.transition_failed.connect(_retry_departure,CONNECT_ONE_SHOT)
	else:
		_retry_departure()

## 失败结算已经记账。只让玩家重试返图，不再扣取入场费用、重演失守或重复报送结果。
func _retry_departure() -> void:
	if not is_inside_tree() or get_tree().current_scene!=self:
		return
	(phase_presentation as Director).film.reopen()
	var prompt := AcceptDialog.new() # 局内失败提示随战场释放，不跨场保留。
	prompt.process_mode = Node.PROCESS_MODE_ALWAYS
	prompt.title = "返回地图"
	prompt.dialog_text = "地图暂时无法加载。"
	prompt.ok_button_text = "重试返回地图"
	prompt.dialog_close_on_escape = false
	prompt.confirmed.connect(func() -> void:
		prompt.queue_free()
		if not preview_return_scene.is_empty():
			leave_battle_preview()
		else:
			AdventureSession.return_to_map()
		_watch_departure())
	prompt.canceled.connect(prompt.popup_centered.bind(Vector2i(388,130)),CONNECT_DEFERRED)
	add_child(prompt)
	Global.mobile.style_dialog(prompt)
	prompt.popup_centered(Vector2i(388,130))

## 原生失守已锁住 [param zombie] 的进屋判定和存档状态，本关只把这位演员借给门内的摄影机。
func _play_breach_presentation(zombie: Zombie000Base) -> void:
	await (phase_presentation as Director).close_show(false,zombie)

## [param glo_pos] 为本轮真正的清场位置。暂停只覆盖逃跑镜头，不提前生成奖杯或吞掉保存重试。
func _finish_round_victory(glo_pos: Vector2) -> void:
	var director := phase_presentation as Director # 选择继续时走 play_phase，只有结束挑战才会走本段。
	if not director.closed and curr_game_round == game_para.game_round:
		TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.AdventureContinue)
		await director.close_show(true)
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.AdventureContinue)
	if is_inside_tree() and not is_queued_for_deletion():
		super(glo_pos)
