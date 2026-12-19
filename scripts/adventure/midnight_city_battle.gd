## 不日城的正式战斗入口；沿用原生种植、波次、僵王、胜负及冒险结算。
extends MainGameManager

## 本关载体几何，棋盘、承载面与失守边界共用。
const Deck := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")
## 通用失败流程中只替换本关演出。
const ConvoyBreach := preload("res://scripts/adventure/midnight_city/city_convoy_breach.gd")
## 不夜城的本地 HUD 材质控制器，原生战斗初始化与状态仍由基类持有。
const CityHud := preload("res://scripts/adventure/midnight_city/midnight_city_hud.gd")

## 城市材质随正式场景准备，编辑器直接进入仍由场景正常读取。
const CityWorld := preload("res://scripts/adventure/midnight_city/city_world_3d.gd")
## 只取本关遭遇配置的脚本身份和路径，不在地图或启动期持有其演出。
const HeartConfig := preload("res://scripts/adventure/midnight_city/heart/heart_config.gd")
## 本关开局已核对过的三阶陆地原型。气球和巨人的粒子节点实例化时会消耗随机数，
## 仍由真实出场流程创建。此表只限制树外准备，绝不修改波表的抽选范围。
const CITY_OPENING: Array[CharacterRegistry.ZombieType] = [
	CharacterRegistry.ZombieType.Z001Norm, CharacterRegistry.ZombieType.Z005Bucket,
	CharacterRegistry.ZombieType.Z047UrbanDancer, CharacterRegistry.ZombieType.Z048UrbanPole,
	CharacterRegistry.ZombieType.Z049UrbanPaper, CharacterRegistry.ZombieType.Z046UrbanJackson,
]
## 开局敌人与首领援军共用树外外观准备器和既有本局外观缓存。
const OpeningAssets := preload("res://scripts/character/zombie_boss/shared/furnace_boss_support_assets.gd")
## 白爵士场景由注册表的战场租约持有，导演脚本的局部引用随棋盘释放。
var _heart_direction: GDScript
## 在本关租约已持有的场景中只读查询原动画，路径失配时保留角色自备流程。
const DUKE_LIBRARY := "res://scenes/character/zombie_boss/white_duke_visual.tscn::JacksonNativeLibrary"
## 与战场图集和召唤资源共用现有的可分帧工作额度。
const Preparation := preload("res://scripts/character/zombie_boss/shared/furnace_preparation_budget.gd")
## 分帧深复制的原版动作，第一次白爵士登记后转交给角色，绝不复用已修改的关键帧。
var _duke_clips: Dictionary[Animation, Animation] = {}
## 单场只发起一次非阻塞准备。资源未齐时角色工厂仍按原路径获取。
var _heart_requested := false
## 与转场、战场共用分帧队列和超时策略。首领的准备不阻塞必要资源的交付。
const ResourceBatch := preload("res://scripts/ui/transitions/resource_load_batch.gd")


## 只为第一幅完整画面申领必需资源，后程首领不参与转场超时判断。
static func get_initial_resource_paths() -> PackedStringArray:
	return CityWorld.initial_material_paths()


## 先等城市完整，选卡的出现与后程首领无关。
func _ready() -> void:
	# 继续使用 SceneTransition 的揭幕屏障。模型未齐时不启动选卡、波次或首领准备。
	_initializing_visuals = true
	var environment: Node = $CanvasLayerBG/MidnightCityEnvironment # 本关环境，预览时已同步完成。
	if not await environment.prepare_for_selection():
		return
	_initializing_visuals = false
	if has_meta(&"prepared_resources") and DisplayServer.get_name() != "headless":
		_prepare_encounter(AdventureCombatAccess.phase_for(game_para))
	var skin := CityHud.new() # 只属于本关的原生 HUD 换肤。
	skin.name = &"MidnightCityHud"
	add_child(skin)
	skin.setup(self)
	await super()


