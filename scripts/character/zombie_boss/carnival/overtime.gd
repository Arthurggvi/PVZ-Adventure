## 六路节目抢一个直播间。遥控器卡住后，她能看见和玩家完全相同的预警，也在相同的格子里挨打。
extends "res://scripts/character/zombie_boss/carnival/turn.gd"

## 下层仍从原节目台调出相同的机械和判定。
const Fly := preload("res://scripts/adventure/carnival/machinery.gd")
## 节目名、我方／敌方／主持人伤害、幸存时的事故原画、出膛和落点音。
const BANKS := {
	&"knife": [45000,45000,4800,&"mishap1",&"blade",&"nail"],
	&"ice": [900,1800,2600,&"mishap2",&"hail",&"rime"],
	&"cup": [24000,24000,6800,&"mishap3",&"guywire",&"trapfloor"]
}
## 前三回依旧是玩家认得出的次序，后三回重新抽签，每种恰好出现两次。
var programme: Array[StringName] = [&"knife",&"ice",&"cup"]
## 暖场之后每小节第一拍拍下一个按钮，第三拍出手，第四拍落地。
const START := 4.0
## 沿用机关内部的秒表。一拍的变化按当下音乐进度积分，暂停、冻结、减速都不会提前落地。
const PERIOD := 0.45
## 集火使她在出膛前犹豫，横移失败。
const FLINCH := 2350
## 舞台共用的预警、飞行与落地动画。
var loft: Fly
## 当前被夹在遥控器里的节目序号。
var slot := -1
## 每个机位从标记到出膛，单独计算净受击。
var pain := 0
## 每三次中一次会自己绊脚。集火还能迫使其余几次失误。
var clumsy := PackedInt32Array()
## 上一个落点时她是否结结实实挨了一下。
var flattened := false
## 已锁定的出发格、逃跑地点与下一组真正起跳的位置。
var mark := Vector2i.ZERO
## 她在出手前选中的就近安全格。被击退至原位时与 [member mark] 重合。
var exit_to := Vector2i.ZERO
## 最初从右台侧走上棋盘，结束时用同一条路退场。
var home := 0.0

## 分配机关，准备两处必然的事故，不重播同一个节目转场。
func _open() -> void:
	length = 30.0
	home = host.boss_home_x
	loft = stage.desk.rig
	var second: Array[StringName] = programme.duplicate() # 只洗后半场。
	field.shuffle(second)
	if second[0]==programme.back():
		second.reverse()
	programme.append_array(second)
	clumsy.append(rng.randi_range(0,2))
	clumsy.append(rng.randi_range(3,5))
	mark = Vector2i(host.lane,maxi(0,game.board.extent.y-3))
	exit_to = mark
	stage.feeds.wide = false
	stage.band.fx(&"test",-11.0,0.87)

## 仅在两拍的预警窗内接受 [param loss]，自己的机关也不会替下一次判定垫伤害。
func hurt(loss: int) -> void:
	if slot>=0 and not loft.moving and loft.landed<0.0:
		pain += loss

## [param mode] 为原节目类型。她的脚下必有一个落点，飞刀另外撒开七格。
func _underfoot(mode: StringName) -> Array[Vector2i]:
	if mode==&"knife":
		var spread := field.scatter(8) # 不放回抽取。
		if not spread.has(mark):
			spread[0] = mark
		return spread
	var size := Vector2i(2,4) if mode==&"ice" else Vector2i(2,2) # 奖杯必须按行保存四角。
	var shift := Vector2i(rng.randi_range(0,size.x-1),rng.randi_range(0,size.y-1)) # 人不总在正中。
	var corner := (mark-shift).clamp(Vector2i.ZERO,game.board.extent-size) # 贴边时也不越出棋盘。
	return tiles(corner,size)

## 从标记里找同一行的空隙。返回值为可以赶到的最近一格，优先向左跑，避免连续挤到出台口。
func _escape() -> Vector2i:
	if slot in clumsy or pain>=FLINCH:
		return mark
	var sign_x := -1 if mark.y>floori(game.board.extent.y*0.5) else 1 # 交替往中间和墙角跑。
	for jump: int in range(1,4): # 跨过一小段冰区。
		for side: int in [sign_x,-sign_x]: # 主方向不通才能回头。
			var choice := mark+Vector2i(0,side*jump) # 她也只能站在合法格。
			if game.board.cell_at(choice)!=null and not loft.cells.has(choice):
				return choice
	return mark

## [param order] 为从零开始的一小节节目。先标记、再横移、最后按双方真实位置结算一次。
func _arm(order: int) -> void:
	slot = order
	pain = 0
	flattened = false
	mark = exit_to
	loft.mark(programme[slot],_underfoot(programme[slot]),2*PERIOD)
	stage.band.fx(&"pricegun",-10.2,1.0+slot*0.073)
	stage.feeds.pop = 0.63

## 结算当次节目，自己吃到伤害时只赠一张面具，已经死亡的演员不再加演。
func _impact() -> void:
	var bank: Array = BANKS[programme[slot]] # 取回与同场节目一致的数值和拟音。
	var result := field.strike(bank[0],bank[1]) # 先让双方棋子分摊同一个事故。
	loft.hit()
	loft.crowned = result.x>0
	punch(loft.focus,1.0 if programme[slot]==&"cup" else 0.76)
	stage.band.fx(bank[5],-8.7,0.79+0.092*slot)
	var cell := game.board.cell_at_ground_point(host.global_position,host.lane) # 用脚点判定，不能靠原画高矮逃过一劫。
	if cell==null or not loft.cells.has(cell.row_col) or game._round_end_claimed:
		return
	var health := host.hp_component.curr_hp # 真正造成伤害才有笑声和倒彩。
	host.be_attacked_bullet(bank[2],BulletRegistry.AttackMode.Real,true,false)
	flattened = health>host.hp_component.curr_hp
	if flattened and not host.is_death:
		caller.heckle()
		stage.band.fx(&"squash",-7.6,0.82+0.08*slot)
		if slot>0 and stage.mic.room():
			stage.mic.say(&"AC07" if programme[slot]==&"cup" else &"AC08",8)

