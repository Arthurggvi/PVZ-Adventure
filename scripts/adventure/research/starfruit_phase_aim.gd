## 原版杨桃同一冻结齐射共享一次真实星角分配，不在黑白阶段持有目标。
extends RefCounted
const Aim = preload("res://scripts/adventure/research/starfruit_aim_routes.gd")
var _origins: PackedVector2Array
var _rays: PackedVector2Array
var _center: Vector2
var _include_roof: bool
var _resolved: bool=false

## [param origins] 与 [param rays] 是已离手五个原生星角。
static func capture(origins: PackedVector2Array,rays: PackedVector2Array,center: Vector2,include_roof: bool) -> RefCounted:
	var plan=new()
	plan._origins=origins
	plan._rays=rays
	plan._center=center
	plan._include_roof=include_roof
	return plan

## 第一个载荷实际执行时求解整组；分帧消费不重新扫描敌人。
func direction(game: MainGameManager,index: int) -> Vector2:
	if not _resolved:
		_rays=Aim.resolve_rays(game,_origins,_rays,_center,_include_roof)
		_resolved=true
	return _rays[index]
