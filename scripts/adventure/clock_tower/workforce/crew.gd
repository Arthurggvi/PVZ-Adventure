## 钟楼各台机芯共用的战场时间。所有刷新、复生、技能召唤都通过场内僵尸管理器发布。
extends Node2D

## 在物理七列和原生托盘编号之间换算。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 独立的上弦、投掷与防具部件。
const Part := preload("res://scripts/adventure/clock_tower/workforce/timepiece.gd")
## 滑桥的有序占格表。
const Machine := preload("res://scripts/adventure/clock_tower/turntable.gd")
## 各行脚点的透视标尺。
const Zones := preload("res://scripts/adventure/clock_tower/zones.gd")
## 符号化僵尸编号。
const Kind := CharacterRegistry.ZombieType
## 在机台的三维空间中追踪八足机器和脱落的残躯。
const Spider := preload("res://scripts/adventure/clock_tower/eternity/spider.gd")
## 镜前通行至少相隔一段完整换层时间。双机同时到达优先让下行从镜前走。
var glass_ready := .0
## 上次绕柱的时刻，关柱后不再分配井壁路径。
var column_ready := .0
## 接触声和钟声在机台上分别定位。
var acoustics := preload("res://scripts/adventure/clock_tower/workforce/chamber.gd").new()
## 当前场景的可交互机台根轴。
var platform: Node3D
## 活动机器以及已脱离实体的落井演出。
var spiders: Array[Spider] = []
## 从天井扑向观众时短暂遮住地面演员的临镜层。
const Near := preload("res://scripts/adventure/clock_tower/eternity/near_pass.gd")
## 未出现织布机时没有额外的三维缓冲。
var foreground: Near
## 照明与投影只在出现巨型机械时创建。
const Beam := preload("res://scripts/adventure/clock_tower/eternity/illumination.gd")
## 一处天光供整组织布机和它们的投影共用。
var lightwell: Beam
## 同一战场共用的短时记录。没有存档文件或离开战斗后的残留。
var memory := preload("res://scripts/adventure/clock_tower/workforce/history.gd").new()
## 拨针、机械余光、掷表和裂纹。
var glass := preload("res://scripts/adventure/clock_tower/workforce/watchglass.gd").new()
## 战斗、场内动作和归行的唯一权威。
var battle: MainGameManager
## 当前七行的实际投影。
var ruler: Zones
## 真实承载面。
var deck: Machine
## 弱编号表，供领主回拨时筛选独立植物。
var actors: Dictionary[int,bool]
## 当前阶段的首领，未入场时空置。
var angel: ZB000Base
## 当前关卡持有的一座仪式镜头，装台后休眠，直到真正召入才分配给首领。
var choir: Node2D
## 存活的钟楼专属角色。键为实例编号，值不会跨出角色的死亡时刻。
var devices: Dictionary[int,Part] = {}
## 免伤和加速只登记一个来源，不让多扇门或多面钟重复相乘。
var guarded: Dictionary[int,bool] = {}
## 同一报时周期内受加速的实例。
var hurrying: Dictionary[int,bool] = {}
## 当前全场加速将在何时停止。
var until := .0
## 下次重新比较前后位置的时刻。破甲和出生不等采样。
var audit := .0
## 投出的每一枚表追随被选中托盘，落地后只追踪实际被击中的植物。
var flights: Array[Dictionary] = []
## 对同一株的多枚表只续期，原本种下的其他时钟来源仍可相乘。
var slowed := memory.slowed
## 八足机体对每株植物的一次碾压记录。
var contacts := {}
## 已放置的座钟以制作者身份约束数量，防止同一块钟穿越时间后出现两份。
var handed := {}
## [param title] 设备实物碰撞种类，[param at] 可定位声音的物理位置。
signal sound(title: StringName, at: Vector2)
## 穿过外钟圈后统一变更甲板取景，战斗逻辑不必持有二维相机。
signal sanctuary
## 战斗机台完成当帧投影之后，才计算远景与掠过镜头的姿态。
signal compose
## 独占钟廊镜头时用 [param delta] 驱动远景、灯光和六翼，不允许机台在盲区结算。
signal advent_frame(delta: float)

