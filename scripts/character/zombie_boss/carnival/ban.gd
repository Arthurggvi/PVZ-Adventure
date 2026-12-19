## 禁止回放。银幕自作主张重播绊倒的底片，转为一边仍在出丑、一边本人找导演，直至右屏被拆下。
extends "res://scripts/character/zombie_boss/carnival/turn.gd"

## 挂架和舞台共用的镜头。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 脱钩前最后一个实际姿态。
var hook := Transform3D.IDENTITY
## 正式柜体的场前投影。命中后纹理沿不规则裂口崩离。
var box := preload("res://scripts/character/zombie_boss/carnival/falling_screen.gd").new()
## 脱钩、脱手、击地三声分开。
const RIP := 10.19
## 预备姿势到此拍才放手。
const CAST := 15.76
## 落地时收掉回放并销毁右侧信号。
const HIT := 17.5
## 砸中三行五列。每一格只进入一次正式伤害流程。
const FOOTPRINT := Vector2i(3,5)
## 落点矩形的左上角。
var corner := Vector2i.ZERO
## 棋盘上的接触中心。
var crash := Vector2.ZERO
## 抬起的最后一帧，双手控制的箱体底边。
var carry := Vector2.ZERO
## 拆屏前，朝中间排快走的源深度。
var aisle := 0.0
## 只有真的飞出去的屏幕才从剧院缺席到散场。
var shattered := false

## 暂停回放也依然有完整素材。首次表演优先，打断后未拆毁的柜体仍然有机会被她拽回来。
func _open() -> void:
	length = 21.0
	stage.feeds.side = 1
	stage.feeds.protest = false
	stage.feeds.loop = 0.0
	stage.feeds.wide = true
	var fitting = stage.house.relay._fittings[1] # 右屏原本播的是全景机位。
	caller.add_child(box)
	box.prepare(fitting)
	aisle = host.global_position.y
	var middle := floori(game.board.extent.x*0.5) # 扛起屏幕后方不遮住种子卡和钟。
	if host.lane!=middle:
		host.boss_target_lane = middle
	var reach := (game.board.extent-FOOTPRINT).max(Vector2i.ZERO) # 把整个伤害矩形留在棋盘里。
	corner = Vector2i(rng.randi_range(0,reach.x),rng.randi_range(0,reach.y))
	crash = point(corner+Vector2i(1,2))
	stage.band.fx(&"rewind",-7.9,1.22)

## 震动、倒放、断索、砸屏均为一次性过帧事件。禁止以重播时钟再次命中。
func sample() -> void:
	if cue(0.0):
		_open()
	_mime()
	if cue(0.73):
		# 先看清屏里是谁，再对着导播小声纠正。观众的笑声要留在她说完之后。
		stage.mic.say(&"B33" if stage.desk.asked_for_replay else &"B18",8,true,[2.02])
	if cue(3.34):
		stage.feeds.protest = true
		stage.feeds.pop = 0.71
	if cue(5.44):
		stage.desk.cast.chorus(&"laugh",true)
	if cue(6.37):
		stage.band.fx(&"rewind",-10.3,0.77)
		stage.mic.say(&"B19",4,true,[1.38])
	if cue(9.32):
		stage.band.fx(&"snag",-5.1,1.0)
	if cue(RIP):
		# 两次制止都没人听。吊架扯断才抬高声音，两句之间留半拍换气。
		stage.mic.say(&"B02",9,true,[1.89])
		hook = stage.house.relay._fittings[1]._body.transform
		stage.feeds.torn = 1
		stage.feeds.yank = 0.0
		stage.band.fx(&"openwire",-9.1,0.91)
		punch(Vector2(1194,223),0.84)
	if beat<RIP:
		stage.feeds.yank = smoothstep(9.19,RIP,beat)
		return
	if beat<HIT:
		_carry()
	if cue(12.6):
		stage.band.fx(&"klaxon",-11.5,0.8)
	if cue(16.04):
		stage.mic.say(&"AC03",9,true,[0.92])
	if cue(CAST):
		stage.band.fx(&"through",-5.8,0.73)
		stage.band.fx(&"guywire",-8.4,0.53)
	if cue(HIT):
		shattered = true
		box.smash(rng)
		stage.feeds.protest = false
		stage.feeds.loop = -1.0
		strike(tiles(corner,FOOTPRINT),45000,CombatHitScope.PlantImpact.CRUSH)
		stage.band.fx(&"aftershock",-5.2)
		stage.desk.cast.chorus(&"silence")
		punch(crash,1.14)
	if beat>=HIT:
		box.scatter(beat-HIT)
	if cue(HIT+1.89):
		stage.band.fx(&"cough",-9.7,0.89)

