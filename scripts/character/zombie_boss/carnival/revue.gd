## 台下场记。只推进一段主动作，反打在主动作结束后采样，绝不让摄影机重复造成伤害。
extends Node2D

## 一招有自己的拍数、预警和收招。
const Turn := preload("res://scripts/character/zombie_boss/carnival/turn.gd")
## 双机的每一格都能反投手上道具。
const Star := preload("res://scripts/character/zombie_boss/carnival/principal.gd")
## 按键到演员动作段的映射。只有本次压轴才会装入。
const ACTS := {
	&"mic": preload("res://scripts/character/zombie_boss/carnival/mic.gd"),
	&"overtime": preload("res://scripts/character/zombie_boss/carnival/overtime.gd"),
	&"ban": preload("res://scripts/character/zombie_boss/carnival/ban.gd"),
	&"swing": preload("res://scripts/character/zombie_boss/carnival/swing.gd"),
	&"knives": preload("res://scripts/character/zombie_boss/carnival/knives.gd"),
	&"menagerie": preload("res://scripts/character/zombie_boss/carnival/menagerie.gd"),
	&"broadside": preload("res://scripts/character/zombie_boss/carnival/broadside.gd"),
	&"juggle": preload("res://scripts/character/zombie_boss/carnival/juggle.gd"),
	&"quarrel": preload("res://scripts/character/zombie_boss/carnival/quarrel.gd")
}
## 当晚三段过场、两台摄影和舞台混音。
var stage: Node
## 场上唯一的首领。
var lead: ZB000Base
## 五只会笑的面具。
var seats := preload("res://scripts/character/zombie_boss/carnival/peanut_gallery.gd").new()
## 一份跨动作有效的入场券台账。停演时归还所有外加速度。
var troupe := preload("res://scripts/character/zombie_boss/carnival/troupe.gd").new()
## 短时钉痕属于地面，允许跨招，转场、谢幕和停演一并回收。
var pins := preload("res://scripts/character/zombie_boss/carnival/pins.gd").new()
## 两张独立反打的透片，只在现场有道具时重新曝光。
var stock: Array[Node2D] = []
## 当前动作，不与常驻剧场互相持有强引用。
var number: Turn
## 空值即待机。
var title: StringName
## 待机剩余拍数。
var rest := 0.0
## 上一次读到的唱片拍数，确保二倍速与物理暂停不重播攻击。
var _last_beat := 0.0
## 记录上一段结束前的行动倍率，慢动作恢复后可以重新对拍。
var _rate := 1.0
## 在脚步和机关之间保留不被受击打断的台词间隔。单位实秒。
var _breath := 0.0
## 两句之间吃到的总伤害，只用来决定表情，不进打断数。
var _bruise := 0
## 上一次受击的录音组。轻重交替时也避免两次连用同一声。
var _last_reply := &""
## 上次受击之后的实秒数，免得安静了几拍后才叫疼。
var _after := 0.0
## 真实战斗暂停以外的交战时间，单位战斗秒。
var elapsed := 0.0
## 剩下的主节目，到底以后重新洗牌。
var bill: Array[StringName] = []
## 上次登台名目，换轮不重样。
var previous: StringName
## 强制插播只在本拍结束后执行，避免伤害信号重入。
var _protest := false
## 本场倒彩已经引发过几次争吵，第一次复述骂声，后来就认出了起哄的人。
var disputes := 0

## [param show] 只在入场开始时调用。这里没有自己的场景时钟。
func install(show: Node) -> void:
	stage = show
	troupe.caller = self
	lead = show.lead
	stage.desk.rig.get_parent().add_child(self)
	seats.name = &"PeanutGallery"
	stage.house.add_child(seats)
	lead.hp_component.combat_health_lost.connect(_bruise_on_hit)
	hide()
	seats.hide()

## 镜头交给玩家后，分别给近摄和中景添一张透明前景。镜头切回时不重复分配。
func start() -> void:
	if stock.is_empty():
		for image: Star in stage.feeds.lenses: # 两台摄像机不同光轴，反投共享同一坐标。
			var overlay := Node2D.new() # 录像回放时这层不会重演手上的真道具。
			image.add_child(overlay)
			overlay.draw.connect(_insert.bind(overlay))
			stock.append(overlay)
	stage.feeds.props = _shoot
	visible = true
	seats.show()
	_last_beat = stage.band.needle.beat
	_breath = 3.6
	_after = 5.0
	# 首回按乐句，之后不放回地抽取。正常速度下首轮第十六拍的第三响正落在低音进入处。
	if lead.furious:
		bill.assign([&"ban",&"overtime",&"mic",&"knives",&"menagerie",&"swing",&"juggle",&"broadside"])
		# 摔疼了先找台下的目光。给后面重放留出发火的余地。
		stage.mic.say(&"B24",8,true,[1.27,1.99])
	else:
		bill.assign([&"broadside",&"knives",&"juggle",&"swing",&"menagerie"])
	_protest = seats.left>0
	_hold(6.0 if lead.furious else 3.46,true)