## 将 [param game] 中的 [param board] [param lanes] 与 [param entities] 连成同一组读数。将机械装配在 [param stage] 上。
func bind(game: MainGameManager, board: Machine, lanes: Zones, entities: Dictionary[int,bool], stage: Node3D) -> void:
	platform = stage
	battle = game
	deck = board
	ruler = lanes
	actors = entities
	add_child(glass)
	add_child(acoustics)
	sound.connect(acoustics.ring)
	glass.z_index = 819
	memory.rewound.connect(glass.rewind)
	game.zombie_manager.signal_zombie_created.connect(_enlist)
	for z: Zombie000Base in game.zombie_manager.all_zombies_1d: # 处理已经出生的对象。
		_enlist(z)

## [param z] 在时区的实际横、纵坐标。未进平台时保留列外距离。
func tile(z: Zombie000Base) -> Vector2i:
	var lane := clampi(z.lane,0,6) # 幕间入口也有一致的投影标尺。
	var scale_x := ruler.lanes[lane] # 中点与物理间距。
	return Vector2i(roundi((z.global_position.x-scale_x.x)/scale_x.y),lane-3)

## [param point] 是以中心为零点的物理格，滑桥未落座时沿用起点的托盘。
func tray(point: Vector2i) -> PlantCell:
	return deck.cells[deck.permutation[Deck.index(point)]]

## [param cell] 的脚点始终取自实际托盘，随升降与旋转同步。
static func foot(cell: PlantCell) -> Vector2:
	return cell.get_global_transform()*cell.get_ground_anchor_local_position()

## 巨物接近镜头时才启用第二层可见性。前后两次穿越始终共用同一个视口与光心。
func open_view() -> void:
	if is_instance_valid(foreground):
		return
	foreground = Near.new()
	var pane := CanvasLayer.new() # 高于战场，低于菜单和种子栏。
	pane.layer = 7
	pane.follow_viewport_enabled = true
	add_child(pane)
	pane.add_child(foreground)
	foreground.focus(platform)

## [param z] 首次登记和复活后的接线相同。绑定死亡信号时不提前保留尸体。
func _enlist(z: Zombie000Base) -> void:
	if not memory.living(z) or z.is_hypno:
		return
	var id := z.get_instance_id() # 复活实例将得到新编号。
	z.signal_character_death.connect(_depart.bind(z),CONNECT_ONE_SHOT)
	z.tree_exiting.connect(_leave.bind(id,z),CONNECT_ONE_SHOT)
	var part := z.get_node_or_null(^"Timepiece") as Part # 原生僵尸也受门和钟影响。
	if part!=null:
		devices[id] = part
		if is_instance_valid(part.art) and is_instance_valid(part.art.dial):
			part.art.dial.fittings = glass.fittings
		part.open_gate.connect(_gate)
		part.chime.connect(_pulse)
		part.uncoiled.connect(_spring)
		part.burst.connect(_burst)
		part.dropped.connect(_place)
		part.released.connect(_cast)
		if part.kind==Kind.Z065Loom:
			contacts[id] = {}
			var motion: Spider.Passage.Motion = battle.get("tower").lift.motion # 与画面同一段实际行程。
			var route := Spider.Passage.Route.RIM # 失去支柱时沿台沿翻入。
			if not z.has_meta(&"tower_lineage"):
				# 追踪光需要看见鼠标和落点。领主召来的织布机沿外框升起，保留上下两条逃生视线。
				if not is_instance_valid(angel) and memory.now>=glass_ready and (z.lane==6 or motion.plunge or memory.now<column_ready):
					route = Spider.Passage.Route.GLASS
					glass_ready = memory.now+23.
				elif memory.now>=column_ready and not motion.plunge:
					route = Spider.Passage.Route.COLUMN
					column_ready = memory.now+13.
			var spider := Spider.new(platform,z,route,motion) # 复活直接回到原行，跳过攀爬。
			spider.epoch = float(battle.get("action_time"))-spider.time
			spiders.append(spider)
			open_view()
			if not is_instance_valid(lightwell):
				lightwell = Beam.new()
				lightwell.hang(platform,battle.get("tower").far_camera)
			spider.impact.connect(_steel)
			if not spider.landed:
				sound.emit(&"loom",z.global_position)
	memory.arrive(z)
	_fields()

## [param z] 死亡时记录落点，撤销挡在队伍前方的铁门。
func _depart(z: Zombie000Base) -> void:
	memory.departed(z,tile(z))
	_leave(z.get_instance_id(),z)
	if z.zombie_type==Kind.Z060ClockDoor:
		_fields()

