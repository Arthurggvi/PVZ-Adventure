## 进阶状态教学：仅操作展示帧，真实数值由档案提供，不挂载战斗状态。
extends RefCounted

const IDS: Array[StringName] = [&"cactus_shock", &"cactus_wound", &"cactus_thunder",
	&"garlic_poison", &"sorrow_cold", &"cactus_flood", &"statue_mark",
	&"stacked_vulnerability", &"negative_suppression", &"life_floor", &"ice_shell",
	&"reduction_erosion", &"card_recovery_boost", &"fungal_mutation", &"corn_poison", &"starfruit_refraction"]

## 两侧同步采样同一输入。返回是否处理此身份，未知身份交还主模型。
static func apply(frame: Dictionary, entry: Dictionary, time: float, affected: bool) -> bool:
	var id: StringName = entry.get("preview_id", &"")
	if not IDS.has(id):
		return false
	var values: Dictionary = entry.get("preview", {})
	var age: float = maxf(0.0, time - 1.0)
	var active: bool = affected and time >= 1.0
	match id:
		&"sorrow_cold":
			var layers: int = mini(10, floori(age / 0.65) + 1) if active else 0
			frame["rate"] = 1.0 - layers * 0.1
			frame["pose"] = &"attack"
			frame["outgoing"] = true
			var attack_age: float = age
			if active:
				attack_age = 0.0
				for index: int in range(9):
					attack_age += clampf(age - index * 0.65, 0.0, 0.65) * (0.9 - index * 0.1)
			frame["shot"] = fposmod(attack_age, 1.5) / 1.5 if layers < 10 else -1.0
			frame["counter"] = layers / 10.0
			frame["tint"] = Color.WHITE.lerp(Color("526bba"), layers / 10.0)
			frame["metric"] = "悲寒 %d / 10" % layers
			frame["detail"] = "行动速度 ×%s" % String.num(frame["rate"], 2)
		&"negative_suppression":
			var frozen: bool = time >= 1.0 and (not affected or age < 1.0 or age >= 5.0)
			frame["pose"] = &"attack"
			frame["rate"] = 0.0 if frozen else 1.0
			frame["effect"] = "ice" if frozen else ""
			frame["special"] = "ward" if active and not frozen else ""
			frame["metric"] = "冰冻保留 · 效果屏蔽" if active and not frozen else ("冰冻生效" if frozen else "等待施加")
			frame["detail"] = "离开光照后恢复原状态"
		&"corn_poison":
			_corn(frame, values, age, active)
		&"garlic_poison":
			var layers: int = mini(int(values.get("amount", 3)), 1 + floori(age / 2.0)) if active else 0
			var loss: int = 0
			for tick: int in range(1, floori(age) + 1):
				loss += mini(int(values.get("amount", 3)), 1 + floori((tick - 0.001) / 2.0)) * 20 if active else 0
			frame["health_visible"] = true
			frame["health"] = maxf(0.0, 1000.0 - loss)
			frame["tint"] = Color("79ff7a") if active else Color.WHITE
			frame["hit"] = _pulse(age, 1.0) if active else 0.0
			var last_tick_layers: int = mini(int(values.get("amount", 3)), 1 + floori((floori(age) - 0.001) / 2.0)) if active else 0
			frame["value"] = "−%d" % (last_tick_layers * 20)
			frame["metric"] = "蒜毒 %d层 · 每秒%d" % [layers, layers * 20]
			frame["detail"] = "示例本体1000 · 独立毒素"
		&"cactus_shock", &"cactus_thunder":
			_electric(frame, id, age, active)
		&"cactus_flood", &"statue_mark", &"fungal_mutation", &"starfruit_refraction":
			_death_mark(frame, id, age, active)
		&"card_recovery_boost":
			var rate: float = float(values.get("rate", 2.0)) if active else 1.0
			var remaining: float = maxf(0.0, 8.0 - age * rate)
			frame["special"] = "card_clock"
			frame["counter"] = 1.0 - remaining / 8.0
			frame["metric"] = "冷却剩余 %.1f秒" % remaining
			frame["detail"] = "示例恢复速度 ×%s" % String.num(rate, 2)
		_:
			_health(frame, id, values, age, active)
	return true

## 雷系示例先发生真正承伤，再观察额外跳跃或五层落雷。
static func _electric(frame: Dictionary, id: StringName, age: float, active: bool) -> void:
	var hits: int = floori(age / 1.2)
	frame["health_visible"] = true
	frame["health"] = 1000.0 - hits * 20.0
	frame["shot"] = fposmod(age, 1.2) / 1.2
	frame["hit"] = _pulse(age, 1.2)
	frame["value"] = "−20"
	if id == &"cactus_shock":
		frame["offset"] = Vector2(-42.0, 0.0)
		frame["special"] = "shock"
		frame["shock_hits"] = hits if active else 0
		frame["aux"] = clampf(fposmod(age, 1.2) / 0.066, 0.0, 3.0) if active and hits > 0 else 0.0
		frame["metric"] = "实伤触发 · 电链3跳" if active else "普通受击"
		frame["detail"] = "每跳10 · 起点不额外受伤"
	else:
		var points: int = hits % 5 if active else 0
		var strikes: int = floori(hits / 5.0) if active else 0
		frame["health"] -= strikes * 60
		frame["special"] = "thunder" if active and hits > 0 and points == 0 else ""
		frame["counter"] = points / 5.0
		frame["metric"] = "惊雷 %d / 5" % points if frame["special"] == "" else "满5层 · 落雷60"
		frame["detail"] = "落雷后层数清零"

