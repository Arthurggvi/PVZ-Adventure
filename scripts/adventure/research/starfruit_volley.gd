## 杨桃整轮离手快照。普通战斗与相位队列使用相同弹数、位置、角度及伤害。
extends RefCounted

const Runtime = preload("res://scripts/adventure/research/starfruit_battle_runtime.gd")
const Aim = preload("res://scripts/adventure/research/starfruit_aim_routes.gd")

## 执行窗口解析实际合法星角；原生金星和紫、蓝派生仍共用一份方向。
static func execute(shot: RepeaterShotContext, origins: PackedVector2Array, rays: PackedVector2Array,
		center: Vector2, traits: int, stellar: bool, comet: bool, meteor: bool) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var resolved: PackedVector2Array = Aim.resolve_rays(shot.game,origins,rays,center,(traits & Bullet008Star.Trait.PIERCE)==0)
	emit(shot,origins,resolved,traits,stellar,comet,meteor)

## [param shot] 的五个 [param origins] 和 [param rays] 已由原生动画冻结；
## [param meteor] 表示本轮兑现明星。执行队列不持有源株。
static func emit(shot: RepeaterShotContext, origins: PackedVector2Array, rays: PackedVector2Array,
		traits: int, stellar: bool, comet: bool, meteor: bool, attack: AttackComponentBulletBase = null) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var runtime = Runtime.for_battle(shot.game) # 战场唯一星弹运行时。
	for index: int in origins.size(): # 普通星、间隙星及同向蓝星保持原发射顺序。
		if not shot.is_active():
			return
		var origin: Vector2 = origins[index] # 本枚真实出射点。
		var ray: Vector2 = rays[index] # 已冻结的原生方向。
		runtime.launch(shot, origin, ray, traits, Bullet008Star.Kind.GOLD, attack)
		if stellar:
			var next: int = (index + 1) % origins.size() # 最后一角与第一角闭合。
			var between: Vector2 = (ray + rays[next]).normalized() # 原生两射线间的角平分线。
			var midpoint: Vector2 = origin.lerp(origins[next], 0.5) # 不读取已退场的动画节点。
			runtime.launch(shot, midpoint + between * 5.0, between, traits, Bullet008Star.Kind.VIOLET, attack)
		if comet:
			runtime.launch(shot, origin + ray * 10.0, ray, traits, Bullet008Star.Kind.BLUE, attack)
	if meteor and shot.is_active():
		runtime.cast_meteor(shot, traits)
