## 苍穹公爵通过共用僵王生命与阶段机制驱动蓝、红两套形态。
extends ZB000Base
class_name ZB007SkyDuke

## [param action] 为已经就绪并开始播放的动作名。
signal action_started(action: StringName)
## [param action] 标识越过发令或人物消失时点的动作，供上层技能连接。
signal action_cue(action: StringName)
## [param action] 为已经播放完整时间轴的单次动作名。
signal action_finished(action: StringName)
## 转阶段离场后重新触发带领机蒙版的开场召唤。
signal opening_replayed

## 图集播放器挂在身体节点下，身体受击颜色沿用既有合成。
const Visual = preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_visual.gd")
## 只有进入正式花园飞艇战场后实例化行动树，图鉴不运行战斗。
const ActionTree := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_action_tree.gd")
## 死亡阶段复用自毁战机和原爆炸池，周身风暴使用独立的大片风切画层。
const FinaleBarrage := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_crash_wave.gd")
const FinaleStorm := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_finale_storm.gd")
## 本体完全消隐时，交给战场继续播放的裂光及沉降余尘。
const FinaleDepartureFlash := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_finale_departure_flash.gd")
## 有实弹、载具及移动甲板的正式兼容战场。
const AIRSHIP_BOARD := &"wonderland.garden_airship"
## 原画异常未发出命令时仍交付完整编队。
const COMMAND_FALLBACK := 1.65
## 兜底必须留出末轮空坠、慢速传送和备用发令的时间。
const DEFEAT_TIMEOUT := COMMAND_FALLBACK + FinaleBarrage.FINALE_LAST_ARRIVAL + 3.25
## 公爵的本体纵跨出生行及其相邻上下两行。
const OCCUPIED_ROWS := 3
## 原待机首帧在 Body 局部坐标中的可见高度，单位为像素。
const IDLE_ART_HEIGHT := 187.68
## 同一帧在 Body 局部坐标中的可见中心 Y，单位为像素。
const IDLE_ART_CENTER_Y := -110.98
## 头顶血量标签与标准待机轮廓的间距，单位为战场像素。
const HEALTH_LABEL_GAP := 12.0
## 二阶段最暗时保留少量原画亮度，让发光部位仍能勾出轮廓。
const PHASE_TWO_MIN_BRIGHTNESS := 0.14
## 二阶段从亮到暗及从暗到亮各用 1.95 战斗秒。
const PHASE_TWO_BREATH_HALF_SECONDS := 1.95

## 本体的表现节点，动画位移不会改变血条、碰撞和逻辑站位。
@onready var _visual: Visual = $Body/SkyDukeVisual
## 一列三行的受击范围，由出场格子的宽度和当前棋盘行距确定。缺少棋盘时沿用场景配置。
var _footprint := Vector2.ZERO
## 正式战斗才持有的技能时钟。
var _actions: ActionTree
## 恢复生命的同帧不重放入场召唤。
var _restored := false
## 入场透明段暂时关闭原生受击区，显形关键帧恢复。
var _arrival_pending := false
## 半血转场期间先保留蓝色形态，红色显形才正式提交二阶段。
var _phase_shift_pending := false
## 正式遭遇自带的生命下限，红色显形时恢复。
var _pre_shift_hp_floor := 0
## 确保死亡关键帧与回退计时只交付一次结算。
var _departure_pending := false
## 死亡演出仍属于原登记战场，读取正式结算许可。
var _death_game: MainGameManager
## 专属主体及战场撕裂风暴随实际消隐时间坍缩。
var _finale_storm: FinaleStorm
## 命令、弹幕收尾与离场各有独立的一次性交付。
var _finale_launched := false
var _finale_finished := false
var _teleport_finished := false


## 独立遭遇可调整行动和运输舰数量，或启用二阶段定时俯冲。
const EncounterRules = preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_encounter_rules.gd")
## 由遭遇工厂在入树前安装，交给实际战场行动树读取。
var _encounter_rules: Resource


## [param configuration] 为公爵专用资源或通用技能配置；拒绝无效数值。
func install_skill_configuration(configuration: Resource) -> bool:
	if configuration is EncounterRules:
		if not is_finite(configuration.action_interval) or configuration.action_interval <= 0.0 \
				or not is_finite(configuration.phase_two_interval) or configuration.phase_two_interval <= 0.0 \
				or not is_finite(configuration.phase_two_crash_interval) or configuration.phase_two_crash_interval < 0.0 \
				or configuration.transport_count < 0 or configuration.transport_count > 4:
			return false
		_encounter_rules = configuration.duplicate(true)
		return true
	return super.install_skill_configuration(configuration)


