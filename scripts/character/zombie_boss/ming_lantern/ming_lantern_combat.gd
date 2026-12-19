## 结算明灯技能的命中和本体死亡时的清场。
extends RefCounted
class_name MingLanternCombat

## 灯条插入本格的基础伤害。
const ROD_IMPACT := 300
## 水下爆炸的基础伤害，命中僵尸时再乘对应倍率。
const UNDERWATER_DAMAGE := 8000
## 主浪对僵尸的未折算伤害，原生遭遇实扣 100 点。
const WAVE_IMPACT_DAMAGE := 200
## 原生技能对僵尸使用的伤害倍率，也是魅惑僵尸的固定倍率。
const NATIVE_ZOMBIE_DAMAGE_RATIO := 0.5

## 本场战斗的棋盘和角色索引；图鉴演出不创建此结算器。
var game: MainGameManager
## 明灯本人，也是其直接伤害和碾压的归因。
var caster: ZB000Base
## 浪是否穿过普通僵尸，穿过时仍受植物阻挡。
var pierce_zombies: bool = false
## 友方僵尸受技能伤害的倍率。
var friendly_damage_ratio: float = NATIVE_ZOMBIE_DAMAGE_RATIO
## 首道浪对可受强制位移的僵尸推动的格数。
var wave_zombie_push_cells: float = 1.0
## 震荡对植物的冻结时间，单位为战斗秒。
var plant_freeze_seconds: float = 3.0
## 海啸结束首批推移后，是否从左向右补浪。
var tide_return_wave: bool = false
## 植物棋盘迁移后的滑行表现。
const PlantSlide = preload("res://scripts/character/zombie_boss/ming_lantern/ming_lantern_plant_slide.gd")
## 同次滔天内灯条爆炸实际受害身份去重。
var tidal_active: bool=false
var tidal_hits: Dictionary={}

## [param active_now] 本次滔天开始或结束；不影响正常技能。
func set_tidal(active_now: bool) -> void:
	tidal_active=active_now
	tidal_hits.clear()

## 本次入场的战场仍在运行，格子允许修改。
func active() -> bool:
	return is_instance_valid(game) and is_instance_valid(game.zombie_manager) \
		and game.zombie_manager.is_game_running() and game.board != null and game.board.allows_mutation()

## 明灯死亡时处决本战场登记的普通僵尸，包括已魅惑和仍在入场的实例。
func defeat_remaining_zombies() -> void:
	if not active():
		return
	for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d.duplicate(): # 死亡回调会同步从原列表移除角色。
		if _alive(zombie):
			zombie.retire_from_battle(true)

## [param address] 的受力最外层植物受伤，经过本格的僵尸按对应倍率受伤。
func rod_impact(address: Vector2i) -> void:
	if not active():
		return
	var cell: PlantCell = game.board.cell_at(address) # 灯条落下时重新定位实际地块。
	if cell == null:
		return
	# 依次选择保护壳、核心植物、伴生或底座，灯条插入一次只打中一株。
	var victim: Plant000Base
	for slot: CharacterRegistry.PlacePlantInCell in [CharacterRegistry.PlacePlantInCell.Shell,
			CharacterRegistry.PlacePlantInCell.Norm, CharacterRegistry.PlacePlantInCell.Imitater]: # 与普通啃食一致的层级。
		var candidate: Plant000Base = cell.plant_in_cell.get(slot) as Plant000Base # 读取当前格最外层。
		if _alive(candidate):
			victim = candidate
			break
	if victim == null:
		victim = cell.first_companion_plant()
		if victim == null:
			var residents: Array[Plant000Base] = cell.living_plants() # 底座或悬浮层由地块返回实际占用。
			if not residents.is_empty():
				victim = residents[0]
	if victim != null:
		_hit(victim,caster.skill_int("rod_hit",ROD_IMPACT))
	for zombie: Zombie000Base in _zombies([cell]): # 仍命中经过落点的双方僵尸。
		_hit(zombie, int(caster.skill_int("rod_hit", ROD_IMPACT) * _zombie_damage_ratio(zombie)))

