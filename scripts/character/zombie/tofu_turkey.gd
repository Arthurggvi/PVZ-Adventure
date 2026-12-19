## 可受击、可行走的原生友方角色。原版 born/walk/eat/die 动作驱动攻击，未另建碰撞或血量系统。
extends Zombie000Base

## 中文版一级120 DPS，原版44帧循环内四个真实啄食事件，每击44保持精确长期DPS。
const EAT_FRAMES: Array[int] = [5,15,25,35]
const EAT_SECONDS: float = 44.0 / 30.0
const BORN_SECONDS: float = 9.0 / 30.0
const DIE_SECONDS: float = 41.0 / 30.0
const PECK_DAMAGE: int = 44
const EAT_SOUND: AudioStream = preload("res://assets/adventure/plants/turkeypult/audio/eat.tres")
const FLAP_SOUND: AudioStream = preload("res://assets/adventure/plants/turkeypult/audio/flap.tres")
const DIE_SOUND: AudioStream = preload("res://assets/adventure/plants/turkeypult/audio/die.tres")
const Query = preload("res://scripts/battle/plant_target_query.gd")
const Hit = preload("res://scripts/battle/projectiles/combat/projectile_hit_transaction.gd")
## 投手在离手时冻结的转职值，不保留投手本体。
const TurkeyShot = preload("res://scripts/bullet/turkeypult_shot.gd")
## 出生时随原动画装配头饰与服装。
const Outfit = preload("res://scripts/character/zombie/tofu_turkey_outfit.gd")

## 冻结的出手来源和已获增益随实体保留，不能跨战局兑现。
var _shot: RepeaterShotContext
## 普通战斗快照仍可生成无转职的基础友军。
var _turkey: TurkeyShot
## 新生命独立计算的剩余保护秒数，既不沿用母株年龄也不按攻速折算。
var _protection_left := 0.0
var _damage_factor: float = 1.0
var _born_left: float = BORN_SECONDS
var _eat_clock: float = 0.0
var _eat_index: int = 0
var _flap_clock: float = 0.0
var _die_clock: float = 0.0
var _death_started: bool = false
var _right_edge: PlantCell
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player

## 离树注入 [param shot] 和弹体兑现的 [param factor]。体型与血池必须先于原生初始化完成。
func configure_source(shot: RepeaterShotContext, factor: float) -> void:
	_shot = shot
	_damage_factor = maxf(0.0,factor)
	_turkey = shot as TurkeyShot
	if _turkey == null:
		return
	_damage_factor *= _turkey.peck_multiplier
	scale *= _turkey.size_multiplier
	var health := get_node(^"HpComponent") as HpComponentZombie # 本体生命与头盔耐久是两个独立血池。
	health.max_hp = roundi(health.max_hp * _turkey.health_multiplier)
	_protection_left = _turkey.protection_seconds
	if _protection_left > 0.0:
		health.damage_reduction.set_uncapped_source(get_instance_id(), _turkey.protection)
	var gear := Outfit.Gear.NONE # 只在有地狱鸡天赋的独立友军出生时抽签。
	if _turkey.cone_hp > 0:
		gear = randi_range(Outfit.Gear.NONE, Outfit.Gear.BUCKET) as Outfit.Gear
		if gear != Outfit.Gear.NONE:
			health.max_hp_armor1 = _turkey.cone_hp if gear == Outfit.Gear.CONE else _turkey.bucket_hp
			health.sfx_be_attack_armor1 = SoundManagerClass.TypeBeAttackSFX.Plastic if gear == Outfit.Gear.CONE else SoundManagerClass.TypeBeAttackSFX.Shield
	Outfit.fit(self, gear, _protection_left > 0.0)

func records_enemy_discovery() -> bool:
	return false

## 防止普通入场加速改变独立召唤物的速度。
func judge_battlefield_update_speed() -> void:
	pass

## 真实出生后只在 land 动作完成时允许行走和啄食；展示不运行战斗。
func _ready() -> void:
	head1_path_candidate.assign([NodePath("Body/BodyCorrect/HeadAnchor")])
	super()
	_animation.play(&"idle")
	if character_init_type != E_CharacterInitType.IsNorm:
		set_physics_process(false)
		return
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	signal_character_be_hypno.connect(_restore_native_color)
	if _turkey != null and (_turkey.blast_damage > 0 or _turkey.freeze_points > 0.0 or _turkey.stun_seconds > 0.0):
		hp_component.before_death.connect(_on_fall, CONNECT_ONE_SHOT)
	move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsCharacter)
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	swim_box_component.lock_swim_pose()
	_animation.play(&"born")
	_animation.seek(0.0,true)
	set_physics_process(true)

## 保留真实阵营标记、攻击方向及受击层，只撤销普通魅惑染色。
func _restore_native_color() -> void:
	body.set_other_color(BodyCharacter.E_ChangeColors.HypnoColor,Color.WHITE)
	# 来源存在才成为实际可运行召唤物；始终面对原生友军前进方向。
	SoundManager.play_world_sfx(FLAP_SOUND, self, global_position, 14.0, 0.65, &"turkey_birth")

