## 高空杂技。横越每一行都先看得见偷取标识，抓到的那一株用原生被盗快照一路跟在手里。
extends "res://scripts/character/zombie_boss/carnival/turn.gd"

## 戴着镜头盖起飞的那台摄影机。整招仅一次扑观众席。
var insert := preload("res://scripts/character/zombie_boss/carnival/flyby.gd").new()
## 两侧吊索握把的中心。
var bar := Vector2.ZERO
## 横杠的倾斜角。
var tilt := 0.0
## 当前索长的透视比例。
var zoom := 0.0
## 头顶灯架的悬挂点。
var seat := Vector2.ZERO
## 首领平时所在的右侧，换行后仍回这一列。
var home := 0.0
## 腾空前的画面层级。
var depth := 0
## 当趟标记。接下来的攻击只看这格，允许玩家提前撤走。
var target := Vector2i(-1,-1)
## 场地上收招的十字中心和全部落点。
var landing := Vector2i(-1,-1)
## 命中格，以数组去重。
var cross: Array[Vector2i] = []
## 实际战斗中偷走的那株的定格。
var sample_plant: Node2D
## 原快照含自身固有比例，随手上扑镜一起做透视。
var size := Vector2.ONE
## 一次被伞反弹的退场反应。
var refused := false
## 当前荡过的趟号。
var lap := -1
## 单趟拍数。
var period := 4.0
## 从第一个离地动作到落地碰撞的拍数。
var drop := 0.0
## 交叉击地前一瞬绕回的起点。
var leap := Vector2.ZERO
## 行切换开始前的站立深度。
var aisle := 0.0
## 开场时提前悬下的横杆。
const LIFT := 1.85
## 每趟到达最低点的相位。
const DIP := 0.5

## 秋千上台前先把摄影机安好，只在高空期间提亮前景。
func _open() -> void:
	home = host.boss_home_x
	depth = rig.z_index
	rig.z_index = 268
	period = 3.24 if red else 4.0
	drop = LIFT+period*(4 if red else 3)+1.86
	length = drop+(3.73 if red else 4.81)
	handheld = true
	stage.feeds.wide = true
	caller.add_child(insert)
	stage.mic.say(&"B14",5,true,[1.21,1.74])
	stage.band.fx(&"guywire",-7.8,0.89)
	_begin_lap(0)

## 选在不同的一行，最后才回头照顾只种过一行的玩家。落点标定后不会临时追着植物跑。
## [param index] 为即将表演的一趟。起拍时就把旧植物送向观众席。
func _begin_lap(index: int) -> void:
	insert.hide()
	lap = index
	refused = false
	_release()
	var best := -1 # 异行有植物优先。空场仍然荡跃和落地。
	for address: Vector2i in field.scatter(game.board.extent.x*game.board.extent.y): # 尽量不在原格反复扑空。
		var score := int(address.x!=host.lane) # 不在同一行表演。
		var plant := game.board.cell_at(address).get_bungi_target() # 忽略隐藏在地下的植物。
		if Floor.valid(plant) and not plant.is_being_relocated and plant.phase_allows_hit():
			score += 2
		if score>best:
			best = score
			target = address
		if best==3:
			break
	aisle = host.global_position.y
	if target.x!=host.lane:
		host.boss_target_lane = target.x
	stage.band.fx(&"latch",-11.6,1.03+0.14*index)

## 以 [param u] 完成换行，在原生命中组件里同步归属与前后的景深。
func _change(u: float) -> void:
	if host.boss_target_lane<0:
		return
	var line: float = manager.all_zombie_rows[host.boss_target_lane].zombie_create_position.global_position.y # 行的绝对深度。
	var left := absf(line-host.global_position.y) # 目标行剩余路程。
	var remaining := absf(line-aisle)*(1.0-u) # 本拍应剩路程。
	host.global_position.x = home
	host.advance_boss_lane_change(manager,maxf(0.0,left-remaining)+float(u>=1.0))

## 落手时再问地块的原生保护伞。成功弹开也算她当众出糗一次。
func _take() -> void:
	var cell := game.board.cell_at(target) # 传送和铲除都允许解围。
	if cell==null:
		return
	var guard := Plant038UmbrellaLeaf.covering(cell) # 与蹦极相同的覆盖和冷却判定。
	if guard!=null:
		guard.trigger_guard()
		stage.band.fx(&"elastic",-5.6,1.36)
		caller.heckle()
		refused = true
		return
	var plant := cell.get_bungi_target() # 同格多层使用原生偷取顺序。
	if not Floor.valid(plant) or not plant.phase_allows_hit() or plant.is_being_relocated:
		stage.band.fx(&"swish",-11.0,1.18)
		return
	field.stage_hit = true
	sample_plant = cell.be_bungi()
	field.stage_hit = false
	if is_instance_valid(sample_plant):
		sample_plant.reparent(caller)
		size = sample_plant.scale
		if lap==(3 if red else 2):
			stage.mic.say(&"AC02",5,false,[0.39])
		stage.band.fx(&"pickup",-8.1,1.19+0.12*lap)
		stage.feeds.pop = 0.71

