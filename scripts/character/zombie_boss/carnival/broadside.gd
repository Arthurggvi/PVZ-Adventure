## 人间大炮。竖指、挥臂报数、台下五响。她在等第二轮，玩家若拆光炮车，她会白捂半天耳朵。
extends "res://scripts/character/zombie_boss/carnival/turn.gd"

## 记录实战中成功入场的炮车。停机、魅惑与破甲都有可能使预定的齐射落空。
var wagons: Array[WeakRef] = []
## 每轮第一声响的拍数。意外飞出的炮手不算第三响。
var bangs := [-1.0,-1.0]
## 竖指示意的拍点，发怒时提前两拍。
var pickup := 0.0
## 手指点到的落灯位置也是车轮第一次出现的位置。
var plates: Array[Vector2] = []

## 开场在安静的弦乐上给观众报数。灯还没落地，就先怕起来了。
func sample() -> void:
	if cue(0.0):
		pickup = 2.0 if red else 0.0
		length = 16.0-pickup
		handheld = true
		stage.mic.say(&"B11" if red else &"B10",6,true,[1.21,2.18] if red else [1.44,1.64])
		stage.band.fx(&"tap_mic",-12.2,1.37)
		stage.feeds.wide = true
	var t := beat+pickup # 表演谱上的原始拍数。
	if cue(2.0-pickup):
		stage.band.fx(&"click",-12.6,1.44)
	if cue(4.33-pickup):
		stage.band.fx(&"sling",-9.1,1.14)
	if cue(5.0-pickup):
		stage.band.fx(&"boot",-7.8,1.22)
		stage.feeds.pop = 0.83
		stage.house.impact = 0.72
	if t<6.49:
		_point(t)
	if cue(6.0-pickup):
		_open()
	_shots()
	if t>=6.49:
		_react(t)

## [param t] 按领拍的指尖拉到头顶，再用靴跟压住第五拍。
func _point(t: float) -> void:
	var key: StringName = &"orders1" # 空掌讨掌声。
	var offset := Vector2.ZERO # 踩稳后只有身形发生位移。
	var scale_y := 1.0 # 反向预备和踩实后的回弹。
	if t>=5.39:
		key = &"cueball1"
		offset.x = -19
	elif t>=5.0:
		key = &"orders4"
		scale_y = 0.91+0.09*progress(5.0-pickup,5.39-pickup)
		offset.x = -14
	elif t>=4.74:
		key = &"cueball4"
	elif t>=4.24:
		key = &"cueball3"
		offset.x = 24
		scale_y = 1.04
	elif t>=3.81:
		key = &"cueball2"
	elif t>=2.94:
		key = &"orders3"
		offset.x = 12
	elif t>=1.89:
		key = &"orders2"
	else:
		scale_y = 1.0-0.037*pow(maxf(0.0,cos(t*TAU)),2.0)
	rig.put(key,offset,rig.HEIGHT,0.0,Vector2(2.0-scale_y,scale_y))

## 每行各算自己的末格，梯形地板的前后两排并不对齐。两次紧急发射由演员原有动作负责。
func _open() -> void:
	var tier := host.encounter_summon_tier(&"tier4") # 主线和乱流各自的出场等阶。
	for row: int in game.board.extent.x: # 每行叫一位炮手，不拿空行替代失约的演员。
		var edge := -INF # 对斜边和个别缺格取实际最右地面。
		var foot := Vector2.ZERO # 把车轮落到出生点，直接进入第一轮瞄准。
		for cell: PlantCell in game.board.row_cells(row): # 实际开放地面。
			var spot := cell.get_spawn_global_position() # 车轮踏板中心。
			if spot.x>edge:
				edge = spot.x
				foot = spot
		if not is_finite(edge):
			continue
		var actor: Zombie000Base = caller.troupe.invite(host,CharacterRegistry.ZombieType.Z057CarnivalCannon,
			row,edge,tier,1.23 if red else 1.0,4.0) # 红场催快前两响。
		if actor!=null:
			plates.append(foot)
			wagons.append(weakref(actor))
	if not plates.is_empty():
		stage.band.fx(&"trapfloor",-7.6,1.11)
		punch(plates[floori(plates.size()*0.5)],0.64)

## 只在真有小鬼成功出膛时吓一跳。同一排被控制后延迟发射不重复做全场震动。
func _shots() -> void:
	for ref: WeakRef in wagons: # 断轴和退场后的炮手可以不再存在。
		var actor := ref.get_ref() as Zombie000Base # 车内保留表演完毕的总次数。
		if not is_instance_valid(actor):
			continue
		for i: int in 2: # 只抓连演的两响。
			if bangs[i]<0.0 and actor._shots>i:
				bangs[i] = beat
				stage.band.fx(&"buckling",-10.6,1.07 if i==0 else 0.86)
				stage.feeds.pop = 0.91
				punch(actor.global_position,0.78)
				if i==1:
					stage.desk.cast.chorus(&"laugh",true)

## [param t] 留出捂耳、跳起、偷看的停格。第二次偷看比第一次久。
func _react(t: float) -> void:
	var key: StringName = &"bangbang1" # 双手比到耳边。
	var up := 0.0 # 离地高度。
	var squash := 0.0 # 落地压扁量。
	var jump := false # 腾空原画已经含收腿。
	var since: float = beat-maxf(bangs[0],bangs[1]) # 第一次响起前用等待表情。
	if t>=7.32:
		key = &"bangbang2"
	if bangs[0]>=0.0 and since<1.06:
		key = &"bangbang3"
		jump = true
		up = 38.0+69.0*sin(PI*since/1.06)
	elif bangs[0]>=0.0 and since<1.53:
		key = &"bangbang2"
		squash = 0.17*(1.0-smoothstep(1.06,1.53,since))
	elif t>=14.49:
		key = &"orders2" if red else &"orders1"
	elif t>=10.96 or bangs[0]>=0.0:
		key = &"bangbang4"
	if cue(11.98-pickup) and bangs[0]<0.0:
		stage.mic.say(&"B31",9)
	rig.put(key,Vector2(19,-up),rig.HEIGHT,0.0,Vector2(1+squash,1-squash),0.29 if jump else 1.0)

## [param canvas] 播放指尖小灯与出场脚灯。[param relay] 镜头只收指尖，脚灯仅在棋盘有效。
func paint(canvas: Node2D, relay: bool) -> void:
	var t := beat+pickup # 送客入场的指尖跃光。
	if t>=1.9 and t<6.16:
		var tip := rig.star.to_global(rig.star.palm) # 指尖随每格原画换握点。
		var flare := 0.31+0.69*pow(maxf(0.0,cos((t-0.03)*PI)),6.0) # 半音符强弱。
		Art.halo(canvas,tip,34*flare,Color("ffcf729a"))
		Art.gleam(canvas,tip,15*flare)
	if relay:
		return
	for p: Vector2 in plates: # 入场擦掉地上印的光圈，让位于炮车自己的着陆标。
		var u := progress(6.0-pickup,6.84-pickup) # 第一次警告音前散开。
		if u>=1.0:
			break
		var color := Color(1.0,0.79,0.36,1.0-u) # 五处灯口不同时铺满棋盘。
		var size := 56.0+47.0*u # 斜台方向压短光圈。
		canvas.draw_set_transform(p,0.0,Vector2(1.0,0.24))
		canvas.draw_arc(Vector2.ZERO,size,0.0,TAU,36,color,5.0,true)
		canvas.draw_set_transform(Vector2.ZERO)
		for side: int in [-1,1]: # 踏板两端射光。
			Art.gleam(canvas,p+Vector2(side*size,-84*u),21.0*(1.0-u))
