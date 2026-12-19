## 都市之心的灯阵。每次起灯独占一个实例，判定、灯位和消退都读取同一个战斗时钟。
extends RefCounted

## 五种主动作的次序也是二阶段五个独立时钟的索引。
enum Act { ALONE, FIRE, HUNGER, ABYSS, LOST }
## 按 [enum Act] 排列的主灯色，战场和图鉴在同一动作上使用同一束光。
const COLORS := [Color("b450ff"), Color("ff3823"), Color("ffb529"), Color("6164ff"), Color("21f992")]
## 两个阶段的主动作间隔，单位为战斗秒，不含登场和转场。
const CAST_INTERVAL := 7.0
## 揭面后白爵士和全场僵尸共用的承伤倍率，2 倍对应 100% 易伤。
const PHASE_TWO_DAMAGE_FACTOR := 2.0
## 透视棋盘。只对本次遭遇引用，不假设五行九列。
const Deck := preload("../city_deck_geometry.gd")
## 二阶段单灯的间隔，单位为战斗秒。
const INTERVALS := [15.0,12.0,8.0,8.0,6.0]
## 深渊群体免伤与加速共用的战斗秒数。
const ABYSS_BUFF_SECONDS := 1.0
## 以单格为宽的扫描面从一端移动到另一端的秒数。
const SWEEP := 3.25
## 每次主动作的施放点，准备姿势在此之前完成。
signal cast(kind: int)
## 光心瞬态。爆炸、出兵和靛灯脉冲分别使用自己的空间位置。
signal impact(kind: int, point: Vector2)

## 一盏灯独有的判定和时间。对象编号同时是无效化效果唯一的解除凭据。
class Cue:
	## 光谱编号，与 Act 一致。
	var kind: int
	## 稳定的来源编号，供灯架定位。
	var index: int
	## 尚未起灯时为负数。
	var age := 0.0
	## 熄灯时刻，单位为秒。
	var end := 0.0
	## 落在甲板上的脚点。
	var point := Vector2.ZERO
	## 行、列，移动灯的列随扫描实时更新。
	var cell := Vector2i.ZERO
	## 焦点使用弱引用，允许安全铲除或退场。
	var subject: WeakRef
	## 每次出兵或点亮时推进一次。
	var count := 0
	## 仅在原生无效化申请成功后释放对应来源。
	var locked := false
	## 标明二阶段独立灯，红灯仅扫单行，其他灯据此收敛光晕。
	var single := false
	## 靛灯的单次点亮或金灯出兵产生瞬态。
	var pulse := 0.0
	## 发光强度，熄灭间歇不会触发碰撞。
	var energy := 1.0
	## 这一束扫过的对象。按实例去重，不用植物槽或实时位置做键。
	var hits: Dictionary = {}

## 仍有实际效果的灯。表现层只读。
var lamps: Array[Cue] = []
## 正式演员和战斗寿命一致。
var boss: ZB003WhiteDuke
## 当前战场提供格子与原生增援入口。
var game: MainGameManager
## 「渴望」的主灯和副灯共用这份援军名单。变种替换原种的位置，保留五种等概率和原抽取顺序。
var summon_pool: Array[CharacterRegistry.ZombieType] = [
	CharacterRegistry.ZombieType.Z001Norm,
	_urban_or_base("Z047UrbanDancer", CharacterRegistry.ZombieType.Z010Dancer),
	_urban_or_base("Z046UrbanJackson", CharacterRegistry.ZombieType.Z009Jackson),
	_urban_or_base("Z048UrbanPole", CharacterRegistry.ZombieType.Z004PoleVaulter),
	CharacterRegistry.ZombieType.Z005Bucket,
]
## 主动作计时独立于所有持续效果。
var until_cast := 1.45
## 首轮依次亮相，后续每轮随机排列且不连续重招。
var sequence: Array[int] = [0,1,2,3,4]
## 五个独立的二阶段节拍。
var auxiliary: Array = []
## 灯位序号单调递增。
var _serial := 0
## 配对的靛灯每轮尽量照向不同的人。
var _chosen := {}
## 不扰动波次的随机流。
var _rng := RandomNumberGenerator.new()


