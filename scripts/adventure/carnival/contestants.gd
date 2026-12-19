## 舞台机关和原生战斗间的接口。控制实际报名、受击回执、变身交接和主动撤奖，不播放台词。
extends RefCounted

## 可安全从礼帽换成另一只的陆地类型；不把召唤主、投掷中或占用特殊地形的实例强制退休。
const HAT_POOL := [1,3,4,5,6,7,10,16,19,22,52,53,55,58]
## 各演员的同档替补。与正式战力表同一档，个别无同档的用邻档。
const PEERS := {1:[25],3:[4,6],4:[3,6],5:[52],6:[3,4],7:[5,52],10:[1],16:[5],19:[5,52],22:[5,52],
	52:[5,58],53:[55,58],55:[53,58],58:[53,55]}
## 补位的小鬼和投掷的小鬼穿同一件星星戏服。
const Penny := preload("res://scripts/character/zombie/carnival/penny.gd")
## 同一物种有多档，不把职业／精英词条当作物种编号。
const POWER := CharacterRegistry.ZombieSpawnPower
## 演出机关显示层。
const Apparatus := preload("res://scripts/adventure/carnival/machinery.gd")
## 真实战斗入口。
var game: MainGameManager
## 锁定区域和视觉共用同一个实体机关。
var rig: Apparatus
## 独立于战斗掉落的随机器。
var rng: RandomNumberGenerator
## 同一个舞台伤害栈不作为观众应赞美的玩家击杀。
var stage_hit := false
## 主持人报幕后锁定场次，影响增援的等阶、顺风和重型演员名额。
var late := false
## 一次揭帽最多变出一位重型特邀演员，深夜加一位。
var _leads := 0
## 获奖原株，保留它的弱引用直至落杯。
var _nominees: Dictionary[int,WeakRef] = {}
## 每名演员在获奖区内最后发生的主动移动或死亡原因。
var _removed: Dictionary[int,bool] = {}
## 风势对之后进场的演员有效，单位为游戏秒。
var wind_remaining := 0.0
## 这次送葬队伍的身份。转化、撤退、魅惑均不能当作团灭。
var family: Dictionary[int,bool] = {}
## 这一批送葬演员的总人数。最后一位报到前，先登台的演员即使全灭也不能提前播「团聚」。
var _expected := 0
## 队伍所剩的快速团灭判定窗口，过期即丢弃。
var reunion_left := 0.0
## 窗口之内确认全灭，只允许一次事后评论。
var reunited := false

## 让 [param battle]、[param apparatus] 和 [param random] 在本关共享同一份实例身份。
func setup(battle: MainGameManager, apparatus: Apparatus, random: RandomNumberGenerator) -> void:
	game = battle
	rig = apparatus
	rng = random
	game.board.plant_dying.connect(_plant_dying)
	game.board.plant_relocated.connect(_moved)
	game.zombie_manager.signal_zombie_created.connect(_arrive)

## [param actor] 必须是当前场内有实体、可受击的活体。本方法不假设阵营。
static func valid(actor: Character000Base) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() \
		and not actor.is_death and not actor.is_show and is_instance_valid(actor.hp_component) \
		and not actor.hp_component.is_death and actor.phase_allows_hit()

## 按当前库存列出场上真正具备可移除实体的植物。不把多格植物或附属物重复计入。
func plants() -> Array[Plant000Base]:
	var result: Array[Plant000Base] = [] # 只在抽节目或低频战况采样时遍历。
	for cell: PlantCell in game.board.cells(): # 只从实际持有节点的格子登记。
		for plant: Plant000Base in cell.living_plants(true): # 伴生与防具各算一个真实实例。
			if plant.plant_cell==cell and valid(plant):
				result.append(plant)
	return result

## 在既有随机器里对 [param items] 原地洗牌。不会消耗该局自然刷新和掉落的随机序列。
func shuffle(items: Array) -> void:
	for i: int in range(items.size()-1,0,-1): # 逆序洗牌。
		var j := rng.randi_range(0,i) # 尚未洗到的随机一项。
		var hold: Variant = items[i] # 交换时不能改变演员身份。
		items[i] = items[j]
		items[j] = hold

