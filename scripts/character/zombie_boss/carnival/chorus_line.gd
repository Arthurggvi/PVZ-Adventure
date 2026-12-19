## 摄影机揪出第三排那个持签名的观众。翻到正面时全场一起举起主持人的脸。
## 这层只占包厢、舞台侧缘和最前排的空档，不在战斗格上盖东西。
extends Node2D

## 入场签名用的节目单和同一支签字笔。
const Autograph := preload("res://scripts/character/zombie_boss/carnival/autograph.gd")
## 面具的正反面。
const Seats := preload("res://scripts/character/zombie_boss/carnival/peanut_gallery.gd")
## 角灯、纸面和铜饰。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 今晚发行的恶作剧面具，轮廓在刘海和帽子上抠过。
var _smile := load("res://assets/adventure/carnival/rush/livemask.webp") as Texture2D
## 开场签字时用的背板。
var _plate := load(Seats.PLATES_PATH) as Texture2D
## 有多少人敢当面起哄。
var jeers := 0
## 上次翻牌后的真实秒数。
var _snicker := 0.0
## 歌曲的绝对拍位。
var _beat := 0.0
## 持票人的出镜时间。
var _stare := -1.0
## 翻面笑声在观众席中的进度，以拍计。
var _wave := -1.0
## 砸最后几下麦克风时有人先戴上她的面具。
var _chorus := 0.0
## 谁在向舞台上回照。
var _flash := -1

## 从 [param stage] 的真实倒彩计数和 [param show] 的返场调度取样。常态下不刷新空画布。
func cue(stage: Node, show: Node) -> void:
	var count: int = stage.acts.seats.count # 倒彩的实际层数。
	if count>jeers:
		_flash = -1 if count%2==0 else 1
		if count in [2,4]:
			stage.house.stalls.snapshot(_flash)
	jeers = count
	_snicker = stage.acts.seats.snicker
	_beat = stage.house.music.beat
	_stare = show.dispute
	_wave = show.wave
	var finale := smoothstep(16.0,19.04,show.hammer)*(1.0-smoothstep(22.8,23.33,show.hammer)) # 只在最后几下露出过道。
	var drop := smoothstep(207.94,208.51,_beat)*(1.0-smoothstep(211.78,213.03,_beat)) # 低音归来的头一小节。
	_chorus = maxf(finale,drop)*(1.0-show.quiet) if _stare<0.0 else 0.0
	visible = _stare>=0.0 or _chorus>0.0 or (jeers>0 and jeers<5 and _snicker<1.0)
	if visible:
		queue_redraw()

## 在 [param p] 处举起一张宽 [param size] 的签名照，沿 [param turn] 歪头。[param color] 随台下灯光转暖。
func _mask(p: Vector2, size: float, turn: float, color: Color) -> void:
	draw_set_transform(p,turn)
	draw_line(Vector2(0,0.39*size),Vector2(0,0.93*size),Color("4a172c"),5.0,true)
	draw_line(Vector2(0,0.4*size),Vector2(0,0.9*size),Color("e2ac7b"),2.0,true)
	draw_texture_rect(_smile,Rect2(-Vector2.ONE*size*0.5,Vector2.ONE*size),false,color)
	draw_set_transform(Vector2.ZERO)

## 签名照从右包厢探到光圈内，玩家能在她开口讨还之前认出那六笔。
func _fan() -> void:
	var jump := smoothstep(1.33,1.88,_stare) # 探出头。
	var fold := smoothstep(4.53,4.71,_stare) # 一听到还字，先往回缩。
	var slip := smoothstep(6.16,6.62,_stare) # 到公式化微笑出现前回到原位。
	var light := smoothstep(1.13,1.39,_stare)*(1.0-slip) # 先在最后一座亮一束光。
	var arrive := jump*(1.0-slip) # 近景留在侧台。
	var anchor := Vector2(1521,218).lerp(Vector2(1359,183),arrive) # 摄像师指定的包厢。
	anchor += Vector2(16*fold,17*fold+3.8*cos(_stare*7.4))
	var size := light*(55+137*arrive) # 从栏杆后面翻上来。
	if size<1.0:
		return
	draw_colored_polygon(PackedVector2Array([Vector2(1123,-31),Vector2(1186,-31),anchor+Vector2(71,11),anchor+Vector2(-51,57)]),Color(1.0,0.68,0.27,0.16*light))
	Art.halo(self,anchor,size*1.15,Color(1.0,0.42,0.14,0.83*light))
	var k := smoothstep(1.64,2.03,_stare)-smoothstep(0.0,0.35,_wave) # 被认出就拿签名面挡脸，再反过来笑。
	var angle := -0.21*arrive+0.095*sin(_stare*5.1)+fold*0.16 # 手抖。
	var flip := Vector2(maxf(0.037,absf(cos(k*PI))),1.0) # 侧面保留一线厚度。
	draw_set_transform(anchor,angle,flip)
	if k>0.5:
		Seats.face(_plate,self,Vector2.ZERO,3,size)
		draw_set_transform(anchor,angle,flip*size/735.0)
		for path: Array in Autograph.SEAL: # 签名和入场那支笔完全一样。
			Autograph._stroke(self,path,1.0)
	else:
		draw_texture_rect(_smile,Rect2(-Vector2.ONE*size*0.5,Vector2.ONE*size),false)
	draw_set_transform(Vector2.ZERO)

## 由右侧第三排开始，包厢之间稍迟几格；同一排名的笑脸朝同一个方向偏头。
func _draw() -> void:
	if _stare>=0.0:
		_fan()
	elif jeers>0 and jeers<5 and _snicker<1.0:
		var wink := sin(PI*smoothstep(0.0,0.83,_snicker)) # 一颗追光打在刚笑出来的那个人身上。
		var where := Vector2(800+728*_flash,94 if jeers<=2 else 222) # 第一声和第三声在不同楼层。
		Art.halo(self,where,91*wink,Color(1.0,0.49,0.18,0.72*wink))
		if jeers>=3 and wink>0.03:
			_mask(where,58.0*wink,0.24*_flash,Color("fff0dc"))
	if _wave<0.0 and _chorus<=0.0:
		return
	for side: int in [-1,1]: # 两翼错开半拍。
		for i: int in 11: # 六席在栏杆上，五席在乐池前沿。
			var front := i>=6 # 乐池窄边避开下方血条。
			var age := _wave-0.104*i-(0.32 if side<0 else 0.0) # 传过侧台，向观众漫开。
			var up := smoothstep(-0.04,0.26,age)*(1.0-smoothstep(6.32,6.69,_stare)) # 与营业微笑一同收下。
			if _wave<0.0:
				up = _chorus*(0.91 if front else 0.84)
			if up<0.05:
				continue
			var turn := sin(_beat*PI*0.5+0.47*i) # 反拍向同伴挑眉。
			var rise := absf(turn)*11.0 # 前排高度限制在底槽之内。
			var p := Vector2(800+side*(730+39*(i%3-1)),99+132*(i/3)+6*(i%2)) # 包厢灯罩下的脸。
			if front:
				p = Vector2(800+side*(760-(i-6)*91),881+65*(1.0-up)-rise)
			var size := (102.0 if front else 51.0)*up # 近景重叠远景。
			_mask(p,size,turn*0.26,Color("ffe6d8") if _wave>=0.0 else Color("f7877c"))
