## 乔录制专用的正式熔炉入口；隔离存档、走原选卡流程，不修改正式关卡或生命数值。
extends RefCounted

## 复用已有的音频静默与正式场景退出流程。
const BaseStage = preload("res://tests/adventure/john_acceptance_stage.gd")
## 正式演员共享光照材质，用其真实绑定情况确认演员没有走 IsShow 绕路。
const ACTOR_SHADER_PATH: String = "res://shaders/adventure/wonderland/john_furnace_actor.gdshader"

## [param host] 提供树和冻结来源身份；[param low]、[param nightmare] 沿用现有画质/关卡配置。
## 返回经过正式选卡的四路11列战斗；仅在本隔离录制里暂停出怪和植物攻击。
static func open(host: Node, low: bool, nightmare: bool, combat: bool = false) -> MainGameManager:
	assert(OS.get_user_data_dir().contains("furnace-review"), "Independent furnace-review user directory required")
	if not await _quiet_output(host): return null
	Global.save_service.stop_autosave()
	var username: String = "joe-four-%s" % Time.get_ticks_usec() # 每次录制独立建档，不能触及正式玩家资料。
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	Global.config_service.optional_rendering_disabled = low
	var state: AdventureState = Global.global_game_state.adventure_state # 本次隔离冒险状态。
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	AdventureStageCatalog.mark_cleared(state, &"wonderland.frozen_tundra", StagePhaseDefinition.Kind.NORMAL)
	var selected: Array[String] = [] # 当前新档已有的合法卡牌实例。
	for snapshot: Dictionary in Global.adventure_inventory.list_cards(): # 不凭空添加不存在的卡牌。
		selected.append(str(snapshot["uid"]))
	assert(Global.adventure_inventory.set_deck(selected))
	var stage_index: int = AdventureStageRegistry.JOHN_FURNACE # 正式熔炉注册号，不另建离线布景。
	var stage: StageDefinition = AdventureStageCatalog.load_stage(stage_index) # 正式关卡定义。
	var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NIGHTMARE if nightmare else StagePhaseDefinition.Kind.NORMAL) # 原生阶段配置。
	assert(AdventureSession._start_battle_attempt(stage_index, stage, phase))
	while not is_instance_valid(Global.main_game):
		await host.get_tree().process_frame
	var battle: MainGameManager = Global.main_game # 被正式切场协议接纳的战斗。
	while battle.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not battle.card_manager.is_norm_appeared:
		await host.get_tree().process_frame
	var chooser: CardSlotNorm = battle.card_manager.card_slot_norm # 现有选卡界面。
	for uid: String in state.selected_card_uids: # 使用正常候选按钮提交本次卡组。
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(uid) # 卡牌实例对应的界面候选。
		assert(candidate != null)
		candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while battle.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await host.get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	battle.zombie_manager.zombie_wave_manager.suspend_advancement(&"joe_four_acceptance")
	if not combat: battle.day_suns_manager.pause_day_sun()
	assert(battle.board.extent == Vector2i(4, 11))
	assert(battle.has_node("FurnaceDirector"), "Capture must use the actual furnace scene")
	print("JOE_FORMAL_STAGE index=", stage_index, " scene=", battle.scene_file_path, " board=", battle.board.extent)
	for row: int in range(4): # 四条真实钢铁栈桥。
		for col: int in [1, 3, 5]: # 前场三个错开列位保留技能入射和屏障空间。
			var cell: PlantCell = battle.board.cell_at(Vector2i(row, col)) # 正式棋盘格。
			var plant: Plant000Base = cell.create_plant(CharacterRegistry.PlantType.P001PeaShooterSingle, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup) # 场景预置沿正常登记入场，不冒充玩家点卡。
			assert(is_instance_valid(plant) and not plant.is_show)
			var attack: AttackComponentBase = plant.get_node_or_null("AttackComponent") as AttackComponentBase # 只停本录制的射击组件，防止长招期间杀死光照演员。
			assert(attack != null)
			if not combat: attack.disable_component(ComponentNormBase.E_IsEnableFactor.InitType)
	var actors: Array[Zombie000Base] = [] # 两名普通出战演员，光照接入完全沿用生成信号。
	var species: Array[CharacterRegistry.ZombieType] = [CharacterRegistry.ZombieType.Z001Norm, CharacterRegistry.ZombieType.Z005Bucket] # 有机皮肤与铁器各一名。
	for index: int in range(2): # 放在后三列且避开乔的主要身体区域。
		var lane: int = index * 2 # 分别使用第一路与第三路。
		var foot: Vector2 = battle.board.cell_at(Vector2i(lane, 10)).get_spawn_global_position() # 最后列的实际世界脚点。
		var zombie: Zombie000Base = battle.zombie_manager.create_skill_zombie(species[index], lane, foot.x) # IsNorm原生登记，不伪造展示身份。
		assert(is_instance_valid(zombie) and not zombie.is_show)
		if not combat: zombie.move_component.set_move_rate_source(host.get_instance_id(), 0.0)
		actors.append(zombie)
	await host.get_tree().create_timer(0.45).timeout
	var diagnosed: bool = false # 本次入口最多输出一份失败证据，且同时覆盖普通与铁桶。
	for zombie: Zombie000Base in actors: # 实测有机与金属绘制裁片都接受正式熔炉光材质。
		var parts: int = _lit_parts(zombie) # 当前演员实际绑定的受光裁片数。
		if parts <= 0 and not diagnosed:
			_lighting_summary(actors)
			diagnosed = true
		assert(parts > 0, "Native zombie did not bind furnace actor lighting")
		print("JOE_NATIVE_ACTOR type=", zombie.zombie_type, " lit_parts=", parts, " feet=", zombie.global_position)
	print("JOE_NATIVE_SCENE ", JSON.stringify(actor_counts(battle)), " plants_attack_disabled_for_capture=", not combat, " zombies_movement_only_paused=", not combat)
	return battle