## [param address] 为 3×3 爆心，多格植物在同一次爆炸只受一次伤害。
func underwater_blast(address: Vector2i) -> void:
	if not active():
		return
	var area: Array[PlantCell] = game.board.neighbors(game.board.cell_at(address), 1) # 地图边缘按实际可用格裁切。
	var blast_scope: CombatHitScope = CombatHitScope.for_plant_attack(caster, CombatHitScope.PlantImpact.EXPLOSION) # 同一爆炸共享加护费用。
	for plant: Plant000Base in _plants(area): # 爆炸伤害各株实际生命。
		if _alive(plant):
			var id: int=plant.get_instance_id()
			if caster.encounter_tuning!=null and tidal_active:
				if tidal_hits.has(id):
					continue
				tidal_hits[id]=true
			plant.be_attacked_bullet(caster.skill_int("blast",UNDERWATER_DAMAGE),BulletRegistry.AttackMode.Penetration,false,false,0,-1,null,blast_scope)
	for zombie: Zombie000Base in _zombies(area): # 保留原有防御与受击处理。
		_hit(zombie, int(caster.skill_int("blast", UNDERWATER_DAMAGE) * _zombie_damage_ratio(zombie)))

## [param address] 为 3×3 锚尖落点。植物按遭遇规则承受碾压，僵尸伤害以含护甲的当前生命计算。
func anchor_impact(address: Vector2i) -> void:
	if not active():
		return
	var area: Array[PlantCell] = game.board.neighbors(game.board.cell_at(address), 1) # 使用真实占格而非锚图片大小。
	for plant: Plant000Base in _plants(area): # 逐个复核，多格植物不会重复碾压。
		if _alive(plant):
			if caster.encounter_tuning==null:
				plant.be_hit_instantly(CombatHitScope.for_plant_attack(caster,CombatHitScope.PlantImpact.CRUSH))
			else:
				plant.be_hit_from(caster.skill_int("anchor",300),caster,BulletRegistry.AttackMode.Penetration,false,false,CombatHitScope.PlantImpact.CRUSH)
	for zombie: Zombie000Base in _zombies(area): # 保留碾压的向上取整。
		if _alive(zombie):
			_hit(zombie, ceili(zombie.hp_component.get_all_hp() * _zombie_damage_ratio(zombie)))

## [param address] 为震颤中心，[param origin] 和 [param radius] 描述当前椭圆的世界几何。
## [param touched] 在主环和余波之间共享，以免同次震颤刷新控制。
func ring_progress(address: Vector2i, origin: Vector2, radius: Vector2, touched: Dictionary[int, bool]) -> void:
	if not active() or radius.x <= 0.0 or radius.y <= 0.0:
		return
	var area: Array[PlantCell] = game.board.neighbors(game.board.cell_at(address), 2) # 控制不会超出五行五列。
	for cell: PlantCell in area: # 按真实居住格判断多格植物的首次接触。
		if ((cell.get_global_rect().get_center() - origin) / radius).length_squared() > 1.0:
			continue
		for plant: Plant000Base in cell.living_plants(): # 施加纯冻结及后续减速，无冰弹附伤。
			var id: int = plant.get_instance_id() # 同一效果的命中身份。
			if not touched.has(id):
				touched[id] = true
				plant.apply_ice_freeze_control(caster.skill_float("freeze", plant_freeze_seconds), 4.0)
	for zombie: Zombie000Base in _zombies(area): # 普通僵尸只减速。
		var id: int = zombie.get_instance_id() # 本环的已接触标记。
		if not touched.has(id) and ((zombie.global_position - origin) / radius).length_squared() <= 1.0:
			touched[id] = true
			zombie.be_ice_decelerate(6.0)

