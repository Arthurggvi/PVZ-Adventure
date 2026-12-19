## 我不干了。手中失真的话筒越砸越大，最后一次落地却弹出一朵白花。
extends "res://scripts/character/zombie_boss/carnival/turn.gd"

## 散开的八个顿点。后四响从两拍加到一拍，最后故意留下近两小节的空场。
const HITS := [8.0,11.5,14.5,17.0,19.0,20.5,21.75,22.75]
## 话筒由真正的台上透视投到棋盘，双屏从同一张底片反拍。
var mic := preload("res://scripts/character/zombie_boss/carnival/chrome.gd").new()
## 三拍前定点，后半段可同时看见相继亮起的两三处。
var impacts: Array[Vector2i] = []
## 观众侧一整次演出的深度。
var depth := 0
## 动作开始前的落脚处。
var home := 0.0
## 当前将要砸下的序号。换拍只在这里换一次行。
var step := -1
## 迈出上一脚时的纵深。
var aisle := 0.0
## 话筒头在棋盘上的投影中心。只影响反光和缆线。
var cap := Vector2.ZERO
## 两手合拢时短握柄的中心。
var hand := Vector2.ZERO
## 甩向观众席时的迎面速度。归零时不出现长尾。
var blur := 0.0
## 投影的变焦倍率，控制地面接触阴影。
var swell := 0.0

## 前四下追人，后四下沿上一砸的邻格乱敲。已经预警的位置不随玩家改种而移动。
func _open() -> void:
	length = 32.0
	handheld = true
	exposed = true
	home = host.boss_home_x
	depth = rig.z_index
	rig.z_index = 267
	caller.add_child(mic)
	mic.prepare()
	var deck := field.scatter(game.board.extent.x*game.board.extent.y) # 每格仅砸一次。
	var anchor := Vector2i(host.lane,game.board.extent.y-4) # 开始时优先舞台右侧。
	for i: int in HITS.size(): # 目标选择同时受脚程与情绪影响。
		var best := -INF # 已看过的最高分。
		var choice := anchor # 仅在没有可选格时回到上一处。
		for cell: Vector2i in deck: # 洗牌顺序决定同分位置。
			var living := not game.board.cell_at(cell).living_plants(true).is_empty() # 用一格即一票，多层也一样。
			var score := rng.randf_range(0.0,2.0)+float(living)*(2.5 if i<4 else 0.72) # 后半段开始失去准头。
			var jump := Vector2(cell-anchor).length() # 最快的三下不会在相隔整版的两格间横跳。
			score -= maxf(0.0,jump-(3.78 if i<4 else 1.85))*2.43
			score -= 2.12*float(cell.y>=game.board.extent.y-2)
			if score>best:
				best = score
				choice = cell
		impacts.append(choice)
		deck.erase(choice)
		anchor = choice
	stage.band.fx(&"tap_mic",-8.6,0.82)
	stage.feeds.wide = false
	stage.mic.say(&"B21",9,true,[1.43])

## 两手握在一起。两张握姿都以当前身体骨点为准。
func _handle() -> void:
	hand = rig.star.to_global(rig.star.palm.lerp(rig.star.glove,0.5))

## 怒吼、削顶、膨胀。第一声啸叫发生在她把话筒拿离嘴边的瞬间。
func _test() -> void:
	var key: StringName = &"strangle1" # 琴键前还在强颜欢笑。
	if beat>=2.94:
		key = &"strangle4"
	elif beat>=1.21:
		key = &"strangle3"
	elif beat>=0.46:
		key = &"strangle2"
	var shock := smoothstep(1.15,1.49,beat)-smoothstep(2.49,2.85,beat) # 喊哑前的爆发。
	rig.put(key,Vector2(sin(beat*38)*shock*2.3,0),rig.HEIGHT*(1.0+0.057*shock))
	if cue(1.36):
		stage.feeds.pop = 1.0
		stage.band.fx(&"howlround",-10.9)
	if cue(2.94):
		stage.feeds.wide = true
		stage.band.fx(&"elastic",-7.1,0.62)
	if beat>=3.02:
		_handle()
		var u := smoothstep(3.02,4.0,beat) # 银头从掌心长到演员上身大小。
		cap = hand.lerp(Vector2(home-181,host.global_position.y-49),u)
		swell = u
		mic.pose(hand,cap,1.0,0.19,u,0.59*sin(PI*u))

## [param i] 指定这次要落在哪一格旁，保持握点右侧有踩脚的空间。
func _foot(i: int) -> float:
	if i<0:
		return home
	return minf(home,point(impacts[i]).x+257.0)

## [param i] 的起跳与落地按 [param u] 完成。实体横向移动仍留在当前行的地面，不能用跃空躲伤害。
func _jump(i: int, u: float) -> void:
	if step!=i:
		step = i
		aisle = host.global_position.y
		if impacts[i].x!=host.lane:
			host.boss_target_lane = impacts[i].x
	var shift := smoothstep(0.29,0.94,u) # 收势之后起跳。
	if host.boss_target_lane>=0:
		var surface: float = manager.all_zombie_rows[host.boss_target_lane].zombie_create_position.global_position.y # 行归属由原生接口收口。
		host.global_position.x = home
		var distance := maxf(0,absf(surface-host.global_position.y)-absf(surface-aisle)*(1.0-shift)) # 只推到本帧应到位置。
		host.advance_boss_lane_change(manager,distance+float(shift==1.0))
	host.global_position.x = lerpf(_foot(i-1),_foot(i),shift)