## [param minimum] 为收招后的最小空拍。[param bar] 让新节目踩到最近的小节起点。
func _hold(minimum: float, bar := false) -> void:
	var step := 4.0 if bar else 1.0 # 小节或最近一次踩点。
	var down: float = stage.band.needle.beat # 在谱的下一处空隙开演。
	var target := down+minimum/_rate # 倍速下不强迫多等一轮小节。
	var gap := fposmod(-target,step) # 回环整整四百拍，仍沿用同一个格点。
	if gap>step-0.12:
		gap -= step
	rest = maxf(0.0,minimum+gap*_rate)

## [param loss] 只用实际结算的伤害。免伤、过量伤害不帮玩家额外打断第二次。
func _bruise_on_hit(loss: int) -> void:
	if not visible or loss<=0 or lead.is_death:
		return
	if number!=null:
		number.hurt(loss)
	_bruise += loss
	_after = 0.0

## 只将空手的舞台坐标 [param point] 交给正在演的节目。未命中仍交还给原生输入。
func tap(point: Vector2) -> bool:
	return visible and number!=null and not _protest and not lead.is_death and number.tap(point)

## 一次独立的砸场算一张。最后一张升起来时屏幕必须让给和观众争吵的演员。
func heckle() -> void:
	if not visible or lead.is_death or seats.left>0.0:
		return
	var laugh := seats.snicker>=0.13 # 多人同格谢幕时面具逐个数，台下一起笑一次。
	_protest = seats.heckle()
	if laugh:
		stage.desk.cast.chorus(&"laugh",true)
		stage.band.fx(&"sceptre",-9.1,0.82+0.097*seats.count)
	stage.house.stalls.buck(lead.global_position,1.0)
	stage.feeds.pop = 0.83
	stage.house.relay.jolt(0.86)
	_breath = 2.68

## 插播前退场，回收此次主动作持有的判定和易伤。半血时已经获得的倒彩不清空。
func stop() -> void:
	hide()
	seats.hide()
	_end()
	pins.live.clear()
	stage.feeds.props = Callable()
	for overlay: Node2D in stock: # 旧画格不能留在新一段特写上。
		if is_instance_valid(overlay):
			overlay.hide()

## 散场时释放分散在布景与战场的两处节点，双机子片随各自机位销毁。
func retire() -> void:
	stop()
	troupe.check(true)
	if is_instance_valid(lead) and lead.hp_component.combat_health_lost.is_connected(_bruise_on_hit):
		lead.hp_component.combat_health_lost.disconnect(_bruise_on_hit)
	seats.queue_free()
	queue_free()

## 回收实物，异步召唤的演员由原生管理器继续结算。
func _end() -> void:
	if number!=null:
		number.wrap()
		number = null
	if is_instance_valid(lead):
		lead.vulnerable(false)
	seats.magic = false
	seats.exposed = false
	stage.feeds.wide = false
	stage.feeds.headroom = 0.0
	stage.feeds.yank = 0.0
	stage.feeds.protest = false
	stage.feeds.loop = -1.0
	stage.follow = Vector2.INF
	title = &""
	queue_redraw()

## 下一段高危动作，洗牌后不连续重复。被插播的动作不补发跳过的子弹。
func _draw_next() -> StringName:
	if bill.is_empty():
		bill.assign([&"broadside",&"knives",&"juggle",&"swing",&"menagerie"])
		if lead.furious:
			bill.append_array([&"overtime",&"mic"])
			if stage.feeds.torn<0:
				bill.append(&"ban")
		stage.desk.field.shuffle(bill)
		if bill.front()==previous:
			bill.push_back(bill.pop_front())
	previous = bill.pop_front()
	return previous

## [param action] 开始当拍出手，同时清空受击台词的积累。保留跨过起拍的 [param overlap] 拍。
func _begin(action: StringName, overlap := 0.0) -> void:
	_end()
	title = action
	number = ACTS[title].new()
	number.bind(self)
	_bruise = 0
	if title==&"quarrel":
		number.beat = seats.LENGTH-seats.left
	number.advance(overlap)

