## 前哨、突击分队和后续主军。所有参与者来自原生波次，战地物件不参与掉落结算。
extends RefCounted

## 作战日程与旗帜波交接点。
const Plan := preload("res://scripts/adventure/haze/plan.gd")
## 单兵动作和隶属波号。
const Man := preload("res://scripts/adventure/haze/infantry.gd")
## 两挺车载机枪的动态挂点。
const Carrier := preload("res://scripts/adventure/haze/carrier.gd")
## 已鸣警的波次，前导声只能在第一次开战时响起。
var announced := -1
## 新分队的出击时刻。少数车灯和远处火光由它引出。
var start := -60.
## 战场指挥与原生接口。
var war: Node
## 已经松手的手雷和烟罐。失去投掷者后仍着地。
var bombs: Array[Dictionary] = []
## 与弹道落点连接的贴地毒烟，吹散后不再伤害。
var clouds: Array[Dictionary] = []
## 同路多枚手雷分别瞄准掩体和它前面的壕沟。
var lanes := {}
## 正在脱离士兵、尚未落地的绸伞。
var folds: Array[Dictionary] = []
## 每波仅第一枚手雷炸响后触发一次整队的脚步声，哨音已在拉环录音中。
var rushed := -1

## [param chief] 已安装对应的战局和混音。
func _init(chief: Node) -> void:
	war = chief

## 每次进入下一个阶段，清空未落地的战地物件。
func clear() -> void:
	announced = -1
	start = -60.
	bombs.clear()
	clouds.clear()
	folds.clear()
	lanes.clear()
	rushed = -1

## [param number] 对应一支主军。旗帜波等候出兵期间先投烟罐，无旗帜时与出兵同刻。
func announce(number: int) -> void:
	if announced==number:
		return
	announced = number
	start = war.now
	lanes.clear()
	match Plan.event(number):
		Plan.Event.CHARGE:
			war.score.cue(&"pins",Vector2(743,287),-6.8)
			war.charge = -1.
		Plan.Event.GAS:
			war.score.cue(&"valve",Vector2(679,311),-6.3)
			for i: int in (9 if number<40 else 13): # 错开第一排的爆阀声与第二排翻滚的罐子。
				var lane := (i*3+number)%5 # 前五罐横贯五路。
				var col := clampi(maxi(3,war.line(lane))+1+(2 if i>=5 else 0),4,9) # 沿真实掩体前投放。
				var tile: PlantCell = war.cell(lane,col) # 锁定后不追踪。
				var from := Vector2(945.+(i%3)*61.,145.+lane*33.) # 远壕起抛。
				_arc(from,tile,1.16+.126*(i%4),.071+.196*i,true)
		Plan.Event.DROP:
			war.score.cue(&"silk",Vector2(621,82),-5.9,1.,-3.86)
		Plan.Event.BARRAGE:
			war.score.cue(&"battery",Vector2(719,215),-9.01)
		Plan.Event.LIGHT:
			war.score.cue(&"star",Vector2(477,321),-6.46)

## [param man] 完成装配，按波内岗位预备投掷、瞄准或空降。临时预备队不跨波复用命令。
func muster(man: Man) -> void:
	var z := man.host # 原生刷怪入口已经分配的行和状态。
	var event := Plan.event(man.wave) # 单兵的出生任务跟到队尾。
	var slot := man.rank # 实际剩余兵力可能与预计总数不同。
	if event==Plan.Event.DROP and slot<(2 if man.wave==13 else 3):
		man.command(Man.Act.DROP,4.26+[.0,.43,1.57][slot])
		z.curr_be_attack_status = Zombie000Base.E_BeAttackStatusZombie.IsSky
		man.position = Vector2(.0,-421.)
		man.z_index = 3
		return
	if man.job==Man.Job.ARMOR:
		z.global_position.x = minf(985.,z.global_position.x+(58.+slot*29. if event==Plan.Event.CHARGE else 43.))
		man.command(Man.Act.DOWN,3.54+slot*.49)
		man.wait = 2.3
		man.volley = 3.34
		return
	if event==Plan.Event.CHARGE:
		z.global_position.x -= 29.+121.*man.style
		man.command(Man.Act.THROW,1.356+man.style*.78)
		return
	if man.job==Man.Job.FLAME:
		z.global_position.x -= 113.+man.style*55.
		man.wait = .86+man.style
	elif event==Plan.Event.BARRAGE and man.job==Man.Job.RADIO:
		z.global_position.x -= 71.+35.*man.style
		man.corrections = 3
		man.command(Man.Act.CALL,3.72+1.12*slot)
	elif event==Plan.Event.LIGHT and man.job in [Man.Job.RIFLE,Man.Job.MG]:
		z.global_position.x -= 37.+man.style*67.
		man.wait = 1.06+man.style*.672
	elif man.rank>=4:
		z.global_position.x += man.style*61. # 雾里拉开散兵间隔，让前后排的手脚分得开。