## [param key] 指定行动或俯冲间隔；未覆盖的字段使用 [param fallback] 或通用配置。
func skill_float(key: String, fallback: float) -> float:
	if _encounter_rules != null:
		if key == "interval":
			return _encounter_rules.action_interval
		if key == "phase_two_interval":
			return _encounter_rules.phase_two_interval
		if key == "phase_two_crash_interval":
			return _encounter_rules.phase_two_crash_interval
	return super.skill_float(key, fallback)


## [param key] 指定技能数量；仅替换运输舰数量，其他字段沿用 [param fallback]。
func skill_int(key: String, fallback: int) -> int:
	if key == "transports" and _encounter_rules != null:
		return _encounter_rules.transport_count
	return super.skill_int(key, fallback)


## 接入共用 Boss 初始化、行动倍率和表现事件。
func _ready() -> void:
	super._ready()
	_fit_footprint()
	signal_update_speed.connect(_visual.set_action_rate)
	_visual.set_action_rate(speed_factor_product())
	_visual.set_phase(boss_phase)
	_visual.action_started.connect(action_started.emit)
	_visual.action_cue.connect(action_cue.emit)
	_visual.action_finished.connect(action_finished.emit)
	_visual.teleport_hidden.connect(_on_finale_hidden)
	action_cue.connect(_enable_after_arrival)
	action_cue.connect(_disable_during_phase_departure)
	action_cue.connect(_on_finale_cue)
	action_finished.connect(_on_departure_finished)
	_setup_battle.call_deferred()


## 等原生工厂完成本局血量恢复，再按实际场景启用技能。
func _setup_battle() -> void:
	var game: MainGameManager = Global.main_game # 当前全局战场可能是纯展示或已退出。
	if is_death or not is_instance_valid(game) or not game.is_ancestor_of(self) \
			or character_init_type != E_CharacterInitType.IsNorm or not game.zombie_manager.is_game_running() \
			or game.board == null or game.board.board_id != AIRSHIP_BOARD:
		return
	_actions = ActionTree.new()
	_actions.name = &"SkyDukeActionTree"
	add_child(_actions)
	action_started.connect(_actions.on_action_started)
	action_cue.connect(_actions.on_action_cue)
	action_finished.connect(_actions.on_action_finished)
	_actions.phase_opening_started.connect(opening_replayed.emit)
	_actions.phase_arrival_preparing.connect(_prepare_phase_arrival)
	_pre_shift_hp_floor = hp_component.combat_minimum_hp
	if boss_phase < 2:
		# 单次超额攻击也要先落到严格低于半血的转场门槛。
		hp_component.combat_minimum_hp = maxi(_pre_shift_hp_floor,
			ceili(float(hp_component.max_hp) * phase_two_threshold_ratio) - 1)
	if not _restored:
		_arrival_pending = true
		hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		signal_status_update.emit()
	_actions.start(game, self, play_action, _restored)


## 恢复 [param remaining_hp] 时接续正常行动，两阶段继续沿用共同的生命阈值。
func restore_boss_hp(remaining_hp: int) -> void:
	_restored = true
	super.restore_boss_hp(remaining_hp)


## 当 [param action] 的反向传送显形时恢复受击及索敌。
func _enable_after_arrival(action: StringName) -> void:
	if not _arrival_pending or action != &"teleport_in" or is_death:
		return
	_arrival_pending = false
	hurt_box_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
	if _phase_shift_pending:
		_phase_shift_pending = false
		hp_component.combat_minimum_hp = _pre_shift_hp_floor
		super._enter_phase_two(true)
	signal_status_update.emit()


## [param animated] 为真实战斗触发；静默读档与无行动树的展示直接恢复阶段。
func _enter_phase_two(animated: bool) -> void:
	if _phase_shift_pending:
		return
	if animated and is_instance_valid(_actions) and _actions.queue_phase_shift():
		_phase_shift_pending = true
		return
	super._enter_phase_two(animated)


## [param action] 到达蓝色退场消隐帧后，暂时关闭真实索敌及受击框。
func _disable_during_phase_departure(action: StringName) -> void:
	if not _phase_shift_pending or action != &"teleport_out" or is_death:
		return
	_arrival_pending = true
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	signal_status_update.emit()


## 在离场和开场召唤之后预取红色入场的反向图集。
func _prepare_phase_arrival() -> void:
	_visual.set_phase(2)


