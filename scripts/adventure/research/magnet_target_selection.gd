## 原版索敌几何与有界候选排名；永恒只移除局部距离限制。
extends RefCounted
const CELL_WIDTH:float=80.0
const MAX_LANE_DELTA:int=2

## 原逻辑左上角与实际受击矩形的原版距离、行权重。
static func target_score(source:Vector2,target:Rect2,lane_delta:int,eating:bool,scale_factor:float)->float:
	if scale_factor<=0.0 or absi(lane_delta)>MAX_LANE_DELTA or not target.has_area():
		return INF
	var center:Vector2=source+Vector2(0,20.0*scale_factor)
	var nearest:=Vector2(clampf(center.x,target.position.x,target.end.x),clampf(center.y,target.position.y,target.end.y))
	var radius:float=(320.0 if eating else 270.0)*scale_factor
	if center.distance_squared_to(nearest)>radius*radius:
		return INF
	return source.distance_to(target.position)+absi(lane_delta)*CELL_WIDTH*scale_factor

## 同一铁器只被领取一次；物种特有的失去道具行为仍由原生回调负责。
static func can_take_from(zombie:Variant)->bool:
	if not is_instance_valid(zombie) or not zombie is Zombie000Base or zombie.is_queued_for_deletion() or zombie.is_death or zombie.is_hypno or zombie.retiring_from_battle:
		return false
	if not zombie.phase_allows_hit():
		return false
	if zombie.iron_type==Zombie000Base.IronType.Null or not is_instance_valid(zombie.iron_node) or zombie.iron_node.is_be_magnet:
		return false
	if zombie.iron_type in [Zombie000Base.IronType.IronArmor1, Zombie000Base.IronType.IronArmor2] and remaining_iron(zombie) <= 0:
		return false
	if zombie.curr_be_attack_status==Zombie000Base.E_BeAttackStatusZombie.IsDraggedUnder or (zombie is Zombie016Jackbox and zombie.is_pop):
		return false
	return is_instance_valid(zombie.hurt_box_component) and zombie.hurt_box_component.is_in_battle_view()

static func zombie_rect(zombie:Zombie000Base)->Rect2:
	var area:Area2D=zombie.hurt_box_component.hurt_box_real
	var result:=Rect2()
	if not is_instance_valid(area):
		return result
	for child:Node in area.get_children():
		var collider:=child as CollisionShape2D
		if collider==null or collider.shape==null:
			continue
		var bounds:Rect2=collider.global_transform*collider.shape.get_rect()
		result=result.merge(bounds) if result.has_area() else bounds
	return result

static func valid_ladder(ladder:Variant)->bool:
	return is_instance_valid(ladder) and not ladder._destroyed and not ladder.is_queued_for_deletion() and is_instance_valid(ladder.iron_node) and not ladder.iron_node.is_be_magnet

## 不把本体或临时护甲算进真实铁器耐久；无独立血池的铁器为零。
static func remaining_iron(zombie:Zombie000Base)->int:
	var hp:=zombie.hp_component as HpComponentZombie
	match zombie.iron_type:
		Zombie000Base.IronType.IronArmor1:return maxi(0,hp.curr_hp_armor1)
		Zombie000Base.IronType.IronArmor2:return maxi(0,hp.curr_hp_armor2)
		_:return 0

## 僵尸先于已架设梯子。候选只保存本轮容量，不排序无关的所有目标。
static func collect(game:MainGameManager,cell:PlantCell,whole:bool,capacity:int)->Array:
	var ranked:Array[Dictionary]=[]
	var rect:Rect2=cell.get_global_rect()
	var ratio:float=rect.size.x/CELL_WIDTH
	var rows:Array=game.zombie_manager.all_zombies_2d
	var seen:Dictionary[int,bool]={}
	for lane:int in range(rows.size()):
		if not whole and absi(lane-cell.combat_lane)>MAX_LANE_DELTA:
			continue
		for zombie:Variant in rows[lane]:
			if not can_take_from(zombie):
				continue
			var identity:int=zombie.get_instance_id()
			if seen.has(identity):
				continue
			seen[identity]=true
			var bounds:Rect2=zombie_rect(zombie)
			if not bounds.has_area():
				continue
			var score:float=rect.position.distance_to(bounds.position)+absi(lane-cell.combat_lane)*rect.size.x if whole else target_score(rect.position,bounds,lane-cell.combat_lane,zombie.is_attack,ratio)
			if is_finite(score):
				_insert(ranked,zombie,score,capacity)
	var result:Array=[]
	for item:Dictionary in ranked:
		result.append(item.node)
	if result.size()>=capacity:
		return result
	ranked.clear()
	var cells:Array[PlantCell]=[]
	var projected: bool=cell.board.uses_projected_combat_lanes()
	if whole or projected:
		cells=cell.board.cells()
	else:
		for row:int in range(cell.row_col.x-2,cell.row_col.x+3):
			for col:int in range(cell.row_col.y-2,cell.row_col.y+3):
				var other:PlantCell=cell.board.cell_at(Vector2i(row,col))
				if is_instance_valid(other):
					cells.append(other)
	for other:PlantCell in cells:
		if not is_instance_valid(other) or other.is_queued_for_deletion() or not valid_ladder(other.ladder):
			continue
		if whole and not cell.get_viewport_rect().intersects(other.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,other.size)):
			continue
		var dy: int=absi(other.combat_lane-cell.combat_lane)
		var dx: int=absi(other.row_col.y-cell.row_col.y)
		# 扶梯保留原规则的五乘五列距；浮台只改变实际攻防行，不改变逻辑列。
		if projected and not whole and (dy>MAX_LANE_DELTA or dx>MAX_LANE_DELTA):
			continue
		_insert(ranked,other.ladder,maxf(float(dy),dx)+dy*0.05,capacity-result.size())
	for item:Dictionary in ranked:
		result.append(item.node)
	return result

## 稳定实例编号处理等距竞争；单件原版只维护一个最佳项。
static func _insert(ranked:Array[Dictionary],node:Node,score:float,capacity:int)->void:
	var identity:int=node.get_instance_id()
	var index:int=0
	while index<ranked.size():
		var old:Dictionary=ranked[index]
		if score<float(old.score) or (score==float(old.score) and identity<int(old.id)):
			break
		index+=1
	if index>=capacity:
		return
	ranked.insert(index,{"node":node,"score":score,"id":identity})
	if ranked.size()>capacity:
		ranked.pop_back()
