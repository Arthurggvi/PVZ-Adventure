## 只改装本局原生自然波。编队、掉落、归属、控制、清场和卡组均沿用冒险战斗。
extends Node

## 关卡局部类型引用。
const Score := preload("res://scripts/adventure/haze/score.gd")
## 关卡局部类型引用。
const Field := preload("res://scripts/adventure/haze/field.gd")
## 士兵可见的武装和动作。
const Man := preload("res://scripts/adventure/haze/infantry.gd")
## 本阶段波号与武装对照。
const Plan := preload("res://scripts/adventure/haze/plan.gd")
## 单位在行军姿态下的移动倍率。
const STEP := Plan.STEP
## 附属于本局的专项动作与抛射物。
var operations := preload("res://scripts/adventure/haze/operations.gd").new(self)
## 正在预告的波号，原生刷新把旗帜波拆成前哨和主军。
var incoming := 0
## 炮火临时封格使用独立来源，绝不覆盖毁灭菇等状态。
const HOLE := &"haze.impact"
## 本局入口。
var battle: MainGameManager
## 投影与地雾。
var field: Field
## 本局听觉环境。
var score: Score
## 烟火、落点和残留层。
var fx: Node2D
## 存活士兵引用；每次处理前复核有效性和阵营。
var units: Array[Man] = []
## 以实际波号记录已分配的岗位。
var serial := {}
## 当前位置的士兵序号。
var issued := 0
## 局内事件时钟。
var now := 0.
## 当前阶段切换状态。
var night := false
## 航空灯点燃时刻。
var flare := -80.
## 号令中枢的重叠保护。
var whistle := -10.
## 当前机群过境的起点。
var raid := -90.
## 预定口令。
var charge := -1.
## 当前阶段波次。
var wave := 0
## 当前实弹落点，按时延在原生地格结算。
var shells: Array[Dictionary] = []
## 活跃的弹坑和燃烧区，按单独的格引用解除。
var sites: Array[Dictionary] = []
## 从吹风动作帧到雾墙离开画面的战斗秒数。
const WIND_SWEEP := .84
## 风口完全张开后保持的战斗秒数，连续吹风只续时。
const WIND_HOLD := 8.5
## 风停后地雾重新贴近战线所需的秒数。
const FOG_RETURN := 1.75
## 最近一次吹风的战斗时刻。负值表示本阶段还没吹过风。
var blown_at := -90.
## 起风点的屏幕坐标，按画幅高度归一化。
var wind_origin := Vector2.ZERO
## 已被推出屏幕的雾量，连续吹风从当前进度接续。
var wind_start := 0.
## 贴地风力，供雨线、余烬和地雾共用。
var wind := 0.
## 毒雾余留秒数，影响雾墙位置与颜色。
var gas := 0.
## 每盏灯登记原株和种植时刻，移栽时复用，接战后段保留。
var lanterns: Dictionary[int,Dictionary] = {}
## 同一份屏幕投影供地雾、烟罐和毒烟伤害读取，依次为灯心、半径和点亮进度。
var lamps := PackedVector4Array()
## 当前炮火的视觉归因，在结算同一批死亡后撤销。
var cause := 0
## 同一轮允许的最大警报覆盖不超过五个点。
var last_salvo := -20.
## 限定同一时刻强刺激。
var last_kick := -8.
## 冲击反馈的当前强度。
var shock := 0.
## 旗帜波遮退后给玩家的重建时间。
var quiet_until := 0.
## 走独立局内序列，避免扰动主线掉落。
var rng := RandomNumberGenerator.new()

## 在 [param game] 的地块中安排局内事件，将演出投影到 [param stage]。
func install(game: MainGameManager,stage: Node) -> void:
	battle = game
	field = stage.field
	score = stage.score
	fx = stage.fx
	game.ui_remind_word.connect(&"alarm",_alarm)
	game.zombie_manager.signal_zombie_created.connect(_equip)
	for row: int in 5: # 预种、复生和正常下卡都绑定实际入场的植株。
		for tile: PlantCell in battle.board.row_cells(row): # 只关注本局棋盘。
			tile.signal_plant_create.connect(_planted.unbind(1))
			_planted(tile)
	var waves := game.zombie_manager.zombie_wave_manager # 真正的自然波通知。
	waves.adventure_wave_started.connect(_wave)
	waves.adventure_wave_before.connect(_before)

## 取得 [param row] 行、[param col] 列上的原生地块。
func cell(row: int, col: int) -> PlantCell:
	return battle.board.cell_at(Vector2i(row,col))

## [param tile] 的实际着地点，坐标与原生角色统一。
func foot(tile: PlantCell) -> Vector2:
	var rect := tile.get_global_rect() # 自定义棋盘真实矩形。
	return rect.position+Vector2(rect.size.x*.5,rect.size.y-12.)

