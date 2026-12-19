## 烟火在三维相机下投影，地上残留处于植物下方，枪焰和预警穿过雾幕。
extends Node2D

## 车体和射手的运行时节点。
const Carrier := preload("res://scripts/adventure/haze/carrier.gd")
## 风推过雨线和余烬的累计横移，风停后不向后跳回。
var drift := 0.
## 由真实地块上的辣椒火焰决定持续时间。每格只保留最后一次主火。
var lane_fires := {}
## 此战使用的投掷物与车辆挂点。
var kit := preload("res://scripts/adventure/haze/equipment.gd").new()

## 关卡局部类型引用。
const Orders := preload("res://scripts/adventure/haze/orders.gd")
## 关卡局部类型引用。
const Field := preload("res://scripts/adventure/haze/field.gd")
## 高射炮、弹道和击中路径。
var flak := preload("res://scripts/adventure/haze/flak.gd").new()
## 步兵部件用于被炸起的残余。
const Man := preload("res://scripts/adventure/haze/infantry.gd")
## 前后景共用的飞土、木片和滚动烟体。
var salvo := preload("res://scripts/adventure/haze/barrage.gd").new()
## 地面与镜头共用真实三维机位。
var field: Field
## 地块命令与实际剩余秒数。
var war: Orders
## 投射在三维土壤上方的阴影和战损。
var ground := Node2D.new()
## 足迹和水波交回地形材质，让二者受真实水线裁切。
var tracks := preload("res://scripts/adventure/haze/tracks.gd").new()
## 信号落在水中时，让雾、地表和照明使用同一组坐标。
var beacons := PackedVector4Array()
## 预告、余烬与新坑的热度。正数为倒计时，负数为恢复前剩余时间。
var heat := PackedVector4Array()
## 独立加法辉光层。
var lights := Node2D.new()
## 径向散射光。
var halo := GradientTexture2D.new()
## 真实死亡残骸，数量有界，停住后不刷新。
var dead: Array[Man] = []
## 以战场像素为基准的近爆。
var hits: Array[Dictionary] = []
## 由同一枪械骨骼触发的弹壳、枪焰、硝烟与末端碎片。
var arms := preload("res://scripts/adventure/haze/firearms.gd").new()
## 弹着时的短暂飞溅，不参与昼夜和通关判定。
var spray: Array[Dictionary] = []
## 植株接触阴影，以地块为单位降频采样。
var roots := PackedVector2Array()
## 每行一个占位掩码。只对有植株的地格计算根部湿泥、逆光和局部遮蔽。
var leaves := PackedInt32Array([0,0,0,0,0])
## 足迹检查时刻。
var root_scan := .0
## 镜头时刻，负值表示常规战斗。
var cue := -1.
## 过场时的冲击包络。
var shock := .0
## 泥点上次溅上镜头的时刻，用于合并连发落土。
var splash_at := -8.
## 真实战场变换。
var camera := Transform2D.IDENTITY
## 战场时间。
var time := 0.
## 画面边缘的光源坐标。
var glows: Array[Dictionary] = []
## 记录当前过场最多五十个炮击，避免离线贴片替换。
var sequence: Array[Vector4] = []
## 局部火焰运动随机序列。
var seed_fx := RandomNumberGenerator.new()

## 在 [param stage] 的视口和真实卡槽之间布置成像层。
func setup(stage: Node) -> void:
	field = stage.field
	war = stage.war
	add_child(salvo)
	salvo.setup(field,stage.air)
	flak.setup(field)
	arms.setup(self)
	kit.setup(self)
	# 原生爆炸特效入树时还在切换坐标，延后一拍取已经归位的世界爆心。
	war.battle.bombs.child_entered_tree.connect(_plant_blast,CONNECT_DEFERRED)
	for row: int in 5: # 辣椒把火放在原生地块下方，沿用该处的起火时刻。
		for cell: PlantCell in war.battle.board.row_cells(row): # 仅本局固定棋盘注册。
			cell.child_entered_tree.connect(_lane_burn)
	for node: Node2D in [self,ground]: # 图集在远景中小于原图百分之十，需多级线性过滤。
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(tracks)
	tracks.setup(war,field.clay)
	stage.add_child(ground)
	ground.draw.connect(_floor)
	add_child(lights)
	lights.draw.connect(_radiance)
	var additive := CanvasItemMaterial.new() # 灯芯与烟幕各自混合。
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	lights.material = additive
	halo.width = 192
	halo.height = 192
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(.5,.5)
	halo.fill_to = Vector2(1.,.5)
	var curve := Gradient.new() # 由火核快速落至宽散射尾部。
	curve.offsets = PackedFloat32Array([0.,.07,.19,.41,.72,1.])
	curve.colors = PackedColorArray([Color.WHITE,Color(1,1,1,.78),Color(1,1,1,.43),Color(1,1,1,.145),Color(1,1,1,.028),Color.TRANSPARENT])
	halo.gradient = curve
	seed_fx.seed = 1918
	for i: int in 37: # 三层空爆，逐排落向镜头。
		var layer := floorf(i/11.) # 方位错开。
		var pos := Vector3(seed_fx.randf_range(-34.,34.)/(1.+layer*.32),.3,-47.+layer*12.1+seed_fx.randf_range(-2.,2.)) # 壕沟和城区。
		sequence.append(Vector4(pos.x,pos.y,pos.z,4.25+i*.243+seed_fx.randf_range(-.11,.1)))