## 每场只解析一次都市变种的枚举名 [param urban_key]。未注册或缺少场景时保留原种 [param base]。
static func _urban_or_base(urban_key: String, base: CharacterRegistry.ZombieType) -> CharacterRegistry.ZombieType:
	var species: CharacterRegistry.ZombieType = CharacterRegistry.ZombieType.get(urban_key, CharacterRegistry.ZombieType.Null) # 变种拥有独立的物种编号。
	var entry: Dictionary = CharacterRegistry.ZombieInfo.get(species, {}) # 仅读注册信息，不提前加载角色。
	var path: String = entry.get(CharacterRegistry.ZombieInfoAttribute.ZombieScenes, "") # 与后续外观准备共用注册路径。
	return species if not path.is_empty() and ResourceLoader.exists(path, "PackedScene") else base


## 以 [param duke] 为所有攻击来源。[param battle] 负责原生伤害、位置和召唤槽位。
func setup(duke: ZB003WhiteDuke, battle: MainGameManager) -> void:
	boss = duke
	game = battle
	_rng.randomize()


## 从爆闪退去时开始计时，不补发剪影期间的动作。
func second_phase() -> void:
	auxiliary = INTERVALS.duplicate()


## 返回有效的战场目标，区分铲掉的原株与同格新种的植物。
func _alive(actor: Character000Base) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() and not actor.is_death and not actor.is_hypno


## 获取 [param lamp] 的原目标。无引用或刚被铲除时返回空。
func _subject(lamp: Cue) -> Character000Base:
	return lamp.subject.get_ref() as Character000Base if lamp.subject != null else null


## [param lo] 到 [param hi] 是含首尾的列范围，[param row] 为 -1 时查全部行。
func _plants(lo: int = 0, hi: int = Deck.COLUMNS-1, row: int = -1) -> Array[Plant000Base]:
	var result: Array[Plant000Base] = [] # 跨格实体只进入候选一次。
	for r: int in Deck.ROWS: # 只遍历战斗甲板。
		if row >= 0 and r != row:
			continue
		for col: int in range(maxi(0,lo), mini(Deck.COLUMNS,hi+1)): # 边界爆炸裁在本行内。
			var tile: PlantCell = game.board.cell_at(Vector2i(r,col)) # 使用占位器，不按画面重叠猜测。
			if tile == null:
				continue
			for plant: Plant000Base in tile.living_plants(true): # 保护层也是真实受击目标。
				if _alive(plant) and not result.has(plant):
					result.append(plant)
	return result


## 甲板和接驳桥上已经登场的非魅惑敌人。
func _enemies() -> Array[Zombie000Base]:
	var result: Array[Zombie000Base] = [] # 排除展示实体和镜头外等候的队伍。
	for actor: Zombie000Base in game.zombie_manager.all_zombies_1d: # Boss 自身不参与受益判定。
		if _alive(actor) and not actor.is_show and actor.global_position.x < Deck.VIEW.x and actor.lane >= 0 and actor.lane < Deck.ROWS:
			result.append(actor)
	return result


## [param target] 的真实脚点不随动画上下漂移。
func _feet(target: Character000Base) -> Vector2:
	if target is Plant000Base:
		var rc: Vector2i = (target as Plant000Base).plant_cell.row_col # 与格子绘制使用同一投影。
		return Deck.foot(rc.x,rc.y)
	return target.global_position


## [param kind] 与 [param duration] 分别为动作和寿命，[param rc] 为起始行列。
func _add(kind: int, duration: float, rc := Vector2i.ZERO) -> Cue:
	var lamp := Cue.new() # 每盏灯独立持有目标，即使同色重叠也不覆盖。
	_serial += 1
	lamp.index = _serial
	lamp.kind = kind
	lamp.end = duration
	lamp.cell = rc
	lamp.point = Deck.foot(rc.x,rc.y)
	lamps.append(lamp)
	return lamp