## 返回 [param tile] 当前仍在场的遮挡物，优先外层南瓜。
func front(tile: PlantCell) -> Plant000Base:
	for layer: int in [CharacterRegistry.PlacePlantInCell.Shell,CharacterRegistry.PlacePlantInCell.Norm,CharacterRegistry.PlacePlantInCell.Float]: # 地刺和地雷可从枪口下方通过。
		var p: Plant000Base = tile.plant_in_cell.get(layer) # 不保留已经铲走的目标。
		if is_instance_valid(p) and p.phase_allows_hit() and not p.is_death and not p.is_queued_for_deletion() and p.plant_type not in [5,22,34]:
			return p
	return null

## 从 [param soldier] 枪口向左重查最近一株，开火一刻才命中。
func target(soldier: Man) -> Plant000Base:
	var host := soldier.host # 当前实际行，换行后不沿用旧目标。
	for col: int in range(10,-1,-1): # 沿射界由近至远。
		var tile := cell(host.lane,col) # 同一行最前方的阻拦者。
		if tile!=null and foot(tile).x<=host.global_position.x+15.:
			var p := front(tile) # 内层植物由外层掩护。
			if p!=null:
				return p
	return null

## 只关闭本场 [param unit] 的血量显示。组件继续处理伤害、护甲与受伤阶段。
func _hide_health(unit: Character000Base) -> void:
	unit.hp_component.is_can_look_hp = false
	unit.hp_component.hide()

## 登记 [param tile] 上已完成种植的实体。叠种外壳时不能重新点亮或再次起风。
func _planted(tile: PlantCell) -> void:
	for plant: Plant000Base in tile.living_plants(true): # 连同南瓜和伴生植物一起隐藏血量。
		_hide_health(plant)
		if plant is Plant026Plantern:
			var id := plant.get_instance_id() # 同格铲除后重种的灯需重新亮起。
			if not lanterns.has(id):
				lanterns[id] = {"plant":plant,"since":now}
		elif plant is Plant028Blover and not plant.is_blow_away_once:
			var callback := _blow.bind(plant) # 只响应这株真正的吹风帧。
			if not plant.wind_started.is_connected(callback):
				plant.wind_started.connect(callback,CONNECT_ONE_SHOT)

## 所有 [param zombie] 都隐藏血量，只有本关正常编队更换武装。
func _equip(zombie: Zombie000Base) -> void:
	_hide_health(zombie)
	if zombie.curr_wave<0 or zombie.is_hypno or zombie.zombie_type not in [1,2]:
		return
	var id := zombie.curr_wave+1 # 波号从一开始。
	var rank := int(serial.get(id,0)) # 后续同波的兵位。
	serial[id] = rank+1
	var role := Plan.role(id,rank,night) # 只有常规步兵按战术次序轮转。
	var man := Man.new() # 身体和全套动作随原生个体释放。
	issued += 1
	man.wave = id
	man.rank = rank
	zombie.hp_component.set_spawn_max_health(Plan.health(role,id,night))
	var bite := zombie.attack_component as AttackComponentZombieNorm # 沿用原生阶级的攻击基数接口，保留战斗内增减益。
	if bite!=null:
		bite.scale_base_attack((1.49+.081*floorf((id-1)/10.))*(1.32 if night else 1.))
	if field.cast.free_slots.size()<3 and not fx.dead.is_empty():
		fx.dead.pop_front().free()
	man.dress(zombie,role,issued)
	man.bind(field,fx)
	man.command(Man.Act.WALK,0.)
	man.move(STEP[role])
	operations.muster(man)
	units.append(man)
	zombie.signal_character_death.connect(_fallen.bind(man),CONNECT_ONE_SHOT)
	if not night and id==1 and rank==1:
		_open_flank.call_deferred()

## 首排抽中同一行时在雾里展开。等待原生生成回调结束后再请求相邻行，失败时沿原路继续。
func _open_flank() -> void:
	if units.size()<2 or not alive(units[0]) or not alive(units[1]):
		return
	var rear := units[1].host # 第二个入场的士兵尚在雾墙后。
	if units[0].host.lane==rear.lane and rear.global_position.x>728.:
		var step := 1 if rear.lane==0 else (-1 if rear.lane==4 else (1 if rng.randf()<.5 else -1)) # 保留出兵侧的不确定性。
		rear.try_shift_to_lane(rear.lane+step,.63)