## [param number] 主军编成后，分开关键兵种占据的火线并确定降落位置。
func arrange(number: int) -> void:
	var taken := {} # 仅分散主攻装备，普通步兵仍保留原生编队。
	for man: Man in war.units: # 原生选路极少数会重合，优先用相邻通路。
		if not war.alive(man) or man.wave!=number or man.host.is_hypno:
			continue
		var specialist := man.job in [Man.Job.ARMOR,Man.Job.FLAME] or man.corrections>0 or man.act==Man.Act.DROP # 分组对象。
		if not specialist and not (Plan.event(number)==Plan.Event.LIGHT and man.job==Man.Job.MG):
			continue
		var z := man.host # 使用原生换行接口，避免伤害判定与画面分离。
		if taken.has(z.lane):
			for direction: int in ([1,-1] if z.lane<2 else [-1,1]): # 向仍未占用的道路移动。
				var next := z.lane+direction # 尽量错开车队。
				if next>=0 and next<5 and not taken.has(next) and z.try_shift_to_lane(next,.41):
					break
		taken[z.lane] = true
		if man.act==Man.Act.DROP:
			var col := clampi(war.line(z.lane)-1-man.rank%2,3,7) # 两个着陆纵深，保留后方三列生产线。
			man.destination = war.cell(z.lane,col)
			z.global_position.x = war.foot(man.destination).x+22.
			z.move_component.update_previous_ground_global_x()
			man.previous_x = z.global_position.x
		elif man.corrections>0:
			man.destination = war.cell(z.lane,clampi(war.line(z.lane)+2,5,9))

## [param origin] 为手掌或壕沟，[param tile] 为队列落点，[param flight] 为腾空秒数，[param lag] 为离手延迟，[param gas] 标记毒烟。
func _arc(origin: Vector2,tile: PlantCell,flight: float,lag: float,gas: bool) -> void:
	var seed: float = war.rng.randf() # 由本枚引信保持恒定的翻滚相位。
	var to: Vector2 = war.foot(tile)+Vector2(21.*sin(48.*seed),-12.-13.*seed) # 小幅偏离格子中心。
	bombs.append({"from":origin,"tile":tile,"to":to,"age":-lag,"span":flight,"gas":gas,"seed":seed,"bounced":false})

## [param step] 只使用战斗时钟。哑火、瞬间击杀与通关都不会再回调到已清空的局。
func advance(step: float) -> void:
	for i: int in range(bombs.size()-1,-1,-1): # 手雷落地弹跳，再由自身引信决定爆点。
		var bomb := bombs[i] # 起点在出手那一帧固定。
		bomb.age += step
		if bomb.age>=bomb.span and not bomb.bounced:
			bomb.bounced = true
			war.fx.tracks.press(bomb.to,.86)
			war.score.cue(&"step",bomb.to,-11.,1.64)
		if bomb.age<bomb.span+.384:
			continue
		bombs.remove_at(i)
		if bomb.gas:
			clouds.append({"at":bomb.to,"tile":bomb.tile,"age":.0,"life":7.61+1.8*bomb.seed,"seed":bomb.seed,"tick":.48})
			war.fx.spark(bomb.to,Color(.82,.986,.35),.43)
		else:
			war._land(bomb.tile,bomb.has("fuel"),Plan.Round.FUEL if bomb.has("fuel") else Plan.Round.GRENADE)
	for i: int in range(clouds.size()-1,-1,-1): # 旧罐被风吹走，未落地的后排烟罐仍可落地。
		var cloud := clouds[i] # 烟柱逐渐贴地流向阵地。
		cloud.age += step
		cloud.tick -= step
		if war.blowing() and not cloud.has("swept"):
			cloud.swept = cloud.age
			cloud.life = minf(cloud.life,cloud.age+.68)
		if cloud.age>=cloud.life:
			clouds.remove_at(i)
			continue
		if not cloud.has("swept"):
			war.gas = maxf(war.gas,1.04)
			if cloud.tick<=.0:
				cloud.tick += 1.19
				var cell: Vector2i = cloud.tile.row_col # 贴地毒烟只伤紧邻格，灯的范围为安全通路。
				var victim: Plant000Base = war.front(war.cell(cell.x,cell.y-1)) # 不穿透外壳。
				if is_instance_valid(victim) and not _lit(victim.global_position):
					victim.be_attacked_bullet(22,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,CombatHitScope.for_area())
	for i: int in range(folds.size()-1,-1,-1): # 伞布在落地后继续飘动。
		folds[i].age += step
		if folds[i].age>1.53:
			folds.remove_at(i)