## [param lane] 是攻击行，[param left]、[param right] 是本帧浪覆盖的左右坐标。
## [param push_cells] 为植物顺推步数。[param rightward] 为回浪，只结算植物。
## [param hit_zombies] 记录 [param wave] 已扫过的僵尸。返回截停横坐标，仍可前进时返回 NAN。
func wave_contact(lane: int, left: float, right: float, push_cells: int,
		hit_zombies: Dictionary, wave: MingLanternWave, rightward: bool) -> float:
	if not active():
		return NAN
	var cells: Array[PlantCell] = game.board.row_cells(lane) # 沿当前攻击行扫描实格。
	var plant_cell: PlantCell # 该方向上最先阻挡浪头的地块。
	var front: float = right + 1.0 if rightward else left - 1.0 # 从最远侧开始挑选最早接触的位置。
	for cell: PlantCell in cells: # 两种方向共用真实地块的中心。
		var x: float = cell.get_global_rect().get_center().x # 浪越过格心时才接触占位植物。
		if x >= left and x <= right and (x < front if rightward else x > front) and not cell.living_plants().is_empty():
			front = x
			plant_cell = cell
	if not rightward:
		var zombies: Array[Zombie000Base] = _zombies(cells) # 回浪完全跳过僵尸索引。
		if not pierce_zombies:
			var blocker: Zombie000Base # 原生非贯穿浪的第一个僵尸阻挡者。
			for zombie: Zombie000Base in zombies: # 与植物位置比较先后。
				var x: float = zombie.global_position.x # 横向脚点作为碰撞位置。
				if x > front and x >= left and x <= right:
					front = x
					blocker = zombie
			if blocker != null:
				_hit_wave_zombie(blocker, lane)
				return front
		else:
			var limit: float = front if plant_cell != null else left # 植物挡住后方，不结算越过截停点的僵尸。
			var contacts: Array[Zombie000Base] = [] # 单次浪对每个僵尸结算一次。
			for zombie: Zombie000Base in zombies: # 收集这一帧的新增接触。
				var x: float = zombie.global_position.x # 以当前脚点对齐水花。
				if x >= limit and x <= right and not hit_zombies.has(zombie.get_instance_id()):
					contacts.append(zombie)
			contacts.sort_custom(func(a: Zombie000Base, b: Zombie000Base) -> bool:
				return a.global_position.x > b.global_position.x)
			for zombie: Zombie000Base in contacts: # 从右往左依次结算。
				if not _alive(zombie):
					continue
				hit_zombies[zombie.get_instance_id()] = true
				wave.splash_at(zombie.global_position.x)
				_hit_wave_zombie(zombie, lane)
	if plant_cell != null:
		var positions: Dictionary = PlantSlide.capture(cells) # 先记录植物的可见起点。
		_push_plant_chain(plant_cell, push_cells, 1 if rightward else -1)
		PlantSlide.play(positions, push_cells)
		return front
	return NAN

## 首浪伤害 [param zombie]，存活时沿 [param lane] 应用本遭遇的格数位移。
func _hit_wave_zombie(zombie: Zombie000Base, lane: int) -> void:
	_hit(zombie, int(WAVE_IMPACT_DAMAGE * _zombie_damage_ratio(zombie)))
	if _alive(zombie) and wave_zombie_push_cells > 0.0:
		var pitch: float = BoardQueries.local_pitch(game.board, game.board.nearest_cell(zombie.global_position, lane)).x # 按命中处棋盘格宽换算。
		zombie.move_component.apply_forced_displacement(Vector2(-pitch * wave_zombie_push_cells, 0.0), 0.19)

## [param entry] 为被击中的植物格，[param steps] 为推进次数，[param direction] 为每次的列偏移。
func _push_plant_chain(entry: PlantCell, steps: int, direction: int) -> void:
	for _step: int in range(steps): # 二阶段先完成一次占格，再按新位置结算第二格。
		if entry == null or entry.living_plants().is_empty():
			return
		var chain: Array[PlantCell] = [entry] # 沿行进方向追踪连续占位。
		var gap: PlantCell = _adjacent_cell(entry, direction) # 当前接续位置。
		while gap != null and not gap.living_plants().is_empty():
			chain.append(gap)
			gap = _adjacent_cell(gap, direction)
		var moved: Dictionary[int, bool] = {} # 多格植物的占格重叠只移动一次。
		for index: int in range(chain.size() - 1, -1, -1): # 从推进方向最远的一端开始腾位。
			var source: PlantCell = chain[index] # 候选植物所属的实际物理列。
			var plants: Array[Plant000Base] = source.living_plants() # 先查看是否需要整格搬动承托。
			var destination: PlantCell = _adjacent_cell(source, direction) # 本格的收力位置。
			if destination != null and plants.size() > 1 and is_instance_valid(source.get_support_plant()):
				if not source.relocate_supported_stack(destination):
					return
				for plant: Plant000Base in plants: # 已移动的承托成员不参与后续单株处理。
					moved[plant.get_instance_id()] = true
				continue
			for plant: Plant000Base in plants: # 普通与多格植物沿用经完整预检的占格迁移。
				var id: int = plant.get_instance_id() # 一次推进中只结算一次。
				if moved.has(id) or not _alive(plant):
					continue
				moved[id] = true
				var home: PlantCell = plant.plant_cell # 多格植物以权威主格搬移。
				var next: PlantCell = _adjacent_cell(home, direction) # 以权威主格迁移，允许多格重叠。
				if next == null:
					if caster.encounter_tuning!=null:
						plant.be_hit_from(caster.skill_int("edge",100),caster,BulletRegistry.AttackMode.Penetration,false,false,CombatHitScope.PlantImpact.CRUSH)
						return # 边缘阻止本次整个推移链，不清除植物腾位置。
					plant.be_hit_instantly(CombatHitScope.for_plant_attack(caster,CombatHitScope.PlantImpact.CRUSH))
				elif not home.relocate_plant(plant, next):
					return
		entry = _adjacent_cell(entry, direction)