## [param man] 退场后只留下与战斗解耦的分件。火焰和爆炸按本次死亡归因。
func _fallen(man: Man) -> void:
	if not is_instance_valid(man) or not is_instance_valid(man.host):
		return
	var hp := man.host.hp_component # 按最终一击选择残留。
	var blast := cause==1 or (hp.death_hit_tags & CombatHitScope.HitTag.EXPLOSION)!=0 # 沿用原生炸弹标记。
	var fire := cause==2 or hp.death_cause==CombatHitScope.DeathCause.FIRE # 火焰焦黑。
	var where := man.host.global_position # 保存真实死亡点，不把尸体塞回最近空格。
	if man.act==Man.Act.DROP:
		operations.release(man)
	if man.job==Man.Job.FLAME and cause!=3:
		operations.rupture(man)
	man.hide()
	man.host.hide()
	if where.x<932.:
		fx.body(man,where,blast,fire)
		if cause==3 and not fx.dead.is_empty():
			fx.dead.back().grounded = true
	if man.job==Man.Job.OFFICER and man.act==Man.Act.CALL:
		_shockwave(where,170.,1.3)
	if man.armed and not blast and not fire and man.act==Man.Act.RUSH:
		# 被抢先打倒只在原地喷火，留给玩家扑灭冲锋的机会。
		fx.spark(where,Color(1.,.31,.08),.48)

## 以低飞机队的第一拍为零，提前的负数留给防空笛。
func sortie() -> float:
	return now-raid-Plan.APPROACH

## [param number] 进入大波前保存真实波号。非旗帜波的事件由实兵自己触发。
func _before(number: int) -> void:
	incoming = number

## 找到 [param lane] 距进攻方向最近的非地刺植物。[param floor_col] 以内为营地，航弹不锁定。
func line(lane: int,floor_col: int=2) -> int:
	for col: int in range(10,floor_col-1,-1): # 朝营地方向寻找掩体。
		if front(cell(lane,col))!=null:
			return col
	return -1

## [param final] 最终阵地出动最后一列。听到警笛，枪手和军官也丢下手上的活。
func _alarm(final: bool) -> void:
	var event := Plan.event(incoming) # 使用刷新管理器给出的下一波号。
	if event!=Plan.Event.RAID:
		battle.ui_remind_word.set(&"lead",2.58 if event==Plan.Event.GAS else .73)
		operations.announce(incoming)
		return
	battle.ui_remind_word.set(&"lead",Plan.IMPACT+.67)
	raid = now
	charge = -1.
	flare = -80.
	last_salvo = now+Plan.IMPACT
	var forward := rng.randi_range(0,1)==1 # 城内或近壕开始投弹。
	score.alarm(forward)
	for man: Man in units: # 不解除原生冰冻和魅惑。载具乘员随警报收枪。
		if not alive(man) or man.injured or man.host.is_hypno or man.act==Man.Act.DROP:
			continue
		man.armed = false
		man.corrections = 0
		man.reach = .0
		man.panic = .0
		man.command(Man.Act.DOWN,Plan.IMPACT+.65+1.62*man.style)
	var count := 5 if final or incoming>=30 else 4 # 每路最多一个爆心。
	var skip := rng.randi_range(0,4) if count==4 else -1 # 第一轮始终留出一路补种。
	if skip>=0 and line(skip)>=0:
		for row: int in 5: # 首轮若有空路，给空路留口，防止仅有的一道防线被航线绕开。
			if line(row)<0:
				skip = row
				break
	var lead := -1 # 沿前沿飞掠，邻道之间最多侧移一格。
	var n := 0 # 投弹顺序。
	var prefer := -1 # 首枚重弹尽量落在真实防线上。
	for i: int in 5: # 首架跟踪一处可见工事，后机只在固定航线上修正。
		var lane := i if forward else 4-i # 飞行航向。
		if lane!=skip and line(lane)>=0:
			prefer = lane
			break
	for i: int in 5: # 信号弹先落，之后的补种和铲除不会令目标重新定位。
		var lane := i if forward else 4-i # 当前经过的行。
		if lane==skip:
			continue
		var edge_col := line(lane) # 航线预判时的最前排。
		if lead<0:
			lead = line(prefer) if prefer>=0 else 5
		var goal := edge_col if edge_col>=0 else lead+1 # 无防守的空路偏向壕沟。
		if n==2 and incoming==10 and goal==lead and lane!=prefer:
			goal += 1
		if lane==prefer:
			lead = goal
		lead = clampi(lead+clampi(goal-lead,-1,1),2,10)
		var burn := n%2==1 and lane!=prefer # 起爆点与燃烧区交错。
		_queue(cell(lane,lead),Plan.IMPACT+n*.63,burn,Plan.APPROACH+1.06+n*.468,Plan.Round.AIR)
		n += 1

## [param number] 的主军真正入场后才开始本波进攻。
func _wave(number: int) -> void:
	wave = number
	operations.announce(number)
	operations.arrange(number)
	match Plan.event(number):
		Plan.Event.RAID:
			charge = now+3.96
		Plan.Event.LIGHT:
			flare = now+1.121
		Plan.Event.BARRAGE:
			last_salvo = now+7.
		Plan.Event.NONE:
			if number==1:
				charge = now+2.31
			elif number%10==1:
				quiet_until = now+5.3
				score.cue(&"wounded",Vector2(183,412),-16.2,.892)
			elif number in [3,9,18,28,39,48,58]:
				charge = now+2.88

