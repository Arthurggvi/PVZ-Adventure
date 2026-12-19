## 单次引爆的原有音效与全场冰雾；无转职和转职使用同一寒冰菇结算入口。
extends BombComponentBase
class_name BombComponentIce

@onready var bomb_effect: BombEffectBase = $BombEffect
## 出生冻结的独立卡UID及事件。
var _card_uid: String
var _events: Array[Dictionary] = []
## 独立模式明确冻结基础时长；零表示沿用原生逐目标规则。
var _fixed_freeze_seconds: float = 0.0

## 仅出生配方设置本株基础冻结，不修改全局原版规则。
func configure_fixed_freeze(seconds: float) -> bool:
	if not is_finite(seconds) or seconds <= 0.0 or is_inside_tree():
		return false
	_fixed_freeze_seconds = seconds
	return true

func configure_promotions(uid: String,events: Array[Dictionary]) -> void:
	_card_uid = uid
	_events = events.duplicate(true)

func capture_phase_blast() -> PhaseBlastTask:
	var task: PhaseBlastTask = PhaseBlastTask.capture(self, bomb_effect)
	var cast: AdventureIceShroomCast = AdventureIceShroomCast.prepare_cast(owner as Plant015IceShroom, _events, _fixed_freeze_seconds)
	if cast == null:
		return null
	task.retained = cast
	task.resolver = cast._detonate.bind(_card_uid, owner.get_instance_id())
	return task

func _start_bomb_fx() -> void:
	bomb_effect.activate_bomb_effect()

func _bomb_all_enemy() -> void:
	AdventureIceShroomCast.try_cast(owner as Plant015IceShroom,_card_uid,_events,_fixed_freeze_seconds)
