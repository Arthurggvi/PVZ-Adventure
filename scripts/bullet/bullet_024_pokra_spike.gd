## 终结刺弹：同一真实弹体贯穿本行，每个目标只结算一次，迟缓走公共注册入口。
extends BulletLinear000Base

const Art = preload("res://scripts/character/plant/pokra_hit_art.gd")

func init_bullet(params: Dictionary[E_InitParasAttr,Variant]) -> void:
	super(params)
	hit_scope = CombatHitScope.new()
	hit_scope.attacker_id = attack_source.source_id if attack_source != null else 0

func _attack_enemy(enemy: Character000Base) -> void:
	super(enemy)
	var receipt: Variant = _impact_receipt()
	if not receipt is Dictionary or receipt.get("duplicate_hit",false) or int(receipt.get("actual_loss",0)) <= 0:
		return
	var target := HpComponent.hit_recipient(receipt) # 实际承伤者同时接收迟缓和命中表现。
	if not is_instance_valid(target):
		return
	Art.play(Global.main_game,target,signf(direction.x),true,global_position)
	AdventurePlantNegativeEffects.apply(target,AdventurePlantNegativeEffects.Kind.STALL,hit_scope.attacker_id,3.0,0.0,{"battle":attack_source})