## 快照从来不持有活植物。只清理本趟的战利品。
func _release() -> void:
	if is_instance_valid(sample_plant):
		sample_plant.hide()
		sample_plant.queue_free()
		sample_plant = null

## 单次采样中允许跨拍，先结算上一趟，再给下一趟选择位置。
func sample() -> void:
	if cue(0.0):
		_open()
	if beat<LIFT:
		_wind()
		return
	var end := drop-1.86 # 松手前最后一个节拍。
	while lap<(3 if red else 2) and beat>=LIFT+(lap+1)*period:
		_change(1.0)
		_begin_lap(lap+1)
	if beat<end:
		var start := LIFT+lap*period # 第一次预告早于起跳，之后每次落点保留半趟预警。
		var u := (beat-start)/period # 0 为高点，二分之一为抢夺。
		_change(smoothstep(0.0,0.34,u))
		if cue(start+0.036):
			stage.band.fx(&"capstan",-10.1,0.88+0.11*lap)
		if cue(start+period*DIP):
			_take()
		_arc(u)
	else:
		if cue(end):
			_change(1.0)
			_ready_to_drop()
		_ground()

## 出发前两拍。一根金杠冲下来，双手接住，在第一拍末端先蹲低一点。
func _wind() -> void:
	var p := progress(0.0,LIFT) # 横杠沿视轴滑下。
	var coil := sin(PI*progress(0.62,1.39)) # 蹬地蓄力。
	var spring := progress(1.37,LIFT) # 由蹲到甩腿。
	rig.put(&"loft2" if spring<0.56 else &"loft3",Vector2(0,-153*spring*spring),rig.HEIGHT,
		0.0,Vector2(1+0.11*coil,1-0.12*coil),1.0-0.72*spring)
	_grip(0.0,true)
	bar.y -= (1.0-smoothstep(0.0,0.42,p))*552.0
	if cue(1.29):
		stage.band.fx(&"twirl",-7.9,1.16)

## [param t] 是离心侧摆。双手 [param both] 都挂在杠上时，横杠的角度由两手共同决定。
func _grip(t: float, both := false) -> void:
	bar = rig.star.to_global(rig.star.palm)
	tilt = -t*0.29
	zoom = rig.star.stature/rig.HEIGHT
	if both:
		var second := rig.star.to_global(rig.star.glove) # 双手的实际间距。
		tilt = (second-bar).angle()
		bar = bar.lerp(second,0.5)
	seat = Vector2(881.0+193.0*t,-145)