## 死亡标记不改变存活目标的基础行动，只在示例死亡时显示其后果。
static func _death_mark(frame: Dictionary, id: StringName, age: float, active: bool) -> void:
	var dead: bool = age >= 4.0
	frame["health_visible"] = true
	frame["health"] = 0.0 if dead else 1000.0
	frame["rate"] = 0.0 if dead else 1.0
	frame["alpha"] = 0.16 if dead else 1.0
	frame["metric"] = "普通死亡" if dead else "正常行动"
	frame["detail"] = "死亡事件对照"
	if not active:
		return
	frame["special"] = String(id)
	frame["aux"] = maxf(0.0, age - 4.0) if dead else -1.0
	frame["metric"] = {"cactus_flood":"死亡 → 12枚尖刺", "statue_mark":"死亡 → 冰雕", "fungal_mutation":"死亡 → 弱化菌体", "starfruit_refraction":"死亡 → 10枚星弹"}[String(id)] if dead else "已登记死亡标记"
	if dead and id == &"statue_mark":
		frame["alpha"] = 0.9
		frame["effect"] = "ice"
		frame["tint"] = Color("9ceaff")
	if dead and id == &"fungal_mutation":
		frame["metric"] = "原地生成弱化菌体"
	frame["detail"] = "满足来源的死亡资格后触发"

## 承伤、冰壳与生命下限使用同一组可观察命中。
static func _health(frame: Dictionary, id: StringName, values: Dictionary, age: float, active: bool) -> void:
	var input: int = int(values.get("input", 100))
	var hits: int = floori(age / 1.3)
	var output: int = input
	frame["health_visible"] = true
	frame["shot"] = fposmod(age, 1.3) / 1.3
	frame["hit"] = _pulse(age, 1.3)
	match id:
		&"cactus_wound":
			var layers: int = int(values.get("amount", 20)) if active else 0
			output += mini(layers, input * 2)
			frame["special"] = "wound" if active else ""
			frame["metric"] = "创伤%d层 · 承伤%d" % [layers, output]
			frame["detail"] = "附伤不超过原伤害×2"
		&"stacked_vulnerability":
			output = roundi(input * (1.0 + float(values.get("amount", 0.21)))) if active else input
			frame["metric"] = "命中%d → 承伤%d" % [input, output]
			frame["detail"] = "只增加承伤 · 输出不变"
		&"reduction_erosion":
			var reduction: float = maxf(0.0, 0.5 - float(values.get("amount", 0.2))) if active else 0.5
			output = roundi(input * (1.0 - reduction))
			frame["metric"] = "剩余减伤%d%% · 承伤%d" % [roundi(reduction * 100), output]
			frame["detail"] = "示例原减伤50% · 侵蚀20%"
		&"life_floor":
			var minimum: float = float(values.get("amount", 200)) if active else 0.0
			frame["health"] = maxf(minimum, 1000.0 - hits * input)
			frame["value"] = "−%d" % int(minf(input, maxf(0.0, 1000.0 - (hits - 1) * input - minimum)))
			frame["special"] = "floor" if active else ""
			frame["aux"] = minimum
			frame["metric"] = "生命%d · 下限%d" % [int(frame["health"]), int(minimum)]
			frame["detail"] = "战斗损伤下限 · 不额外治疗"
			return
		&"ice_shell":
			var capacity: float = float(values.get("amount", 800)) if active else 0.0
			frame["armor_max"] = maxf(1.0, capacity)
			frame["armor"] = maxf(0.0, capacity - hits * input)
			frame["health"] = maxf(0.0, 1000.0 - maxf(0.0, hits * input - capacity))
			frame["rate"] = 0.0 if frame["armor"] > 0 else 1.0
			frame["effect"] = "ice" if frame["armor"] > 0 else ""
			frame["special"] = "ice_shell" if frame["armor"] > 0 else ""
			frame["value"] = "−%d" % input
			frame["metric"] = "冰壳耐久 %d" % int(frame["armor"])
			frame["detail"] = "雪山持久冰壳示例 · 破壳解冻"
			return
	frame["health"] = maxf(0.0, 1000.0 - hits * output)
	frame["value"] = "−%d" % output

## 命中后的短余辉，不用计时器或每帧创建对象。
static func _pulse(age: float, interval: float) -> float:
	return maxf(0.0, 1.0 - fposmod(age, interval) / 0.35) if age >= interval else 0.0


## 玉米中毒用较高示例血池显示微量毒伤；逐秒保留整数余量。
static func _corn(frame: Dictionary, values: Dictionary, age: float, active: bool) -> void:
	var maximum: int = 10000
	var max_stacks: int = int(values.get("amount", 5))
	var layers: int = mini(max_stacks, 1 + floori(age)) if active else 0
	var total: int = 0
	for tick: int in range(1, floori(age) + 1):
		total += mini(max_stacks, tick) * 5 if active else 0
	frame["max_health"] = float(maximum)
	frame["health_visible"] = true
	frame["health"] = float(maxi(0, maximum - total))
	frame["tint"] = Color(1.03, 0.52, 1.08) if active else Color.WHITE
	frame["hit"] = _pulse(age, 1.0) if active else 0.0
	frame["value"] = "−%d" % (mini(max_stacks, floori(age)) * 5)
	frame["metric"] = "玉米中毒 %d / 5层" % layers
	frame["detail"] = "示例生命10000 · 每层每秒5"