## [param item] 只有在引爆后才交给独立特效层。保留原生转职、伤害和回收，文字让位给附近的枪线和乘员。
func _plant_blast(item: Node) -> void:
	if not is_instance_valid(item) or item.is_queued_for_deletion() or not is_inside_tree():
		return
	if item is BombEffectPotatoMine:
		var mine := item as BombEffectPotatoMine # 让原本抛散的薯块与泥柱同时落下。
		mine.spudow.hide()
		mine.mashed.self_modulate = Color(.63,.49,.32,.46)
		mine.flash.self_modulate = Color(1.,.702,.364,.41)
		mine.gpu_particles_2d.self_modulate = Color(.55,.433,.318)
		blast(mine.global_position,false,.419)
	elif item is BombEffectCherryBomb:
		var fruit := item as BombEffectCherryBomb # 只处理正式主爆，分裂小弹保留原来的形状和表现预算。
		fruit.explosive_font.self_modulate.a = .0
		if fruit.cherry_presentation and not fruit.small_burst:
			fruit.self_modulate.a = .431
			blast(fruit.global_position,true,.62)

## [param item] 为地块接纳的新对象。转职持续火仍由其自己的表现与伤害时钟管理。
func _lane_burn(item: Node) -> void:
	if item is JalapenoFireVisual and not item.is_ground:
		item.modulate = Color(1.,.617,.38,.236)
		lane_fires[item.get_parent()] = {"node":item,"start":time+item.wave_delay}

## 让辣椒原有的逐格引爆顺序点亮积水。同一行火焰从根部展开，随风折断。
func _fire_line() -> void:
	for cell: PlantCell in lane_fires.keys(): # 烟焰跟随当前地格，节点退出即结束。
		var entry: Dictionary = lane_fires[cell] # 主火由原生地块按自身时限回收。
		if not is_instance_valid(entry.node) or entry.node.is_queued_for_deletion():
			lane_fires.erase(cell)
			continue
		var age: float = time-entry.start # 远处几格稍迟点燃。
		if age<=.0:
			continue
		var seed := fposmod(cell.row_col.y*.677+cell.row_col.x*.461,1.) # 区分同一行连续的焰舌。
		var amount := smoothstep(.0,.106,age)*(1.-smoothstep(.66+seed*.268,1.58,age)) # 退火时不齐灭。
		var at: Vector2 = camera*war.foot(cell)-Vector2(0,21) # 沿用地表火的脚点。
		var p := field.ground(at) # 近远具有相同的屏幕格宽。
		var unit := salvo.scale_at(p,1.) # 实际烟团绘制单位。
		var height := 74.+amount*(64.+26.*sin(time*11.1+seed*16.)) # 点火后先窜高再落下。
		salvo.fumes(p,134.*unit,unit*height,seed,3.,amount)
		salvo.fumes(p+Vector3(unit*31.,.03,.0),93.*unit,unit*height*.74,seed+.49,3.,amount*.916)
		if cell.row_col.y%3==1:
			field.light(p+Vector3.UP*.59,amount*1.353)
		_glow(at-Vector2(.0,22.),165.,Color(1.,.217,.048,.29*amount))

## 记录 [param pt] 的空气散射，[param diameter] 为直径，[param color] 为强度与色相。
func _glow(pt: Vector2, diameter: float, color: Color) -> void:
	glows.append({"at":pt,"d":diameter,"tint":color})

## [param at] 是世界脚点， [param explosion] 决定分离，[param burn] 保留焦黑，身体来自 [param man]。
func body(man: Man,at: Vector2,explosion: bool,burn: bool) -> void:
	var copy := Man.new() # 遗体不保留角色节点或存档引用。
	if man.job==Man.Job.ARMOR:
		war.battle.add_child(copy)
		copy.z_index = 50
	else:
		ground.add_child(copy)
	copy.global_position = at+man.position
	var hit := at+man.pin(1,Vector3(-.017,.281,.0)) # 在骨架交给残骸前保存真实受击点。
	copy.remains(man,explosion,burn)
	dead.append(copy)
	if man.job!=Man.Job.ARMOR:
		bleed(at,hit,1.29 if explosion else (.5 if burn else .87),man.knock if explosion else .81)
	if man.act==Man.Act.RUSH:
		tracks.stain(at+Vector2(-32,2),.689)
	while dead.size()>24:
		dead.pop_front().queue_free()

## 身体在 [param at] 触地，[param speed] 越快水纹越大。[param blast] 使湿土落点另有碎响。
func touch(at: Vector2,speed: float,blast: bool) -> void:
	tracks.press(at,clampf(speed*.253,.68,1.49))
	if blast:
		tracks.stain(at,.74)
		field.kick(camera*at,clampf(speed*.044,.054,.359))
	if speed>1.9:
		war.score.cue(&"thump",at,-14.6 if not blast else -9.6,.91+.19*sin(at.x))

## 以 [param at] 为脚点，从 [param hit] 抛出 [param power] 强度的血珠，横向偏移由 [param bias] 决定。
func bleed(at: Vector2,hit: Vector2,power: float,bias: float) -> void:
	tracks.stain(at,power)
	spray.append({"foot":at,"hit":hit,"birth":time,"power":power,"bias":bias})
	if spray.size()>14:
		spray.pop_front()