## [param at] 是举手发令者的真实位置。已经吹响的命令不随军官死亡撤销。
func sound_charge(at: Vector2) -> void:
	if now-whistle<10.5 or now-raid<Plan.IMPACT+1.1:
		return
	whistle = now
	score.cue(&"whistle",at,-11.)
	score.cue(&"boots",at,-7.)
	for p: Man in units: # 只召回能听令的步兵，机枪架好后不再跟随。
		if not alive(p) or p.injured or p.host.is_hypno or p.job not in [Man.Job.LINE,Man.Job.RIFLE,Man.Job.PACK] or p.host.is_hard_controlled():
			continue
		if p.act in [Man.Act.RUSH,Man.Act.THROW,Man.Act.DROP] or p.host.is_cold_frozen() or (p.spent and p.act!=Man.Act.DOWN):
			continue
		# 伏倒的人再听令起身。端刺刀后丢弃射击机会，撞击也会重创自己。
		p.volleys = 3
		var duration := 5.65 if night else (6.44 if p.wave==1 else 5.29) # 第一排从集结壕一路跑出雾墙，抵达中线再耗尽体力。
		p.command(Man.Act.RUSH,duration if p.job!=Man.Job.PACK else 5.25)

## [param man] 可能已在同一物理帧随载体被回收，先验引用再读取状态。
func alive(man: Variant) -> bool:
	return is_instance_valid(man) and is_instance_valid(man.host) and not man.host.is_death and not man.host.is_queued_for_deletion()

## [param man] 结束本次动作并在 [param cooldown] 秒后才可再次瞄准。
func _release(man: Man,cooldown: float) -> void:
	man.command(Man.Act.WALK,0.)
	man.move(STEP[man.job])
	man.wait = cooldown

## [param man] 的弹道。射击命中和枪口闪光共享同一个目标与时刻。
func _shoot(man: Man) -> void:
	var mg := man.job==Man.Job.MG # 机枪横卧，射线较低。
	var at := man.host.global_position+man.muzzle() # 枪口世界坐标。
	var victim := target(man) # 在拉栓与击发之间允许临时插入坚果。
	var to := Vector2(-169,at.y) # 落空时继续飞出左侧。
	if is_instance_valid(victim):
		to = victim.global_position+Vector2(0,-28)
		_hit(victim,13 if mg else (86 if now-flare<10. and now>=flare else 62),man.host)
	man.fired()
	score.cue(&"auto" if mg else &"shot",at,-13. if mg else -9.5)
	fx.trace(at,to,mg)

## [param victim] 承受 [param value] 直接伤害。使用 [param source] 的原生攻击归属。
func _hit(victim: Plant000Base,value: int,source: Zombie000Base) -> void:
	if not victim.is_cold_frozen():
		victim.be_attacked_bullet(value,BulletRegistry.AttackMode.Norm,true,false,0,-1,null,CombatHitScope.for_plant_attack(source))

## [param man] 冲锋首次接触造成一次创口。爆破手的冲程不能撤回。
func _rush(man: Man) -> void:
	var z := man.host # 身体抵达前排才造成冲击。
	var victim := target(man) # 沿本行复查。
	var touched := is_instance_valid(victim) and (z.is_attack or z.global_position.x-victim.global_position.x<57.) # 防止冲锋隔格伤害。
	if man.armed and (touched or man.remaining<=0. or z.global_position.x< -53.):
		var col := clampi(roundi(((victim.global_position.x if touched else z.global_position.x)+47.)/86.),0,10) # 只影响本行触发点。
		var tile := cell(z.lane,col) # 真实的炸点。
		man.armed = false
		cause = 1
		z.hp_component.Hp_loss_death(false)
		cause = 0
		_land(tile,false,Plan.Round.PACK)
		return
	if touched and not man.spent:
		man.spent = true
		_hit(victim,158,z)
		fx.spark(z.global_position+Vector2(-36,-25),Color(.97,.74,.44),.42)
		# 已经冲进阵线的人留在脚下，受伤的先头兵可能当场倒下。
		z.be_attacked_bullet(117,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,CombatHitScope.for_area())
		if alive(man):
			man.command(Man.Act.DOWN,1.14)
	elif man.remaining<=0.:
		man.command(Man.Act.DOWN,.92)

