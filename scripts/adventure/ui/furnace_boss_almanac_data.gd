## 熔炉兄弟的主线图鉴资料；只读当前遭遇与战斗常量，不创建战斗实例。
extends RefCounted

const JOHN: int = CharacterRegistry.ZombieBossType.ZB008John
const JOE: int = CharacterRegistry.ZombieBossType.ZB009Joe
const BALANCE = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")
const OVERRIDE_PATH := "res://resources/adventure/stages/overrides/wonderland_john_furnace.tres"
const STAGE := "res://assets/adventure/wonderland/battle/john_furnace/almanac_stage.webp"

static func includes(type_id: int) -> bool:
	return type_id in [JOHN, JOE]

## 只在打开详情/关卡预览时读取主线遭遇；避免将 30 万模板生命当作实际血量。
static func profile(type_id: int, portrait: Texture2D, story: String) -> Dictionary:
	var config: AdventureStageOverride = load(OVERRIDE_PATH) as AdventureStageOverride
	if config == null:
		return {}
	for encounter: BossEncounterDefinition in config.nightmare_bosses:
		if encounter == null or int(encounter.boss_type) != type_id:
			continue
		var title: String = "约翰" if type_id == JOHN else "乔"
		return {"title": title, "phase_two_title": title, "health": encounter.resolve_max_health(0, true),
			"threshold": 0.0, "inclusive": false, "transition_text": "乔阵亡" if type_id == JOHN else "约翰阵亡",
			"portrait": portrait, "config": null, "story": story}
	return {}

static func interval(phase: int) -> float:
	return BALANCE.SOLO_COOLDOWN if phase == 2 else BALANCE.PAIR_COOLDOWN

static func _skill(id: String, title: String, description: String, clips: Array[StringName] = []) -> Dictionary:
	return {"id": id, "title": title, "description": description, "clips": clips}

## 图鉴仅预演原生本体动作。依赖真实战场的死亡与转阶段以机制条目说明。
static func skills(type_id: int, phase: int) -> Array[Dictionary]:
	var second: bool = phase == 2 # 仅同伴阵亡后使用独存技能说明。
	var floor_percent: int = roundi(BALANCE.SURVIVOR_HEALTH_FLOOR * 100.0) # 转场后幸存者的生命下限。
	var result: Array[Dictionary] = [] # 当前阶段图鉴中的动作与说明。
	if type_id == JOHN:
		result = [
			_skill("stomp", "撕裂重力！！", "从有植物的格子中选择落点，优先覆盖最多植物。无植物时优先砸前三列。中心格碾压秒杀，其余 3×3 范围造成 %d 点碾压伤害，5×5 内植物眩晕 1 秒。%s" % [BALANCE.GRAVITY_SPLASH_DAMAGE, "另有两个残影优先选择不同植物同步砸击，每次砸击施加全场 1 秒灼烧。最后返回第 3 行。" if second else "随后返回行末。"], [&"stomp"]),
			_skill("stellar", "抛射恒星！！", "蓄积巨大恒星并向前释放，焚化光球扫过的同行植物。转阶段演出中会释放三颗分叉恒星。", [&"stellar"]),
			_skill("earthbreaker", "震击！！", "使全场植物与符合条件的僵尸灼烧 %d 秒。受灼烧的敌方普通僵尸移速提升 %d%%，灼烧结束时解除。" % [8 if second else 6, roundi(100.0 * (BALANCE.EARTHBREAKER_SPEED - 1.0)) if second else 60], [&"earthbreaker"]),
			_skill("barrage", "过载！！", "向前方倾泻 565 发光弹，单发对首次接触的植物造成 %d 点闪电伤害，不穿透前排。" % (BALANCE.BARRAGE_DAMAGE if second else 20), [&"barrage"]),
			_skill("entrance", "登场", "从空中显形并砸落到正式出场位置。", [&"entrance"]),
			_skill("death", "退场", "核心失控，躯体崩解，碎片和灰烬被吸向黑洞。若乔仍存活，将触发乔的权限接管。")
		]
		if second:
			result.append(_skill("transition", "解除限制", "乔阵亡后，约翰捏碎限制器，震击引发熔炉崩塌，连续四次撕裂重力，最后释放三重恒星。演出期间无敌并暂停普通战斗，完成后生命低于 %d%% 时补足至该值。" % floor_percent))
	else:
		result = [
			_skill("stellar", "能源融毁", "吸收场上阳光并持续 20 秒夺取阳光余额，每秒扣除 %d，随后爆发，使全场植物灼烧 2 秒。" % (BALANCE.STELLAR_DRAIN_PHASE_TWO if second else BALANCE.STELLAR_DRAIN), [&"stellar"]),
			_skill("summon", "单位支援", "每条路召来一名%s阶巨人，熔炉四路共四名，错峰从天而降。" % ("四" if second else "三"), [&"summon"]),
			_skill("boundary", "屏障控制", "在倒数第三列前端设置屏障 15 秒，拦截常规弹体，并使区域内僵尸及 Boss 所受伤害降低 %d%%。" % (roundi(100.0 * (1.0 - BALANCE.SHIELD_PHASE_TWO_MULTIPLIER)) if second else 50), [&"boundary"]),
			_skill("voltage", "电压释放", "首次命中后进行四次折射，每次使目标植物眩晕 2 秒。%s" % ("每次额外造成 %d 点真实伤害。" % BALANCE.VOLTAGE_DAMAGE if second else "一阶段不附加直接伤害。"), [&"voltage"]),
			_skill("entrance", "登场", "在落雷中显形，进入正式出场位置。", [&"entrance"]),
			_skill("death", "退场", "义体故障，电浆喷发与装甲解体；若约翰仍存活，将触发其限制器解除。")
		]
		if second:
			result.append(_skill("transition", "权限接管", "约翰阵亡后，乔接管熔炉，释放三道折射放电，随后从右至左逐格电击，命中造成 %d 点真实伤害并眩晕 2 秒，最后召唤四名三阶巨人。演出期间无敌并暂停普通战斗，完成后生命低于 %d%% 时补足至该值。" % [BALANCE.TAKEOVER_DAMAGE, floor_percent]))
	return result

static func passive(type_id: int, phase: int) -> String:
	var count: int = BALANCE.SOLO_SUPPORT_COUNT if phase == 2 else BALANCE.PAIR_SUPPORT_COUNT # 每批援军的最大数量。
	var shared: String = "每 %s 秒最多召来 %d 名援军，全场共享 %d 个援军名额，其中投篮车最多 %d 辆。技能结束后开始冷却。" % [String.num(BALANCE.SUPPORT_INTERVAL, 0), count, BALANCE.SUPPORT_CAP, BALANCE.CATAPULT_CAP] # 两名兄弟共用一批援军。
	if phase == 1:
		return shared + "\n开场以屏障掩护过载。此后还会用震击加速支援巨人，或在能源融毁时发动撕裂重力。相邻两轮配合不同。同伴阵亡后进入狂暴。"
	if type_id == JOHN:
		return shared + "\n首招过载，蓄力时间缩短 %d%%。每 3 秒留下紫色时空残影，重力砸击额外产生两个攻击残影。" % roundi(100.0 * (1.0 - BALANCE.CHARGE_DURATION_FACTOR))
	return shared + "\n首招电压释放，每秒被动夺取 %d 阳光。屏障控制不会连续发动。" % BALANCE.PASSIVE_DRAIN