## 不查看当时阵容的 [param count] 个固定落点。完全落空是确实会发生的结果。
func scatter(count: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [] # 只从可用的真格子选取。
	for cell: PlantCell in game.board.cells(): # 即使是空位也可中签。
		cells.append(cell.row_col)
	shuffle(cells)
	cells.resize(mini(cells.size(),count))
	return cells

## 选择一棵实有植物并围成两行两列。按 [param group] 的随机中心定址，保留同格和跨格的真实参演身份。
func nominate(group: Array[Plant000Base]) -> Array[Vector2i]:
	_nominees.clear()
	_removed.clear()
	var cells: Array[Vector2i] = [] # 预警后不随原植株移动。
	if group.is_empty():
		return cells
	var at := group[rng.randi_range(0,group.size()-1)].plant_cell.row_col # 抽中的植物只决定这一刻的圈定区域。
	var origin := at-Vector2i(rng.randi_range(0,1),rng.randi_range(0,1)) # 边缘也保持完整的四格。
	origin = origin.clamp(Vector2i.ZERO,game.board.extent-Vector2i(2,2))
	for step: Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]: # 四格按行列寻址。
		var addr := origin+step # 正式格址。
		cells.append(addr)
		for plant: Plant000Base in game.board.cell_at(addr).living_plants(true): # 原株身份在预警开始前冻结。
			if valid(plant):
				_nominees[plant.get_instance_id()] = weakref(plant)
	return cells

## [param plant] 发出死亡通知时已冻结原生死亡原因，不能按落杯时剩余数量猜测。
func _plant_dying(plant: Plant000Base) -> void:
	var id := plant.get_instance_id() # 铲除释放实例后仍可查到原因。
	if _nominees.has(id) and not _removed.get(id,false):
		_removed[id] = plant.death_reward_cause()==Plant000Base.DeathRewardCause.PLAYER_SHOVEL

## 原生手套搬走所有原株也算主动离席。搬出又搬回仍算留在获奖区。
func _moved() -> void:
	for id: int in _nominees: # 只核对本届候选。
		var plant := _nominees[id].get_ref() as Plant000Base # 未死亡的原株。
		if valid(plant) and is_instance_valid(plant.plant_cell):
			_removed[id] = not _occupies(plant)

## 检查 [param plant] 的任一实际占位，避免跨两格的植物只按主格计算。
func _occupies(plant: Plant000Base) -> bool:
	for addr: Vector2i in rig.cells: # 最多只有获奖区四格。
		if plant in game.board.cell_at(addr).living_plants(true):
			return true
	return false

## 拒绝领奖需每个预警原株都有主动撤离记录。其他死亡、直接销毁或空名单均不满足。
func refused() -> bool:
	for id: int in _nominees: # 自然死亡与其他敌人的击杀会阻止拒奖播报。
		if not _removed.get(id,false):
			return false
	return not _nominees.is_empty()

## [param plant_damage]、[param zombie_damage] 使用原生命中和减伤；零值不打该方。
## 返回实际受击次数、致死的植物与僵尸数量（依次为 x、y、z），不把落点上的原有尸体算作死亡。
func strike(plant_damage: int, zombie_damage: int) -> Vector3i:
	var targets: Array[Character000Base] = [] # 对象名单先冻结，再处理可能改变占位的死亡回调。
	if plant_damage>0:
		for addr: Vector2i in rig.cells: # 多层种植分别进入各自的生命保护。
			for plant: Plant000Base in game.board.cell_at(addr).living_plants(true): # 多格实体交由正式作用域二次去重。
				if valid(plant) and not targets.has(plant):
					targets.append(plant)
	if zombie_damage>0:
		for actor: Zombie000Base in game.zombie_manager.all_zombies_1d: # 飞刀和冰雹不按阵营豁免。
			if not valid(actor) or actor.is_changing_lane:
				continue
			var cell := game.board.cell_at_ground_point(actor.global_position,actor.lane) # 只判足下真实格，不吸附盘外演员。
			if cell != null and cell.row_col in rig.cells:
				targets.append(actor)
	var scope := CombatHitScope.new() # 一次机关同一护卫只承担一击，避免转伤重复。
	scope.hit_tags = CombatHitScope.HitTag.AREA
	if rig.kind==&"cup":
		scope.hit_tags |= CombatHitScope.HitTag.EXPLOSION
		scope.plant_impact = CombatHitScope.PlantImpact.EXPLOSION
	var hits := Vector3i.ZERO # 原生受击回执才算命中，不用目标数量推测。
	var receipt := {} # 同步复用，一个受击者对应一份最新回执。
	stage_hit = true
	for actor: Character000Base in targets: # 实际受击者可能因为死亡连锁提前脱场。
		if game._round_end_claimed:
			break
		if not valid(actor):
			continue
		var damage := plant_damage if actor is Plant000Base else zombie_damage # 两种血池沿用各自的防具规则。
		actor.be_attacked_bullet(damage,BulletRegistry.AttackMode.Norm,true,false,0,-1,receipt,scope)
		if receipt.get("actual_loss",0)>0:
			hits.x += 1
		if receipt.get("casualty") is Plant000Base:
			hits.y += 1
		elif receipt.get("casualty") is Zombie000Base:
			hits.z += 1
	stage_hit = false
	_nominees.clear()
	_removed.clear()
	return hits

