## 场边记者。只在原生战斗事件发生时取证，定期复核危机和资源压力。
## 不延迟播报旧事；节目中只能累计事实，不能占用下一段对白。
extends Node

## [param point] 是实际冲击位置，[param force] 仅驱动剧院的弹性，不参与数值结算。
signal thump(point: Vector2, force: float)
## [param mark] 是场下特技演员的实际面部定位，落地后停用。
signal follow(mark: Node2D)

## 舞台伤害的同步作用域与实际参演名单。
const Contestants := preload("res://scripts/adventure/carnival/contestants.gd")
## 具备黑白照片的在场物种。
const Broadcast := preload("res://scripts/adventure/carnival/telecast.gd")
## 消耗型或自行离场的植物，不参加「贵价非自毁」与连续损失调侃。
const CONSUMABLES := [3,5,12,13,15,16,18,20,21,28,36]
## 同一帧可能有多个同步引信。保留完整的 Godot 实例身份，与实际命中及击杀分别核对。
class Blast:
	## 引信节点的 64 位实例号，释放后不需要保留节点。
	var source: int
	## 引爆点只保留舞台坐标，不让已经消耗的植物一直留在内存里。
	var center := Vector2.ZERO
	## 护甲损伤也算命中。
	var impacts := 0
	## 真正击败的敌方角色。
	var kills := 0

## 本场独享的原生战斗引用。
var game: MainGameManager
## 场边访谈读取实际发生的动作。
var field: Contestants
## 正常推进的战斗秒，菜单暂停时不增加。
var clock := 0.0
## 普通台词许可，正式节目关闭时只记录现场资料。
var open := false
## 保存最近死亡物种与时间，不持有已释放的僵尸。
var _history: Array[Vector2] = []
## 刚刚发生的爆炸嵌套，按同步引信栈拆分，不把同帧其他豌豆算进来。
var _blasts: Array[Blast] = []
## 每类解说上一次上镜时刻。
var _cooldown := {}
## 已经说过的同类句号，用于轮替。
var _used := {}
## 下一次允许普通解说的时刻。
var _next := 0.0
## 不中断的强粗口冷却，跨深夜场保留。
var _swear := -300.0
## 最近一次灰烬引信时间。
var _last_blast := -80.0
## 近期死亡的植物时间，排序后截断。
var _losses: Array[float] = []
## 交战期间无损起算。
var _last_loss := 0.0
## 上一次确认对演员造成实际损失的时间。
var _action := -90.0
## 有高危演员被玩家击败，但仍可能有余敌的自然波次。波号从零开始。
var _pending_waves: Dictionary[int,bool] = {}
## 通过原生剩余人数复核的已清空波次，允许后面的波先清完。
var _cleared_waves: Dictionary[int,bool] = {}
## 前排演员脚下的最新采样位置，供深夜场的布景注视。空场时转向镜头。
var vanguard := Vector2.ZERO
## 对应这次前排采样的演员。末波机位跟着真正的脚点走，演员退场后留在原处。
var soloist: Zombie000Base
## 侧台的两组机械灯。每一位对应一路，横向为入场，纵向为接近防线。
var crossings := Vector2i.ZERO
## 把两侧门槛一次性从实景投影到全部五路。阵型不变时按行查表。
var _wings := PackedVector2Array()
## 防线进入危机时的时间，负数为安全。
var _danger := -1.0
## 端线恢复安全的确认时间。
var _rescued := 0.0
## 资源连续富余／短缺的秒数。
var _wealth := Vector2.ZERO
## 存款梗每幕只给一个空档。连续攒钱时，后面的间歇留给真实战况、观众和串场戏。
var _savings_reported := false
## 见到能买第一株植物的余款后，才允许再次点评拮据。
var _broke := false
## 同一幕只有新增一整组防线，才保留再次夸奖阵型的机会。
var _next_formation := 15
## 不中断的无损交战按里程碑触发，失守时重新从零累计。
var _next_streak := 34.0
## 与最终被采用的新闻一起冻结的现场数字。金额、数量、路号或交战秒数，按台词编号解释。
var figure := 0.0
## 与播出事由同一次冻结的位置。无特定对象的整场统计留为零。
var focus := Vector2.ZERO
## 险情解除后还需在事发地点放映一次。
var _danger_at := Vector2.ZERO
## 不每帧扫描战场，四分之一秒取样。
var _poll := 0.0
## 战况优先级，仅保存此时仍可评论的一条线索。
var _candidate := -1
## 候选的到期时间。
var _expiry := -1.0
## 候选权重不参与随机节目抽取。
var _priority := -1
## 群体推进需要比较相邻两次采样的同一组演员。
var _x_before := {}
## 推进观察的起始时间。
var _check_run := 0.0
## 持续交战计数，用于排除刚开局的空闲时间。
var _fighting := 0.0

