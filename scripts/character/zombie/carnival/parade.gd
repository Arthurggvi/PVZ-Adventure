## 嘉年华演员的战场取样。格伤害复用战斗命中策略，棋盘边界随本局投影。
extends RefCounted

## 活体仍属当前对局时，按 [param who] 自身所在行取脚下格，幕后候场返回空。
static func under(who: Zombie000Base) -> PlantCell:
	var game: MainGameManager = Global.main_game # 图鉴和选卡界面没有正在运作的对局。
	if who.is_show or not is_instance_valid(game) or not game.is_ancestor_of(who) or game.board == null:
		return null
	return game.board.cell_at_ground_point(who.global_position,who.lane)

## 给 [param who] 已离手的道具写入施放时阵营。演员谢幕后禁止由引用回查其状态。
static func ticket(who: Zombie000Base) -> CombatHitScope:
	var scope := CombatHitScope.for_area() # 保留施放者归属与阵营。
	scope.set_attack_origin(who)
	return scope

## 对 [param cell] 上有受击实体的角色造成 [param damage] 穿透伤害。按 [param released] 的施放时阵营结算，
## [param everyone] 为真时连同伴也受伤，同一轮共用 [param struck] 避免多格单位重复受击，返回实际命中数。
static func burst(cell: PlantCell, damage: int, released: CombatHitScope, everyone: bool, struck: Dictionary) -> int:
	if not is_instance_valid(cell) or not cell.is_inside_tree() or damage <= 0:
		return 0
	var box := RectangleShape2D.new() # 以真实格脚底为基准，碰撞查询只做初筛。
	box.size = Vector2(cell.size.x + 24.0,128.0)
	var at := Transform2D(0.0,cell.get_spawn_global_position()-Vector2(0,53)) # 兼容低矮和立姿。
	# 沿用小丑的交互层与双方阵营受击区。
	var candidates := CombatExplosion.query_shape(cell.get_world_2d().direct_space_state,box,at,
			CombatExplosion.combat_actor_mask(2050),true)
	var hits: Array[Area2D] = [] # 以落地当刻的占位为准。
	for area: Area2D in candidates: # 同角色的多个受击框只给一次回执。
		var entity := area.owner as Character000Base # 不结算遮罩或其他触发器。
		if not is_instance_valid(entity):
			continue
		entity = entity.combat_hit_owner()
		if not is_instance_valid(entity) or not entity.combat_target_active() or entity.lane != cell.combat_lane:
			continue
		if entity is Plant000Base:
			var plant := entity as Plant000Base # 防具、附属和多格植物均以实际占格为准。
			if plant.plant_cell != cell and not plant.battle_placement_cells.has(cell):
				continue
		elif cell.board.cell_at_ground_point(entity.global_position,entity.lane) != cell:
			continue
		var identity := entity.get_instance_id() # 锁在整轮爆炸，不能在十字和对角之间跑动吃到八次。
		if struck.has(identity):
			continue
		struck[identity] = true
		hits.append(area)
	return CombatExplosion.resolve_targets(hits,released.attacker_id,cell.combat_lane,0,
			released.exclude_boss,damage,false,everyone,null,released)
