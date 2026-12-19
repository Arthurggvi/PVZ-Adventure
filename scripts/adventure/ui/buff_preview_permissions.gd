## 资格类演示：用同一组视觉样本对比索敌、阶段与伤害的不同，不执行战斗方法。
extends RefCounted

const IDS: Array[StringName] = [&"concealment", &"school_mist", &"control_immunity", &"time_contract", &"damage_reflection"]

static func apply(frame: Dictionary, entry: Dictionary, time: float, affected: bool) -> bool:
	var id: StringName = entry.get("preview_id", &"")
	if not IDS.has(id):
		return false
	var age: float = maxf(0.0, time - 1.0)
	var active: bool = affected and time >= 1.0
	match id:
		&"concealment":
			frame["offset"] = Vector2(-38, 0)
			frame["alpha"] = 0.57 if active else 1.0
			frame["pose"] = &"idle"
			# 对照僵尸停在植物前，隐蔽组继续走过；两组使用同一个位移时钟。
			frame["aux"] = maxf(-20.0 if active else 66.0, 153.0 - age * 28.0)
			frame["special"] = "concealment"
			frame["metric"] = "无视植物 · 继续前进" if active else "接近植物 · 停下啃咬"
			frame["detail"] = "隐蔽并非伤害无敌"
		&"school_mist":
			var monochrome: bool = active and age < 4.0
			frame["offset"] = Vector2(37, 0)
			frame["pose"] = &"walk"
			frame["rate"] = 1.0
			frame["move"] = -0.8 if monochrome else -1.0
			frame["alpha"] = 0.34 if monochrome else 1.0
			frame["tint"] = Color("bfc0c6") if monochrome else Color.WHITE
			frame["special"] = "school_mist"
			frame["aux"] = 1.0 if monochrome else (2.0 if active else 0.0)
			frame["metric"] = "黑白 · 僵尸迷雾" if monochrome else ("胶片 · 植物迷雾" if active else "普通战场")
			frame["detail"] = "僵尸移速×0.8 · 不可命中" if monochrome else ("植物停攻 · 仍可受击" if active else "双侧均为正常角色")
		&"control_immunity":
			var frozen: bool = time >= 1.0 and not affected
			frame["pose"] = &"walk"
			frame["rate"] = 0.0 if frozen else 1.0
			frame["effect"] = "ice" if frozen else ""
			frame["special"] = "ward" if active else ""
			frame["tint"] = Color("9ceaff") if frozen else Color.WHITE
			frame["health_visible"] = true
			frame["health"] = 1000.0 - floori(age / 2.0) * 100.0
			frame["metric"] = "拒绝控制 · 继续行动" if active else ("冻结 · 停止行动" if frozen else "等待命中")
			frame["detail"] = "同一普通伤害仍然结算"
		&"time_contract":
			var used: int = mini(3, floori(age / 2.0)) if active else 0
			frame["special"] = "time_contract"
			frame["aux"] = used
			frame["counter"] = (3.0 - used) / 3.0 if active else 0.0
			frame["metric"] = "可透支 %d / 3张" % (3 - used) if active else "冷却中 · 不可种植"
			frame["detail"] = "成功种植才偿还剩余CD"
			frame["alpha"] = 0.3
		&"damage_reflection":
			var input: int = int(entry.get("preview", {}).get("input", 100))
			var hits: int = floori(age / 1.5)
			var reflected: int = input if active else 0
			frame["offset"] = Vector2(-39, 0)
			frame["health_visible"] = true
			frame["health"] = maxf(0.0, 1000.0 - hits * input)
			frame["aux"] = maxf(0.0, 1000.0 - hits * reflected)
			frame["reflected"] = reflected
			frame["special"] = "damage_reflection"
			frame["hit"] = maxf(0.0, 1.0 - fposmod(age, 1.5) / 0.45) if hits > 0 else 0.0
			frame["value"] = "−%d" % input
			frame["metric"] = "实伤%d · 反伤%d" % [input, reflected]
			frame["detail"] = "攻击者生命%d / 1000" % int(frame["aux"])
	return true
