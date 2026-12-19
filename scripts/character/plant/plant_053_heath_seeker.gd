## 一次性植物。按原版动画的三个出手标记散射飞镖，收尾后释放种植格。
extends Plant000Base

## 石楠专用的转职齐射配置，按路径解析以兼容新脚本首次导入。
const Volley = preload("res://scripts/adventure/research/heath_seeker_volley.gd")
## 植株和离手飞镖使用同一个转职花色。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_heath_seeker_promotion_art.gd")

## 本株唯一的弹体资源，随植物场景按需加载。
const DART_SCENE: PackedScene = preload("res://scenes/bullet/heath_seeker_dart.tscn")
## 原版起手声，两个样本等权且不连续重复。
const WINDUP_SOUND: AudioStream = preload("res://assets/adventure/plants/heath_seeker/attack.tres")
## 原始 PAM 的每秒帧数。
const SOURCE_FPS: float = 30.0
## 连发三个 use_action 标记在合并后的攻击动画中的帧号，从零计数。
const RELEASE_FRAMES: Array[int] = [22, 24, 26]
## 每个标记发出三枚，共九枚。
const DARTS_PER_RELEASE: int = 3
## 同一标记下相邻飞镖的间隔，单位为动作秒。
const DART_INTERVAL: float = 0.01
## 相邻飞镖的初始夹角，单位为度。
const DART_SLOT_DEGREES: float = 25.0
## 飞镖出生点距旋涡中心的距离，单位为战场像素。
const DART_SPAWN_RADIUS: float = 40.0
## 起手、连发和收尾共 50 帧，末帧完全透明。
const ACTION_DURATION: float = 50.0 / SOURCE_FPS
## 冒险版平衡后的基础穿透和终结伤害，发射时应用本株的伤害修正。
const PIERCING_DAMAGE: int = 100
const FINAL_DAMAGE: int = 250

## 本次攻击绑定的棋盘、轮次和阶段，已发出的弹体继续持有同一快照。
var _shot: RepeaterShotContext
## 转职齐射的独立快照，仅带事件的出战株创建。
var _volley: Volley
## 动画开始后的动作秒数，和植物动画使用同一个速度倍率。
var _elapsed: float = 0.0
## 已经提交的飞镖数，从零开始，保证补帧时每发只生成一次。
var _fired: int = 0
## 第一枚离手时结算并冻结整次齐射的两个伤害档位。
var _piercing_damage: int = 0
var _final_damage: int = 0
## 通用动画组件提供冻结、减速和游戏速度同步。
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
## 旋涡中心的世界挂点，跟随植株身体和移动平台。
@onready var _launch: Marker2D = $Body/BodyCorrect/Launch

## 在入树前冻结 [param uid] 对应的 [param event]，未转职保持原发射行为。
func configure_heath_promotion(uid: String, event: Dictionary) -> void:
	if _volley == null:
		_volley = Volley.new()
	_volley.configure(uid, event)

## 图鉴、花园和选卡展示只播放待机，出战实例等待实际战斗和格子登记。
func _ready() -> void:
	if plant_spawn_profile != null:
		var rank: int = plant_spawn_profile.promotion_tier() # 从本株冻结的转数选色。
		PromotionArt.apply_to_body($Body/BodyCorrect, rank)
		if _volley != null:
			_volley.appearance_rank = rank
	super()
	set_physics_process(character_init_type == E_CharacterInitType.IsNorm)

## 用 [param delta] 推进一次性动作。跨阶段取消，普通暂停与冻结保留已经到达的进度。
func _physics_process(delta: float) -> void:
	if is_death or is_queued_for_deletion() or is_sleeping or _animation.speed_scale <= 0.0:
		return
	if _shot == null:
		_shot = RepeaterShotContext.from_plant(self)
		if _shot == null:
			return
		_shot.game.detect_component_global.enable_component(ComponentNormBase.E_IsEnableFactor.Global)
		_animation.play(&"attack")
		SoundManager.play_world_sfx(WINDUP_SOUND, self, _launch.global_position, 0.0, 1.0, &"heath_seeker")
		return
	if not _shot.is_active():
		character_death()
		return
	_elapsed += delta * _animation.speed_scale
	var base_count: int = RELEASE_FRAMES.size() * DARTS_PER_RELEASE # 原动作三个标记的总弹数。
	var dart_count: int = _volley.dart_count(base_count) if _volley != null else base_count # 先加弹再翻倍。
	while _fired < dart_count and _elapsed >= _release_time(_fired, dart_count):
		if _fired == 0:
			_piercing_damage = battle_damage(PIERCING_DAMAGE)
			_final_damage = battle_damage(FINAL_DAMAGE)
			_shot.attack_context = capture_attack_context()
			if _volley != null:
				_volley.begin(_shot)
		var slot: int = _fired # 先消费此发的时刻，所有弹体拥有各自的飞行和命中状态。
		_fired += 1
		_emit_dart(slot, dart_count)
	if _elapsed >= ACTION_DURATION:
		character_death()

## 返回 [param dart_count] 枚齐射的第 [param slot] 发离手时刻，仍分配到原三个出手标记。
func _release_time(slot: int, dart_count: int) -> float:
	var groups: int = RELEASE_FRAMES.size() # 原版三个动画事件。
	var group: int = mini(groups - 1, floori(float(slot * groups) / dart_count)) # 尽量均匀分配各组。
	var first: int = ceili(float(group * dart_count) / groups) # 当前组的首个槽位。
	var interval: float = minf(DART_INTERVAL, 2.0 / SOURCE_FPS / ceili(float(dart_count) / groups)) # 加弹时避免跨过下一个事件。
	return RELEASE_FRAMES[group] / SOURCE_FPS + (slot - first) * interval

## 按 [param slot] 和 [param dart_count] 确定等距散射角，把飞镖登记到原战场。
func _emit_dart(slot: int, dart_count: int) -> void:
	var container: Node2D = _shot.game.bullets # 弹体随战场清场，与母株的退场时间无关。
	var step: float = minf(DART_SLOT_DEGREES, 200.0 / maxf(1.0, dart_count - 1)) # 加弹不突破原200度扇形。
	var angle: float = deg_to_rad((slot - (dart_count - 1) * 0.5) * step) # 散射以面朝方向为轴。
	var facing: Vector2 = _launch.global_transform.x.normalized() # 跟随源植株的实际朝向。
	var world_direction: Vector2 = facing.rotated(angle) # 角度在世界空间展开，平台位移不改变初始扇形。
	var point: Vector2 = _launch.global_position + world_direction * DART_SPAWN_RADIUS # 原始离心发射点。
	var local_point: Vector2 = container.to_local(point) # 原生子弹初始化需要父容器的局部坐标。
	var dart := DART_SCENE.instantiate() as HeathSeekerDart # 场景脚本负责单枚弹体的索敌及伤害路由。
	dart.init_bullet({
		Bullet000NormBase.E_InitParasAttr.BulletLane: lane,
		Bullet000NormBase.E_InitParasAttr.Position: local_point,
		Bullet000NormBase.E_InitParasAttr.Direction: (container.to_local(point + world_direction) - local_point).normalized(),
		Bullet000NormBase.E_InitParasAttr.AttackContext: _shot.attack_context,
	})
	dart.configure(_shot, _piercing_damage, _final_damage, _volley)
	ProjectileRuntime.attach(container, dart)