## [param actor] 的落帽条件在预选和烟雾交接前各检查一次。不在左端半格突变大型演员。
static func _eligible(actor: Zombie000Base) -> bool:
	return valid(actor) and not actor.is_hypno and not actor.is_changing_lane and not actor.retiring_from_battle \
			and actor.zombie_type in HAT_POOL and not actor.move_component.is_forced_airborne() \
			and not (actor is Zombie016Jackbox and actor.is_pop) \
			and not (actor is Zombie019Pogo and actor.is_pogo and actor._bounce==Zombie019Pogo.Bounce.Vault) \
			and actor.global_position.x>390 and actor.global_position.x<1370

## 只有进入有效台面的演员可被礼帽邀约。禁止抓取离场、魅惑和跨行中的对象。
func magicians() -> Array[Zombie000Base]:
	var live: Array[Zombie000Base] = [] # 由正式战斗列表取样，不另建演员容器。
	for actor: Zombie000Base in game.zombie_manager.all_zombies_1d: # 排除已退场的演员。
		if _eligible(actor):
			live.append(actor)
	return live

## 揭帽拍锁定重型名额。帽内演员先死亡时不消耗名额。
func begin_trick() -> void:
	_leads = 2 if late else 1

## 从 [param lane] 的地面横坐标 [param x] 请来 [param species]。落地前传好 [param tier]，允许原位接替 [param old]。
## 只有真实成功出场才可计数。小鬼保留原生步行和判定。
func summon(species: int, lane: int, x: float, tier: StringName, old: Zombie000Base = null) -> Zombie000Base:
	return game.zombie_manager.create_skill_zombie(species,lane,x,tier,old,
		Penny.walk_on if species==25 else Callable())

## 只接替 [param ref] 锁定的原演员。整组共用 [param branch]，0 加强、1 相近、2 缩水、3 消失。
## 返回是否已交接。烟雾中被打倒或改变阵营的演员不补位，不触发死亡。
func transform_actor(ref: WeakRef, branch: int) -> bool:
	var old := ref.get_ref() as Zombie000Base # 每顶帽子揭开前都要复查状态，旧演员可能早已离树。
	if game._round_end_claimed or not _eligible(old):
		return false
	if branch!=3:
		var id := _replacement(old.zombie_type,branch,old.global_position.x) # 所有目标用相同强弱方向。
		var tier := &"tier4" if branch!=2 and old.adventure_tier_id==&"tier4" else &"elite" # 缩水最多降到三阶。
		var fresh := summon(id,old.lane,old.global_position.x,tier,old) # 先接替战斗名额。
		if not is_instance_valid(fresh):
			return false
		if id in [56,57]:
			_leads -= 1
	# 伴舞可与其他演员共用节拍器。换人不触发死亡，必须在旧实例有效时交还舞位和管理权。
	if old is Zombie009Jackson and is_instance_valid(old.jackson_manager) \
			and old.jackson_manager.zombie_dancers.get(old.dancer_id) == old:
		old.dancer_manager_change()
	game.zombie_manager.retire_converted_zombie(old)
	return true

## 为 [param species] 按 [param branch] 选不同的陆地物种。越过地面横坐标 [param x] 的后场界线不再凭空变出炮车。
func _replacement(species: int, branch: int, x: float) -> int:
	var pool: Array = [] # 同一场不会混用结果分支。
	match branch:
		0:
			for candidate: int in [52,53,55,58]: # 先从嘉年华本团里找更强的。
				if POWER[candidate] > POWER[species]:
					pool.append(candidate)
			if _leads>0:
				if x>705:
					pool.append(56)
				if x>1050:
					pool.append(57)
			if pool.is_empty():
				pool.append(8) # 六档演员在前场改由七档橄榄球员接替。
		1:
			pool = PEERS[species]
		_:
			pool = [25] if species==1 else [1,25]
	return pool[rng.randi_range(0,pool.size()-1)]