## 在 [param battle] 中挂接正式信号。[param actors] 提供舞台伤害与原生击杀之间的界线。
func setup(battle: MainGameManager, actors: Contestants) -> void:
	game = battle
	field = actors
	var layout := field.rig.rake # 与机关和地灯同一份木台位置。
	_wings.clear()
	for i: int in layout.dimensions.x: # 一排两道门槛，左侧越过首格中心前亮起。
		_wings.append(Vector2(layout.point(layout.dimensions.y,i+0.5).x,layout.point(0.6,i+0.5).x))
	game.board.plant_dying.connect(_lost)
	game.zombie_manager.signal_zombie_created.connect(_observe)
	for cell: PlantCell in game.board.cells(): # 只绑定本场的棋盘。
		cell.signal_plant_create.connect(_planted)
		_planted(cell,CharacterRegistry.PlantType.Null)

## [param cell] 是产生植物的格子。[param _species] 是原生种植动作的种类，实际检测从已登记实例读取。
func _planted(cell: PlantCell, _species: CharacterRegistry.PlantType) -> void:
	for plant: Plant000Base in cell.living_plants(true): # 复合种植时每个引信只绑定一次。
		var bomb := plant.get_node_or_null(^"BombComponent") as BombComponentBase # 不沿用其他植物的爆炸设定。
		if bomb == null or not bomb.is_cherry_bomb or bomb is BombComponentIce:
			continue
		var id := bomb.get_instance_id() # 同帧连锁反应按引信身份分组。
		if not bomb.blast_resolution_started.is_connected(_blast_start.bind(id,plant)):
			bomb.blast_resolution_started.connect(_blast_start.bind(id,plant))
			bomb.signal_bomb_once.connect(_blast_end.bind(id))

## 取 [param plant] 所在格的实际中心。死亡信号迟于移出格子时，使用最后的画面位置。
func _location(plant: Plant000Base) -> Vector2:
	if not is_instance_valid(plant.plant_cell):
		return plant.global_position-Vector2(0,31)
	var spot := plant.plant_cell.row_col # 斜台不能拿横纵编号直接乘格宽。
	return field.rig.rake.point(spot.y+0.5,spot.x+0.5)

## 记录 [param id] 的同步引爆，命中与击杀分别计数。[param plant] 的位置在启动时采集。
func _blast_start(id: int, plant: Plant000Base) -> void:
	var blast := Blast.new() # 在结算栈末尾归集本次命中。
	blast.source = id
	blast.center = _location(plant)
	_blasts.append(blast)

## [param id] 引信完成真实伤害后才判断落空；战场没有敌人时也属于一次漂亮的落空。
func _blast_end(id: int) -> void:
	if _blasts.is_empty() or _blasts[-1].source!=id:
		return
	var result: Blast = _blasts.pop_back() # 同步回调的最后一步，普通豌豆伤害不会进来。
	if result.kills>=4:
		_offer(1,87,result.kills,result.center)
	elif result.impacts==0:
		_offer(5,84,0.0,result.center)
	if clock-_last_blast<6.0:
		_offer(3,89,0.0,result.center)
	_last_blast = clock

## [param actor] 的正式 HP 报告能区分真实攻击损失、脚本退役和已经死亡的重复扣血。
func _observe(actor: Zombie000Base) -> void:
	if not is_instance_valid(actor) or actor.is_show or not is_instance_valid(actor.hp_component):
		return
	var registered := clock # 从登台时间起计算精英存活时长。
	actor.hp_component.combat_health_lost.connect(_wound.bind(actor))
	actor.hp_component.before_death.connect(_fall.bind(actor,registered),CONNECT_ONE_SHOT)
	var show := actor.get_node_or_null(^"Body/Footlights") # 演员自报出糗，其他物种无须订阅。
	if show!=null and show.has_signal(&"missed"):
		show.connect(&"missed",_slip)
	if show!=null and show.has_signal(&"thump"):
		show.connect(&"thump",thump.emit)
	if show!=null and show.has_signal(&"follow"):
		show.connect(&"follow",follow.emit)