## [param man] 使用 [param dt] 秒原生有效时间。硬控打断举手和电台读条，已下达的火力命令仍然有效。
func _act(man: Man,dt: float) -> void:
	var z := man.host # 逐个确认姿态和阵营。
	man.pose(dt)
	if man.planted!=0 and is_instance_valid(man.actor):
		var side := float(man.planted) # 从刚踩进泥里的脚掌取得坐标。
		var force := 1.14 if man.act==Man.Act.RUSH else .74 # 快跑会溅起较多泥水。
		if man.injured:
			force = .49
		var mark := z.global_position+man.pin(8 if side>0. else 11,Vector3(-.071,-.114,.0)) # 靴底。
		if man.injured:
			mark = z.global_position+man.pin(14 if side>0. else 17)
		fx.tracks.press(mark,side*force)
	if man.injured:
		return
	if z.is_hypno:
		if man.act==Man.Act.DROP:
			operations.release(man)
			man.position = Vector2.ZERO
			man.rotation = .0
			man.z_index = 1
			z.curr_be_attack_status = Zombie000Base.E_BeAttackStatusZombie.IsNorm
		if man.act!=Man.Act.WALK or man.withheld:
			_release(man,5.)
		return
	if z.is_hard_controlled() or z.is_cold_frozen() or not z.phase_allows_attack():
		if man.act in [Man.Act.CALL,Man.Act.AIM,Man.Act.BURST,Man.Act.THROW,Man.Act.BURN]:
			man.corrections = 0
			man.reach = .0
			_release(man,4.)
		return
	if z.global_position.x>895. and man.act not in [Man.Act.DOWN,Man.Act.THROW,Man.Act.DROP]:
		return
	man.remaining -= dt
	man.wait -= dt
	if operations.act(man,dt):
		return
	match man.act:
		Man.Act.DOWN:
			if man.remaining<=0.:
				_release(man,1.62)
		Man.Act.RUSH:
			_rush(man)
		Man.Act.WALK:
			if man.wait>0. or z.is_attack or now<quiet_until:
				return
			if man.job==Man.Job.PACK:
				man.command(Man.Act.RUSH,5.25)
				score.cue(&"boots",z.global_position,-10.)
			elif man.job==Man.Job.OFFICER and now-whistle>13. and man.volleys<1:
				man.command(Man.Act.CALL,2.)
			elif man.job==Man.Job.RADIO and now-last_salvo>10.:
				man.command(Man.Act.CALL,3.9)
				score.cue(&"radio",z.global_position,-11.)
			elif man.job in [Man.Job.RIFLE,Man.Job.MG] and man.volleys<3 and target(man)!=null:
				man.command(Man.Act.AIM,1.57 if man.job==Man.Job.MG else 1.12)
				score.cue(&"bolt",z.global_position,-8.8)
		Man.Act.AIM:
			if man.remaining<=0.:
				man.volleys += 1
				if man.job==Man.Job.MG:
					man.command(Man.Act.BURST,4.62 if Plan.event(man.wave)==Plan.Event.LIGHT and man.volleys==1 else (3.28 if field.white>.2 else 2.26))
				else:
					_shoot(man)
					_release(man,.658 if Plan.event(man.wave)==Plan.Event.LIGHT else 4.3)
		Man.Act.BURST:
			man.burst -= dt
			if man.remaining<=0. or z.is_attack:
				_release(man,6.05)
			elif man.burst<=0.:
				_shoot(man)
				man.burst += .153
		Man.Act.CALL:
			if man.remaining<=0.:
				_release(man,9.)
				if man.job==Man.Job.OFFICER:
					man.volleys += 1
					sound_charge(z.global_position)
				elif now-last_salvo>10.:
					var lane := z.lane # 电台只呼叫本行局部打击。
					var aim := clampi(roundi((z.global_position.x+48.)/86.)-3,3,8) # 无植物也只打中段。
					for col: int in range(8,2,-1): # 只锁本行最外侧可见阵地。
						if front(cell(lane,col))!=null:
							aim = col
							break
					_queue(cell(lane,aim),2.52,false)
					last_salvo = now

## [param tile] 接收 [param delay] 秒后的投弹，[param burning] 选择燃烧弹，[param marker] 是信号筒落地前置秒数，[param kind] 决定引信。
func _queue(tile: PlantCell,delay: float,burning: bool,marker: float=.39,kind: Plan.Round=Plan.Round.FIELD) -> void:
	if tile==null:
		return
	for queued: Dictionary in shells: # 不让两个预告占用同一块地。
		if queued.tile==tile:
			return
	shells.append({"tile":tile,"at":foot(tile),"left":delay,"fuse":delay-marker,"edge":not tile.living_plants(true).is_empty(),"fire":burning,"heard":false,"braced":false,"kind":kind})

## 临近 [param at] 的炮弹还有 [param left] 秒落地。附近看见信号的步兵放弃瞄准，背着炸药的仍然前冲。
func _take_cover(at: Vector2,left: float) -> void:
	for man: Man in units: # 只对本次弹着点执行一次，不让相邻预告反复刷新卧倒。
		if not alive(man) or man.injured or man.job not in [Man.Job.LINE,Man.Job.RIFLE,Man.Job.MG]:
			continue
		if man.act in [Man.Act.RUSH,Man.Act.DOWN,Man.Act.DROP,Man.Act.THROW] or man.host.is_hypno or man.host.is_attack:
			continue
		if man.host.is_hard_controlled() or man.host.is_cold_frozen() or not man.host.phase_allows_attack():
			continue
		var d := man.host.global_position.distance_squared_to(at) # 只打断落点一格多以内的动作。
		var limit := 139. if man.job==Man.Job.MG else 71.+61.*man.style # 上膛和卧倒的速度不同。
		if d<limit*limit:
			man.command(Man.Act.DOWN,left+.38)