## [param id] 对应的 [param z] 真正离场时清除监听。可逆换行保留原弦长。
func _leave(id: int, z: Zombie000Base) -> void:
	if z.is_changing_lane:
		z.tree_exiting.connect(_leave.bind(id,z),CONNECT_ONE_SHOT)
		return
	devices.erase(id)
	guarded.erase(id)
	hurrying.erase(id)
	contacts.erase(id)

## [param delta] 为一帧真实战斗时间，与音乐对拍只改变升降轨迹。暂停菜单在首领在场时仍允许本函数推进。
func advance(delta: float) -> void:
	memory.advance(delta,battle,actors,angel)
	for id: int in devices.keys(): # 报时、破表可同步发布其他角色。
		var part := devices.get(id) as Part # 上一个死亡信号可移除相邻设备。
		if not is_instance_valid(part) or not memory.living(part.unit):
			continue
		part.advance(delta)
		if part.kind==Kind.Z065Loom and not part.unit.is_hypno and not part.unit.is_stunned() and not part.unit.get_meta(&"tower_climbing",false):
			_crush(part.unit,id)
	if memory.now>=audit or (until<=memory.now and not hurrying.is_empty()):
		_fields()
	move_machines(delta,false)
	_projectiles(delta)
	glass.advance(delta,guarded,hurrying,maxf(.0,until-memory.now))

## 用 [param delta] 推进八足姿态。[param remnants] 只放行断轴后的自由落体，不允许活体在过场中前进。
func move_machines(delta: float,remnants: bool) -> void:
	for i: int in range(spiders.size()-1,-1,-1): # 残躯落入视野外才回收。
		var spider := spiders[i] # 不保留已落入深井的实例。
		if remnants and not spider.falling:
			continue
		if not spider.advance(delta):
			spiders.remove_at(i)

## 换室期间原生死亡动画已过了可见时段。只结束旧残像，死亡事件和回收依旧归原生角色所有。
func lower_curtain() -> void:
	for row: ZombieRow in battle.zombie_manager.all_zombie_rows: # 未脱离原生行的死亡动画。
		for item: Node in row.get_children(): # 同行挂有碰撞点和轨道，不能整行关闭。
			var zombie := item as Zombie000Base # 催眠或仍然存活的对象会跟随镜头保留。
			if is_instance_valid(zombie) and zombie.is_death:
				zombie.hide()

## [param _z] 门轴折断时当拍撤销免伤，不延续到下一次刷新。
func _gate(_z: Zombie000Base) -> void:
	_fields()

## 每行最靠前的完整门提供身后保护，其他行的门不会跨行遮挡。自身不可挡住自己。
func _fields() -> void:
	audit = memory.now+.047
	var front := [INF,INF,INF,INF,INF,INF,INF] # 各行面朝左的最小横坐标。
	for part: Part in devices.values(): # 只有完整二类防具仍在的敌对铁门有效。
		if part.secured and part.kind==Kind.Z060ClockDoor and memory.living(part.unit) and not part.unit.is_hypno:
			front[part.unit.lane] = minf(front[part.unit.lane],part.unit.global_position.x)
	for z: Zombie000Base in battle.zombie_manager.all_zombies_1d: # 光环边缘移动时只写实际改变的来源。
		if not memory.living(z) or z.lane<0 or z.lane>=7:
			continue
		var id := z.get_instance_id() # 原生编号足以在本次存活期内去重。
		var shielded: bool = not z.is_hypno and z.global_position.x>front[z.lane] # 后方队伍，包含其他完整门。
		if shielded!=guarded.has(id):
			(z.hp_component as HpComponentZombie).damage_reduction.set_uncapped_source(get_instance_id(),.99 if shielded else .0)
			if shielded:
				guarded[id] = true
			else:
				guarded.erase(id)
		var fast := until>memory.now and not z.is_hypno # 多钟异相只延长出力时段。
		if fast!=hurrying.has(id):
			z.set_action_speedup(get_instance_id(),2. if fast else 1.)
			if fast:
				hurrying[id] = true
			else:
				hurrying.erase(id)

## [param z] 敲响一记，所有秒针短暂震颤后指向同一正午。
func _pulse(z: Zombie000Base) -> void:
	until = memory.now+1.5
	_fields()
	glass.strike(z.global_position-Vector2(0,68))
	sound.emit(&"clock",z.global_position)