## [param i] 表示即将落下的拍点。[param u] 为这一击归一化进程，计入压扁的余韵。
func _swing(i: int, u: float) -> void:
	_jump(i,u)
	var key: StringName = &"hoist1" # 向上提之前先让观众感到重。
	if u>=0.855:
		key = &"strikeout3"
	elif u>=0.703:
		key = &"strikeout2"
	elif u>=0.546:
		key = &"strikeout1"
	elif u>=0.427:
		key = &"hoist4"
	elif u>=0.314:
		key = &"hoist3"
	elif u>=0.203:
		key = &"hoist2"
	elif i>0 and u<0.132:
		key = &"strikeout4"
	var lift := sin(PI*smoothstep(0.32,0.942,u)) # 最后几响只离地半步。
	var compress := 1.0-smoothstep(0.0,0.159,u) if i>0 else 0.0 # 一击未起，下一击已至。
	var shape := Vector2(1.0+0.14*compress,1.0-0.18*compress) # 只在重拍压缩。
	rig.put(key,Vector2(0,-lift*(87.0-i*7.0)),rig.HEIGHT,
		0.097*lift*sin(TAU*u),shape,1.0-0.97*lift)
	_handle()
	_head(i,u)
	if cue(HITS[i]-minf(0.72,0.34*(HITS[i]-(4.0 if i==0 else HITS[i-1])))):
		stage.band.fx(&"through",-10.4,0.76+0.082*i)

## 从第 [param i] 次挥出时的握点反推收音头。迎镜、蓄力和落下的分配由 [param u] 决定。
func _head(i: int, u: float) -> void:
	var from := point(impacts[i-1])-Vector2(0,33) if i>0 else Vector2(home-181,host.global_position.y-49) # 上次收音头停住的地方。
	var to := point(impacts[i])-Vector2(0,33) # 本次连杆的落点。
	var arch := smoothstep(0.17,0.60,u) # 从地面抄起来。
	var chop := smoothstep(0.613,1.0,u) # 越过头顶，朝落点挥下。
	var high := hand+Vector2(158,-62) # 预备姿势。
	cap = from.lerp(high,arch)
	cap.x -= 151*sin(PI*arch)
	cap.y += 38*sin(PI*arch)
	cap = cap.lerp(to,chop)
	cap.x -= (171.0+32*(i%2))*sin(PI*chop)
	cap.y -= 73*sin(PI*chop)
	var flare := sin(PI*chop) # 冲向镜头，收音头先于主人近身。
	blur = flare
	var power := 1.0 if i==0 or i==7 else 0.53 # 只在首末两响把格栅送到屏幕前。
	var depth_cue := 1.0+power*flare*(1.27+0.71*flare*power)-0.26*sin(PI*arch) # 与偏轴机位共享纵深。
	var zoom := 1.0+0.416*power*flare # 切换三维视角时放大前端冲击。
	swell = zoom*depth_cue
	mic.pose(hand,cap,depth_cue,0.19-1.08*sin(PI*arch)+0.76*flare,zoom,sin(TAU*u)*0.94)

## [param i] 是落地序号。最后一砸只打同一格，强度来自声画和更短的节拍。
func _impact(i: int) -> void:
	_jump(i,1.0)
	var last_one := i==HITS.size()-1 # 独立的碎裂和失声。
	strike([impacts[i]],16000 if last_one else 8400,CombatHitScope.PlantImpact.CRUSH)
	punch(point(impacts[i]),1.14 if last_one else 0.87)
	if last_one:
		stage.band.fx(&"crashbar",-4.3)
		stage.desk.cast.chorus(&"silence")
		stage.feeds.wide = false
	else:
		stage.band.fx(&"cranium",-6.4,0.77+0.077*i)
		if i==0 or i==3:
			stage.band.fx(&"trapfloor",-11.1,0.88+0.09*i)