## [param at] 爆炸，附带 [param fire] 火势并按 [param strength] 的强度扰动尸骸。
func blast(at: Vector2, fire: bool, strength: float) -> void:
	hits.append({"point":at,"birth":time,"fire":fire,"power":strength})
	tracks.press(at-Vector2(0,22),1.65+strength)
	var spot := field.ground(camera*at-Vector2(0,22)) # 先记下受热的泥土，再掀开地表。
	salvo.imprint(spot,salvo.scale_at(spot,151.*strength),fire,time)
	if not fire:
		field.crater(camera*at-Vector2(0,22),strength)
	for body_piece: Man in dead: # 新一次冲击重新唤醒已沉底的分件。
		if body_piece.position.distance_to(at)<119. and body_piece.age>.4:
			body_piece.toss(true,signf(body_piece.position.x-at.x)*134.*strength)

## 记录 [param at] 至 [param to] 的 [param automatic] 射线。
func trace(at: Vector2,to: Vector2,automatic: bool) -> void:
	arms.trace(at,to,automatic,Color(1.,.56,.17),1.)

## [param man] 的枪栓抛出一颗弹壳，[param auto] 决定抛壳的初速。
func eject(man: Man,auto: bool) -> void:
	arms.eject(man,auto)

## [param at] 的短促 [param color] 火花，受 [param strength] 影响。
func spark(at: Vector2,color: Color,strength: float) -> void:
	arms.trace(at,at,false,color,strength)

## 爆点 [param point] 的泥石按 [param age] 秒分批落地。[param dt] 用于跨帧判定，[param power] 区分近远。
func _residue(age: float,dt: float,point: Vector2,power: float) -> void:
	if age<.0 or age>1.98:
		return
	if cue<.0:
		field.impact.hit(point,age,power*(.645+.203*clampf(point.y/600.,.0,1.)),.036)
	if age>=.115 and age-dt<.115 and power>.61 and time-splash_at>1.32:
		splash_at = time
		field.impact.soil(point,time-age+.115,power,power>.79)
		war.score.cue(&"clods",point,-12.6+power*4.3,.924+fposmod(point.y,.24))
	if age>=.516 and age-dt<.516:
		field.kick(point,power*.421)
		war.score.cue(&"rubble",point,-13.6+power*7.8,.78+.25*absf(sin(point.x)))
	if age>=1.043 and age-dt<1.043:
		field.kick(point+Vector2(-131,6),power*.246)
	if age>=1.835 and age-dt<1.835:
		field.kick(point+Vector2(190,18),power*.134)

## 一组斜向进入同一片街区的燃烧弹。[param now] 是群弹着地以来的秒数，[param row] 为编队序号。
## [param battle] 时只打在棋盘后的远壕，玩家区域的落点始终由战斗规则提供。
func _rain(now: float,row: int,battle: bool) -> void:
	if now< -1.37 or now>1.91:
		return
	var count := 11 if field.compact else (14 if battle else 19) # 不与近弹抢占特效预算。
	for i: int in count: # 交错投放，同一列火舌之间保留空隙。
		var k := float(i)/count # 飞机飞过的顺序。
		var a := sin(i*17.68+row*2.83) # 左右散布。
		var b := fposmod(i*.61803+.283*row,1.) # 前后距离。
		var x := 26.-k*58.+a*6.51 # 由右上向左下撕开天际。
		var z := -58.+b*31. # 城区纵深。
		var left := .73*k+.129*a-now # 末端不是同时着地。
		if battle:
			x = 18.-k*34.+a*4.62
			z = -36.+b*16.
		var point := Vector3(x,.18,z) # 地平线下方的位置。
		var course := Vector3(39.+a*6.23,44.+8.*b,-23.-8.*b) # 来袭方向，在同一轮中基本平行。
		var seed := fposmod(i*.3553+row*.391,1.) # 每条尾烟的细丝和风向有少量差别。
		var radius := (.67+b*.523)*(.79 if battle else 1.) # 实物米数。
		salvo.incoming(point,left,course,radius,seed,.778+.57*seed)
		if i%3==1 and not field.compact:
			var escort := Vector3(-17.+7.14*a,.37,z-7.46) # 另一列从左侧的云层俯冲，两组航迹在远壕上方交叉。
			var velocity := Vector3(-23.-4.35*b,51.+7.37*a,-31.) # 左翼与主机群保持开角。
			salvo.incoming(escort,left+.164,velocity,radius*.84,seed+.47,.92)
			if left<-.164 and left>-.8:
				var dt := -left-.164 # 远侧的光点迅速被烟吞掉。
				salvo.cloud(escort+Vector3.UP*(.63+dt),radius*(.54+1.721*(1.-exp(-19.*dt))),dt,seed,6.,1.-smoothstep(.221,.621,dt))
		if left>=.0 or left<-.87:
			continue
		var attack := 1.-exp(left*16.41) # 沿街成排闪燃，只持续到火头衰减。
		var height := .24+attack*(.247+b*.771)+.39*sqrt(-left) # 火头上翻。
		var scale_fx := 1.18 if battle else 1.66 # 留出正常战斗视线。
		salvo.cloud(point+Vector3(.58*left,height,.0),(.34+attack*scale_fx)*(.84+.48*b),-left,seed,6.,1.-smoothstep(.22,.85,-left))
		if i%4==1 or (battle and i%3==0):
			var spread := Vector3.ONE*(1.98+1.89*b) # 后壕先掀出一排黑土，避免亮点浮在天上。
			salvo.surge(Transform3D(Basis.IDENTITY.scaled(spread),point),Color(-left,seed,.0,.0))
			field.light(point+Vector3.UP,.94*exp(left*6.7))