## 第一拍特意让观众看到大红按钮，第二拍摁到底，第三拍先看镜头才开始甩锅。
func _remote() -> void:
	var cel: StringName = &"clicker1" # 手指放在按钮旁，先装无辜。
	var crush := sin(PI*progress(1.04,1.58)) # 按钮到底时肘肩一起压低。
	if beat>=3.07:
		cel = &"clicker4"
	elif beat>=1.82:
		cel = &"clicker3"
	elif beat>=1.03:
		cel = &"clicker2"
	var rattle := sin(beat*29.0)*smoothstep(3.02,3.51,beat) # 后半拍手抖。
	var scuttle := smoothstep(3.17,4.0,beat) # 落入第一组射程。
	host.global_position.x = lerpf(home,rake.foot(mark).x,scuttle)
	rig.put(cel,Vector2(3.4*rattle,-38*sin(PI*scuttle)),rig.HEIGHT,
		0.029*rattle,Vector2(1+0.068*crush,1-0.09*crush),1.0-0.86*sin(PI*scuttle))
	if cue(1.19):
		stage.band.fx(&"clutch",-7.2,1.29)
		stage.band.fx(&"zap",-9.4,0.84)
		stage.feeds.pop = 0.91
	if cue(1.82):
		stage.band.fx(&"turncoat",-12.6,1.47)
	if cue(2.11):
		stage.mic.say(&"B20",9,true,[1.42,1.84])
	if cue(3.18):
		stage.band.fx(&"squeak",-9.2,1.42)
		stage.feeds.wide = true

## [param phase] 为局部拍数。被打断时原地发抖，没被打断的斜冲留到落地前一刻才停。
func _flee(phase: float) -> void:
	var skid := smoothstep(2.02,2.83,phase) # 横移和脚部投影同时到位。
	var move := mark!=exit_to # 被集火打断时不能播放成功闪避。
	host.global_position.x = lerpf(rake.foot(mark).x,rake.foot(exit_to).x,skid)
	var hop := sin(PI*skid) if move else 0.0 # 最大离地高度约半格。
	var key: StringName = &"fluster1" # 先撇开眼睛。
	var side := 1.0 # 往反面跑时把整张表演格一起翻转，手、眼和唇片保持同向。
	var lean := 0.0 # 立定后还想收回一只脚。
	if phase>=2.0 and move:
		key = &"fluster3" if phase<2.65 else &"fluster4"
		side = -1 if exit_to.y>mark.y else 1
	elif phase>=0.97:
		key = &"fluster2"
		lean = 0.021*sin(beat*24.0)
	rig.put(key,Vector2(0,-43*hop),rig.HEIGHT,lean,Vector2(side,1.0),1.0-0.89*hop)

## 落下去的奖杯举起来时，露出里面的人。留出彻底静止的一格给双屏笑点。
func _freeze() -> void:
	var key: StringName = BANKS[programme[slot]][3] if flattened else &"fluster1" # 冻住、扣住、钉住。
	var squish := float(flattened)*(1.0-smoothstep(0.0,0.31,beat-START-slot*4.0-3.0)) # 一个落地挤压之后立即停格。
	rig.put(key,Vector2.ZERO,rig.HEIGHT,0,Vector2(1.0+0.16*squish,1.0-0.23*squish))
	stage.feeds.wide = false

## 最后一格垂头丧气地走回去，脚步跟乐曲的八分音符。
func _retreat() -> void:
	var amount := smoothstep(28.0,30.0,beat) # 两拍爬回原来的位置。
	host.global_position.x = lerpf(rake.foot(exit_to).x,home,amount)
	rig.put(&"mishap4",Vector2(0,-5*absf(sin(TAU*beat))),rig.HEIGHT,0.018*sin(PI*beat))
	if cue(28.03):
		stage.mic.say(&"B27",8,true,[1.41])
	if floori((beat-28.0)*2)>floori((last-28.0)*2):
		stage.band.fx(&"step",-11.6,0.74)

## 每个跨拍事件只结算一次。先确定她能否到达旁边的格子，再结算真实落点。
func sample() -> void:
	if cue(0.0):
		_open()
	if beat<START:
		_remote()
		return
	if last>=0.0:
		loft.advance((beat-last)*PERIOD)
	if beat>=28.0:
		_retreat()
		return
	var i := floori((beat-START)/4.0) # 当前开关。
	var down := START+4.0*i # 第一拍。
	if slot!=i:
		_arm(i)
		stage.feeds.wide = true
	if cue(down+2.0):
		exit_to = _escape()
		loft.release(PERIOD,Vector2(800,144))
		stage.band.fx(BANKS[programme[i]][4],-8.5,0.83+i*0.061)
	if beat<down+3.0 or cue(down+3.0):
		_flee(beat-down)
	if cue(down+3.0):
		_impact()
	if beat>=down+3.0:
		_freeze()

## 倒彩、结算或中途抢镜都要立即撤销未落地的机关及其覆盖层。
func wrap() -> void:
	if is_instance_valid(loft):
		loft.clear()
	if is_instance_valid(host) and host.is_inside_tree():
		host.global_position.x = home
