## Living fungal host. HP-dependent locomotion is independent of attack damage and native control factors.
extends Zombie000Base

const LOW_SPEED: float = 0.5
## 满血时相对普通僵尸基准移速的倍率。
const HIGH_SPEED: float = 2.0
var _death_handled: bool = false

func _ready() -> void:
	head1_path_candidate.assign([NodePath("Body/HeadAnchor")])
	super()

func ready_norm() -> void:
	super()
	hp_component.signal_hp_loss.connect(_on_health_changed)
	hp_component.before_death.connect(_on_before_death,CONNECT_ONE_SHOT)
	_on_health_changed(hp_component.curr_hp,false)

## 用 [param remaining] 当前生命值在最低与满血移速之间插值。
## 受伤与治疗都刷新基础移速；[param _drop] 掉落标记不参与计算，减速和冻结仍独立结算。
func _on_health_changed(remaining: int,_drop: bool) -> void:
	if is_death:
		return
	var fraction: float = clampf(float(remaining)/maxf(1.0,float(hp_component.max_hp)),0.0,1.0) # 限制在 0 到 1 的生命比例。
	move_component.ori_speed = MoveComponent.DEFAULT_ORI_SPEED*lerpf(LOW_SPEED,HIGH_SPEED,fraction)
	move_component.owner_update_speed(speed_factor_product())

func _on_before_death(_cause: CombatHitScope.DeathCause) -> void:
	if is_death or retiring_from_battle or is_hypno or not hp_component.death_effects_allowed():
		return
	var game: MainGameManager = Global.main_game
	if is_instance_valid(game) and game.is_ancestor_of(self):
		game.zombie_manager.queue_fungal_body(self,false)

func _preserves_blast_death_animation() -> bool:
	return true

func character_death() -> void:
	if _death_handled:
		return
	_death_handled = true
	anim_component.stop_anim()
	move_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	super()
	queue_free()