## [param at] 附近的路灯使用与雾遮罩相同的投影半径。
func _lit(at: Vector2) -> bool:
	var uv: Vector2 = war.battle.get_viewport().get_canvas_transform()*at-Vector2(0,36) # 棋盘到雾层。
	for lamp: Vector4 in war.lamps: # 只判断实际存在的灯。
		if uv.distance_squared_to(Vector2(lamp.x,lamp.y))<=lamp.z*lamp.z:
			return true
	return false

## [param man] 的丝伞随降落或中弹脱开，此后不跟随伤员移动。
func release(man: Man) -> void:
	folds.append({"at":man.global_position,"age":.0,"seed":man.style})
	if folds.size()>5:
		folds.pop_front()

## [param man] 以真实伞兵高度下降。行动受控时由上游保留余时。
func _descend(man: Man) -> void:
	if man.destination==null:
		return
	var progress := clampf(1.-man.remaining/man.duration,.0,1.) # 开伞一刻急减速。
	var room := clampf(man.host.global_position.y-221.,68.,251.) # 靠近卡栏的路先快速落到可见高度，开伞以后随风横移。
	var lift := (1.-progress)*room+(337.-room)*(1.-smoothstep(.0,.264,progress)) # 越过卡槽的前景掉落。
	var swing := (1.-smoothstep(.72,1.,progress))*sin(progress*9.1+man.style*8.4) # 横风。
	man.position = Vector2((138.+76.*man.style)*pow(1.-progress,1.37)+29.*swing,-lift)
	man.rotation = swing*.118
	if man.remaining<=.0:
		man.position = Vector2.ZERO
		man.rotation = .0
		man.z_index = 1
		release(man)
		man.host.curr_be_attack_status = Zombie000Base.E_BeAttackStatusZombie.IsNorm
		man.command(Man.Act.DOWN,.637)
		war.fx.touch(man.host.global_position,4.83,false)
		war.score.cue(&"splash",man.host.global_position,-7.46,.89)

## [param man] 出手前可被硬控打断。松手后即使阵亡，手雷也会沿原弹道落下。
func _throw(man: Man) -> void:
	if not man.thrown and man.remaining<=man.duration*.464:
		man.thrown = true
		var lane := man.host.lane # 手雷仅投本路，跨路转移会让下一人重新选点。
		var turn := int(lanes.get(lane,0)) # 接替投向障碍前方，避免集中毁掉一株植物。
		lanes[lane] = turn+1
		var col: int = war.line(lane) # 最多威胁至第四列。
		col = clampi(col,3,8) if col>=0 else 5
		var tile: PlantCell = war.cell(lane,mini(9,col+mini(3,turn))) # 同一路按推进方向错开。
		var span := .981+man.style*.387 # 近处受引信延迟制约，仍能看清落点。
		_arc(man.global_position+man.pin(14),tile,span,.0,false)
		man.volley = span+.424 # 松手后等自己投掷的手雷炸响。
		war.score.cue(&"whip",man.global_position,-12.8,1.27)
	if man.thrown and man.volley<=.0:
		if rushed!=man.wave:
			rushed = man.wave
			war.whistle = war.now
			war.score.cue(&"boots",man.host.global_position,-6.1)
		man.volleys = 3
		man.command(Man.Act.RUSH,7.69)