## 碎掉后的两个空拍先不要接梗。先让观众看她坐在那里喘气，再看到掉下去的银头。
func _flower() -> void:
	var crack := progress(HITS[-1],23.56) # 收音头砸进地板，弹簧被压回。
	var walk := smoothstep(30.8,32.0,beat) # 对导播挥完手再退回侧台。
	host.global_position.x = lerpf(_foot(HITS.size()-1),home,walk)
	var key: StringName = &"strikeout4" # 最后一击塌到地上。
	if beat>=28.16:
		key = &"buttonhole4"
	elif beat>=26.72:
		key = &"buttonhole3"
	elif beat>=25.06:
		key = &"buttonhole2"
	elif beat>=23.57:
		key = &"buttonhole1"
	var press := sin(PI*crack)*0.12 # 失控后坐倒。
	var bloom := sin(PI*progress(26.71,27.48)) # 弹簧带她窜起来半步。
	var hop := sin(PI*walk) # 跳回家。
	rig.put(key,Vector2(0,-19.0*bloom-61*hop),rig.HEIGHT,0.062*bloom-0.071*hop,
		Vector2(1+press-0.047*bloom,1-press+0.083*bloom),1.0-0.86*hop)
	blur = 0.0
	if crack<1.0:
		_handle()
		swell = 1.0-smoothstep(0.11,1.0,crack)
		cap = (point(impacts[-1])-Vector2(0,33)).lerp(hand,1.0-swell)
		mic.pose(hand,cap,1,0.19-crack*1.27,swell,0.54)
	else:
		mic.hide()
	if cue(23.55):
		stage.feeds.wide = true
		stage.band.fx(&"sag",-10.2,0.8)
	if cue(25.09):
		stage.band.fx(&"buckle",-8.5,0.95)
	if cue(26.72):
		stage.band.fx(&"sprout",-4.61)
		stage.feeds.wide = false
	if cue(27.33):
		stage.desk.cast.chorus(&"laugh",true)
	if cue(28.16):
		stage.mic.say(&"B28",7,true,[2.04])

## 击打与机关使用同一落拍。加速穿过极短的最后两响时也不能把一个目标结算两次。
func sample() -> void:
	if cue(0.0):
		_open()
	if cue(9.63):
		stage.mic.say(&"B25",9,true,[0.87,1.41])
	if cue(16.13):
		stage.mic.say(&"AC03",9,false,[0.76])
	if beat<4.0:
		_test()
		return
	for i: int in HITS.size(): # 按绝对时刻推进。
		var down: float = HITS[i] # 当前响的落槌点。
		if cue(down):
			_impact(i)
		if beat<down:
			_swing(i,progress(4.0 if i==0 else HITS[i-1],down))
			return
	_flower()

## 倒彩和剧情会提前切断这一招。真身回归安全的棋盘行，三维道具与视口一同回收。
func wrap() -> void:
	if is_instance_valid(mic):
		mic.hide()
		mic.queue_free()
	if is_instance_valid(rig):
		rig.z_index = depth
	if is_instance_valid(host) and host.is_inside_tree() and is_instance_valid(manager):
		host.global_position.x = home
		host.boss_target_lane = host.lane
		host.advance_boss_lane_change(manager,2400.0)

## [param canvas] 为场面或返送镜头，[param relay] 为真时只叠加实物。黑胶刻纹在命中后向外迸开。
func paint(canvas: Node2D, relay: bool) -> void:
	if relay:
		if is_instance_valid(mic) and mic.visible:
			canvas.draw_texture_rect(mic.glass.texture,Rect2(0,0,1600,900),false)
		return
	if is_instance_valid(mic) and mic.visible:
		var reach := maxf(0.0,cap.y-231.0) # 杆头在地面的接触影。
		var foot := Vector2(cap.x,clampf(host.global_position.y-17,407,817)) # 不飘过观众席。
		Art.oval(canvas,foot,Vector2(56,17)*minf(swell,1.19),Color(0.06,0.0,0.11,minf(0.52,reach*0.0012)))
		if blur>0.0:
			Art.halo(canvas,cap,118*swell,Color(1.0,0.087,0.19,blur*0.71))
	for i: int in impacts.size(): # 预告只画三个以内的大圆和收紧的计时臂。
		var age: float = beat-HITS[i] # 负数表示距离落地的拍数。
		if age< -3.0 or age>0.91:
			continue
		var at := point(impacts[i]) # 落点的投影。
		if age<0:
			var t := 1.0+age/3.0 # 由金到红，最后合拢。
			var p := 41.0-12.0*t # 让植物脸留在警告中央。
			var tint := Color("ff405e") if age> -1.0 else Art.GOLD # 吊灯色阶。
			canvas.draw_arc(at,p,0,TAU,40,Art.INK,8.1,true)
			canvas.draw_arc(at,p,PI*0.5,PI*0.5+TAU*t,40,tint,5.1,true)
			for ray: int in range(-2,3): # 微型收音格栅。
				var v := Vector2(0,5+(2-absi(ray))*4.13) # 中间几道长一些。
				var bar := at+Vector2(ray*6,0) # 横向间隔。
				canvas.draw_line(bar-v,bar+v,Art.INK,5.2,true)
				canvas.draw_line(bar-v,bar+v,Art.IVORY,2.47,true)
		else:
			var t := age/0.91 # 回声只活不到一拍。
			var burst := 1.0-t # 收尾透明度。
			var center := at-Vector2(0,7) # 贴着地板。
			Art.gleam(canvas,center,127.0*burst,Art.IVORY)
			for ring: int in 2: # 两道声压波向外推开。
				var radius := 49.0+(113-37*ring)*(1.0-burst*burst) # 同心扩散。
				canvas.draw_set_transform(center,0,Vector2(1.0,0.49))
				canvas.draw_arc(Vector2.ZERO,radius,0,TAU,48,Color(1.0,0.75,0.43,burst),3.0+5.0*burst,true)
				canvas.draw_set_transform(Vector2.ZERO)