## 从 [param list] 中抽走一个目标；同组不重复。
func _pick(list: Array) -> Variant:
	return list.pop_at(_rng.randi_range(0,list.size()-1))


## 发出 [param kind]。二阶段 [param single] 仅发一灯，不改变主动作节拍。
func _perform(kind: int, single: bool) -> void:
	match kind:
		Act.ALONE, Act.LOST:
			var lost := kind == Act.LOST # 绿色只看车头侧前三列。
			var pool := _plants(0,2 if lost else Deck.COLUMNS-1) # 无候选时空放，绝不补抓越界对象。
			for slot: int in mini(pool.size(),1 if single else (4 if lost else 3)): # 一束只跟一个实例。
				var plant: Plant000Base = _pick(pool) # 同格重种不会继承计时。
				var lamp := _add(kind,6.0 if lost else 5.0,plant.plant_cell.row_col) # 每种灯的生效时长。
				lamp.single = single
				lamp.subject = weakref(plant)
				if lost:
					lamp.locked = AdventurePlantNegativeEffects.apply(plant,AdventurePlantNegativeEffects.Kind.NULLIFICATION,lamp.get_instance_id())
		Act.FIRE:
			for i: int in (1 if single else Deck.ROWS): # 奇数行从前扫向后，偶数行相反。
				var row := _rng.randi_range(0,Deck.ROWS-1) if single else i # 单灯随机行。
				var lamp := _add(kind,SWEEP,Vector2i(row,0 if row%2 == 0 else Deck.COLUMNS-1)) # 蓄光后依次发动。
				lamp.single = single
				lamp.age = -.63 - (.0 if single else float(row)*.16)
		Act.HUNGER:
			for i: int in (1 if single else Deck.ROWS): # 每条路都能出兵。
				var row := _rng.randi_range(0,Deck.ROWS-1) if single else i # 单灯只选一行。
				var first := maxi(0,Deck.COLUMNS-5) # 末五列，不含接驳桥。
				var pool := _plants(first,Deck.COLUMNS-1,row) # 优先锁植物，之后保留该位置。
				var col := _rng.randi_range(first,Deck.COLUMNS-1) if pool.is_empty() else (_pick(pool) as Plant000Base).plant_cell.row_col.y # 空行随机落点。
				_add(kind,7.,Vector2i(row,col)).single = single
		Act.ABYSS:
			for slot: int in (1 if single else 2): # 初次点亮后，主动作另有四轮重新锁定。
				_add(kind,.96 if single else 6.56).single = single


## [param dt] 使用战斗秒数。演出暂停时不推进事件，不使用场外计时器。
func advance(dt: float) -> void:
	until_cast -= dt
	if until_cast <= 0.0:
		var kind: int = sequence.pop_front() # 主动作的间隔与召唤和重锁无关。
		until_cast += CAST_INTERVAL
		cast.emit(kind)
		_perform(kind,false)
		if sequence.is_empty():
			var next: Array[int] = [0,1,2,3,4] # 每轮五种各出现一次。
			next.erase(kind)
			sequence.append(_pick(next))
			next.append(kind)
			while not next.is_empty():
				sequence.append(_pick(next))
	for kind: int in auxiliary.size(): # 五个计时器可以在同一帧同时触发。
		auxiliary[kind] -= dt
		if auxiliary[kind] <= 0.0:
			auxiliary[kind] += INTERVALS[kind]
			_perform(kind,true)
	_chosen.clear()
	for i: int in range(lamps.size()-1,-1,-1): # 倒序回收，保证同帧多束到期时不漏灯。
		var lamp := lamps[i] # 一次推进对应一次判定。
		lamp.pulse = maxf(0.,lamp.pulse-dt*3.6)
		lamp.age += dt
		match lamp.kind:
			Act.ALONE, Act.LOST:
				var plant := _subject(lamp) as Plant000Base # 铲除和退出格子都解除。
				if not _alive(plant) or not is_instance_valid(plant.plant_cell) or not plant.plant_cell.living_plants(true).has(plant):
					_retire(lamp)
					continue
				lamp.cell = plant.plant_cell.row_col
				lamp.point = _feet(plant)
				if lamp.kind == Act.ALONE and lamp.age >= lamp.end:
					_detonate(lamp)
			Act.HUNGER:
				while lamp.count < 2 and lamp.age >= (lamp.count+1)*3.0:
					lamp.count += 1
					_summon(lamp)
			Act.FIRE:
				_sweep(lamp,dt)
			Act.ABYSS:
				_sink(lamp)
		if lamp.age >= lamp.end:
			_retire(lamp)