## [param u] 从一侧高点走到另一侧。演员向灯口飞，掌心在最低点和预警格精确相合。投影位置与命中行同步更新。
func _arc(u: float) -> void:
	var target_point := point(target) # 明确偷的是哪棵。
	var dive := sin(PI*u) # 吊绳最下端速度最快。
	var touchdown := smoothstep(0.31,DIP,u)-smoothstep(0.55,0.67,u) # 抓取期间校准手的位置。
	var down := -cos(PI*u) # 水平位移相位。
	var pass_by := (1.0+down)*0.5 # 往返时从另一侧接上。
	if lap%2==1:
		pass_by = 1.0-pass_by
	var edge := lerpf(home,473.0,pass_by) # 两边横杆高点。
	var x := lerpf(edge,target_point.x-48,dive*dive) # 抓取时横穿到目标旁。
	var y := lerpf(330.0,host.global_position.y-18.0,dive*dive) # 由棚顶荡到前后排深度。
	var key: StringName = &"loft3" # 两手吊住。
	if u>=0.81:
		key = &"swallow4"
	elif u>=0.595:
		key = &"swallow3"
	elif u>=0.39:
		key = &"swallow2"
	elif u>=0.23:
		key = &"swallow1"
	elif u>=0.11:
		key = &"loft4"
	host.global_position.x = lerpf(home,x,smoothstep(0,0.365,u)-smoothstep(0.69,1.0,u))
	var force := smoothstep(0.5,0.75,u)-smoothstep(0.76,1.0,u) # 朝向观众冲出的惯性。
	var h := 188+54*dive+force*(172 if lap==1 else 41) # 只有中间那一趟冲出屏幕。
	var angle := -0.21*cos(PI*u)*(1.0 if lap%2==0 else -1.0) # 交替从两侧切入。
	var away := 71.0*sin(PI*clampf((u-DIP)*2.0,0,1)) if refused else 0.0 # 保护伞弹开她的手。
	rig.travel(key,Vector2(x,y-away),h,angle)
	rig.star.global_position += (target_point-rig.star.to_global(rig.star.glove))*touchdown
	stage.follow = Vector2(x,y)
	_grip(down if lap%2==0 else -down,key==&"loft3")
	var take := (u-0.624)/0.315 # 揭到镜头前的一次回身。
	var close := Vector2.INF # 未扑镜时沿用手中快照。
	if lap==1:
		close = insert.grab(take)
		if cue(LIFT+period*1.674):
			stage.band.fx(&"snap_zoom",-6.3,0.87)
			stage.feeds.pop = 1.0
		if cue(LIFT+period*1.739):
			stage.band.fx(&"tapglass",-6.2,0.82)
			punch(Vector2(1021,286),0.7)
	if is_instance_valid(sample_plant):
		var palm := rig.star.to_global(rig.star.glove) # 战利品出现在她托起的手上。
		var shrink := 1.0-smoothstep(0.898,1.0,u) # 画面切出前朝包厢抛走。
		sample_plant.global_position = palm+Vector2(0,19-170*(1-shrink))
		sample_plant.scale = size*(h/rig.HEIGHT)*shrink
		sample_plant.rotation = (u-DIP)*1.12
		if close.is_finite():
			sample_plant.global_position = close+Vector2(0,104)
			sample_plant.scale = size*3.41
			sample_plant.rotation = 0.31-0.71*take

## 摆过最后一轮才选落脚点。十字尽量留在右边半场，实体会落在十字的中央。
func _ready_to_drop() -> void:
	insert.hide()
	_release()
	leap = rig.star.global_position
	host.global_position.x = home
	seat = Vector2.ZERO
	zoom = 0.0
	var rows := game.board.extent.x # 当前舞台排数。
	var columns := game.board.extent.y # 正式列数。
	for option: Vector2i in field.scatter(rows*columns): # 先保证中心与两臂都有足够的余地。
		if option.x>0 and option.x<rows-1 and option.y>=floori(columns*0.38) and option.y<columns-1:
			landing = option
			break
	if landing.x<0:
		landing = target
	cross.append(landing)
	for side: Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]: # 在真实边界截断。
		for reach: int in (2 if red else 1): # 红场十字延长。
			var tile := landing+side*(1+reach) # 每一格单独申请，缺格不补。
			if game.board.cell_at(tile)!=null:
				cross.append(tile)
	aisle = host.global_position.y
	if landing.x!=host.lane:
		host.boss_target_lane = landing.x
	stage.band.fx(&"openwire",-7.1,1.07)
	stage.mic.say(&"AC10",5)

## 飞离秋千、击地、失衡、回到待机线。失衡时保持原生可攻击。
func _ground() -> void:
	var mark := game.board.cell_at(landing).get_spawn_global_position() # 舞台落脚线、十字、索敌位置共用。
	var u := progress(drop-1.86,drop) # 离手后只用一次抛物线。
	_change(smoothstep(0,0.71,u))
	var stumble := beat-drop # 踩下后几拍内不允许再切新技。
	var return_home := progress(length-0.85,length) # 退回右侧的一次小跳。
	host.global_position.x = lerpf(lerpf(home,mark.x,u),home,return_home)
	stage.follow = Vector2(mark.x,mark.y)
	if stumble<0.0:
		var feet := leap.lerp(mark,u)-Vector2(0,163*sin(PI*u)) # 前沿冲过警告格。
		rig.travel(&"somersault1",feet,218.0+66.0*sin(PI*u),0.23*(1-u))
		return
	if cue(drop):
		strike(cross,24000 if red else 16000,CombatHitScope.PlantImpact.CRUSH)
		punch(mark,1.0)
		stage.band.fx(&"boot",-5.9,0.72)
		stage.band.fx(&"trapfloor",-8.7,0.77)
	if cue(drop+0.93):
		stage.band.fx(&"squeak",-9.2,0.82)
		stage.mic.say(&"AC09",8)
		stage.desk.cast.chorus(&"laugh",true)
	var key: StringName = &"somersault2" # 单手撑地。
	if stumble>=0.78:
		key = &"somersault3" if stumble<1.56 or stumble>2.61 and stumble<2.99 else &"somersault4"
	var hop := sin(PI*return_home) # 脚尖滑开再跳走。
	var sway := sin(5.74*stumble)*smoothstep(0.62,1.24,stumble)*(1.0-return_home) # 失衡倾斜。
	rig.put(key if return_home==0.0 else &"somersault1",Vector2(0,-56*hop),rig.HEIGHT,
		0.162*sway,Vector2.ONE,1.0-hop*0.91)
	if return_home>0.0:
		stage.follow = host.global_position

