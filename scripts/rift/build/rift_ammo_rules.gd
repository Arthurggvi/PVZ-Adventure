## 弹药效果参数契约；增加效果类型才扩展协议，增加同类卡只修改资源。
extends RefCounted
class_name RiftAmmoRules

## 各效果参数的闭区间；整数参数独立校验。范围单位为真实格，时长为战斗秒。
const SCHEMA: Dictionary = {
	"slow": {"seconds": Vector2(0.1, 60.0)},
	"fire": {},
	"splash": {"damage": Vector2(1, 100000)},
	"blast": {"damage": Vector2(1, 100000), "width": Vector2(1, 8), "rows": Vector2(1, 7), "primary": Vector2(0, 1)},
	"armor": {"factor": Vector2(1.0, 10.0)},
	"butter": {"seconds": Vector2(0.1, 60.0)},
	"chain": {"count": Vector2(1, 8), "radius": Vector2(0.1, 8.0), "decay": Vector2(0.01, 1.0)},
	"slime": {"seconds": Vector2(0.1, 60.0), "move": Vector2(0.05, 1.0)},
	"parasite": {"seconds": Vector2(0.1, 60.0), "radius": Vector2(0.1, 8.0), "count": Vector2(1, 4), "generations": Vector2(0, 4), "spread_factor": Vector2(0.01, 1.0)},
	"sunder": {"seconds": Vector2(0.1, 60.0), "factor": Vector2(1.0, 10.0)},
	"seed": {"seconds": Vector2(0.1, 60.0), "radius": Vector2(0.1, 8.0), "damage": Vector2(1, 100000), "death_damage": Vector2(1, 100000)},
	"leech": {"fraction": Vector2(0.01, 1.0)},
	"push": {"cells": Vector2(0.01, 2.0)}
}
## 数值不可隐式截断的参数。
const INTEGERS: Array[String] = ["count", "generations", "damage", "death_damage", "rows", "primary"]
## 本模式已审核的程序弹体外观类型。
const SKINS: Array[String] = ["spore", "electric", "slime", "parasite", "sunder", "seed", "leech", "shock", "explosive", "cob_cannon"]

## [param raw] 每张弹药的效果数组。拒绝未知机制、重复项及漏填字段。
static func valid_effects(raw: Variant) -> bool:
	if not raw is Array:
		return false
	var seen: Dictionary[String, bool] = {} # 单卡同机制只有一份权威参数。
	for entry: Variant in raw: # 验证纯数据，不读取战场。
		if not entry is Dictionary or not entry.get("kind") is String or not SCHEMA.has(entry.kind) or seen.has(entry.kind):
			return false
		var fields: Dictionary = SCHEMA[entry.kind] # 当前机制权威字段。
		if entry.size() != fields.size() + 1:
			return false
		for key: String in fields: # 拒绝缺失、NaN、越界和分数计数。
			var value: Variant = entry.get(key) # 当前机制参数。
			var limits: Vector2 = fields[key] # 闭区间。
			if not (value is int or value is float) or not is_finite(value) or float(value) < limits.x or float(value) > limits.y:
				return false
			if key in INTEGERS and not PlantCardInstance.is_nonnegative_integer(value):
				return false
		seen[entry.kind] = true
	return true

## [param effects] 已验证的冻结机制数组；[param kind] 指定机制，缺失返回空字典。
static func find(effects: Array, kind: String) -> Dictionary:
	for effect: Dictionary in effects: # 只遍历少量静态效果。
		if effect.kind == kind:
			return effect
	return {}

## 装备弹药的尺寸下限在派生飞行快照中保留；不改变伤害倍率。
static func flight_scale(shot: Dictionary) -> float:
	return maxf(float(shot.get("scale",1.0)),float(shot.get("minimum_scale",0.0)))