## [param lamp] 只清除属于自身的无效化，不抢占其他来源。
func _retire(lamp: Cue) -> void:
	if lamp.locked:
		AdventurePlantNegativeEffects.release(_subject(lamp) as Plant000Base,AdventurePlantNegativeEffects.Kind.NULLIFICATION,lamp.get_instance_id())
	lamps.erase(lamp)


## 撤场立即停止所有布灯及待执行判定。
func clear() -> void:
	for lamp: Cue in lamps.duplicate(): # 先解除状态，再丢弃弱引用。
		_retire(lamp)
	auxiliary.clear()


## [param lamp] 的中心和相邻八格均走原生瞬杀入口。
func _detonate(lamp: Cue) -> void:
	impact.emit(Act.ALONE,lamp.point)
	var victims: Array[Plant000Base] = [] # 捕捉起爆时刻的占格快照。
	for row: int in range(maxi(0,lamp.cell.x-1),mini(Deck.ROWS,lamp.cell.x+2)): # 上下相邻行。
		victims.append_array(_plants(lamp.cell.y-1,lamp.cell.y+1,row))
	for plant: Plant000Base in victims: # 保护与死亡结算由共用攻击门禁处理。
		if _alive(plant):
			plant.be_hit_instantly(CombatHitScope.for_plant_attack(boss),true)


## [param lamp] 从上一次到当前落点的扫掠区完整覆盖 [param dt]，低帧率也不会漏列。
func _sweep(lamp: Cue, dt: float) -> void:
	lamp.energy = .23 if lamp.age < 0. else 1.
	if lamp.age < 0.:
		return
	var row := lamp.cell.x # 行宽随透视改变。
	var left := Deck.foot(row,0) # 首列脚点。
	var right := Deck.foot(row,Deck.COLUMNS-1) # 尾列脚点。
	var f := clampf(lamp.age/SWEEP,0.,1.) # 奇偶行反向。
	var previous := clampf((lamp.age-dt)/SWEEP,0.,1.) # 扫过的起点。
	lamp.point = left.lerp(right,f if row%2 == 0 else 1.-f)
	var old_x := lerpf(left.x,right.x,previous if row%2 == 0 else 1.-previous) # 上次照射的中心。
	var units := _plants(0,Deck.COLUMNS-1,row) # 同行全部可照射对象。
	var targets: Array = [] # 可混合植物和僵尸。
	targets.append_array(units)
	for enemy: Zombie000Base in _enemies(): # 只照到当前行。
		if enemy.lane == row:
			targets.append(enemy)
	for target: Character000Base in targets: # 同一盏灯每人仅施加一次。
		if lamp.hits.has(target.get_instance_id()):
			continue
		var x := _feet(target).x # 不按动画中心计算。
		if x < minf(lamp.point.x,old_x)-43. or x > maxf(lamp.point.x,old_x)+43.:
			continue
		lamp.hits[target.get_instance_id()] = true
		if target is Plant000Base:
			AdventurePlantNegativeEffects.apply(target,AdventurePlantNegativeEffects.Kind.BURN,0,10.)
		else:
			AdventureZombieTimedSpeedBoost.apply_to(target,2.,12.)


