## 变形共用原生小鬼、敌人名额与波次血池。只有新体被战场接纳后才退役原体。
extends RefCounted

## [param shot] 限制战场与轮次，[param target] 提供原行、脚点、波次、缩小及掉落身份。
## 可选的 [param tier] 指定等阶，[param retain] 大于零时保留本体生命比例与最低总血池比例。
## 默认转换为满血普通小鬼。无法入场时保留原目标并返回空。
static func replace(shot: RepeaterShotContext, target: Zombie000Base, tier: StringName = &"", retain: float = 0.0) -> Zombie000Base:
	var manager := shot.game.zombie_manager # 仅使用施法所属的登记簿。
	if not shot.is_active() or not manager.is_lane_open(target.lane):
		return null
	var row: ZombieRow = manager.all_zombie_rows[target.lane] # 原生入场会根据世界 X 修正一次坡面高度。
	var point := target.global_position # 从真实脚点反算入场前的世界位置。
	var slope := shot.game.main_game_slope # 平地无需回退。
	if is_instance_valid(slope):
		point -= row.get_global_transform().basis_xform(Vector2(0.0, slope.get_all_slope_y(point.x)))
	var previous: int = target.hp_component.get_all_hp() # 变形按剩余总血池差额移交。
	var fraction := target.hp_component.living_health_fraction() # 只供保留生命比例的变形使用。
	var minimum := ceili(float(maxi(0, previous - target.hp_component.death_hp)) * retain) # 死亡阈值不属于有效生命。
	var attributes := { # 继承自然刷新和当前波次，不能伪造新增援。
		Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsNorm,
		Zombie000Base.E_ZInitAttr.Lane: target.lane,
		Zombie000Base.E_ZInitAttr.CurrWave: target.curr_wave,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType: target.curr_zombie_row_type,
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: target.participates_natural_refresh,
		Zombie000Base.E_ZInitAttr.AllowsLootDrops: target.allows_loot_drops,
		Zombie000Base.E_ZInitAttr.IsMiniZombie: target.is_mini_zombie,
	}
	var modifier: ZombieSpawnModifier = AdventureZombieTierBinding.new(tier) if not tier.is_empty() else null # 普通小鬼不继承原体技能。
	var imp := manager.create_norm_zombie(CharacterRegistry.ZombieType.Z025Imp, row, attributes, point,
			Callable(), modifier, null, target) # 限量关卡可直接移交旧名额。
	if not is_instance_valid(imp):
		return null
	var health := imp.hp_component as HpComponentZombie # 小鬼使用原生护甲与生命分流。
	if retain > 0.0:
		health.curr_hp = clampi(roundi(health.max_hp * fraction), health.death_hp + 1, health.max_hp)
		var extra := minimum - maxi(0, health.get_all_hp() - health.death_hp) # 魔术菇按原规则补足护甲。
		if extra > 0:
			health.grant_bonus_armor(extra)
	manager.zombie_wave_manager.transfer_wave_member(target, imp, previous - health.get_all_hp())
	manager.retire_converted_zombie(target)
	return imp