## [param joke] 必须是演员刚刚实际做过的动作。[param point] 保留事情发生时的位置，事后死亡不改写素材。
func _slip(joke: StringName, point: Vector2) -> void:
	var first: int = {&"spoke":35,&"canopy":36,&"receipt":37,&"fumble":38,&"backfire":39,&"obituary":40}.get(joke,0) # 按失手原因报幕。
	if first>0 and not _used.has(first):
		_offer(first,91,0.0,point)

## [param amount] 是截断过量伤害后的实际受击量；[param actor] 的临时盔甲同样算命中。
func _wound(amount: int, actor: Zombie000Base) -> void:
	if amount<=0 or field.stage_hit or actor.is_hypno or actor.retiring_from_battle:
		return
	_action = clock
	if not _blasts.is_empty():
		_blasts[-1].impacts += 1

## [param actor] 出生于 [param debut]。只记录真正失去生命的敌方演员，拒绝节目自伤、自爆和非击杀离场。
## [param _cause] 说明原生死因，此处不同致死效果共享一份击杀记录。
func _fall(_cause: CombatHitScope.DeathCause, actor: Zombie000Base, debut: float) -> void:
	if actor.is_hypno or actor.retiring_from_battle or actor.is_death or field.stage_hit:
		return
	if actor is Zombie016Jackbox and actor.is_pop and actor.bomb_component_jackbox.is_bomb:
		return
	var species := int(actor.zombie_type) # 不按照冒险等阶拆开同一物种。
	var threat: int = Contestants.POWER.get(species,0) # 原生战斗注册表。
	if species in Broadcast.ORDER:
		_history.append(Vector2(clock,species))
		if _history.size()>96:
			_history.pop_front()
	field.record_kill(actor.get_instance_id())
	if not _blasts.is_empty():
		_blasts[-1].kills += 1
	if threat>=4 and actor.curr_wave>=0:
		_pending_waves[actor.curr_wave] = true
	if species==CharacterRegistry.ZombieType.Z058CarnivalPhotographer and not _used.has(40):
		return # 等相机落地。提前报精英阵亡会抢掉真实快门和遗照的镜头。
	if threat>=7 or (threat>=4 and actor.adventure_tier_id!=&"base" and actor.adventure_tier_id!=&""):
		if actor.adventure_tier_id in [&"elite",&"tier4"] and clock-debut<6.0:
			_offer(23,81,clock-debut,actor.global_position-Vector2(0,58))
		else:
			_offer(21,60,clock-debut,actor.global_position-Vector2(0,58))

## 选择近期出现次数最多的特色僵尸。相同次数优先最后一位，没有合法记录时返回零。
func obituary() -> int:
	var counts := {} # 仅保留最近 72 战斗秒且带有可用照片的物种。
	var best := 0 # 零是禁止邀约标记。
	var weight := 0 # 先比较是否是特色演员，再比较次数。
	for record: Vector2 in _history: # 时间由早至晚，平局让后出现者覆盖。
		if clock-record.x>72.0:
			continue
		var id := int(record.y) # 影像和出场工厂共用的物种。
		counts[id] = int(counts.get(id,0))+1
		var value := int(counts[id])+(0 if id in [1,2,10,25] else 100) # 特殊物种优先。
		if value>=weight:
			best = id
			weight = value
	return best

## [param plant] 的主动铲除与敌方击杀走不同的评论，也不把临时召唤、修补、自毁或奖杯伤害当作敌方食用。
func _lost(plant: Plant000Base) -> void:
	if plant.plant_type in CONSUMABLES:
		return
	var reason := plant.death_reward_cause() # 在原生格子清理之前读取不可变原因。
	var price := int(Global.character_registry.get_plant_info(plant.plant_type,CharacterRegistry.PlantInfoAttribute.SunCost)) # 标准阳光价。
	for card: Card in game.card_manager.card_slot_battle.curr_cards: # 当前持有实际出战卡时用实战卡费。
		if card.card_reference != null and card.card_reference.content_id==plant.plant_type:
			price = card.sun_cost
			break
	if reason==Plant000Base.DeathRewardCause.PLAYER_SHOVEL:
		if price>=200:
			_offer(11,77,price,_location(plant))
		return
	if not reason in [Plant000Base.DeathRewardCause.NORMAL,Plant000Base.DeathRewardCause.FORCED_COMBAT]:
		return
	_last_loss = clock
	_fighting = 0.0
	_next_streak = 34.0
	if field.stage_hit:
		return # 节目造成了损失，不能再播无损，也不把它记成观众见证的敌方击杀。
	_losses.append(clock)
	while not _losses.is_empty() and clock-_losses[0]>4.2:
		_losses.pop_front()
	if _losses.size()>=3:
		_offer(9,88,_losses.size(),_location(plant))
	elif price>=200:
		_offer(7,78,price,_location(plant))
	elif price>0:
		_offer(33,71,price,_location(plant))