## 切相或被起哄抢走拍点时，收回悬空的横杆、战利品和镜头，不在观众席重放旧判定。
func wrap() -> void:
	_release()
	if is_instance_valid(insert):
		insert.hide()
		insert.queue_free()
	if is_instance_valid(rig):
		rig.z_index = depth
	if is_instance_valid(host) and host.is_inside_tree() and is_instance_valid(manager):
		host.global_position.x = home
		host.boss_target_lane = host.lane
		host.advance_boss_lane_change(manager,2400)

## 只有横杆与手部跟进转播 [param relay]。画布 [param canvas] 上的落地点不会被摄影机复制。
func paint(canvas: Node2D, relay: bool) -> void:
	if zoom>0:
		var length_axis := Vector2(65*zoom,0).rotated(tilt) # 杠的左右端相对抓握中心。
		for side: int in [-1,1]: # 悬索从同一对顶灯升降机垂下。
			var latch := bar+length_axis*side # 下锚点。
			var top := seat+Vector2(side*94,0) # 上锚点。
			canvas.draw_line(latch,top,Art.INK,6.1*zoom,true)
			canvas.draw_line(latch,top,Color("b7645c"),2.77*zoom,true)
			canvas.draw_line(latch,latch.lerp(top,0.046),Art.GOLD,6.0*zoom,true)
			canvas.draw_circle(latch,7.0*zoom,Art.INK)
			canvas.draw_circle(latch,5.0*zoom,Art.GOLD)
		for section: int in 3: # 掌心两旁露出横杠，不让金属穿过手指。
			if section==2 and rig.star.pose not in [&"loft2",&"loft3"]:
				continue
			var limits: Vector2 = [Vector2(-1,-0.136),Vector2(0.136,1),Vector2(-0.19,0.19)][section] # 留出指节。
			if rig.star.pose in [&"loft2",&"loft3"]:
				limits = [Vector2(-1,-0.53),Vector2(0.53,1),Vector2(-0.23,0.23)][section]
			canvas.draw_line(bar+length_axis*limits.x,bar+length_axis*limits.y,Art.INK,9.8*zoom,true)
			canvas.draw_line(bar+length_axis*limits.x,bar+length_axis*limits.y,Art.GOLD,5.1*zoom,true)
	if relay or lap<0:
		return
	if landing.x<0:
		var remain := LIFT+period*(lap+DIP)-beat # 给伞和铲子留实际的反应窗口。
		if remain>0.0:
			var p := point(target) # 一只剧场手套钩住的那格。
			var radius := 31+6*sin(beat*PI) # 伸缩的上提环。
			canvas.draw_arc(p,radius,0,TAU,32,Art.INK,7.1,true)
			canvas.draw_arc(p,radius,0,TAU,32,Color("ff6b94"),4.1,true)
			for h: int in [0,1]: # 盗取标记始终向上，区别于伤害红框。
				var tip := p+Vector2(0,-25-12*h-11*fposmod(beat,1.0)) # 双箭头分层。
				var line := PackedVector2Array([tip+Vector2(-11,9),tip,tip+Vector2(11,9)]) # 提起方向。
				canvas.draw_polyline(line,Art.INK,7,true)
				canvas.draw_polyline(line,Art.IVORY,3.8,true)
		return
	var wind := progress(drop-1.86,drop) # 十字只在落地前亮起。
	if beat<drop:
		for tile: Vector2i in cross: # 格框完全覆盖真实伤害区。
			border(canvas,tile,Vector2i.ONE,Color("ff6152"),wind)
	elif beat<drop+0.91:
		var age := progress(drop,drop+0.91) # 沿十字激起一排烟尘。
		for tile: Vector2i in cross: # 每格只过一层，留下失衡表情。
			var p := point(tile) # 冲击起点。
			Art.gleam(canvas,p,61.0*(1-age),Color("ffc17b"))
			Art.oval(canvas,p+Vector2(0,13),Vector2(31+18*age,11+8*age),Color(1.0,0.84,0.63,0.64*(1-age)))
