## 苹果保持原生单体抛射。只有宝石弹携带附加效果，命中和溅射使用同一个离手快照。
extends Bullet000ParabolaBase

## 无外部弹道绑定时的飞行秒数。
const FLIGHT_SECONDS: float = 1.2
## 离手时已经冻结了弹种和倍率。
const AppleShot = preload("res://scripts/bullet/applemortar_shot.gd")
## 宝石外观仅在实际发出宝石弹时装配。
const GemArt = preload("res://scripts/fx/bullet_effect/apple_gem_art.gd")
## 受光中心与真实弹体和弹影同步，独立于果体自转。
const GemLight = preload("res://scripts/fx/bullet_effect/apple_gem_light.gd")
## 沿真实飞行路径采样的折光尾迹。
const GemTrail = preload("res://scripts/fx/bullet_effect/apple_gem_trail.gd")
## 命中特效和状态溅射共用真实接触点。
const Anchor = preload("res://scripts/battle/imported_impact_anchor.gd")
## 原果体自转速度，弧度每秒。
const SPIN: float = 5.0
## 原目标死亡后也不移动爆散中心。
var _impact_point: Vector2 = Vector2.INF
## 本弹独有的宝石，空字典代表普通苹果。
var _gem: Dictionary = {}
## 飞行期间的投光随原弹体退场。
var _light: GemLight
## 命中时交给本弹的碎晶演出，取消发射时随弹销毁。
var _trail: GemTrail
## 实际溅射受击点相对于爆心的偏移，仅用于表示命中反馈。
var splash_contacts := PackedVector2Array()

## [param params] 含原始发射行。只在初始化读取一次，之后追踪换行不会重抽。
func init_bullet(params: Dictionary[E_InitParasAttr,Variant]) -> void:
	super(params)
	if attack_source is AppleShot:
		_gem = attack_source.round_for(lane)
		if not _gem.is_empty():
			trigger_be_attack_sfx = false # 宝石由破裂瞬态接管命中声，避免肉身湿响盖住细碎高频。
	hit_scope = CombatHitScope.new()
	hit_scope.attacker_id = attack_source.source_id if attack_source != null else 0

## 普通苹果返回空名，供脱离弹体的命中特效确定材质。
func gem_kind() -> StringName:
	return _gem.get("gem", &"")

## 保持原有投手和影子协议，只有宝石装配刻面果体、尾迹和投光。
func _ready() -> void:
	super()
	if flight_binding == null:
		movement_component.all_time = FLIGHT_SECONDS
	if not _gem.is_empty():
		$Body/AppleMortarProjectileVisual.hide()
		body.add_child(GemArt.new(gem_kind()))
		_trail = GemTrail.new(gem_kind())
		add_child(_trail)
		_trail.follow(0.0, body.rotation)
		_light = GemLight.new(GemArt.STONES[gem_kind()][4], attack_source.pitch_at(global_position, lane))
		add_child(_light)
		var height := bullet_shadow.global_position.y - global_position.y # 同一高度同时驱动屏幕受光与环境投影。
		_light.bind_environment(height)
		_light.flight(height)

## 按 [param delta] 战斗秒自然翻滚。位移和弹影都更新完再投光，避免高抛时照亮经过的上方行。
func _physics_process(delta: float) -> void:
	if not is_attack_active():
		queue_free()
		return
	body.rotation = fposmod(body.rotation + delta * SPIN,TAU)
	super(delta)
	if is_queued_for_deletion():
		return
	if _light != null:
		_light.flight(bullet_shadow.global_position.y - global_position.y)
	if _trail != null:
		_trail.follow(delta, body.rotation)

## [param displacement] 是棋盘整体位移，原有尾迹应随棋盘移动。
func translate_with_board(displacement: Vector2) -> void:
	super(displacement)
	if _trail != null:
		_trail.shift(displacement)

## [param impact] 已定位到真实接触点。只转交一次，确保碎晶和尾迹在同一层交接。
func release_gem_trail(impact: Node2D) -> void:
	if _trail != null:
		_trail.finish(impact)
		_trail = null

## 撞击点在扣血前冻结，死亡或代伤不会令原爆散掉到脚下。
func impact_presentation_position() -> Vector2:
	return _impact_point if _impact_point.is_finite() else global_position

## [param enemy] 可能在受击时死亡或由护卫代伤。空落点仍按实际位置扩散宝石状态。
func _attack_enemy(enemy: Character000Base) -> void:
	_impact_point = Anchor.contact(enemy,global_position)
	super(enemy)
	if not _gem.is_empty() and attack_source is AppleShot:
		splash_contacts = attack_source.resolve(_gem, enemy, _impact_receipt(), _impact_point, lane, can_attack_zombie_status)
