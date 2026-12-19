## 花园飞艇正式战斗入口；独立编辑器预览不改变安息平原或现有玩家存档。
extends MainGameManager

## A11 专属的实体与素材按需加载，本战场关闭时释放场景引用。
const A11_MISSILE_PATH := "res://scenes/bullet/a11_missile.tscn"
## 保存本战场已接纳的 A11 资源，连续发射复用同一份场景资源。
var _a11_missile_scene: PackedScene
## 只在公爵实际已倒下且等候最后轰炸时保持原领场身份。
var _sky_duke_finale: WeakRef
## 登记音乐接管时的战斗轮次。
var _finale_music_round := -1
## 登记音乐接管时的冒险阶段，续战可以开启新的战斗曲。
var _finale_music_phase: StagePhaseDefinition
## 公爵已经完全消隐，本场主曲和结算音乐保持停止。
var _finale_music_cut := false

## 仅无正式游戏参数时构建隔离的普通关预览，地图进入继续使用 AdventureSession。
func set_game_para() -> void:
	if Global.game_para == null and game_para == null:
		var stage: StageDefinition = AdventureStageRegistry.resolve(AdventureStageRegistry.GARDEN_AIRSHIP) # 本关独立配置。
		var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(
			stage, StagePhaseDefinition.Kind.NORMAL) # 编辑器预览不消耗钥匙。
		if stage != null and phase != null:
			game_para = AdventureBattleEnvironmentAdapter.build(stage, phase)
			if game_para != null:
				game_para.look_show_zombie = false # 直开显示正式棋盘，不播放预览选卡。
				preview_stage = stage
				preview_return_scene = "res://scenes/adventure/wonderland_map.tscn"
	super()


## 在 [param duke] 发出原生死亡通知之前登记待退场身份，保持已播放的 Boss 曲。
func begin_sky_duke_finale(duke: ZB000Base) -> void:
	_sky_duke_finale = weakref(duke)
	_finale_music_round = curr_game_round
	_finale_music_phase = AdventureSession.get_active_phase(game_para)
	_finale_music_cut = false


## [param duke] 的透明帧直接停掉当局音乐。同一轮的胜利乐不重新起播。
func cut_sky_duke_music(duke: ZB000Base) -> void:
	if _finale_music_cut or not _same_finale_music_context() or _sky_duke_finale.get_ref() != duke:
		return
	_finale_music_cut = true
	SoundManager.stop_music()


## 播放死亡演出时保持原曲时间位置，退场之后保持本轮安静。
func refresh_battle_bgm() -> void:
	if _same_finale_music_context() and (_finale_music_cut or is_instance_valid(_sky_duke_finale.get_ref())):
		return
	super.refresh_battle_bgm()


## 供全局音乐路由判断本场是否已经切停，包含穿过音效池的结算乐段。
func is_battle_music_cut() -> bool:
	return _finale_music_cut and _same_finale_music_context()


## 只有原登记的战场轮次及阶段仍拥有该音乐接管。
func _same_finale_music_context() -> bool:
	return _sky_duke_finale != null and _finale_music_round == curr_game_round \
		and _finale_music_phase == AdventureSession.get_active_phase(game_para)


## [param zombie] 在公爵已战败等待末发时到达左端，按末轮轰炸处理。
func on_zombie_go_home(zombie: Zombie000Base) -> void:
	var duke := _sky_duke_finale.get_ref() as ZB000Base if _sky_duke_finale != null else null
	if duke != null and zombie_manager.allows_boss_defeat_presentation(duke):
		zombie.retire_from_battle(true)
		return
	super.on_zombie_go_home(zombie)


## 在活动甲板发射 A11。[param lane] 为零起始攻击行，[param origin] 为初始弹身中心的世界坐标。
## [param toward_right] 选择水平飞行方向，[param launcher] 仅用于战斗伤害归因。
## [param launch_delay] 为大招逐次点火预留时间，默认立即发射。
## 返回已登记到普通弹体层的真实导弹，不可发射时返回 null。
func launch_a11_missile(lane: int, origin: Vector2, toward_right: bool = false,
		launcher: Character000Base = null, launch_delay: float = 0.0) -> Node2D:
	var phase: StagePhaseDefinition = AdventureSession.get_active_phase(game_para) # 确认仍处于当前战斗阶段。
	if not AdventureZombieTierAbility.battle_context_active(self, curr_game_round, phase) \
			or not origin.is_finite() or board == null or not board.configured \
			or not zombie_manager.is_lane_open(lane) or not is_instance_valid(bullets) or bullets.is_queued_for_deletion():
		return null
	if _a11_missile_scene == null:
		_a11_missile_scene = load(A11_MISSILE_PATH)
	if _a11_missile_scene == null:
		return null
	var missile: Node2D = _a11_missile_scene.instantiate() # 实体脱离发射者，由关卡弹体层管理。
	var quality: int = world_wind.quality_mode if is_instance_valid(world_wind) else 0 # 沿用关卡自己的高低档。
	var reduced: bool = quality == 1 or (quality == 0 and OS.has_feature("mobile")) \
		or (is_instance_valid(Global.config_service) and Global.config_service.optional_rendering_disabled) # 兼容档只精简美术。
	missile.configure(self, lane, origin, toward_right, launcher, reduced, launch_delay)
	ProjectileRuntime.attach(bullets, missile)
	return missile