## [param glo_pos] 原样交给战斗胜利逻辑。普通阶段结算成功、确有续战选项时才准备后程角色。
func create_trophy(glo_pos: Vector2) -> void:
	super(glo_pos)
	if not is_inside_tree() or is_queued_for_deletion() or DisplayServer.get_name() == "headless":
		return
	if AdventureSession.owns_battle(game_para) and AdventureSession.can_offer_nightmare():
		_prepare_encounter(AdventureStageCatalog.find_phase(AdventureSession.active_stage, StagePhaseDefinition.Kind.NIGHTMARE))


## [param phase] 是已入场的阶段或已开放的续战阶段。不推迟选卡、结算或续战。
func _prepare_encounter(phase: StagePhaseDefinition) -> void:
	if phase == null or _heart_requested:
		return
	var paths := PackedStringArray() # 只申领都市之心配置实际使用的根资源。
	for encounter: BossEncounterDefinition in phase.boss_encounters: # 普通白爵士不使用这套演出。
		if encounter == null or not encounter.skill_configuration is HeartConfig:
			continue
		var info: Dictionary = CharacterRegistry.ZombieBossInfo[encounter.boss_type] # 与工厂共用注册表。
		paths.append(info[CharacterRegistry.ZombieBossInfoAttribute.BossScenes])
		# 舞台和肖像都是导演的原有依赖，拆开以免一帧内同步读完美术和脚本。
		paths.append("res://scripts/adventure/midnight_city/heart/heart_stage.gd")
		paths.append("res://scripts/adventure/midnight_city/heart/heart_pose.gd")
		paths.append(HeartConfig.DIRECTION_PATH)
	if paths.is_empty():
		return
	_heart_requested = true
	var batch := ResourceBatch.new() # 本局仅存活到此次准备结束。
	if batch.start(paths) != OK:
		batch.abandon()
		return
	tree_exiting.connect(batch.abandon, CONNECT_ONE_SHOT)
	while true:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion() or Global.main_game != self:
			break
		var status := batch.poll(Preparation.current(self), &"city_stage") # 沿用战场预算。
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_heart_direction = batch.get_resource(HeartConfig.DIRECTION_PATH) as GDScript
			if _heart_direction != null:
				Global.character_registry.retain_prepared_battle(self, batch.resources)
				if zombie_manager.get_living_bosses().is_empty():
					_prepare_heart_assets()
		break
	if tree_exiting.is_connected(batch.abandon):
		tree_exiting.disconnect(batch.abandon)
	batch.abandon()


## 噩梦直入或续战时，每帧登记一个着色器或准备一个动画副本。镜头和演出仍由遭遇开始时创建。
func _prepare_heart_assets() -> void:
	var tasks: Array[Resource] = [] # 保持着色器的登记顺序。
	tasks.assign(_heart_direction.call(&"stage_shaders"))
	var source := _duke_library() # 没有缓存的模型时保留原来的角色创建路径。
	if source != null:
		zombie_manager.boss_member_registered.connect(_give_duke_clips)
		for key: StringName in source.get_animation_list(): # 仅取原资源，角色仍在正式入场时实例化。
			tasks.append(source.get_animation(key))
	for task: Resource in tasks: # 单个动作的关键帧深复制不可拆断。
		while true:
			await get_tree().process_frame
			if not is_inside_tree() or is_queued_for_deletion():
				return
			if task is Animation and not zombie_manager.boss_member_registered.is_connected(_give_duke_clips):
				return
			var work := Preparation.current(self) # 与当帧其他可延迟工作共用准备额度。
			if Preparation.allowance(work, &"city_stage") <= 0:
				continue
			var started := Time.get_ticks_usec() # 单次登记或复制的实际耗时。
			if task is Shader:
				task.get_rid()
			elif task is Animation:
				var animation := task as Animation # 仅按原动画引用交付该副本。
				_duke_clips[animation] = animation.duplicate(true)
			Preparation.charge(work, started)
			break


## 只查询模型随本场交付的动画库。子资源改名或未缓存时，不发出任何新请求。
func _duke_library() -> AnimationLibrary:
	return ResourceLoader.get_cached_ref(DUKE_LIBRARY) as AnimationLibrary