## 中景只看她。舞台上故意留着另一个她的黑历史。
func _mime() -> void:
	if host.boss_target_lane>=0:
		var depth: float = manager.all_zombie_rows[host.boss_target_lane].zombie_create_position.global_position.y # 中心排。
		var step := smoothstep(0,2.78,beat) # 拐回台口。
		host.advance_boss_lane_change(manager,maxf(0,absf(depth-host.global_position.y)-absf(depth-aisle)*(1.0-step))+float(step==1.0))
	var key: StringName = &"hijack1" # 第一遍保持职业微笑。
	var offset := Vector2.ZERO # 重心和手全部按原画记位。
	var spin := 0.0 # 为扛起的重量逆向平衡。
	var press := 0.0 # 发力前的反向压身。
	if beat>=19.08:
		key = &"scrap4"
		press = 0.035*(1.0+sin(beat*PI*2.0))
	elif beat>=16.54:
		key = &"scrap3"
		offset.x = -82.0+54*smoothstep(18.7,19.08,beat)
		press = 0.19*(1.0-smoothstep(16.55,16.87,beat))
	elif beat>=CAST:
		key = &"scrap2"
		offset = Vector2(-92.0,-64*sin(PI*progress(CAST,16.54)))
	elif beat>=14.34:
		key = &"scrap1"
		spin = 0.087*smoothstep(14.37,15.51,beat)
	elif beat>=13.25:
		key = &"heave3"
		offset.x = -39
	elif beat>=12.48:
		key = &"heave4"
		offset.x = -19
	elif beat>=11.34:
		key = &"heave3"
		spin = sin(beat*8.9)*0.034
	elif beat>=10.2:
		key = &"heave2"
		press = 0.057*sin(beat*19.2)
	elif beat>=9.73:
		key = &"heave1"
		offset.x = 18*progress(9.73,RIP)
		spin = 0.034*sin(beat*29)
	elif beat>=9.34:
		key = &"hijack4"
		offset.x = -35*progress(9.34,9.73)
	elif beat>=8.83:
		key = &"hijack3"
		press = 0.043*smoothstep(8.83,9.34,beat)
	elif beat>=6.37:
		# 笑声停了，盯着导播等他照办。到「关掉」收口才屈膝抓屏。
		key = &"rancor1"
	elif beat>=3.14:
		key = &"hijack2"
		offset.y = -4.0*pow(maxf(0,sin(beat*10.0)),4.0)
	rig.put(key,offset,rig.HEIGHT,spin,Vector2(1+press,1-press),0.21 if key==&"scrap2" else 1.0)

## 手握箱体时对齐双手和屏幕下沿。脱手后在真实三维空间旋出背板，先掠过镜片再贴地。
func _carry() -> void:
	var hand := rig.star.to_global(rig.star.palm) # 屏体左支点。
	var other := rig.star.to_global(rig.star.glove) # 右支点。
	var lift := progress(RIP,11.12) # 挣脱吊架所花的时间。
	var free := progress(CAST,HIT) # 空中旋转一圈。
	if beat<CAST:
		carry = hand.lerp(other,0.5)
		carry.y = minf(carry.y,rig.star.to_global(rig.star.eyes).y-52)
		var tilt := clampf((other-hand).angle(),-0.31,0.29) # 两掌和原画之间的夹角。
		box.expose(hook,smoothstep(0,1,lift),carry,0.9+0.047*sin(beat*5.0),
			Vector3(-0.15+0.08*cos(beat*5.0),-0.33+0.142*sin(beat*2.3),-tilt),0.514)
	else:
		var u := smoothstep(0.0,1.0,free) # 翻转时继续向镜头靠近。
		var arc := sin(PI*free) # 远端回落压向棋盘。
		var at := carry.lerp(crash,free)-Vector2(74.0*arc,93.0*arc) # 砸向预告中心。
		var angle := Vector3(-0.16-0.68*u,-0.38+0.38*u+TAU*u,0.06+0.34*arc) # 先露出断电背板再翻回来。
		box.expose(hook,1.0,at,0.92+0.91*arc+0.097*u,angle,0.51*(1.0-u))

## 若被起哄打断，观众把还没砸到地上的屏幕递回去。已经碎掉的柜子直到谢幕都不复原。
func wrap() -> void:
	if is_instance_valid(box):
		box.hide()
		box.queue_free()
	if not shattered:
		stage.feeds.torn = -1
	if is_instance_valid(host) and is_instance_valid(manager) and host.boss_target_lane>=0:
		host.advance_boss_lane_change(manager,2400.0)

## [param canvas] 是前景棋盘。[param relay] 不把镜头再拍回自身。只有一次大警告，没有逐格文字。
func paint(canvas: Node2D, relay: bool) -> void:
	if relay:
		return
	if beat>10.11 and beat<HIT:
		var u := progress(10.11,HIT) # 红框向中心封口。
		var p := border(canvas,corner,FOOTPRINT,Art.RED,u) # 对应落点。
		var shade := 0.17+0.24*smoothstep(CAST,HIT,beat) # 临近地面时阴影变实。
		Art.oval(canvas,p,Vector2(174+57*u,62+42*u),Color(0.12,0.0,0.09,shade))
		for side: int in [-1,1]: # 两段相向的倒放三角。
			var tip := p+Vector2(side*25-24,0) # 所在半边。
			canvas.draw_colored_polygon(PackedVector2Array([tip,tip+Vector2(42,28),tip+Vector2(42,-28)]),Art.IVORY)
	elif beat>=HIT and beat<HIT+1.0:
		var power := 1.0-progress(HIT,HIT+1.0) # 闪光只在碎片后方。
		Art.gleam(canvas,crash,power*314)
		Art.halo(canvas,crash,power*387,Color("ffb06bcb"))