## 只有解说窗口可用才能提供 [param first] 对应的候选；[param priority] 较高的真实情况可覆盖同拍普通评论。
## [param value] 是触发瞬间的统计值，只有当选的评论能把它带上电视。
## [param point] 是这次动作在主画布的绝对位置，和权重一起替换。
func _offer(first: int, priority: int, value := 0.0, point := Vector2.ZERO) -> void:
	if not open or clock<_next or clock<float(_cooldown.get(first,0.0)):
		return
	if _expiry>=clock and _priority>priority:
		return
	_candidate = first
	figure = value
	focus = point
	_expiry = clock+1.25
	_priority = priority

## 正式节目和场边解说共用一个间隔。抽中节目时只问余量，真正开口才记账。
func can_swear() -> bool:
	return clock-_swear>=110.0

## [param code] 是实际开口的组号，[param part] 从零起算。取消在前的节目不占用额度。
func on_line(code: StringName, part: int) -> void:
	# 深夜场关门那一声也算。刚撕完票的首个节目不紧接着再来一句。
	if (part==0 and code in [&"R04",&"R24",&"P07"]) or (part==1 and code in [&"K02",&"S05"]) \
			or (code==&"N01" and part==5):
		_swear = clock

## 取一条仍然有效的评论。连续两次同一事由交替用词，保留粗口但不连发。
func consume() -> StringName:
	if _candidate<0 or not open or _expiry<clock or clock<_next:
		return &""
	var first := _candidate # 常规战况为两条一组，失手特写与事件一一对应。
	_candidate = -1
	_priority = -1
	var pick := first if first>=35 else first+field.rng.randi_range(0,1) # 特定失手不能互换取词。
	if first<35 and _used.has(first):
		pick = first+(0 if _used[first]!=first else 1)
	if pick in [4,24] and not can_swear():
		pick -= 1
	# 在真正播出时才消耗里程碑，短期内被抢掉的机会不算说过。
	match first:
		13: _savings_reported = true
		15: _broke = true
		25: _next_streak = maxf(95.0,figure+88.0)
		27: _next_formation = maxi(30,int(figure)+12)
	_used[first] = pick
	_cooldown[first] = clock+field.rng.randf_range(34.0,57.0)
	cool()
	return StringName("R%02d"%pick)

## 普通闲聊和战况共用 8.2 至 13.3 个战斗秒的冷却，节目期间清空过期候选。
func cool() -> void:
	open = false
	_candidate = -1
	_priority = -1
	_next = clock+field.rng.randf_range(8.2,13.3)

## 供闲聊在没有新鲜战况时检查共同冷却。
func ready_to_chat() -> bool:
	return open and clock>=_next