## 开始倒数时选定最少重叠的登场口。同等空旷的道路之间才抽签，揭晓不追随玩家换路。
func curtain_call() -> Vector2i:
	var column := game.board.extent.y-1 # 公开亮相的位置固定在最远一列。
	var cost: Array[int] = [] # 同路其他表演者只影响站位，不影响大、小、空三个结果的抽取。
	for row: int in game.board.extent.x: # 不盖住已经站在最前排的植物。
		var cell := game.board.cell_at(Vector2i(row,column)) # 沿用关卡棋盘。
		cost.append(1 if cell and not cell.living_plants(true).is_empty() else 0)
	for actor: Zombie000Base in game.zombie_manager.all_zombies_1d: # 已进入镜头和马上要经过侧幕的人群。
		if valid(actor) and actor.lane>=0 and actor.lane<cost.size() and actor.global_position.x>=862:
			cost[actor.lane] += 2
	var minimum: int = cost.min() # 允许满场彩排。
	var open_lanes: Array[int] = [] # 抽签前只收集最空的若干路。
	for row: int in cost.size(): # 以原生路号交给出生工厂。
		if cost[row]==minimum:
			open_lanes.append(row)
	return Vector2i(open_lanes[rng.randi_range(0,open_lanes.size()-1)],column)

## 按整批 [param count] 登记送葬计划，允许演员从侧幕依次进场。未入场的名额不计死亡。
func begin_procession(count: int) -> void:
	_expected = count
	family.clear()
	reunited = false
	reunion_left = 18.0

## 请 [param species] 在 [param lane] 入场。[param index] 为队列中的零基序号，第二排稍往后站。
## 仅 [param relatives] 需要进入家属账簿。返回原生工厂是否已经接纳，供礼花落点使用。
func admit(species: int, lane: int, index: int, relatives: bool) -> bool:
	if game._round_end_claimed:
		return false
	var x := 1383.0+floori(index/float(game.board.extent.x))*89+index%3*22 # 后排从帘后追上。
	var tier := &"tier4" if late and rng.randi_range(0,99)<40 else &"elite" # 深夜场约四成节目增援进到四阶。
	var guest := summon(species,lane,x,tier) # 由原生工厂登记统计与清场。
	if not is_instance_valid(guest):
		return false
	if relatives:
		var id := guest.get_instance_id() # 被魅惑的家属永久退出这一批，旧演出的通知不能影响下一支队伍。
		family[id] = false
		guest.signal_character_be_hypno.connect(_disown.bind(id),CONNECT_ONE_SHOT)
	return true

## 确认 [param id] 对应的是这次真实战斗击杀。窗口内全体确认后才给出「团聚」。
func record_kill(id: int) -> void:
	if not family.has(id) or reunion_left<=0:
		return
	family[id] = true
	if family.size()==_expected and not family.values().has(false):
		reunited = true
		family.clear()

## [param id] 对应的家属已被魅惑。即使其后倒下，也不能播报本队全灭。
func _disown(id: int) -> void:
	if family.has(id):
		family.clear()

## 本舞台的顺风实际生效 [param seconds] 游戏秒，调用既有速度通道以兼容自然减速、换行与离场。
func breeze(seconds: float) -> void:
	wind_remaining = seconds
	for actor: Zombie000Base in game.zombie_manager.all_zombies_1d: # 启动时已在场的对象。
		_arrive(actor)

## [param actor] 新登台也只继承顺风剩余时间。
func _arrive(actor: Zombie000Base) -> void:
	if wind_remaining>0.0 and valid(actor) and not actor.is_hypno:
		AdventureZombieTimedSpeedBoost.apply_to(actor,1.55 if late else 1.37,wind_remaining)

## [param delta] 由游戏时钟推进，和正式移速组件相同。
func advance(delta: float) -> void:
	wind_remaining = maxf(0.0,wind_remaining-delta)
	if reunion_left>0:
		reunion_left -= delta
		if reunion_left<=0:
			family.clear()
			reunited = false

## 换幕或离场后不向新阶段的演员发旧演出指令。
func reset() -> void:
	_nominees.clear()
	_removed.clear()
	wind_remaining = 0.0
	_expected = 0
	family.clear()
	reunion_left = 0.0
	reunited = false