## [param host]只等待启动器确认本PID的设备会话静音；成功前不加载关卡或播放关卡声音。
static func _quiet_output(host: Node) -> bool:
	var path: String = "" # 普通无声Dummy验收无需设备会话门禁。
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--quiet-output-gate="): path = argument.trim_prefix("--quiet-output-gate=")
	if path.is_empty(): return true
	assert(path.is_absolute_path() and path.contains("furnace-review"))
	var deadline: int = Time.get_ticks_msec() + 10000 # 外部静音失败只能退出，不能降级出声。
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(path):
			var confirmation: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) # 只读本次新目录的完整确认。
			if confirmation is Dictionary and int(confirmation.get("pid", -1)) == OS.get_process_id() and bool(confirmation.get("session_muted", false)):
				return true
			break
		await host.get_tree().process_frame
	push_error("Test output session was not confirmed muted")
	host.get_tree().quit(1)
	return false

## [param host]、[param battle] 复用原验收退出；战斗销毁会一并清除本次冻结来源。
static func close(host: Node, battle: MainGameManager) -> void:
	await BaseStage.close(host, battle)

## [param battle] 为正式熔炉；使用第4路第10列的零起始脚点，身体高度由角色自身保持270。
static func spawn_joe(battle: MainGameManager) -> Node2D:
	var feet: Vector2 = battle.board.cell_at(Vector2i(3, 9)).get_spawn_global_position() # 右下角保留星爆与后三列上方的可读空间。
	return _boss(battle, CharacterRegistry.ZombieBossType.ZB009Joe, feet)

## 在 [param battle] 中按原注册表将约翰放到 [param feet] 同一脚点；入口负责顺序显隐比较。
static func comparison(battle: MainGameManager, feet: Vector2) -> Node2D:
	return _boss(battle, CharacterRegistry.ZombieBossType.ZB008John, feet)

## 从 [param kind] 的正式注册场景实例化，加入 [param battle] 后固定到 [param feet]。
static func _boss(battle: MainGameManager, kind: CharacterRegistry.ZombieBossType, feet: Vector2) -> Node2D:
	var scene: PackedScene = Global.character_registry.get_zombie_boss_info(kind, CharacterRegistry.ZombieBossInfoAttribute.BossScenes) # 惰性正式场景获取入口。
	assert(scene != null)
	var boss: Node2D = scene.instantiate() # 当前录制唯一拥有的对应Boss实例。
	if boss.get("combat_enabled") != null: boss.set("combat_enabled", false)
	boss.set("character_init_type", Character000Base.E_CharacterInitType.IsShow)
	battle.zombie_manager.zombie_boss_root.add_child(boss)
	boss.global_position = feet
	boss.z_index = 15
	return boss

## 返回 [param battle] 当前仍活跃的原生植物与僵尸数量，给资源报告提供场景变化语境。
static func actor_counts(battle: MainGameManager) -> Dictionary:
	var plants: int = 0 # 按棋盘现存占位统计，包含正常动画中的演员。
	var zombies: int = 0 # 只数原生登记僵尸，不数表现控制器拥有的巨人幻影。
	for cell: PlantCell in battle.board.cells(): # 棋盘为植物占位的权威入口。
		plants += cell.living_plants().size()
	for zombie: Zombie000Base in battle.zombie_manager.all_zombies_1d: # 只读取仍存活且未排队释放的角色。
		if is_instance_valid(zombie) and not zombie.is_death and not zombie.is_queued_for_deletion():
			zombies += 1
	return {"plants": plants, "zombies": zombies}