## 更新相对唱片的动作时钟。[param delta] 按实际倍速走，独立的 [param dt] 为实秒。
func advance(delta: float, dt: float) -> void:
	var down: float = stage.band.needle.beat # 支持特殊设备切换和音频环回。
	var distance := down-_last_beat # 循环点落在这个小节的中间。
	_last_beat = down
	if distance< -200.0:
		distance += 400.0
	if stage.band.needle.sheet==null or distance>maxf(1.23,dt*4.0) or distance<0.0:
		distance = dt*2.21
	_rate = clampf(delta/maxf(0.00001,dt),0.02,8.0)
	var motion := distance*_rate*lead.action_rate() # 外部动作减速只作用于她自己。
	elapsed += delta
	troupe.check()
	pins.advance(lead.arena,delta)
	_after += dt
	_breath -= dt
	if _after>=0.64:
		_bruise = 0
	var ended := seats.tick(delta if title==&"quarrel" else 0.0,dt,stage.band) # 幕间不空耗惩罚。
	if _protest or seats.left>0.0 and title!=&"quarrel":
		_argue()
	elif title==&"quarrel":
		number.advance(delta)
		if ended:
			_end()
			_hold(2.12)
	elif number!=null:
		number.advance(motion)
		if _protest:
			_argue()
		elif number.beat>=number.length:
			var bars := title in [&"broadside",&"knives",&"juggle",&"ban",&"overtime"] # 完整乐句交棒，追逐段接最近一拍。
			_end()
			_hold(1.69 if lead.furious or bars else 2.42,bars)
	else:
		rest -= motion
		stage.rig.stand(down)
		if rest<=0:
			if lead.tripped or stage.mic.words.line in [&"B23",&"B24"]:
				# 过半血的反应和复工致辞用实秒。战斗加速时给最后几个字留拍，期间没有易伤。
				_hold(0.25)
			else:
				_begin(_draw_next(),-rest)
	if lead.is_death:
		return
	seats.exposed = number!=null and number.exposed
	lead.vulnerable(seats.left>0.0 or seats.exposed)
	if _breath<=0.0 and _bruise>0 and stage.mic.room() and _fits_reaction():
		_bruised()
	queue_redraw()

## 五层插播从唱片脱开，八秒期间主动作不再推进。
func _argue() -> void:
	_protest = false
	if title==&"ban" and not number.shattered and not bill.has(&"ban"):
		bill.insert(mini(2,bill.size()),&"ban")
	pins.live.clear()
	_begin(&"quarrel")
	lead.vulnerable(true)
	_breath = 9.3

## 只给自由反应借麦。猜帽随时会被点开，拆屏、机关和砸麦另有对拍的叫声，保留其间的空白。
func _fits_reaction() -> bool:
	if title==&"juggle" and (number.interruptible() or number.miss>=0.0):
		# 观众屏息等她数完。失手可以打断报数，一直保留到三连响落下再把话筒交回去。
		return false
	if lead.tripped or title in [&"quarrel",&"menagerie",&"ban",&"overtime",&"mic"]:
		return false
	# 换招不会等语气词。至少留约四分之三实秒，免得刚开口就被下一个节目掐断。
	var margin := 1.7*_rate*lead.action_rate() # 倍速改变动作长度，口型和字幕仍按实秒走。
	if number!=null:
		return number.length-number.beat>=margin
	return rest>=margin or _can_complain()

## 第一段鼓点前不插长台词。其它连招的停顿允许把下一招推到稍后的重拍。
func _can_complain() -> bool:
	return number==null and rest>1.57 and previous!=&"broadside" and previous!=&"knives" and not previous.is_empty()

## 留出数小节空档才允许弹出下一句，剧烈受击的两个音型与轻微受击分开。
func _bruised() -> void:
	var pool: Array = [&"AC05",&"AC06"] # 快速受击不遮盖下一个节目开头。
	if _bruise>=850:
		pool = [&"AC07",&"AC08"]
	if _can_complain():
		# 红场留给她咽下疼痛的时间，保留原有硬直和攻击节拍，只给一声闷哼。
		if not lead.furious:
			pool = [&"B05",&"B03"] if _bruise<850 else [&"B06",&"B04"]
		_hold(maxf(rest,(7.52 if _bruise<850 else 10.1)*_rate))
	var pick := int(stage.desk.rng.randi_range(0,pool.size()-1)) # 选中上一句时换另一条，不多抽一次随机数。
	var reply: StringName = pool[1-pick] if pool[pick]==_last_reply else pool[pick] # 每档均有两种录法。
	var mood := 8 if reply in [&"B03",&"B04",&"B06",&"AC05",&"AC06"] else 9 # 轻伤先缩一下。
	if stage.mic.say(reply,mood):
		_last_reply = reply
	_breath = stage.desk.rng.randf_range(6.91,11.38)
	_bruise = 0

## [param image] 正在曝光；[param replay] 为真时退下手持道具。
func _shoot(image: Star, replay: bool) -> void:
	var overlay := stock[stage.feeds.lenses.find(image)] # 主机和反机的透视变换各自独立。
	overlay.visible = not replay and number!=null and number.handheld
	if overlay.visible:
		overlay.transform = stage.rig.star.global_transform.affine_inverse()
		overlay.queue_redraw()

## [param canvas] 的原点已映射到本体脚底，实物和两机眼神不会错位。
func _insert(canvas: Node2D) -> void:
	if number!=null and number.handheld and visible:
		number.paint(canvas,true)

## 渲染不修改随机种子，也不改变任何攻击或倒彩判定。
func _draw() -> void:
	pins.paint(self)
	if number!=null:
		number.paint(self,false)