## [param where] 附近 [param radius] 像素内的弹震会打断火力。倒地时长取 [param seconds] 的局部变体。
func _shockwave(where: Vector2,radius: float,seconds: float) -> void:
	for man: Man in units: # 不使友方魅惑单位接收敌军指令。
		if not alive(man) or man.injured or man.host.is_hypno or man.host.is_hard_controlled() or man.job==Man.Job.ARMOR or man.act==Man.Act.DROP:
			continue
		var d := man.host.global_position.distance_to(where) # 离中心更近的一圈必定伏地。
		if d<radius and (d<radius*.71 or man.style<.58 or man.job==Man.Job.MG):
			man.armed = false
			man.corrections = 0
			man.reach = .0
			man.stagger_from(where)
			var hold := seconds*(.84+man.style*.5) # 弹震不会提前结束警报引起的恐慌。
			man.command(Man.Act.DOWN,maxf(man.remaining,hold) if man.act==Man.Act.DOWN else hold)

## [param tile] 中心和紧邻四格分开结算。[param burning] 落下火油，[param kind] 区分航空重弹和局部炮雷。
func _land(tile: PlantCell,burning: bool,kind: Plan.Round) -> void:
	var point := foot(tile) # 所有表现和碰撞使用同一个落点。
	var satchel := kind in [Plan.Round.PACK,Plan.Round.GRENADE,Plan.Round.FUEL] # 轻型爆破不封格。
	var force := .436 if kind==Plan.Round.GRENADE else (.658 if satchel else (.814 if kind==Plan.Round.FIELD else 1.)) # 空袭爆点最强。
	fx.blast(point,burning,force)
	if kind==Plan.Round.GRENADE:
		score.cue(&"frag",point,-7.38,.929+.197*rng.randf())
	else:
		score.cue(&"break" if now-last_kick>1.55 and not satchel else &"shell",point,-4.6 if not satchel else -7.,1.18 if satchel else .95)
	if not satchel and now-last_kick<=1.55:
		var tone := 1.17 if burning else .841 # 燃烧弹壳的短裂声与高爆弹的沉重撞击。
		score.cue(&"punch",point,-10.7 if burning else -8.83,tone)
	if now-last_kick>1.55:
		last_kick = now
		shock = .84*force
		if not satchel:
			score.concussion()
	var scope := CombatHitScope.for_area() # 双方误伤共用同一落点身份，不挂靠玩家。
	scope.plant_impact = CombatHitScope.PlantImpact.EXPLOSION
	scope.hit_tags |= CombatHitScope.HitTag.EXPLOSION
	cause = 1
	var impact := 1680 if not burning else 460 # 单点直击能在满血坚果上留下破损。
	var fringe := 178 if not burning else 86 # 相邻格的破片能打伤后排，单枚不抹掉满血射手。
	match kind:
		Plan.Round.FIELD:
			impact = 740
			fringe = 93
		Plan.Round.PACK:
			impact = 870
			fringe = 68
		Plan.Round.GRENADE:
			impact = 312
			fringe = 46
		Plan.Round.FUEL:
			impact = 206
			fringe = 71
	for offset: Vector2i in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]: # 棋盘地址先行后列。
		var rc := tile.row_col+offset # 扩散不绕过棋盘边界。
		if rc.x<0 or rc.x>=5 or rc.y<0 or rc.y>=11:
			continue
		var struck := cell(rc.x,rc.y) # 保护、转移和防爆仍由战斗层判定。
		var raw := impact if offset==Vector2i.ZERO else fringe # 受击层共享本次爆炸的命中归属。
		var power := roundi(raw*(1.16 if night else 1.)) # 续战沿用同范围，提高破坏力。
		for p: Plant000Base in struck.living_plants(true): # 保留原生护盾和层间传递。
			if not is_instance_valid(p) or p.is_death:
				continue
			p.be_attacked_bullet(power,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,scope)
	for man: Man in units.duplicate(): # 不按派别过滤敌我伤害，限制误伤半径。
		if not alive(man):
			continue
		var radius := man.host.global_position.distance_to(point) # 直接杀伤小于弹震范围，外围负伤者仍要由玩家处理。
		if radius<(104. if kind==Plan.Round.AIR else 81.) and man.act!=Man.Act.DROP:
			man.stagger_from(point)
			var damage := (207 if radius<65. else 87) if kind==Plan.Round.AIR else (48 if kind==Plan.Round.GRENADE else 112) # 边缘弹片能致残，后续部队仍有威胁。
			man.host.be_attacked_bullet(damage,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,scope)
		if not alive(man) or man.injured or man.host.is_hypno or man.act==Man.Act.DROP or man.job not in [Man.Job.LINE,Man.Job.RIFLE]:
			continue
		var near := radius<(105. if satchel else 149.) # 近失弹只能重创已经失血的步兵，不额外扣血。
		if radius<69. or (near and man.host.hp_component.living_health_fraction()<.46):
			man.stagger_from(point)
			man.actor.cripple()
			man.injured = true
			man.command(Man.Act.WALK,0.)
			man.move(.59)
			fx.bleed(man.host.global_position,man.host.global_position+man.pin(7),1.,man.knock)
	cause = 0
	_shockwave(point,184. if not satchel else 119.,1.98)
	if satchel and kind!=Plan.Round.FUEL:
		return
	for site: Dictionary in sites: # 既有坑洞只承受当次爆炸，不重置封闭时间。
		if site.tile==tile:
			return
	var blocked := not burning and sites.size()<5 # 左三列始终能重建。
	if blocked:
		tile.set_planting_block(HOLE,true)
	sites.append({"tile":tile,"at":point,"fire":burning,"blocked":blocked,"left":(3.8 if kind==Plan.Round.FUEL else 7.6) if burning else 5.25,"tick":.39})