## [param age] 为巷口最近一弹引爆后的秒数。壕内积油短时复燃，倒树和翻身的士兵经过那段亮部。
func _firebreak(age: float) -> void:
	if age<.113 or age>4.03:
		return
	for i: int in (4 if field.compact else 7): # 横风将燃料吹过断树后方，两翼的着火点有高低差。
		var t := age-.127-.197*absf(cos(i*7.83)) # 燃气起爆略晚于泥柱。
		if t<.0:
			continue
		var side := -1. if i%2==0 else 1. # 两股泄出的焰头。
		var peak := 1.-exp(-17.1*t) # 冲出壕沟。
		var size := 1.89+.63*sin(i*4.65) # 火舌尺度。
		var p := Vector3(-2.+side*(4.37+.63*i)-t*.76,.21,-13.4+.37*i) # 逆光位置。
		var energy := 1.-smoothstep(.57,2.22,t) # 复燃的持续时间。
		var up := peak*(.61+.79*absf(cos(i*6.79)))+sqrt(t)*.46 # 上冲速度衰减。
		salvo.cloud(p+Vector3.UP*up,size*(.16+.86*peak),t*.673,.42+i*3.639,9.,energy*.91)
		salvo.fumes(p,size*1.6,size*(1.48+.46*sin(6.*t+i*4.)),i*3.247,3.,peak*energy*.82)
		if i<2:
			field.light(p+Vector3.UP*.81,peak*5.41*exp(-t*2.32))
	for i: int in (4 if field.compact else 8): # 地表泄出的黑土和潮气向玩家滚来，盖住悬空的烟根。
		var side := -1. if i%2 else 1. # 厚薄不一的低矮尘带。
		var t := maxf(.0,age-.138-.031*i) # 后续气体被陆续卷入。
		var wind := 1.-exp(-6.43*t) # 土雾上冲后横向贴地滑移。
		var p := Vector3(-1.67+side*wind*(.71+.417*i)-.67*t,.17+.19*t,-10.2+.67*sin(i*1.713)+wind*1.42) # 地表视差。
		var density := (1.-smoothstep(1.11,3.21,t))*wind # 扫过地表后逐渐透明。
		salvo.cloud(p,1.735*wind+.64*sqrt(t),t,1.11+i*.59,8.,density*.661)

## [param age] 秒内的投弹与每个落点共用同一坐标，包括倒塔与镜头前的近炸。
func _attack(age: float) -> void:
	if age>=.0:
		salvo.incoming(Vector3(-1.67,.04,-10.2),12.55-age,Vector3(19.6,26.9,-12.8),1.483,.53,1.53)
		salvo.incoming(Vector3(-21.6,8.65,-49.7),7.06-age,Vector3(64.,53.,-31.),1.89,.474,1.35)
		salvo.incoming(Vector3(5.72,.04,-18.5),9.37-age,Vector3(18.4,36.,-18.),1.41,.28,.96)
		if age>5.43 and age<7.58:
			for i: int in 3: # 低空三发掠镜而过，落点在画外右侧。
				var left := 6.23+.141*i-age # 第一发距观察者最近。
				var point := Vector3(6.74+i,.0,-8.55-4.53*i) # 落在画外，不侵入尚未开放的棋盘。
				var path := Vector3(-54.7-3.34*i,25.37+5.61*i,-8.46) # 斜扫过靠近镜头的枯树。
				salvo.incoming(point,left,path,1.184-.09*i,.278*i+.39,1.176)
				if left<.0:
					field.light(point+Vector3.UP*1.17,5.79*exp(7.39*left))
		_rain(age-6.53,0,false)
		_rain(age-8.64,1,false)
		_rain(age-11.31,2,false)
		_firebreak(age-12.55)
	else:
		var raid: float = war.sortie() # 防空笛第一次回落，城区就遭到轰炸。
		_rain(raid-3.14,0,true)
		_rain(raid-4.168,1,true)
		_rain(raid-5.8,2,true)