## [param manager] 提供真实棋盘，返回中路末列格心在 ZombieBossRoot 下的坐标。
## 公爵固定出现在中路，[param _spawn_lane] 的常规分路建议不改变这个锚点。
func get_default_boss_spawn_position(manager: ZombieManager, _spawn_lane: int = -1) -> Vector2:
	var cell: PlantCell = _middle_end_cell(manager.main_game.board) # 花园飞艇取固定长桥的中间格。
	if cell == null:
		return super.get_default_boss_spawn_position(manager)
	return manager.zombie_boss_root.to_local(cell.get_global_rect().get_center())


## 按 [param manager] 的实际行距设置体型，然后用 [param spawn_position] 及 [param home_local_x] 完成正式定位。
## 普通生成使用中路末列，显式坐标及读档继续走既有工厂协议。
func place_boss_at_spawn(manager: ZombieManager, spawn_position: Vector2, home_local_x: float = INF) -> void:
	var board: BoardRuntime = manager.main_game.board # 提供当前战场正交行距。
	var cell: PlantCell = _middle_end_cell(board) # 体型以真实末列的格宽为准。
	if cell != null:
		_footprint = Vector2(cell.get_global_rect().size.x, board.local_pitch(cell).y * OCCUPIED_ROWS)
	if is_node_ready():
		_fit_footprint()
	super.place_boss_at_spawn(manager, spawn_position, home_local_x)


## 返回 [param board] 逻辑中路的末列格。稀疏棋盘缺末列时取该路最后一个实际地块。
func _middle_end_cell(board: BoardRuntime) -> PlantCell:
	if board == null or not board.configured:
		return null
	var middle: int = floori(board.extent.x * 0.5) # 攻击行编号从零开始。
	var last: PlantCell = board.cell_at(Vector2i(middle, board.extent.y - 1)) # 行、列地址共用棋盘权威顺序。
	if last != null:
		return last
	var cells: Array[PlantCell] = board.row_cells(middle) # 棋盘已按列排序，空洞没有占位对象。
	return cells.back() if not cells.is_empty() else null


## 由同一格心和三行高度同步本体、检测形状和头顶标签。身体保留素材原有共同锚点。
func _fit_footprint() -> void:
	var hit_area: RectangleShape2D = $HurtBoxComponent/HurtBoxReal/CollisionShape2D.shape # 本实例内的两种受击检测共享这个矩形。
	if _footprint.x > 0.0 and _footprint.y > 0.0 and not hit_area.size.is_equal_approx(_footprint):
		hit_area.size = _footprint
	var height: float = hit_area.size.y # 没有棋盘时使用 Boss 场景本身的三行高度。
	var ratio: float = height / IDLE_ART_HEIGHT # 等比缩放所有动作及身体子节点。
	body.scale = Vector2(ratio * signf(body.scale.x), ratio)
	body.pose_position = Vector2(0.0, -IDLE_ART_CENTER_Y * ratio)
	var meter: Control = $HpComponent/HpControl # 标签保持正常字号，随本体上沿调位。
	meter.position.y = -height * 0.5 - HEALTH_LABEL_GAP


## 请求一次 [param action]。动作名为 [code]command[/code]、[code]sky_order[/code]、
## [code]teleport_in[/code]、[code]teleport_out[/code] 或 [code]idle[/code]。
## 接纳时返回 true。非待机动作从待机起手，显式请求待机用于离场后的出场逻辑。
## Registration precedes _ready; obtain the packed child without using its onready alias.
func adopt_prepared_entrance(pages: Dictionary[String, Texture2D]) -> void:
	var visual: Visual = get_node(^"Body/SkyDukeVisual") as Visual
	visual.adopt_prepared_entrance(pages)


func play_action(action: StringName) -> bool:
	return is_node_ready() and not is_death and not is_queued_for_deletion() and _visual.request_action(action)

## 返回动作指势所对应的实战技能。独立动作预览没有实战技能。
func presentation_skill() -> StringName:
	return _actions.presentation_skill() if is_instance_valid(_actions) else &""


## 返回本体精灵动作的有效秒数。供舞台演出只读取样，战斗技能可使用独立的结算时钟。
func action_elapsed() -> float:
	return _visual.action_elapsed()


## 将共用的 [param phase] 映射到原画与呼吸明暗。静默恢复同样启用二阶段呼吸。
## [param _animated] 由基类控制一次性的阶段事件。
func _apply_boss_visual_phase(phase: int, _animated: bool) -> void:
	body.set_boss_phase_pulse(phase >= 2, PHASE_TWO_MIN_BRIGHTNESS, PHASE_TWO_BREATH_HALF_SECONDS)
	_visual.set_phase(phase)


## 正式遭遇等待离场演出，世界之外的通用展示继续使用原生淡出。
func delays_victory_for_defeat_presentation() -> bool:
	return is_instance_valid(_actions)