## [param area] 的地火会波及经过的士兵和原地植物。
func _scorch(area: Dictionary) -> void:
	var scope := CombatHitScope.for_cause(CombatHitScope.DeathCause.FIRE) # 蓝冰、死亡造型和属性抗性由原生识别。
	scope.hit_tags |= CombatHitScope.HitTag.BURN
	cause = 2
	for p: Plant000Base in area.tile.living_plants(true): # 在火区内补种仍会承受余火。
		if is_instance_valid(p) and not p.is_death:
			p.be_attacked_bullet(42 if night else 36,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,scope)
	for man: Man in units.duplicate(): # 不写入经验或额外补兵回路。
		if alive(man) and man.job!=Man.Job.FLAME and man.act!=Man.Act.DROP and man.host.global_position.distance_to(area.at)<60.:
			man.host.be_attacked_bullet(14,BulletRegistry.AttackMode.Norm,false,false,0,-1,null,scope)
	cause = 0

## 在 [param plant] 真正吹风时接住原生动作。新风从当前雾墙接续，吹风者退场不撤销已吹出的风。
func _blow(plant: Plant028Blover) -> void:
	wind_start = _retreat()
	blown_at = now
	wind_origin = (battle.get_viewport().get_canvas_transform()*plant.global_position-Vector2(0,36))/600.

## 返回雾墙被推离的比例。风停时从右边逐渐涌回，连续吹风不会让雾先闪回场内。
func _retreat() -> float:
	var age := now-blown_at # 使用战斗时间，暂停不消耗驱雾时长。
	return lerpf(wind_start,1.,smoothstep(.0,WIND_SWEEP,age))*(1.-smoothstep(.0,FOG_RETURN,age-WIND_SWEEP-WIND_HOLD))

## 强风持续时，新落地的毒烟罐也会被吹散。
func blowing() -> bool:
	return now-blown_at<WIND_SWEEP+WIND_HOLD

## 移栽与灯罩待机动作都改变实际投光点。失去活动能力时暂停投光，死亡后注销。
func _lanterns() -> void:
	lamps.clear()
	if lanterns.is_empty():
		return
	var matrix := battle.get_viewport().get_canvas_transform() # 与泥地和烟雾使用同一投影。
	for id: int in lanterns.keys(): # 只更新曾种下的灯，不扫描空格。
		var entry := lanterns[id] # 灯的点亮时刻随本株保留。
		if not is_instance_valid(entry.plant) or entry.plant.is_death or entry.plant.is_queued_for_deletion():
			lanterns.erase(id)
			continue
		var plant: Plant026Plantern = entry.plant # 只接受实际在场的活株。
		if not plant.is_inside_tree() or plant.is_activity_blocked() or not plant.lantern_face.is_visible_in_tree():
			continue
		var center := matrix*plant.lantern_face.to_global(Vector2(35.,48.)) # 与教堂的玻璃中心标定一致。
		var pitch := matrix.basis_xform(plant.plant_cell.get_global_rect().size) # 按实际格距覆盖约两格半。
		var radius := 1.25*(pitch.x+pitch.y) # 屏幕像素，外缘另有一层薄雾。
		lamps.append(Vector4(center.x,center.y,radius,smoothstep(.0,.43,now-entry.since)))