## 根据 [param dt] 推进演出时间 [param stage_time]，清退瞬态。照明和音效共用落弹位置。
func advance(dt: float,stage_time: float) -> void:
	cue = stage_time
	drift += war.wind*dt*376.
	time = field.time
	shock = maxf(.0,shock-dt*2.44)
	camera = get_viewport().get_canvas_transform()
	var order := cue-12.69 if cue>=0. else war.now-war.whistle # 上一批藏进土坡后，下一批由壕沟补位。
	if cue<0. and field.wrecked and war.now<1.73 and war.whistle<0.:
		order = 4.91+war.now
	field.ranks.set_shader_parameter(&"passage",cue)
	field.ranks.set_shader_parameter(&"command",order if order<6.6 else -1.)
	ground.transform = camera
	if cue<0.:
		tracks.advance(time,camera)
	while not spray.is_empty() and time-spray[0].birth>.73:
		spray.pop_front()
	if cue<0. and time>=root_scan:
		root_scan = time+.193
		roots.clear()
		leaves.fill(0)
		for lane: int in 5: # 仅扫描当前五条战线。
			for col: int in 11: # 接触阴影即使在浓雾下也留在植物的脚点。
				var cell := war.cell(lane,col) # 兼容选卡期间尚未就绪的地块。
				if cell!=null and not cell.living_plants(true).is_empty():
					roots.append(war.foot(cell))
					leaves[lane] |= 1<<col
		field.air.set_shader_parameter(&"leaves",leaves)
	if cue<0. and not roots.is_empty():
		var tile: PlantCell = war.cell(0,0) # 随镜头回震重新投影，地图缩放时仍贴住脚点。
		if is_instance_valid(tile):
			var first: Vector2 = camera*war.foot(tile) # 左上角地块的根部。
			var pitch := camera.basis_xform(tile.get_global_rect().size) # 横纵向间距。
			field.air.set_shader_parameter(&"bed",Vector4(first.x,first.y,pitch.x,pitch.y))
	while not hits.is_empty() and time-hits[0].birth>4.24:
		hits.pop_front()
	salvo.begin(cue<0.)
	if cue>=.0:
		_residue(cue-12.55,dt,field.project(Vector3(-1.67,.04,-10.2)),1.26)
		_residue(cue-9.37,dt,field.project(Vector3(5.72,.04,-18.5)),.47)
		_residue(cue-flak.CRASH,dt,field.project(flak.route(flak.DAMAGED,flak.CRASH,true).origin),.69)
		_residue(cue-7.06,dt,field.project(Vector3(-21.6,8.65,-49.7)),.251)
		if cue>=.78 and cue<2.3:
			field.light(Vector3(-13.,1.63,-7.31),.43*exp(-2.22*(cue-.78)))
		if cue>=2.314 and cue<3.062:
			# 身侧第二次枪火擦亮回望的脸和水沟，随即被机腹盖住。
			field.light(Vector3(-8.892,1.244,-3.27),.684*smoothstep(2.314,2.412,cue)*exp(-5.71*maxf(.0,cue-2.412)))
	if cue>=0.:
		salvo.erupt(Vector3(-1.67,.04,-10.2),cue-12.55,5.19,false,true)
		salvo.erupt(Vector3(5.72,.04,-18.5),cue-9.37,3.89,true,true)
		salvo.erupt(Vector3(-21.6,8.65,-49.7),cue-7.06,7.42,false,true)
		salvo.erupt(flak.route(flak.DAMAGED,flak.CRASH,true).origin,cue-flak.CRASH,8.93,true,true)
	if cue>=12.55 and cue<13.71:
		field.light(Vector3(-1.67,1.8,-10.2),8.31*exp(-4.36*(cue-12.55)))
	if cue>=7.06 and cue<8.21:
		field.light(Vector3(-21.6,8.65,-49.7),5.4*exp(-3.63*(cue-7.06)))
	if cue>=0.:
		for item: Vector4 in sequence: # 点光跟随地面真实位置。
			var age := cue-item.w # 自爆炸开始的时间。
			if age>=-1.34 and age<.951:
				var seed := fposmod(item.x*.7623,1.) # 高低错开的机群投弹航线。
				var span := 1. if item.z< -17. else .654 # 近景保留弹头越过树杈的速度。
				var path := Vector3(31.+12.*seed,43.+seed*11.,-18.-16.*seed)*span # 与同一架飞机的坠弹保持方向一致。
				salvo.incoming(Vector3(item.x,.015,item.z),-age,path,(1.09+.531*seed)*span,seed,.63+.741*seed)
			if age>=0. and age<4.22:
				var where := Vector3(item.x,.015,item.z) # 航带沿地面延展，各处爆高稍异。
				var span := (3.91+1.14*sin(item.x*1.336))*(1. if item.z< -16. else .573) # 越靠近镜头越能分清小口径落点。
				salvo.erupt(where,age,span,item.w>9.1 and sin(item.w*5.2)<.24)
			if age>=0. and age<1.82:
				field.light(Vector3(item.x,1.1,item.z),2.4*exp(-age*3.5))
			if age>=.27 and age-dt<.27 and item.w<10.7 and sin(item.x*6.41)<.11:
				war.score.cue(&"distant",Vector2(377.+item.x*14.,315),-16.,.74+fposmod(item.w,.35))
	for hit: Dictionary in hits: # 实战落点反投影到真实土层。
		_residue(time-hit.birth,dt,camera*hit.point,hit.power*(.61 if hit.fire else 1.))
		var center := field.ground(camera*hit.point-Vector2(0,22)) # 土柱根部对准实体弹坑。
		var size := salvo.scale_at(center,151.*hit.power) # 近远行同等视觉重量。
		salvo.erupt(center,time-hit.birth,size,hit.fire,true)
		if hit.power>.79 and time-hit.birth<.96:
			salvo.approach(center,hit.birth-time,hit.fire)
		field.light(center+Vector3.UP*.46,3.59*exp((hit.birth-time)*4.7))
	_attack(cue)
	if cue>=.0:
		_street()
	else:
		_signals(dt)
		kit.advance(camera)
		if not lane_fires.is_empty():
			_fire_line()
		for drop: Dictionary in spray: # 随镜头震动重新对齐，血滴由雾遮挡。
			salvo.spatter(camera*drop.foot,camera*drop.hit,time-drop.birth,drop.power,drop.bias)
	arms.advance(camera)
	flak.advance(cue,salvo,war.score)
	salvo.seal()
	field.recoil_step(dt)
	glows.clear()
	ground.queue_redraw()
	queue_redraw()
	lights.queue_redraw()

