## 充能柚子的原版分层动作由蓄能武器状态驱动；展示实例不执行攻击。
extends Plant000Base

## 机械周期的权威组件类型。
const Weapon = preload("res://scripts/character/components/attack_behavior_component/charged_plasma_weapon.gd")
## 原版蓄能起始音（PAM 第 9 帧），来自 StreamingWave 两份随机音频。
const CHARGE_SOUND: AudioStream = preload("res://assets/adventure/plants/citron/audio/charge.tres")
## 原版普攻展开音。
const ATTACK_SOUND: AudioStream = preload("res://assets/adventure/plants/citron/audio/attack.tres")
## 原版收招落地音。
const LAND_SOUND: AudioStream = preload("res://assets/adventure/plants/citron/audio/land.tres")
## 独立武器状态及蓄能时钟。
@onready var _weapon: Weapon = $ChargedPlasmaWeapon
## 分层源动画播放器。
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
## 发射及声音的世界位置。
@onready var _muzzle: Marker2D = $Body/BodyCorrect/Muzzle
## 当前动作的音效是否已消费。
var _cue_played: bool = false

const CitronVolley = preload("res://scripts/adventure/research/citron_volley.gd")
const ElectricFamily = preload("res://scripts/adventure/research/electric_plant_family.gd")
const Routes = preload("res://scripts/battle/plant_projectile_routes.gd")
var _citron_rules: Dictionary = {}
const ChargeVisual = preload("res://scripts/fx/citron_charge_visual.gd")
var _charge_visual: Node2D


## 研究派发在入树前冻结配方，原版武器不需要转职分支。
func configure_citron_promotion(event: Dictionary) -> void:
	var kind: String = str(event.get("kind", ""))
	_citron_rules[kind] = event.duplicate(true)
	var weapon: Weapon = get_node("ChargedPlasmaWeapon")
	weapon.volley_task_provider = _build_citron_volley
	if kind == "citron_electric_family":
		weapon.charge_duration_provider = _family_charge_duration
	if kind == "citron_triple_volley":
		weapon.extra_aim_provider = _fan_can_aim


## 周围每株真实雷电家族植物只计一次。
func _family_charge_duration(base: float) -> float:
	var rule: Dictionary = _citron_rules["citron_electric_family"]
	return base - ElectricFamily.neighbors(self, Global.main_game.board).size() * float(rule["charge_reduction"])


func _fan_can_aim(game: MainGameManager, origin: Vector2, forward: Vector2, states: int) -> bool:
	var rule: Dictionary = _citron_rules["citron_triple_volley"]
	return not Routes.fan(game, origin, forward, states, deg_to_rad(float(rule["half_angle"])), int(BulletRegistry.BulletType.Bullet001Pea), int(rule["count"])).is_empty()


## 同轮主弹及派生伤害共用离手倍率快照，家族增伤不被重复乘算。
func _build_citron_volley(shot: RepeaterShotContext, origin: Vector2, forward: Vector2, entry_y: float, scene: PackedScene) -> PhaseCombatTask:
	if _citron_rules.has("citron_electric_family"):
		var rule: Dictionary = _citron_rules["citron_electric_family"]
		shot.damage_multiplier *= 1.0 + ElectricFamily.neighbors(self, shot.board).size() * float(rule["damage_bonus"])
	return CitronVolley.capture(shot, origin, forward, entry_y, scene, _citron_rules.duplicate(true))

## 展示态保留原始待机；战斗实例绑定机械动作信号。
func _ready() -> void:
	super()
	_animation.play(&"idle2")
	var battle: bool = character_init_type == E_CharacterInitType.IsNorm # 选卡图鉴不推进真实战斗。
	set_process(battle)
	if not battle:
		return
	if not _citron_rules.is_empty() and DisplayServer.get_name()!="headless":
		_charge_visual=ChargeVisual.new()
		_charge_visual.configure(self,_weapon,_citron_rules.has("citron_electric_family"))
		add_child(_charge_visual)
		_charge_visual.global_position=_muzzle.global_position
		_charge_visual.global_scale=Vector2.ONE
	_weapon.charge_started.connect(_on_charge_started)
	_weapon.charge_ready.connect(_on_charge_ready)
	_weapon.windup_started.connect(_on_windup_started)
	_animation.animation_finished.connect(_on_animation_finished)

## 210 帧的源蓄能动作按武器基础时长缩放，其他动作保留原始帧率。
func _on_charge_started(seconds: float) -> void:
	_play(&"charge", _animation.get_animation(&"charge").length / seconds)

## 满能保留亮光闪烁，直到实际进入起手。
func _on_charge_ready() -> void:
	_play(&"idle")

## 根据起手信号播放攻击动作。
func _on_windup_started() -> void:
	_play(&"attack")

## [param animation_name] 为结束的源动画，攻击结束后进入收招。
func _on_animation_finished(animation_name: StringName) -> void:
	if animation_name == &"attack":
		_play(&"recovery")

## 播放 [param animation_name] 并按 [param rate] 缩放源时间，同时清除本动作音频消费标记。
func _play(animation_name: StringName, rate: float = 1.0) -> void:
	_cue_played = false
	_animation.play(animation_name, -1.0, rate)

## 动作与机械状态共享战局门禁及速度；源动作事件只消费一次。
func _process(_delta: float) -> void:
	if is_instance_valid(_charge_visual):
		_charge_visual.global_position=_muzzle.global_position
		_charge_visual.sync_charge(_delta)
	var motion_rate: float = _weapon._plant_speed * character_skill_attack_rate if _weapon._active_game() != null else 0.0
	_animation.speed_scale = motion_rate
	if not _citron_rules.is_empty() and _animation.current_animation == &"charge" and _weapon._state == Weapon.State.CHARGING:
		_animation.speed_scale = 0.0
		_animation.seek(_animation.get_animation(&"charge").length * _weapon.charge_progress(), true)
	if motion_rate <= 0.0 or _cue_played or not _animation.is_playing():
		return
	var time: float = _animation.current_animation_position # 当前源时间轴秒数。
	var sound: AudioStream # 当前源事件选用的音频资源。
	var gain_db: float # 长蓄力维持背景层，发射保留重音，落地声保持轻微。
	var cue: StringName # 空间音频的逻辑去重键。
	if _animation.current_animation == &"charge" and time >= 9.0 / 30.0:
		sound = CHARGE_SOUND
		cue = &"citron_charge"
		gain_db = -3.0
	elif _animation.current_animation == &"attack" and time >= 1.0 / 30.0:
		sound = ATTACK_SOUND
		cue = &"citron_attack"
		gain_db = -8.0
	elif _animation.current_animation == &"recovery" and time >= 21.0 / 30.0:
		sound = LAND_SOUND
		cue = &"citron_land"
		gain_db = 1.0
	if sound != null:
		_cue_played = true
		SoundManager.play_world_sfx(sound, self, _muzzle.global_position, gain_db, 1.0, cue)

## 停战时不播放未完成的攻击动作，机械周期和画面同步。
func phase_holds_animation() -> bool:
	return is_instance_valid(_weapon) and _weapon.is_physics_processing() and not phase_allows_attack()