## [param delta] 对源动画、落地、啄食使用一个合成速度时钟；移动仍由 MoveComponent 完成。
func _physics_process(delta: float) -> void:
	if _death_started:
		_die_clock += delta
		_animation.speed_scale = 1.0
		_animation.seek(minf(_die_clock,DIE_SECONDS),true)
		if _die_clock >= DIE_SECONDS:
			queue_free()
		return
	if is_death or is_queued_for_deletion():
		return
	if _shot == null or not _shot.is_same_battle():
		retire_from_battle()
		return
	if not _shot.is_active() or not phase_allows_attack():
		return
	if _protection_left > 0.0:
		_protection_left = maxf(0.0, _protection_left - delta)
		hp_component.damage_reduction.set_uncapped_source(get_instance_id(),
			_turkey.protection * _protection_left / _turkey.protection_seconds)
	if is_action_suspended():
		return
	var step: float = delta * speed_factor_product()
	if not is_finite(step) or step <= 0.0:
		return
	_animation.speed_scale = 1.0
	if _born_left > 0.0:
		_born_left = maxf(0.0,_born_left-step)
		_animation.seek(BORN_SECONDS-_born_left,true)
		if _born_left <= 0.0:
			move_component.update_move_factor(false,MoveComponent.E_MoveFactor.IsCharacter)
			attack_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
		return
	var game: MainGameManager = _shot.game
	if not game.zombie_manager.is_lane_open(lane):
		retire_from_battle()
		return
	# 当前行实际最右格跟随移动平台。离开棋盘时注销友军，不计敌方击杀。
	if not is_instance_valid(_right_edge) or _right_edge.combat_lane != lane:
		_right_edge = null # 换行后绝不沿用旧行的右端格。
		for cell: PlantCell in _shot.board.row_cells(lane):
			if is_instance_valid(cell) and (_right_edge == null or cell.get_global_rect().end.x > _right_edge.get_global_rect().end.x):
				_right_edge = cell
	if is_instance_valid(_right_edge) and global_position.x > _right_edge.get_global_rect().end.x + 35.0:
		retire_from_battle()
		return
	var enemy: Character000Base = attack_component.detect_component.enemy_can_be_attacked
	if attack_component.is_attack_res and Query.eligible(enemy,E_BeAttackStatusZombie.IsNorm) and BattlePhasePolicy.execution_open(game):
		_advance_peck(step,enemy)
	else:
		_eat_clock = 0.0
		_eat_index = 0
		var action: StringName = &"walk" if move_component.is_move else &"idle"
		if _animation.current_animation != action:
			_animation.play(action)
			_animation.seek(0.0,true)
		_animation.advance(step)
		_flap_clock += step
		if _flap_clock >= 0.5:
			_flap_clock = fmod(_flap_clock,0.5)
			SoundManager.play_world_sfx(FLAP_SOUND, self, global_position, 11.0, 0.5, &"turkey_flap")

## [param step] 是已合成的动作秒，[param enemy] 由原生攻击区选择。
func _advance_peck(step: float,enemy: Character000Base) -> void:
	if _animation.current_animation != &"eat":
		_animation.play(&"eat")
		_animation.seek(0.0,true)
		_eat_clock = 0.0
		_eat_index = 0
	_eat_clock += step
	while _eat_index < EAT_FRAMES.size() and _eat_clock >= float(EAT_FRAMES[_eat_index])/30.0:
		_eat_index += 1 # 先消费事件，再允许原生生命回调。
		if Query.eligible(enemy,E_BeAttackStatusZombie.IsNorm) and _shot.is_active():
			_peck(enemy)
		if is_death or is_queued_for_deletion():
			return
	if _eat_clock >= EAT_SECONDS:
		_eat_clock = fmod(_eat_clock,EAT_SECONDS)
		_eat_index = 0
	_animation.seek(_eat_clock,true)

## [param enemy] 走统一防具、代伤、来源与击杀资格；不直接写入敌人的生命字段。
func _peck(enemy: Character000Base) -> void:
	var damage: int = hp_component.outgoing_damage(roundi(PECK_DAMAGE*_damage_factor))
	var context: PlantAttackContext = _shot.attack_context
	if context != null:
		damage = context.damage_for_hit(damage,enemy)
	var frame: int = context.reward_frame_for_hit(damage) if context != null else -1
	var scope := CombatHitScope.new()
	scope.attacker_id = get_instance_id()
	var casualty: Character000Base
	var receipt: Dictionary = {}
	if enemy is Zombie000Base:
		casualty = Hit.apply_zombie_damage(enemy,damage,BulletRegistry.AttackMode.Penetration,false,context.armor_multiplier if context != null else 1.0,Vector2i(0,-1),receipt,scope)
	else:
		enemy.be_attacked_bullet(damage,BulletRegistry.AttackMode.Penetration,true,false,0,-1,receipt,scope)
		casualty = receipt.get("casualty") as Character000Base
	if is_instance_valid(enemy) and is_instance_valid(enemy.body):
		enemy.body.body_light()
	if context != null:
		context.resolve_hit_kill(casualty,frame)
	if casualty is Zombie000Base:
		report_hypno_kill(casualty)
	if _turkey != null and is_instance_valid(enemy):
		_turkey.burn(enemy)
	SoundManager.play_world_sfx(EAT_SOUND, self, global_position, 15.0, 1.0, &"turkey_peck")

## [param _cause] 是生命组件确认的死因。读取本次扣血的来源，普通退场与被封禁的亡语都不触发。
func _on_fall(_cause: CombatHitScope.DeathCause) -> void:
	if retiring_from_battle or not hp_component.death_effects_allowed() or not is_inside_tree():
		return
	_turkey.fall(global_position, lane, hp_component.active_body_hit_scope)

## 死亡用原版散开、豆腐块残影及声音；不依赖普通僵尸的掉头/灰烬动画。
func character_death() -> void:
	if is_death:
		return
	_death_started = true
	move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDeath)
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	is_can_death_language = false
	super()
	_animation.play(&"die")
	_animation.speed_scale = 1.0
	_animation.seek(0.0,true)
	SoundManager.play_world_sfx(DIE_SOUND, self, global_position, -6.0, 1.0, &"turkey_die")

func _preserves_blast_death_animation() -> bool:
	return true