## 机群标出的地面来向与将要落下的实际航弹共用秒表。[param dt] 仅供落地声触发。
func _signals(dt: float) -> void:
	heat.clear()
	beacons.clear()
	for shell: Dictionary in war.shells: # 飞机依次投下引导火，局部炮击只出现一个。
		var point: Vector2 = camera*shell.at-Vector2(0,22) # 棋格中心。
		var age: float = shell.fuse-shell.left # 信号筒触地为零。
		if age<-.76 or heat.size()>=8:
			continue
		var fuel := float(shell.fire) # 橙色焰头通向燃烧区。
		var edge := Vector2(-22.,20.) if shell.edge else Vector2(4.,7.) # 植物占据中间时，火筒滚到近侧的根旁。
		var dest := field.ground(point) # 立体空间的弹着点。
		var at := salvo.signal_at(dest,age,shell.left,shell.fire,field.ground(point+edge)) # 引导火在相机中的实时投影。
		var strength := 1.-smoothstep(.0,2.28,shell.left) # 末段增强烟与倒影。
		if age>=.0 and age<dt:
			war.score.cue(&"step",point,-12.5,1.66)
			tracks.press(shell.at-Vector2(0,21),1.51)
		var height := maxf(.0,-age) # 火头空中持续拉出短尾。
		beacons.append(Vector4(at.x,at.y,height,fuel))
		if age<-.13:
			continue
		heat.append(Vector4(point.x+edge.x,point.y+edge.y,shell.left,fuel))
		field.light(dest+Vector3.UP*.23,.43+.328*strength)
	for area: Dictionary in war.sites: # 水汽散尽后弹坑留在泥里，裂边余热与封格一起消退。
		var at: Vector2 = camera*area.at-Vector2(0,22) # 地表位置。
		var p := field.ground(at) # 沿真实地面纵深定位。
		var unit := salvo.scale_at(p,1.) # 将棋格宽度换算成米。
		var seed := fposmod(at.x*.231+at.y*.266,1.) # 每处火势的局部风相。
		if area.fire:
			var age: float = 7.6-area.left # 第一团焰浪之后，火分散到燃料落下的几片水面。
			var fade := smoothstep(.04,.41,age)*smoothstep(.0,1.14,area.left) # 点燃后不突变。
			for i: int in 3: # 斜风压低前沿，再由火场背面抬起。
				var off := Vector3(27.*(i-1),.0,8.3*sin(seed+i*2.23))*unit # 地火错落着排开。
				var size := (58.+26.*cos(i*6.7+seed+time*2.32))*fade # 受风起伏的火舌。
				salvo.fumes(p+off,74.*unit,unit*(41.+size),seed+i*.423,3.,fade*.94)
			field.light(p+Vector3.UP*.41,.94*fade)
		elif area.blocked:
			var k := minf(1.,float(area.left)/2.4) # 水汽完全消散时可以重新种植。
			salvo.fumes(p,unit*108.,unit*(46.+k*23.),seed,2.,.45*k)
		if heat.size()<8:
			heat.append(Vector4(at.x,at.y,-float(area.left),3. if area.fire else 2.))
	field.clay.set_shader_parameter(&"sources",heat.size())
	if not heat.is_empty():
		field.clay.set_shader_parameter(&"heat",heat)
	field.air.set_shader_parameter(&"signals",beacons.size())
	if not beacons.is_empty():
		field.air.set_shader_parameter(&"beacons",beacons)

## 城区的燃烧弹先落入壕沟，火焰藏在街垒后面，近处奔跑的人会挡住火光。
func _street() -> void:
	var streets := [Vector3(-17.,-21.,3.21),Vector3(-15.8,-20.,1.98),Vector3(7.4,-22.,3.76),Vector3(9.6,-22.,1.94)] # 地点与火焰高度。
	for i: int in streets.size(): # 每个燃烧点会沿一小段沟槽铺开。
		var pos: Vector3 = streets[i] # 坐标取 X 和 Z。
		var age := cue-8.91-i*.21 # 燃料洒落的时间差。
		var density := smoothstep(.0,.51,age)*(1.-smoothstep(12.71,16.74,cue)) # 交战时退到背景。
		if density<.01:
			continue
		for j: int in 3: # 低处反照在地面与人物身上。
			var foot := Vector3(pos.x+(j-1)*.916,.024,pos.y+.22*cos(j*8.)) # 燃料铺开的边缘。
			var height := pos.z*(.73+.29*sin(cue*3.56+i*1.87+j)) # 各束火焰不同步。
			salvo.fumes(foot,pos.z*.845,height+.91,i*.542+j*.21,3.,density)
		field.light(Vector3(pos.x,.48,pos.y),density*.997)