## [param step] 为当前有效时间增量。由关卡统一推进，选卡、暂停、续战结算均不消耗弹坑与预警。
func advance(step: float) -> void:
	now += step
	var age := now-blown_at # 初风掀起雨线，随后气流减弱，视野仍然保持。
	wind = smoothstep(.0,.13,age)*(1.-smoothstep(.49,1.22,age))
	gas = maxf(0.,gas-step)
	shock = maxf(0.,shock-step*2.25)
	_lanterns()
	operations.advance(step)
	if charge>0. and now>=charge:
		charge = -1.
		sound_charge(Vector2(853,251))
	for i: int in range(units.size()-1,-1,-1): # 迭代期间死亡只标记，下一轮统一回收。
		var man: Man = units[i] # 退场引用可能已由原生清除。
		if not alive(man):
			units.remove_at(i)
			continue
		_act(man,step)
	for i: int in range(shells.size()-1,-1,-1): # 先下降、再落地。
		var shell := shells[i] # 每颗弹只播一次下坠声。
		shell.left -= step
		if shell.left<1.22 and not shell.heard:
			shell.heard = true
			var pitch := .983+.114*fposmod(shell.at.y*.816,1.) # 相邻两道尖啸错开音高，交叠时仍能分清落点。
			score.cue(&"scatter" if shell.fire else &"fall",shell.at,-12.24 if shell.fire else -10.6,pitch)
		if shell.left<.438 and not shell.braced:
			shell.braced = true
			if shell.left>.0:
				_take_cover(shell.at,shell.left)
		if shell.left<=0.:
			shells.remove_at(i)
			_land(shell.tile,shell.fire,shell.kind)
	for i: int in range(sites.size()-1,-1,-1): # 强制到时恢复。
		var area := sites[i] # 不影响这一格上的其他种植限制。
		area.left -= step
		area.tick -= step
		if area.fire and area.tick<=0.:
			_scorch(area)
			area.tick += .56
		if area.left<=0.:
			if area.blocked:
				area.tile.set_planting_block(HOLE,false)
			sites.remove_at(i)


## 以同一批光源照开雾墙和烟罐。视野变化不修改植物索敌。
func visibility() -> void:
	var air := field.air # 场景局部合成材质。
	var edge := 1.01+.096*sin(now*.73)+.065*sin(now*.29)-.22*minf(1.,gas) # 前沿平移。
	var assault_age := now-operations.start # 甩雷时空中引信短暂挑亮壕沟，随后重新被烟吞没。
	var visibility_pulse := Vector4(.0,-90.,-90.,-90.) # 突击队迎面火光、照明压制、校射短脉冲和飘带。
	if Plan.event(operations.announced)==Plan.Event.CHARGE:
		edge += .556*smoothstep(.23,.94,assault_age)*(1.-smoothstep(1.51,2.71,assault_age))
		visibility_pulse.x = smoothstep(2.78,4.857,assault_age)*(1.-smoothstep(8.141,12.94,assault_age))
	elif Plan.event(operations.announced)==Plan.Event.BARRAGE:
		visibility_pulse.z = assault_age
		edge += .561*smoothstep(.0,.641,assault_age)*(1.-smoothstep(3.78,5.84,assault_age))
	elif Plan.event(operations.announced)==Plan.Event.LIGHT:
		visibility_pulse.y = assault_age
	elif Plan.event(operations.announced)==Plan.Event.DROP:
		visibility_pulse.w = assault_age
		edge += .274*smoothstep(.0,.961,assault_age)*(1.-smoothstep(4.7,6.59,assault_age))
	air.set_shader_parameter(&"incursion",visibility_pulse)
	var order_age := now-whistle # 队列冲出时卷动最外层的雾，先露出前排，后面的编制仍不可见。
	edge += .261*smoothstep(1.7,3.91,order_age)*(1.-smoothstep(5.51,7.85,order_age))
	var retreat := _retreat() # 雾向右退出，直到画面边缘才淡去余烟。
	var cover := (1.-field.white)*smoothstep(.0,1.38,now)*(1.-smoothstep(.78,1.,retreat)) # 片头后缓慢合雾。
	air.set_shader_parameter(&"veil",cover)
	air.set_shader_parameter(&"front",edge+retreat*1.39)
	air.set_shader_parameter(&"breeze",Vector4(wind_origin.x,wind_origin.y,wind,now-blown_at))
	air.set_shader_parameter(&"toxic",minf(gas,1.)*.62)
	for material: ShaderMaterial in [air,fx.kit.turbulence,field.clay]: # 烟雾网格、全屏雾幕和积水共用真实灯心。
		material.set_shader_parameter(&"lamp_count",lamps.size())
		if not lamps.is_empty():
			material.set_shader_parameter(&"lanterns",lamps)

## 交接噩梦时回收未投航弹和己方封格，保留地面战损。
func cease() -> void:
	for area: Dictionary in sites: # 只解除本场单独来源。
		if is_instance_valid(area.tile) and area.blocked:
			area.tile.set_planting_block(HOLE,false)
	serial.clear()
	operations.clear()
	incoming = 0
	quiet_until = 0.
	last_salvo = -20.
	last_kick = -8.
	shock = 0.
	blown_at = -90.
	wind_start = 0.
	wind = 0.
	score.alarm_age = -1.
	score.signal_left = .0
	sites.clear()
	shells.clear()
	charge = -1.
	raid = -90.
	flare = -80.
	gas = 0.
	whistle = -10.
	wave = 0