## 用 [param delta] 战斗秒滚动记录；不从音乐拍点或截图上的位置猜测资源和威胁。
func advance(delta: float) -> void:
	clock += delta
	_poll += delta
	if _poll<0.25:
		return
	var span := _poll # 同一场采样累计秒数，避免帧率差异改变冷却。
	_poll = 0
	vanguard = Vector2.ZERO
	soloist = null
	crossings = Vector2i.ZERO
	var nearest := INF # 未登场或已转阵营的僵尸不算接近防线。
	var lane := 0 # 报幕从第一路起算。
	var foes := 0 # 有效威胁数量。
	var gained := 0 # 同一批演员在观察窗内明显逼近的数量。
	_check_cleared()
	var refresh := clock-_check_run>=2.0 # 两秒一组，只记录活人。
	var positions := {} # 下一组的参照位置。
	for actor: Zombie000Base in game.zombie_manager.all_zombies_1d: # 对活跃敌军采样，无需搜索节点树。
		if not Contestants.valid(actor) or actor.is_hypno or actor.retiring_from_battle:
			continue
		var x := actor.global_position.x # 出场前还在侧幕之后的角色不算威胁。
		if actor.lane>=0 and actor.lane<_wings.size():
			var edge := _wings[actor.lane] # 侧台与实景的格心完全对齐，不把幕后待命算作登场。
			if x>edge.x and x<1490:
				crossings.x |= 1<<actor.lane
			elif x<edge.y:
				crossings.y |= 1<<actor.lane
		if x>1400:
			continue
		foes += 1
		if x<nearest:
			nearest = x
			lane = actor.lane+1
			vanguard = actor.global_position
			soloist = actor
		if refresh:
			var id := actor.get_instance_id() # 按身份比较，刚刷新的演员不能白算一人。
			positions[id] = x
			if float(_x_before.get(id,x))-x>=60.0:
				gained += 1
	if refresh:
		if gained>=3 and nearest<1000:
			_offer(29,39,gained,vanguard-Vector2(0,57))
		_check_run = clock
		_x_before = positions
	if nearest<448:
		if _danger<0:
			_danger = clock
		_rescued = 0.0
		_danger_at = vanguard-Vector2(0,57)
		_offer(17,98,lane,_danger_at)
	elif _danger>=0:
		_rescued = _rescued+span if nearest>=548 else 0.0
		if _rescued>=0.74:
			_offer(19,97,0.0,_danger_at)
			_danger = -1.0
			_rescued = 0.0
	if foes>0 and clock-_action<3.0:
		_fighting += span
	var money := int(game.card_manager.card_slot_battle.sun_value) # 读取关卡实际阳光余额。
	if money>=100:
		_broke = false
	_wealth.x = _wealth.x+span if money>=1000 else 0.0
	_wealth.y = _wealth.y+span if money<=25 and nearest<850 and (foes>=3 or nearest<600) else 0.0
	if not ready_to_chat():
		return
	var group := field.plants() # 只在允许解说的窗口检查阵型。
	if not _savings_reported and _wealth.x>=5:
		_offer(13,41,money)
	if not _broke and _wealth.y>=3.6 and group.size()<14:
		_offer(15,65,money)
	if _fighting>=_next_streak and clock-_last_loss>=34 and clock-_action<2 and foes>0 and group.size()>=5:
		_offer(25,55,_fighting)
	if group.size()>=_next_formation and nearest>660 and _danger<0 and clock-_last_loss>4.2:
		var ranks := 0 # 至少五路都有部署，不能把单列堆叠的防具算成完整阵线。
		for plant: Plant000Base in group: # 原生格子的第一分量为行号。
			ranks |= 1 << plant.plant_cell.row_col.x
		if ranks == (1 << game.board.extent.x)-1:
			_offer(27,32,group.size())

## 危险角色阵亡和整波退场可能相隔很久，等待原生死亡回调清点完毕才承认连续三波。
func _check_cleared() -> void:
	if _pending_waves.is_empty():
		return
	for wave: int in _pending_waves.keys(): # 只复核尚未清完的波次，最后一人也可能是普通角色。
		if game.zombie_manager.get_natural_wave_count(wave)!=0:
			continue
		_pending_waves.erase(wave)
		_cleared_waves[wave] = true
		for start: int in range(wave-2,wave+1): # 新清空的一波可能位于序列的任一处。
			if _cleared_waves.has(start) and _cleared_waves.has(start+1) and _cleared_waves.has(start+2):
				_offer(31,85)
				break

## 清空旧幕的战果，继续沿用台词冷却和本场粗口频率。
func reset() -> void:
	open = false
	_candidate = -1
	_priority = -1
	_history.clear()
	_blasts.clear()
	_losses.clear()
	_pending_waves.clear()
	_cleared_waves.clear()
	_x_before.clear()
	crossings = Vector2i.ZERO
	vanguard = Vector2.ZERO
	soloist = null
	_danger = -1.0
	_rescued = 0
	_fighting = 0
	_wealth = Vector2.ZERO
	_savings_reported = false
	_broke = false
	_next_formation = 15
	_next_streak = 34.0
	figure = 0.0
	focus = Vector2.ZERO
	_danger_at = Vector2.ZERO
	_action = -90.0
	_last_blast = -80.0
	_last_loss = clock