## 工厂正式登记 [param member] 后才交付。缺失部分由角色在原时点自行补齐。
func _give_duke_clips(member: ZB000Base) -> void:
	if not member is ZB003WhiteDuke or member.is_inside_tree():
		return
	var visual := member.get_node_or_null(^"Body/WhiteDukeVisual") as WhiteDukeVisual # 已创建但尚未执行就绪。
	if visual == null:
		return
	zombie_manager.boss_member_registered.disconnect(_give_duke_clips)
	visual.accept_prepared_clips(_duke_clips)
	_duke_clips = {}


## 卡组确认后才按真实出战卡准备。选卡收起、镜头和准备倒数仍由原生流程立即接管。
func choosed_card_start_game() -> void:
	if main_game_progress == E_MainGameProgress.CHOOSE_CARD and DisplayServer.get_name() != "headless" \
			and is_instance_valid(card_manager.card_slot_battle):
		_prepare_deployment()
	await super()


## 只借用当前战斗的注册表租约，每帧至多解析一项。原生倒数结束时仍未准备的场景按需获取。
func _prepare_deployment() -> void:
	var species: Array[int] = [] # 同一植物的不同卡实例共用初始场景。
	for card: Card in card_manager.card_slot_battle.curr_cards: # 此时卡组已由冒险确认。
		if not is_instance_valid(card) or card.card_reference == null:
			continue
		var ref := card.card_reference # 只读取身份，不改配方和冷却。
		if ref.card_type != ResourceCardReference.CardType.Plant:
			continue
		var id := int(CharacterRegistry.PlantType.P999Imitater) if ref.is_imitater else int(ref.content_id) # 与正式种植工厂一致。
		if id not in species and CharacterRegistry.PlantInfo.has(id):
			species.append(id)
	if species.is_empty():
		return
	var clips: ResourceBatch # 只持有当前物种的动画，母场景接手后释放批次。
	var index := 0 # 先按卡槽顺序获取场景，再各用一帧准备种植特效和启动首波任务。
	while true:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion() or Global.main_game != self or main_game_progress != E_MainGameProgress.PREPARE:
			return
		var work := Preparation.current(self) # 与其余准备任务共用本帧额度。
		if clips != null and clips.is_running():
			clips.poll(work, &"city_cards")
			continue
		if Preparation.allowance(work, &"city_cards") <= 0:
			continue
		var started := Time.get_ticks_usec() # 只记同步读取、材质登记和首波批次启动的开销。
		if index < species.size():
			if clips == null:
				var scene: String = CharacterRegistry.PlantInfo[species[index]].get(CharacterRegistry.PlantInfoAttribute.PlantScenes, "") # 不实例化植物。
				var inputs := ResourceBatch.animation_inputs(scene) # 多套动作同帧解析会挤占收卡与镜头动画。
				if not inputs.is_empty():
					clips = ResourceBatch.new(true) # 不产生跨出倒计时的后台任务。
					if clips.start(inputs) == OK and clips.is_running():
						Preparation.charge(work, started)
						continue
			Global.character_registry.get_plant_scene(species[index])
			clips = null
		elif index == species.size():
			_prepare_soil_materials(SceneRegistry.PLANT_START_EFFECT)
		else:
			_prepare_debut()
			Preparation.charge(work, started)
			return
		Preparation.charge(work, started)
		index += 1


## 只登记 [param scene] 中随场景交付的粒子材质。创建粒子节点会提前消耗随机数，影响后续波次。
func _prepare_soil_materials(scene: PackedScene) -> void:
	if scene == null:
		return
	var state := scene.get_state() # 读取原场景的材质属性，不复制节点或触发脚本。
	for i: int in state.get_node_count(): # 陆地落地特效中的粒子发射器。
		if state.get_node_type(i) != &"GPUParticles2D":
			continue
		for j: int in state.get_node_property_count(i): # 画布材质与粒子运动材质均由原场景持有。
			if state.get_node_property_name(i, j) in [&"material", &"process_material"]:
				var material := state.get_node_property_value(i, j) as Material # 未指定的属性由原生流程处理。
				if material != null:
					material.get_rid()