## 返回 [param actor] 实际使用原熔炉共享材质的 Sprite2D 裁片数量，不修改任何材质。
static func _lit_parts(actor: Character000Base) -> int:
	var count: int = 0 # 当前可确认的真实受光裁片数。
	for child: Node in actor.body.find_children("*", "Sprite2D", true, false): # 沿用原演员光登记时的绘制树范围。
		var sprite: Sprite2D = child as Sprite2D # 普通骨骼裁片。
		var shader: ShaderMaterial = sprite.material as ShaderMaterial # 特殊自有材质不算作本次共享光的证据。
		if shader != null and shader.shader != null and shader.shader.resource_path == ACTOR_SHADER_PATH:
			count += 1
	return count

## 只读汇总 [param actors] 的原生材质路由；失败时打印一次，绝不替换材质或放宽受光断言。
static func _lighting_summary(actors: Array[Zombie000Base]) -> void:
	var summary: Array[Dictionary] = [] # 两个演员共用一次日志，避免第一处断言遮住第二个演员证据。
	for actor: Zombie000Base in actors: # 按相同过滤条件归组，保留代表裁片路径而非逐片刷屏。
		var groups: Dictionary = {} # 键为完整过滤条件，值记录裁片数量、可见数量和少量路径。
		for child: Node in actor.body.find_children("*", "Sprite2D", true, false): # 与正式适配和受光计数使用同一范围。
			var sprite: Sprite2D = child as Sprite2D # 本次只读检查的原生骨骼裁片。
			var material_info: Dictionary = _material_summary(sprite.material) # 保留自有材质类型与着色器路径。
			var conditions: Dictionary = {"texture_type": sprite.texture.get_class() if sprite.texture != null else "null", "material_type": material_info["type"], "material_shader_path": material_info["shader_path"], "use_parent_material": sprite.use_parent_material, "region_enabled": sprite.region_enabled, "hframes": sprite.hframes, "vframes": sprite.vframes} # 正式演员光的各项过滤输入。
			var signature: String = JSON.stringify(conditions) # 相同过滤条件合并为一个条目。
			if not groups.has(signature):
				conditions["count"] = 0
				conditions["visible_count"] = 0
				conditions["sample_paths"] = []
				groups[signature] = conditions
			var group: Dictionary = groups[signature] # 引用同一归组字典，仅更新诊断统计。
			group["count"] = int(group["count"]) + 1
			group["visible_count"] = int(group["visible_count"]) + int(sprite.is_visible_in_tree())
			if group["sample_paths"].size() < 3:
				group["sample_paths"].append(str(actor.body.get_path_to(sprite)))
		summary.append({"zombie_type": actor.zombie_type, "is_show": actor.is_show, "lit_parts": _lit_parts(actor), "body_material": _material_summary(actor.body.material), "show_status_tints": actor.body.show_status_tints, "sprite_groups": groups.values()})
	print("JOE_NATIVE_LIGHT_DIAGNOSTIC ", JSON.stringify(summary))

## 返回 [param material] 的实际类型与着色器路径；空材质也明确记录，保持纯读取。
static func _material_summary(material: Material) -> Dictionary:
	var shader_material: ShaderMaterial = material as ShaderMaterial # 只有着色器材质才读取 shader 资源。
	var shader_path: String = "" # 非着色器材质及空着色器没有路径。
	if shader_material != null and shader_material.shader != null:
		shader_path = shader_material.shader.resource_path
	return {"type": material.get_class() if material != null else "null", "resource_path": material.resource_path if material != null else "", "shader_path": shader_path}

## [param host] 按自然帧等待并采图；同一脚点与镜头验证两个Boss的实际比例。
static func compare_size(host: Node, battle: MainGameManager, joe: Node2D, presentation: Node2D, metrics: RefCounted) -> void:
	await host.call("_wait", 1.0)
	if not str(host.get("_shots_dir")).is_empty():
		host.call("_save_shot", "joe_height_270_same_feet.png")
	var john: Node2D = comparison(battle, joe.global_position) # 注册表中的310世界像素约翰。
	metrics.watch_node(john, &"john_comparison")
	joe.visible = false
	await host.call("_wait", 1.0)
	var controller: Node2D = john.get_node("Body/JohnPresentation") as Node2D # 读取约翰自己的正式尺寸字段。
	assert(is_equal_approx(float(controller.get("body_height")), 310.0) and john.global_position.is_equal_approx(joe.global_position))
	if not str(host.get("_shots_dir")).is_empty():
		host.call("_save_shot", "john_height_310_same_feet.png")
	print("JOE_SIZE_COMPARISON joe=", presentation.get("body_height"), " john=", controller.get("body_height"), " same_feet=", john.global_position)
	john.queue_free()
	joe.visible = true
	await host.call("_wait", 0.5)