## [param man] 逐次修正坐标，未传出的下一轮可由寒冰、眩晕、爆炸或击杀打断。
func _battery(man: Man) -> void:
	if man.destination==null or man.remaining>.0:
		return
	var tile := man.destination # 原定弹着点，不追踪新种植物。
	var col := tile.row_col.y # 每一次校射往我方走一格。
	war.last_salvo = war.now
	war._queue(tile,1.981,false,.18)
	war.score.cue(&"report",war.foot(tile),-11.53,.97+man.style*.163)
	man.corrections -= 1
	if man.corrections>0:
		man.destination = war.cell(tile.row_col.x,col-1)
		man.command(Man.Act.CALL,1.593)
	else:
		war._release(man,12.46)

## [param man] 以 [param step] 秒为步长，从枪口开始延伸火柱。不等走停就能烧穿同路前后排。
func _burn(man: Man,step: float) -> void:
	var z := man.host # 冻结、眩晕和死亡由上游优先处理。
	var first: Plant000Base = war.target(man) # 受控时不会滞留火焰。
	var gap := z.global_position.x-first.global_position.x if is_instance_valid(first) else 1800. # 切断过远火线。
	if man.act==Man.Act.WALK:
		if gap<318. and man.wait<=.0:
			man.command(Man.Act.BURN,3.38)
			man.burst = .541
			war.score.cue(&"projector",z.global_position,-8.44,.952)
		return
	if man.remaining<=0.:
		man.reach = .0
		war._release(man,1.89)
		return
	man.move(.1 if gap<63. else 1.124)
	man.reach = 264.*smoothstep(.489,1.063,man.duration-man.remaining)
	man.burst -= step
	if man.burst>.0 or man.reach<=0.:
		return
	man.burst += .242
	var origin := z.global_position.x # 与运动中枪口的横向距离。
	var scope := CombatHitScope.for_plant_attack(z) # 保留反伤和真实攻击者。
	scope.hit_tags |= CombatHitScope.HitTag.BURN
	scope.death_cause = CombatHitScope.DeathCause.FIRE
	for col: int in range(10,-1,-1): # 枪身至火舌前端，外壳能替同格本体承伤。
		var tile: PlantCell = war.cell(z.lane,col) # 保留实际前方三格。
		var dist: float = origin-war.foot(tile).x # 火线不会反烧身后。
		if dist>man.reach+44. or dist<-.4:
			continue
		var victim: Plant000Base = war.front(tile) # 后排承受衰减火伤。
		if is_instance_valid(victim):
			var power := roundi(lerpf(92.,29.,smoothstep(67.,294.,dist))*(1.23 if war.night else 1.)) # 越过坚果也能烧到后排。
			victim.be_attacked_bullet(power,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,scope)
			if not war.alive(man):
				return

## [param man] 的油瓶在阵亡后爆裂。记录位置到本次伤害分配结束后再引燃，避免连锁重入。
func rupture(man: Man) -> void:
	if man.cold or man.host.is_hypno or man.global_position.x>907.:
		return
	var col := clampi(roundi((man.global_position.x+47.)/86.),0,10) # 最近实格。
	var tile: PlantCell = war.cell(man.host.lane,col) # 油罐冲击附近敌我目标。
	bombs.append({"from":man.global_position,"to":man.global_position,"tile":tile,"gas":false,"age":.0,"span":.0,"seed":.0,"bounced":true,"fuel":true})

## [param man] 有特殊动作时消费 [param step]，否则交回通用的步行、瞄准和啃咬。
func act(man: Man,step: float) -> bool:
	if man.act==Man.Act.DOWN:
		return false
	man.service += step
	if man.act==Man.Act.DROP:
		_descend(man)
	elif man.act==Man.Act.THROW:
		man.volley -= step
		_throw(man)
	elif man.job==Man.Job.ARMOR:
		_drive(man,step)
	elif man.job==Man.Job.FLAME:
		_burn(man,step)
	elif man.act==Man.Act.CALL and man.corrections>0:
		_battery(man)
	else:
		return false
	return true