## 地表残留与照明时投下的长影永远在植株下方。
func _floor() -> void:
	if cue>=0.:
		return
	var x := field.lights[0].x-150. if not field.lights.is_empty() else 386. # 伞灯的地面分量。
	for foot: Vector2 in roots: # 软阴影由叶片向地表压紧。
		ground.draw_texture_rect(halo,Rect2(foot-Vector2(67,21),Vector2(132,38)),false,Color(.013,.009,.002,.86))
		ground.draw_texture_rect(halo,Rect2(foot-Vector2(42,11),Vector2(84,17)),false,Color(.01,.004,.0,.81))
		if field.white>.0:
			var tail := Vector2((foot.x-x)*.108,26.) # 伞灯投影。
			ground.draw_texture_rect(halo,Rect2(foot+tail-Vector2(39,21),Vector2(84,41)),false,Color(.003,.01,.016,.72*field.white))
			ground.draw_line(foot,foot+tail,Color(.013,.014,.018,.26*field.white),8.,true)
	for man: Man in war.units: # 用当前骨架的完整轮廓投影，避免枪械阴影在伏倒后悬空。
		if not war.alive(man) or not is_instance_valid(man.actor):
			continue
		if man.act==Man.Act.DROP:
			var patch := Vector2(53.,9.)*lerpf(.31,1.,1.-man.remaining/man.duration) # 落点阴影随降落收紧。
			ground.draw_texture_rect(halo,Rect2(man.host.global_position-patch,patch*2.),false,Color(.0,.0,.0,.84))
			continue
		var foot := man.global_position # 原生脚点。
		var tint := Color(.008,.013,.018,.52+.22*field.white) # 地面吸收的倒影。
		var shadow := Transform2D(Vector2(man.scale.x,.0),Vector2(clampf((x-foot.x)*.00041,-.17,.17)*(.24+field.white),-(.18+.43*field.white)),foot) # 随光源偏转。
		ground.draw_set_transform_matrix(shadow)
		man.cast.paint(man.actor,ground,tint)
		ground.draw_set_transform(Vector2.ZERO)
		if man.job==Man.Job.ARMOR:
			ground.draw_texture_rect(halo,Rect2(foot-Vector2(146,27),Vector2(302,57)),false,Color(.002,.005,.006,1.))
			continue
		ground.draw_texture_rect(halo,Rect2(foot-Vector2(56,14),Vector2(111,26)),false,Color(.002,.005,.006,.96))

## 拿起手牌时才在格角露出短刻线。落点跟随原生手势，火场、弹坑和装填提示在刻线上方。
func _guides() -> void:
	var hand := war.battle.hand_manager # 手势、铲子和鼠标共用原生选格。
	if not is_instance_valid(hand) or not hand.has_active_board_action():
		return
	var first := war.cell(0,0) # 由实际地块边界恢复间距，屏幕晃动时也能对准。
	if first==null:
		return
	var tile := first.get_global_rect() # 五行十一列共用的矩形。
	for r: int in 6: # 上下两侧的外缘也需标明。
		for c: int in 12: # 仅显出交点，不遮住泥纹。
			var xy := camera*(tile.position+tile.size*Vector2(c,r)) # 屏幕上的接缝。
			draw_line(xy-Vector2(4,0),xy+Vector2(4,0),Color(.99,.92,.73,.48),1.4,true)
			draw_line(xy-Vector2(0,3),xy+Vector2(0,3),Color(.99,.92,.73,.48),1.4,true)
	var selected := hand.curr_plant_cell # 手离开草坪时不保留旧坐标。
	if not is_instance_valid(selected):
		return
	var focus := camera*selected.get_global_rect().grow(-2.) # 收入地块两像素。
	var ink := Color(1.,.32,.19) if selected.has_planting_block() else Color(.99,.93,.74) # 阻塞格呈锈红。
	draw_rect(focus,Color(ink,.097))
	for dir: Vector2 in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(1,1)]: # 四个相互分离的角标。
		var end := focus.get_center()+focus.size*dir*.5 # 高亮区域的外端点。
		draw_polyline(PackedVector2Array([end-Vector2(13.*dir.x,0),end,end-Vector2(0,11.*dir.y)]),Color(ink,.92),2.3,true)

## 亮度随下坠与落地变化，焰芯和抛出的小火星由实景网格绘制。
func _danger() -> void:
	for marker: Vector4 in beacons: # 只在落点散射光，浓雾里也能看清从哪一格开始。
		var p := Vector2(marker.x,marker.y) # 随信号弹移动。
		var ink := Color(1.,.295,.013) if marker.w>.5 else Color(1.,.024,.003) # 红焰与橙焰。
		var pulse := .73+.131*sin(time*27.+p.x)+.127*cos(time*19.+p.y) # 镁粉并非匀速燃烧。
		var tip := p+Vector2(-6.,-8.) # 喷口高于地面。
		_glow(tip,135.,Color(ink,.583*pulse))
		_glow(tip,47.,Color(ink,.992*pulse))
		_glow(tip,15.,Color(1.,.966,.631,.82*pulse))
		if marker.z>.0:
			for j: int in 9: # 高速下坠，留下逐渐变冷的短尾迹。
				var f := j/9. # 离开火头的时间。
				_glow(tip+Vector2(4.,49.)*(-f),10.+13.*f,Color(ink,.67*(1.-f)))
	for area: Dictionary in war.sites: # 火星从地火升起，被风吹横再熄灭。
		if not area.fire:
			continue
		var at: Vector2 = camera*area.at-Vector2(0,22) # 燃料覆盖的地块中心。
		for i: int in 16: # 小而不规则的余烬。
			var life := fposmod(time*(.91+.77*absf(sin(i)))+i*3.79,1.) # 火屑寿命。
			var point := at+Vector2(cos(i*4.56)*36.+life*life*33.,-life*75.+sin(i*1.9)*8.) # 随风抬高。
			draw_line(point,point+Vector2(-1.7,2.4),Color(.99,.35,.028,(1.-life)*minf(1.,area.left)),1.28,true)
		_glow(at-Vector2(0,17),134.,Color(1.,.164,.021,.32*minf(area.left,1.)))
	for man: Man in war.units: # 穿透雾的只有枪膛、背包和电台信号。
		if not war.alive(man):
			continue
		var at := camera*man.host.global_position # 武器实际所在行。
		if man.act==Man.Act.AIM:
			var gun := at+man.muzzle() # 枪口压低。
			var gleam := smoothstep(.0,.19,man.remaining)*(1.-smoothstep(.18,.94,man.remaining)) # 举枪时金属反光。
			_glow(gun,18.,Color(.935,.774,.447,.62*gleam))
		elif man.act==Man.Act.CALL:
			var radio := man.job==Man.Job.RADIO # 电台红灯，军官冷光。
			var lens := at+(man.pin(20,Vector3(.317,.588,.195)) if radio else man.pin(19)) # 发令姿态上方。
			var wavelet := fposmod(time*1.76,1.) # 无字的倒数脉冲。
			var ink := Color(1.,.26,.1) if radio else Color(.84,.93,1.) # 靠近人物。
			var lit := (1.-wavelet)*.74 if radio else (1.-smoothstep(.1,1.86,man.remaining))*.51 # 电台亮灯，军官举哨至唇边。
			_glow(lens,32. if radio else 18.,Color(ink,lit))
		elif man.act==Man.Act.RUSH and man.armed:
			_glow(at+man.pin(2,Vector3(-.124,.0,.0)),29.,Color(1.,.04,.02,.48+.319*sin(time*26.)))
	kit.signals(self)
	arms.draw(camera)