## 真战斗的掉落和奖杯均与当次离场完成帧对齐。
func drop_diamond_after_presentation() -> bool:
	return delays_victory_for_defeat_presentation()


## 死亡帧关闭普通技能，提交最后一次发令，并在轰炸及传送结束后交还胜利。
func character_death() -> void:
	if is_death:
		return
	if is_instance_valid(_actions):
		_actions.stop()
		_death_game = Global.main_game
		if forced_defeat_source.is_empty() and is_instance_valid(_death_game) \
				and _death_game.is_ancestor_of(self) and is_instance_valid(_death_game.zombie_manager) \
				and _death_game.zombie_manager.is_game_running():
			# 先登记音乐所有权，随后原生死亡信号更新存活列表时不会切回普通战斗曲。
			_death_game.begin_sky_duke_finale(self)
	super.character_death()
	if delays_victory_for_defeat_presentation():
		_departure_pending = true
		if not forced_defeat_source.is_empty() or not _has_finale_permit():
			_force_finish_departure()
			return
		_finale_storm = FinaleStorm.new()
		_finale_storm.configure(self)
		_visual.add_child(_finale_storm)
		_visual.queue_defeat_command()
		get_tree().create_timer(COMMAND_FALLBACK, false).timeout.connect(_launch_finale)
		get_tree().create_timer(DEFEAT_TIMEOUT, false).timeout.connect(_force_finish_departure)
		return
	_visual.stop_playback()
	request_trophy()
	_fade_and_remove()


## [param action] 到达死亡发令帧时，才放出十二轮自毁战机。
func _on_finale_cue(action: StringName) -> void:
	if _departure_pending and action == &"command":
		_launch_finale()


## 校验原 Boss 的死亡演出登记许可。等待奖杯的 GAME_OVER 仍有效。
func _has_finale_permit() -> bool:
	return is_instance_valid(_death_game) and is_instance_valid(_death_game.zombie_manager) \
		and _death_game.zombie_manager.allows_boss_defeat_presentation(self)


## 最后一令只交付一次完整编队，发令和备用计时不会重复生成。
func _launch_finale() -> void:
	if not _departure_pending or _finale_launched or not _has_finale_permit():
		return
	_finale_launched = true
	var random := RandomNumberGenerator.new() # 死亡轨迹的随机序列与普通行动无关。
	random.seed = hash(global_position) ^ get_instance_id()
	var barrage: Node2D = FinaleBarrage.launch_finale(_death_game, self, random) # 登记成功才由命中时钟驱动退场。
	if barrage == null:
		_force_finish_departure()
		return
	barrage.connect(&"finale_departure_due", _begin_finale_departure, CONNECT_ONE_SHOT)
	barrage.connect(&"finale_impacts_finished", _on_finale_impacts_finished, CONNECT_ONE_SHOT)
	if is_instance_valid(_finale_storm):
		_finale_storm.release_command()


## 末轮俯冲前接上传送起手，使后半段轰炸和真实消隐重叠。
func _begin_finale_departure() -> void:
	if not _has_finale_permit():
		return
	_visual.queue_defeat_departure()


## 等全部飞机撞上甲板或飞出屏幕，再与传送共同结算。
func _on_finale_impacts_finished() -> void:
	_finale_finished = true
	_finish_departure()


## 原画实际完全消隐时切停本场音乐，从同一道裂缝交出闪光及沉降余尘。
func _on_finale_hidden() -> void:
	if _departure_pending and _has_finale_permit():
		_death_game.cut_sky_duke_music(self)
		var flash := FinaleDepartureFlash.new() # 尾尘在战场层上独立衰减，可越过本体释放的那一帧。
		flash.seam_world = _visual.global_position
		_death_game.add_child(flash)


## [param action] 为死亡离场结束才允许完成本次遭遇。
func _on_departure_finished(action: StringName) -> void:
	if _departure_pending and action == &"teleport_out":
		_teleport_finished = true
		_finish_departure()


## 退场和末发皆完成后，再释放原生胜利及奖励入口。
func _finish_departure() -> void:
	if not _finale_finished or not _teleport_finished:
		return
	_force_finish_departure()


## 资源故障也清掉剩余僵尸并归还本轮；主动切关时只清理本体。
func _force_finish_departure() -> void:
	if not _departure_pending or not is_inside_tree() or is_queued_for_deletion():
		return
	_departure_pending = false
	_visual.stop_playback()
	if _has_finale_permit():
		if forced_defeat_source.is_empty():
			_death_game.cut_sky_duke_music(self)
			FinaleBarrage.clear_finale_zombies(_death_game.zombie_manager, get_instance_id(), global_position, true)
		request_trophy()
	queue_free()