## [param z] 的弹簧脱扣时，末端飞出金属星屑。
func _spring(z: Zombie000Base) -> void:
	glass.release(z.global_position-Vector2(-26,72))
	sound.emit(&"wind",z.global_position)

## [param z] 的怀表只破裂一次，碎片环同时标出参与恢复的九格范围。
func _burst(z: Zombie000Base) -> void:
	var point := tile(z) # 被触发时的局部空间，不用复生后的脚点重算半径。
	memory.local(battle,point,tile,z)
	_reconcile()
	glass.shatter(z.global_position-Vector2(16,51),ruler.lanes[z.lane].y)
	sound.emit(&"watch",z.global_position)

## 全场倒带后重新判断门的前后关系，去掉已放下的大钟的重复随身形态。
func _reconcile() -> void:
	for part: Part in devices.values(): # 记录曾经发生的交接，即使大钟已经毁灭也不再交接第二次。
		if part.kind==Kind.Z063Restorer and handed.has(memory.lineage(part.unit)):
			part.spent = true
	_fields()

## [param z] 背上的同一个钟在落地后继续敲击，原有加速未结束也不续时。
func _place(z: Zombie000Base) -> void:
	var id := memory.lineage(z) # 交接与血统绑定。
	if handed.has(id) or z.is_hypno:
		return
	var source := devices[z.get_instance_id()] # 碰撞回调内先取下表盘，不能在物理服务器派发命中时创建新的监测区。
	var face := source.art.dial # 同一拍的后续弹丸可能直接击倒原主，先留住出手姿势。
	face.hide()
	_set_down.call_deferred(id,z.get_instance_id(),z.lane,z.global_position.x-29.,z.adventure_tier_id,face.global_transform,source.left)

## 离开碰撞回调后在 [param lane] 的 [param x] 立钟，保留 [param tier] 和交接时的 [param pose]。
## [param id] 为修表匠血统，[param carrier] 是这一次的身体编号，[param left] 为到下一次报时的余秒。
func _set_down(id: int,carrier: int,lane: int,x: float,tier: StringName,pose: Transform2D,left: float) -> void:
	if handed.has(id) or not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(battle) or battle.is_queued_for_deletion():
		return
	var replacement := battle.zombie_manager.create_skill_zombie(Kind.Z066StandingClock,lane,x,tier,
		null,Callable(),{Zombie000Base.E_ZInitAttr.AllowsLootDrops:false}) # 不重复占用自然刷新和掉落。
	if not memory.living(replacement):
		var source := devices.get(carrier) as Part # 场景切换或名额不足时仍由存活的原主负责报时。
		if is_instance_valid(source):
			source.spent = false
		return
	replacement.set_meta(&"tower_maker",id)
	handed[id] = true
	var part := devices[replacement.get_instance_id()] # 新钟接管余下的走时部分。
	part.left = left
	var dial := part.art.dial # 上抛至顶点，随后以重力加速砸向托盘。
	var seat := dial.position # 表座脚点由独立受击物决定。
	dial.global_position = pose.origin
	dial.global_rotation = pose.get_rotation()
	var motion := dial.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS) # 真正的独立座钟随身体落地，可在空中击破。
	motion.tween_property(dial,"position",seat+Vector2(5.,-92.),.193).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	motion.parallel().tween_property(dial,"rotation",-.625,.21)
	motion.tween_property(dial,"position",seat,.264).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	motion.parallel().tween_property(dial,"rotation",.0,.264)
	motion.tween_callback(_land.bind(replacement))
	motion.tween_property(dial,"scale",Vector2(1.11,.92),.037)
	motion.tween_property(dial,"scale",Vector2.ONE,.14).set_trans(Tween.TRANS_SINE)

## [param z] 落地时才由齿圈、火星和音响给出冲击。
func _land(z: Zombie000Base) -> void:
	if memory.living(z):
		glass.strike(z.global_position)
		sound.emit(&"case",z.global_position)

