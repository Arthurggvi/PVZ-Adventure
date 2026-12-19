## 三线齐射的明确命中契约；同一株连击规则由已离手快照持有。
extends RefCounted

const Rules=preload("res://scripts/bullet/three_pea_impact_rules.gd")
var _rules: Rules
var _shot: RepeaterShotContext
var _facing: float

func configure(rules: Rules,shot: RepeaterShotContext,facing: float) -> void:
	_rules=rules
	_shot=shot
	_facing=facing

func apply(target: Character000Base,first: bool,armor: bool) -> void:
	_rules.apply(target,first,armor,_shot,_facing)

## bind的参数强持有离手快照，不依赖母株或组件生命周期。
static func apply_bound(target: Character000Base,first: bool,armor: bool,snapshot: RefCounted) -> void:
	snapshot.apply(target,first,armor)

static func source_active(shot: RepeaterShotContext) -> bool:
	return shot.is_active()

static func is_impact(callback: Callable) -> bool:
	if not callback.is_valid() or callback.get_method()!=&"apply_bound":
		return false
	var args: Array=callback.get_bound_arguments()
	return args.size()==1 and args[0] is RefCounted and args[0].get_script().resource_path=="res://scripts/bullet/three_pea_impact_snapshot.gd" and callback==apply_bound.bind(args[0])

static func is_guard(callback: Callable) -> bool:
	if not callback.is_valid() or callback.get_method()!=&"source_active":
		return false
	var args: Array=callback.get_bound_arguments()
	return args.size()==1 and args[0] is RepeaterShotContext and callback==source_active.bind(args[0])
