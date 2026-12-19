## 可选原生Boss技能配置。无配置时各物种保留原始常量；只接受实际消费的参数。
extends Resource
class_name BossSkillTuning

## 各物种参数的有限闭区间。
const SCHEMAS: Dictionary={
	"ZB001Doctor":{"head_hold_factor":[0.1,10],"ball_speed_factor":[0.1,10]},
	"ZB004MingLantern":{"interval":[1,60],"tidal_after":[1,30],"dual_period":[0,10],"rods":[1,10],"rod_hp":[1,100000],"fuse":[1,60],"rod_hit":[1,100000],"blast":[1,100000],"anchor":[1,100000],"waves":[1,6],"freeze":[0.1,15],"edge":[1,100000]},
	"ZB006Cailleach":{"interval":[1,60],"phase_two_interval":[1,60],"entrance_targets":[0,8],"sleep_targets":[1,8],"shell_hp":[1,100000],"shell_seconds":[1,60],"dr1":[0,0.9],"dr2":[0,0.9],"stars1":[1,20],"stars2":[1,20],"star_fraction":[0.01,1],"howl_shots":[1,200],"rest_targets":[1,20],"rest_fraction":[0.01,1]},
	"ZB007SkyDuke":{"interval":[1,60],"phase_two_interval":[1,60],"opening_fighters":[0,6],"opening_arbiters":[0,6],"assault":[1,12],"transports":[0,4],"crashes":[1,16],"crash_damage":[1,100000],"missiles":[1,12],"missile_damage":[1,100000],"arbiter_limit":[0,6],"immunity":[0.1,15],"turrets":[0,6]}
}
## 原生脚本全局类身份。
@export var actor_class: String=""
## 完整独立参数集合。
@export var parameters: Dictionary={}

## [param type_name] 实际Boss类型；不允许套用其他物种的参数。
func matches(type_name: String) -> bool:
	if actor_class!=type_name or not SCHEMAS.has(actor_class):
		return false
	var schema: Dictionary=SCHEMAS[actor_class]
	if schema.size()!=parameters.size():
		return false
	for key: String in schema:
		var value: Variant=parameters.get(key)
		if not (value is int or value is float) or not is_finite(value) or float(value)<float(schema[key][0]) or float(value)>float(schema[key][1]):
			return false
	return true