## [param z] 优先向最靠后的一列抛表，同列从有效托盘中等概率选择。
func _cast(z: Zombie000Base) -> void:
	for column: int in range(-2,1): # 从左到右的第二、三、四列。
		var choices: Array[Vector2i] = [] # 同一格上有多株植物也只算一次。
		for row: int in range(-3,4): # 只锁定当前确实占用的格子。
			var point := Vector2i(column,row) # 物理地址，随下一次落座重新查表。
			if not tray(point).living_plants().is_empty():
				choices.append(point)
		if not choices.is_empty():
			var target: Vector2i = choices.pick_random() # 抛出即固定中心托盘。
			var dial := glass.cast(devices[z.get_instance_id()].art.release_point()) # 表飞出掌心时的转动中心。
			flights.append({"dial":dial,"start":dial.position,"cell":tray(target),"age":.0})
			sound.emit(&"throw",z.global_position)
			return

## [param delta] 为战斗秒。抛物线约四分之三秒，冲击后按每株独立的到时衰减。
func _projectiles(delta: float) -> void:
	for i: int in range(flights.size()-1,-1,-1): # 每枚表各自有可追踪的落点。
		var shot := flights[i] # 同一托盘移动时，表向新的脚点收拢。
		shot.age += delta
		var t := clampf(float(shot.age)/.759,.0,1.) # 水平速度恒定，竖向受重力。
		var pos := foot(shot.cell) # 落在托盘中心。
		glass.throw_to(shot.dial,shot.start,pos,t)
		if t>=1.:
			shot.dial.queue_free()
			flights.remove_at(i)
			_impact(shot.cell,pos)
	for id: int in slowed.keys(): # 离场者和到期者同时释放。
		var plant := instance_from_id(id) as Plant000Base # 不把新种下的植物移入旧的命中集合。
		var end: float = slowed[id] # 自命中起持续三秒。
		if memory.living(plant):
			plant.set_action_slowdown(get_instance_id(),1.-.9*clampf((end-memory.now)/3.,.0,1.),true)
			if end>memory.now:
				continue
		slowed.erase(id)
	glass.slows = slowed

## [param center] 为实际被击中的托盘，[param pos] 为碎表的脚点。
func _impact(center: PlantCell, pos: Vector2) -> void:
	var point := Deck.at(deck.permutation.find(deck.cells.find(center))) # 落地后取当前物理邻格。
	for x: int in range(maxi(-3,point.x-1),mini(4,point.x+2)): # 落在平台之外的部分不穿墙。
		for y: int in range(maxi(-3,point.y-1),mini(4,point.y+2)): # 在边缘自然截断。
			for p: Plant000Base in tray(Vector2i(x,y)).living_plants(): # 每株只续期一次。
				if memory.living(p):
					slowed[p.get_instance_id()] = memory.now+3.
	glass.frost(pos,ruler.lanes[point.y+3].y)
	sound.emit(&"glass",pos)

## [param cue] 为钩爪、着地、换足或脱离，[param where] 为金属接触点的真实投影。
func _steel(cue: StringName,where: Vector2) -> void:
	if cue==&"grapple" or cue==&"land":
		glass.release(where)
	sound.emit(cue,where)

## [param z] 的梭刀在上下两排的接驳轨上前进。[param id] 对应本机的碾压记录，避免连帧消耗保命效果。
func _crush(z: Zombie000Base, id: int) -> void:
	var touched: Dictionary = contacts[id] # 每台机体独立登记已压过的实例。
	var motion: Spider.Motion = battle.get("tower").lift.motion # 纵桥与横桥都可能把其他行的托盘送到梭刀下。
	var edge := Spider.rail(z) + Vector3.UP * Deck.FACE # 梭刀沿固定导轨走，前足先越过植物。
	for i: int in range(deck.cells.size()): # 七阶换轨时停靠表滞后，只取当前三维脚点。
		var seat := motion.frames[i] * Spider.Motion.FOOT # 旋转和抬升在同一托盘变换里。
		var offset := seat - edge # 刀口前伸约半格，腹下留出错层托盘越过的高度。
		if offset.x < -1.29 or offset.x > .96 or absf(offset.z) > 1.50 or offset.y < -.55 or offset.y > 1.04:
			continue
		for p: Plant000Base in deck.cells[i].living_plants(): # 伴生基座跟随宿主退出，屏障与抗性由原生碾压处理。
			if not memory.living(z) or z.is_stunned(): # 上一株受压时可能当场引爆，让梭刀停在下一株之前。
				return
			if not memory.living(p) or touched.has(p.get_instance_id()):
				continue
			touched[p.get_instance_id()] = true
			p.be_flattened_from_enemy(z)
			glass.release(Deck.project(seat))
			sound.emit(&"crush",Deck.project(edge))