## [param lamp] 的固定坐标是原生出生位置，保留正式等阶、掉落和容量限制。
func _summon(lamp: Cue) -> void:
	var species: CharacterRegistry.ZombieType = summon_pool[_rng.randi_range(0, summon_pool.size() - 1)] # 准入和出生使用同一物种，不因变种再抽签。
	var manager := game.zombie_manager # 仍由本场管理器分配槽位。
	var tier := boss.encounter_summon_tier(&"tier4") # 不沿用自然波次的等阶。
	if manager.available_zombie_slots(1) < 1 or not boss.admits_skill_summon(manager,species,tier):
		return
	var actor := manager.zombie_wave_manager.zombie_wave_create_manager.spawn_boss_support(boss,species,tier,lamp.cell.x) # 召唤无掉落。
	if is_instance_valid(actor):
		actor.global_position = lamp.point
		# 光里先露出侧影，脚步落地后恢复本色。仅改变显示组件，出生格与交互时刻完全一致。
		var body:=actor.body # 按角色管理动画，离场时随节点自动终止。
		var x:=body.position.x # 原始身体偏移，保留撑杆起跳和路面颠簸。
		var shade:=body.modulate # 保留上层战场照明。
		var walk:=body.create_tween() # 光影中的一步约半秒。
		body.position.x=x+22.
		body.modulate=Color(.11,.06,.027,.22)
		walk.tween_property(body,^"position:x",x,.56).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		walk.parallel().tween_property(body,^"modulate",shade,.48).set_trans(Tween.TRANS_SINE)
		lamp.pulse = 1.
		impact.emit(Act.HUNGER,lamp.point)


## [param lamp] 每次重新点亮才抽签。蓝光衰减时不重复刷新状态。
func _sink(lamp: Cue) -> void:
	var turn := mini(4,floori(lamp.age/1.4)) # 主灯第一次加四次，额外灯只活一拍。
	lamp.energy = 1.-smoothstep(.67,1.01,lamp.age-float(turn)*1.4)
	if turn < lamp.count:
		return
	lamp.count = turn+1
	var targets: Array = [] # 允许同时从两军活人中抽取。
	targets.append_array(_plants())
	targets.append_array(_enemies())
	for used: Character000Base in _chosen: # 同时点亮的灯优先分配给不同对象。
		if targets.size() > 1:
			targets.erase(used)
	if targets.is_empty():
		lamp.energy = 0.
		return
	var target := _pick(targets) as Character000Base # 这一拍的中心。
	_chosen[target] = true
	lamp.point = _feet(target)
	lamp.pulse = 1.
	impact.emit(Act.ABYSS,lamp.point)
	if target is Plant000Base:
		AdventurePlantNegativeEffects.apply(target,AdventurePlantNegativeEffects.Kind.ICE_FREEZE,0,2.,10.)
	else:
		var row := target.lane # 以目标所在行的格宽为准。
		var width := Deck.foot(row,1).x-Deck.foot(row,0).x # 将坐标换算成最近格序号。
		var col := roundi((lamp.point.x-Deck.foot(row,0).x)/width) # 接驳处允许越过尾列。
		for ally: Zombie000Base in _enemies(): # 靛蓝光不增强魅惑单位与白爵士本人。
			var pitch := Deck.foot(ally.lane,1).x-Deck.foot(ally.lane,0).x # 目标行的透视格距。
			var unit_col := roundi((ally.global_position.x-Deck.foot(ally.lane,0).x)/pitch) # 以本行格心对齐。
			if absi(ally.lane-row) <= 1 and absi(unit_col-col) <= 1:
				AdventureZombieTimedCombatBuff.grant_immunity(ally,ABYSS_BUFF_SECONDS)
				AdventureZombieTimedSpeedBoost.apply_to(ally,3.0,ABYSS_BUFF_SECONDS)