## 返回 [param source] 沿 [param direction] 的同平台相邻格，断开处返回 null。
func _adjacent_cell(source: PlantCell, direction: int) -> PlantCell:
	if not is_instance_valid(source):
		return null
	var neighbor: PlantCell = game.board.cell_at(source.row_col + Vector2i(0, direction)) # 两个方向都只检查当前逻辑行的紧邻列。
	if neighbor == null:
		return null
	if direction > 0:
		return neighbor if game.board.right_of(source) == neighbor else null
	return neighbor if game.board.right_of(neighbor) == source else null

## [param zombie] 被魅惑后不享受明灯友军的伤害倍率。
func _zombie_damage_ratio(zombie: Zombie000Base) -> float:
	return NATIVE_ZOMBIE_DAMAGE_RATIO if zombie.is_hypno else friendly_damage_ratio

## [param area] 内各植物只登记一次，保留多格占位。
func _plants(area: Array[PlantCell]) -> Array[Plant000Base]:
	var plants: Array[Plant000Base] = [] # 同帧结算用快照。
	for cell: PlantCell in area: # 枚举每格所有存活植物层。
		for plant: Plant000Base in cell.living_plants(): # 实际节点作为去重依据。
			if not plants.has(plant):
				plants.append(plant)
	return plants

## 返回在 [param area] 脚点横向范围内的普通僵尸，包括已魅惑者。
func _zombies(area: Array[PlantCell]) -> Array[Zombie000Base]:
	var result: Array[Zombie000Base] = [] # 不受逐个伤害引起的原始行列表移除影响。
	var lanes: Dictionary[int, Array] = {} # 每行只扫描一次。
	for cell: PlantCell in area: # 按当前行记录地块的实际横向范围。
		var lane: int = cell.combat_lane # 地块当前投影到的实际攻击行。
		if not lanes.has(lane):
			lanes[lane] = []
		lanes[lane].append(cell.get_global_rect())
	for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d: # 含不再登记在敌方行索引的魅惑僵尸。
		if not _alive(zombie) or not lanes.has(zombie.lane) or not zombie.hurt_box_component.is_enabling:
			continue
		var x: float = zombie.global_position.x # 同行内以地面接触点而非贴图边缘定位。
		for rect: Rect2 in lanes[zombie.lane]: # 有间隔的地块不合并成实心矩形。
			if x >= rect.position.x and x < rect.end.x:
				result.append(zombie)
				break
	return result

## [param target] 在同步回调之后仍存在且可以继续交互时返回 true。
func _alive(target: Character000Base) -> bool:
	return is_instance_valid(target) and target.is_inside_tree() and not target.is_death and not target.is_queued_for_deletion()

## 通过现有生命入口给 [param target] 施加 [param damage] 点穿透伤害。
func _hit(target: Character000Base, damage: int) -> void:
	if _alive(target):
		var scope: CombatHitScope = CombatHitScope.for_plant_attack(caster) if target is Plant000Base else null # 仅对植物保留反伤来源。
		target.be_attacked_bullet(damage, BulletRegistry.AttackMode.Penetration, false, false, 0, -1, null, scope)
