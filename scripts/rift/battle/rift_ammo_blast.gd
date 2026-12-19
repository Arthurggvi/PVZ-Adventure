## 两种爆炸弹的原生命中适配：碰撞只冻结事件，原有安全队列负责范围伤害。
extends RefCounted

## [param shot] 已冻结的弹药；[param enqueue] 单场派生队列。
static func impact(target: Character000Base, point: Vector2, bullet: Bullet000NormBase, shot: Dictionary, game: MainGameManager, enqueue: Callable) -> void:
	if not RiftShotEmitter.is_battle_active(game):
		return
	var spec: Dictionary = RiftAmmoRules.find(shot.effects, "blast")
	if spec.is_empty():
		return
	var primary: bool = int(spec.primary) == 1
	# 爆炸弹仅碰到敌人时引爆；加农炮可在投射物实际落地时引爆。
	if not is_instance_valid(target) and (not primary or not bool(shot.lobbed)):
		return
	if is_instance_valid(target) and not (target is Zombie000Base or target is ZB000Base or target is EnemyStructureBase):
		return
	var lane: int = target.lane if is_instance_valid(target) and target.lane >= 0 else bullet.lane
	if lane < 0 or game.board == null:
		return
	var anchor: Vector2 = target.global_position if is_instance_valid(target) else point
	var cell: PlantCell = game.board.cell_at_ground_point(anchor, lane)
	var near: PlantCell = cell if cell != null else game.board.nearest_cell(anchor, lane)
	var pitch: Vector2 = Vector2.ONE * float(shot.pitch)
	var center: Vector2 = point
	if near != null:
		pitch = game.board.local_pitch(near)
		var grid_center: Vector2 = near.get_global_rect().get_center()
		center = grid_center if cell != null else Vector2(point.x, grid_center.y)
	var extent: Vector2 = extent_for(pitch,spec)
	if not extent.is_finite() or extent.x <= 0.0 or extent.y <= 0.0:
		return
	# 加农炮的直接命中已结算400；只对其他实际承伤者再应用范围份额。
	var excluded: Array[int] = []
	if primary and is_instance_valid(target):
		excluded.append(target.get_instance_id())
		var receipt: Variant = bullet._resolved_receipt
		if receipt is Dictionary and is_instance_valid(receipt.get("recipient")):
			var id: int = receipt.recipient.get_instance_id()
			if not id in excluded:
				excluded.append(id)
	var cause: int = bullet.hit_scope.death_cause if bullet.hit_scope != null else CombatHitScope.DeathCause.NORMAL
	enqueue.call({"ammo_event":"blast","point":center,"extent":extent,"lane":lane,"rows":int(spec.rows),"damage":maxi(1,roundi(float(spec.damage)*float(shot.factor))),"statuses":int(shot.statuses),"excluded":excluded,"contact":weakref(target) if is_instance_valid(target) and not primary else null,"cause":cause,"heavy":primary,"attribution":RiftAmmoImpact.secondary_source(shot)})

## 格宽和行距独立，斜坡和非正方形地块使用同一个范围计算。
static func extent_for(pitch: Vector2, spec: Dictionary) -> Vector2:
	return pitch * Vector2(float(spec.width),float(spec.rows))

## 范围精确使用原生碰撞查询，实际承伤去重覆盖护卫代伤。
static func resolve(game: MainGameManager, art: RiftAmmoFieldArt, event: Dictionary,receiver: Callable) -> void:
	if not RiftShotEmitter.is_battle_active(game):
		return
	var shape := RectangleShape2D.new()
	shape.size = event.extent
	var radius: int = floori(float(event.rows-1)*0.5)
	var areas: Array[Area2D] = CombatExplosion.query_shape(game.get_world_2d().direct_space_state,shape,Transform2D(0.0,event.point),512,true)
	var candidates: Array[Character000Base] = CombatExplosion.plant_blast_targets(areas,int(event.lane),radius,int(event.statuses))
	# 真实碰撞中心可能处于棋盘边缘；额外爆炸必须也覆盖原命中目标。
	var contact: WeakRef = event.contact as WeakRef
	var target: Character000Base = contact.get_ref() as Character000Base if contact != null else null
	if CombatExplosion.can_hit_plant_blast(target,int(event.lane),radius,int(event.statuses)) and not target in candidates:
		candidates.push_front(target)
	var scope: CombatHitScope = CombatHitScope.for_cause(int(event.cause) as CombatHitScope.DeathCause)
	scope.hit_tags = CombatHitScope.HitTag.EXPLOSION | CombatHitScope.HitTag.AREA
	for id: int in event.excluded:
		scope.exclude_identity(id)
	for candidate: Character000Base in candidates:
		if is_instance_valid(candidate) and not candidate.get_instance_id() in event.excluded:
			RiftAmmoImpact.apply_reported(candidate,int(event.damage),BulletRegistry.AttackMode.Penetration,scope,event.attribution,receiver)
	art.emit_blast(event.point,event.extent,bool(event.heavy))
	if bool(event.heavy):
		SoundManager.play_corn_cob_impact_SFX(game,event.point,false)
	else:
		SoundManager.play_character_SFX(&"Detonation",game,event.point,3)