## [param man] 本路装甲车以 [param step] 推进，车头碾压和两挺机枪各自结算。
func _drive(man: Man,step: float) -> void:
	var z := man.host # 受原生减速、冰冻和位移控制。
	var truck := man.actor as Carrier # 枪口和履带相对车体独立运动。
	var foot := man.global_position # 包含车头与实际碰撞点的偏移。
	var aim: Plant000Base = war.target(man) # 攻击开始时选当下的第一排。
	var press := is_instance_valid(aim) and z.global_position.x-aim.global_position.x<73. # 轮缘触障。
	man.move(.16 if press else Plan.STEP[Man.Job.ARMOR])
	man.contact -= step
	man.engine -= step
	if man.engine<=.0:
		man.engine = 4.48
		war.score.cue(&"treads",foot,-5.73,.963+.086*man.style)
	if press and man.contact<=.0:
		var scope := CombatHitScope.for_plant_attack(z,CombatHitScope.PlantImpact.CRUSH) # 承重和抗碾压走防御植物的原生实现。
		aim.be_attacked_bullet(2800,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,scope)
		if not war.alive(man):
			return
		man.contact = .861
		truck.jolt = 1.
		war.fx.touch(foot-Vector2(81,0),3.12,false)
		war.score.cue(&"thump",foot,-8.,.738)
	if truck.travelled>=man.tread_at:
		man.tread_at = truck.travelled+.176
		war.fx.tracks.press(foot-Vector2(86,-1),1.46)
		war.fx.tracks.press(foot+Vector2(71,-3),-1.155)
		_roll_over(man,truck,foot)
		if truck.stain>.0:
			war.fx.tracks.track(foot+Vector2(61,-3),truck.stain)
	man.volley -= step
	if man.volley<=.0:
		man.volley = 3.18+.65*man.style
		man.wait = 1.77
		war.score.cue(&"bolt",foot,-8.19,.733)
	if man.wait>.0:
		man.volley += step
		return
	man.burst -= step
	if man.burst>.0:
		return
	man.burst += .097+.052*man.style
	var gun := man.volleys%2 # 两枪交错，不同姿态的枪手同时扫过一个方向。
	man.volleys += 1
	truck.bolts[gun] = 1.
	var muzzle := foot+man.cast.project(truck,truck.port(gun)) # 后坐与枪焰共用枪口。
	var to := Vector2(-185.,foot.y-34.) # 没有目标的曳光弹逐渐熄灭。
	if is_instance_valid(aim) and not aim.is_death:
		to = aim.global_position-Vector2(.0,26.+14.*sin(man.service*17.))
		war._hit(aim,17 if war.night else 14,z)
	war.score.cue(&"auto",muzzle,-13.16,1.132 if gun==0 else .862)
	war.fx.trace(muzzle,to,true)

## [param man] 的 [param truck] 在 [param foot] 处越过倒地伤兵，车速不变，避免行军时误杀站立队列。
func _roll_over(man: Man,truck: Carrier,foot: Vector2) -> void:
	for soldier: Man in war.units: # 已经失去腿或冲锋后倒地的步兵都在履带高度下。
		if not war.alive(soldier) or soldier.host.lane!=man.host.lane or soldier.host.is_hypno or soldier.job==Man.Job.ARMOR:
			continue
		if not soldier.injured and soldier.act!=Man.Act.DOWN:
			continue
		var gap := foot.x-soldier.global_position.x # 前轮与履带之间才会卷入。
		if gap>93. or gap< -14.:
			continue
		war.cause = 3
		soldier.host.hp_component.Hp_loss_death(false)
		war.cause = 0
	for body: Man in war.fx.dead: # 战损残骸沿原来的抛物线落地之后也能卷入。
		if body.job==Man.Job.ARMOR or body.pressed>0. or not body.grounded or body.is_queued_for_deletion():
			continue
		var point := body.position+Vector2(body.drift.x,.0) # 落点可能已经离开阵亡位置。
		if absf(point.y-foot.y)>29. or point.x<foot.x-102. or point.x>foot.x+14.:
			continue
		body.press()
		truck.stain = 1.
		truck.jolt = 1.
		war.fx.bleed(point,point-Vector2(.0,9.),1.16,.941)
		war.fx.tracks.track(foot-Vector2(23,1),1.)
		war.score.cue(&"splash",point,-6.9,.736)
		war.score.cue(&"thump",point,-8.27,.694)