## 近景弹道、暴雨、飘灰和照明弹炫光。
func _draw() -> void:
	if not is_instance_valid(field):
		return
	if cue<0.:
		_guides()
		_danger()
	var clear := 1.-.86*minf(1.,field.impact.burn.z+.87*field.impact.burn.x) # 爆风掀走眼前的雨，强光里不叠静止火星。
	for i: int in (117 if field.compact else 234): # 按深度改变下落速度和长度。
		var k := fposmod(i*.3814,1.) # 雨滴深度。
		var y := fposmod(51.6*i+time*(432.+419.*k),644.)-29. # 垂直位移。
		var x := fposmod(272.35*i-y*.19-time*7.+drift*(.57+.67*k),1102.)-15. # 风的方向。
		draw_line(Vector2(x,y),Vector2(x+(-2.3+war.wind*12.4)*k,y+13.*k),Color(.79,.88,.96,clear*(.046+.114*k)),.86,true)
	for i: int in (39 if field.compact else 81): # 被热风卷起的余烬。
		var u := time*(.52+fposmod(i*.781,.7)) # 独立飘动速率。
		var spot := Vector2(fposmod(135.43*i+u*27.+sin(i+u)*21.+drift*(.83+.41*sin(i)),1086.),620.-fposmod(i*174.41+u*58.,685.)) # 火星位置。
		draw_line(spot,spot+Vector2(-1.82-7.1*war.wind,2.28),Color(1.,.42,.088,clear*(.183+field.red*.41)*absf(sin(i+u))),1.26,true)

## 加法散射只影响战场画面，防止影响种子卡和冷却。
func _radiance() -> void:
	for glow: Dictionary in glows: # 对应同一帧的火球与航灯。
		var size := Vector2.ONE*float(glow.d) # 光源覆盖的像素。
		lights.draw_texture_rect(halo,Rect2(glow.at-size*.5,size),false,glow.tint)

## 撞击瞬间从 [param truck] 剥离射手并接入 [param wreck] 所在的战场。关节保留射击姿态，抛射沿车速方向。
func unseat(wreck: Man,truck: Carrier) -> void:
	for i: int in range(truck.riders.size()-1,-1,-1): # 先拉出车尾的人。没有额外的活体和结算奖励。
		var passenger := truck.riders[i] # 仍在车厢中坐着的本人。
		truck.riders.remove_at(i)
		var start := truck.deck.transform*passenger.transform # 最后一帧的座位到车体映射。
		var thrown := Man.new() # 接收原对象的关节和表面。
		war.battle.add_child(thrown)
		thrown.z_index = 51
		thrown.global_position = wreck.global_position+Vector2(start.origin.x*50.,.0)
		start.origin.x = .0
		for j: int in passenger.bones.size(): # 把车厢高度包含在抛出初值。
			passenger.bones[j] = start*passenger.bones[j]
		passenger.scale = Vector3.ONE
		wreck.cast.place(passenger)
		thrown.actor = passenger
		thrown.cast = wreck.cast
		thrown.effects = self
		thrown.act = Man.Act.FALL
		thrown.style = passenger.style
		thrown.material = wreck.material
		thrown.job = Man.Job.MG if i<2 else Man.Job.RIFLE
		thrown.toss(true,-157.+i*147.)
		thrown._submit()
		dead.append(thrown)
	# 破轴时只露出钢板的反光，翻转到落地时才点燃车尾，避免火球遮住失去座位的射手。
	var axle := wreck.position+Vector2(-75,-24) # 前轮咬进泥里的初始支点。
	tracks.press(axle,1.92)
	spark(axle,Color(1.,.701,.32),1.)
	field.kick(camera*axle,.238)
	war.score.cue(&"grind",wreck.position,-4.38,.849)