## 在首面旗帜以内收集普通池和固定增援。只读权重，不调用出怪规划器或消耗随机数。
func _prepare_debut() -> void:
	var profile := AdventureSession.get_active_wave_profile(game_para) # 直入噩梦读取噩梦阶段。
	if profile == null:
		return
	var roster: Array[CharacterRegistry.ZombieType] = [] # 先准备首波，再按波表顺序准备城区敌人。
	var last := mini(10, profile.wave_count) # 最多覆盖首十波，改短关卡时不跨越首面旗帜。
	for flag: int in profile.flag_waves: # 旗帜配置无需排序。
		last = mini(last, flag)
	for band: WaveBandDefinition in profile.bands: # 普通池可以单独覆盖某一类敌人的等阶。
		if band == null or band.first_wave > last:
			continue
		for kind: CharacterRegistry.ZombieType in band.zombie_weights: # 限于已核对的正权重种类。
			if kind not in CITY_OPENING or kind in roster or band.zombie_weights[kind] <= 0:
				continue
			var tiers: Dictionary = band.species_tier_weights.get(kind, band.tier_weights) # 与真实波次相同的覆盖顺序。
			if int(tiers.get(OpeningAssets.TIER, 0)) > 0:
				roster.append(kind)
	for group: WaveSpawnGroup in profile.scheduled_spawns: # 固定增援使用本组独立的等阶权重。
		if group == null or group.wave > last or group.tier_weights.get(OpeningAssets.TIER, 0) <= 0:
			continue
		for kind: CharacterRegistry.ZombieType in group.zombie_weights: # 同种类只准备一次。
			if kind in CITY_OPENING and kind not in roster and group.zombie_weights[kind] > 0:
				roster.append(kind)
	if roster.is_empty():
		return
	var job := OpeningAssets.new() # 树外样本只向本局现有外观表发布；不登记为自然波次。
	if job.begin(roster, OpeningAssets.TIER) != OK:
		job.stop()
		return
	tree_exiting.connect(job.stop, CONNECT_ONE_SHOT)
	while true:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		if is_queued_for_deletion() or Global.main_game != self or main_game_progress != E_MainGameProgress.PREPARE:
			break
		if job.advance(zombie_manager) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			break
	tree_exiting.disconnect(job.stop)
	job.stop()


## 地图进入使用已接纳的 AdventureSession 参数；编辑器直开构造不落玩家进度的普通阶段预览。
func set_game_para() -> void:
	if Global.game_para == null and game_para == null:
		var stage: StageDefinition = AdventureStageRegistry.resolve(AdventureStageRegistry.MIDNIGHT_CITY) # 本关独立配置副本。
		if stage != null:
			var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL) # 直开固定普通阶段。
			if phase != null:
				game_para = AdventureBattleEnvironmentAdapter.build(stage, phase)
				if game_para != null:
					game_para.look_show_zombie = false # 编辑器直接呈现车顶棋盘，正式入口仍保留原生选卡。
					preview_stage = stage
					preview_return_scene = stage.return_scene
	super()
	if game_para==null:
		return
	# 四行共用的接桥中段容纳白爵士的真实身体与受击盒。
	game_para.boss_spawn_position=Vector2(1230.0,Deck.foot(1,0).y)
	game_para.is_lawn_mover=false
	var collision := get_node_or_null(^"CanvasLayerBG/Background/Home/Area2DHome/CollisionShape2D") as CollisionShape2D # 原生失败接触区。
	if collision!=null:
		var shape := ConvexPolygonShape2D.new() # 只替换边界，仍由 MainGameHome 接纳失守。
		shape.points=Deck.breach_polygon()
		collision.position=Vector2.ZERO
		collision.shape=shape

## [param zombie] 留在实际入侵控制舱的位置，基类持有唯一失败结算。
func _play_breach_presentation(zombie: Zombie000Base) -> void:
	await ConvoyBreach.play(self,zombie,get_node_or_null(^"CanvasLayerBG/MidnightCityEnvironment"))
