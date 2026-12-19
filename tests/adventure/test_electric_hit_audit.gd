## 电击快照复用边界：原生伤害回执等价，未知回调、控制和阶段边界必须失效。
extends "res://tests/adventure/test_matrix_fast_forward.gd"

const HitAudit = preload("res://scripts/bullet/electric_pea_hit_audit.gd")
const Query = preload("res://scripts/bullet/electric_pea_flight_query.gd")

func _run() -> void:
	if not _check(OS.get_user_data_dir().to_lower().contains("matrix-audit"),"isolated profile"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String="matrix-hit-audit-"+str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"profile setup"):
		get_tree().quit(2)
		return
	Global.config_service.display_zombie_HP_label=false
	seed(20261206)
	if await _open_board():
		await _audit_hits()
	print("MATRIX_HIT_AUDIT_RESULT ", "PASS" if _failures==0 else "FAIL", " failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _audit_hits() -> void:
	var target: Zombie000Base=_zombie(NORM,0,5)
	var other: Zombie000Base=_zombie(NORM,1,5)
	var shot: ElectricPeaShotContext=_source(0,0)
	await _ticks(12)
	var hp:=target.hp_component as HpComponentZombie
	var cohort:=Query.FlightCohort.new()
	_game.set_meta(Query.COHORT_META,cohort)
	var expected: int=hp.curr_hp
	var receipt_a: Dictionary={}
	var receipt_b: Dictionary={}
	var scope:=CombatHitScope.new()
	_check(HitAudit.resolve(_game,target,hp,scope,20)==20,"native stable proof")
	cohort.sampled=true
	var generation: int=cohort.geometry_generation
	var native_loss: int=shot.hit(target,20,ElectricPeaShotContext.HitKind.CONTACT,scope,receipt_a,true)
	_check(native_loss==20 and hp.curr_hp==expected-20,"stable damage")
	_check(cohort.sampled and generation==cohort.geometry_generation,"stable geometry retained")
	_check(shot.hit(target,20,ElectricPeaShotContext.HitKind.CONTACT,scope,{},true)==0,"native dedup scope")
	hp.curr_hp=expected
	var fallback_loss: int=shot.hit(target,20,ElectricPeaShotContext.HitKind.CONTACT,CombatHitScope.new(),receipt_b)
	_check(fallback_loss==native_loss and receipt_a==receipt_b and hp.curr_hp==expected-20,"exact receipt equals fallback")
	_check(not cohort.sampled and generation<cohort.geometry_generation,"conservative invalidation")
	# A previously omitted damage-resolved signal can move another live target synchronously.
	var moved: Vector2=other.global_position
	var observer: Callable=func(_amount: int,_cause: int,_tags: int): other.global_position+=Vector2(17,0)
	hp.combat_damage_resolved.connect(observer)
	cohort.sampled=true
	generation=cohort.geometry_generation
	_check(HitAudit.resolve(_game,target,hp,CombatHitScope.new(),20)==-1,"external combat observer rejects fast path")
	var field_before: int=hp.curr_hp
	_check(shot.hit_field(target,CombatHitScope.new()),"matrix reports unknown callback")
	_check(other.global_position==moved+Vector2(17,0) and hp.curr_hp==field_before-shot.matrix_damage,"observer ran in original order")
	_check(not cohort.sampled and generation<cohort.geometry_generation,"matrix invalidates after callback")
	hp.combat_damage_resolved.disconnect(observer)
	# Custom pre-damage adjustment and stun must retain authoritative dispatch.
	var adjust:=CombatHitScope.new()
	adjust.adjust_damage=func(amount: int, bonus: int, _target: Character000Base): return Vector2i(amount*2,bonus)
	cohort.sampled=true
	generation=cohort.geometry_generation
	_check(shot.hit(target,20,ElectricPeaShotContext.HitKind.ARC,adjust,{},true)==40,"adjusted damage")
	_check(not cohort.sampled and generation<cohort.geometry_generation,"adjust callback invalidation")
	shot.promotions.stun_seconds=0.1
	cohort.sampled=true
	generation=cohort.geometry_generation
	shot.hit(target,20,ElectricPeaShotContext.HitKind.ARC,CombatHitScope.new(),{},true)
	_check(not cohort.sampled and generation<cohort.geometry_generation,"stun invalidates geometry")
	shot.promotions.stun_seconds=0.0
	# A body-stage or barrier boundary cannot use the native stable proof.
	var stage: HpStageChangeComponent=target.hp_stage_change_component
	hp.curr_hp=stage.boundary_value_hp[0]+1
	_check(HitAudit.resolve(_game,target,hp,CombatHitScope.new(),20)==-1,"health stage boundary")
	hp.curr_hp=expected
	hp.hit_barrier_charges=1
	_check(HitAudit.resolve(_game,target,hp,CombatHitScope.new(),20)==-1,"barrier boundary")
	hp.hit_barrier_charges=0
	_game.remove_meta(Query.COHORT_META)
	print("MATRIX_HIT_AUDIT stable=",native_loss," fallback=",fallback_loss," external_callback=1")
