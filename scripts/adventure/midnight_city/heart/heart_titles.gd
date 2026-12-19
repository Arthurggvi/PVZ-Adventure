## 直播中可见的灯门、雨中飞溅与甲板上的爆破倒计时。所有坐标沿用实际战场。
extends Node2D

## 使用与地板同一组投影参数计算爆破边界。
const Deck:=preload("../city_deck_geometry.gd")
## 仅给可交互的五秒倒数排字。
const DIAL:=preload("res://assets/adventure/midnight_city/cinema/opus_serif.ttf")
## 每帧根据被锁定的活植物重建，铲除当帧就释放提示。
var _warnings:Array[Dictionary]=[]
## 由灯阵统一退场；此处只读其发光时长。
var _hits:Array[Dictionary]=[]
## 只在指尖与灯头的第一声瞬态使用。
var _signals:Array[Dictionary]=[]
## 场上计时，暂停不累积。
var _clock:=0.
## 节奏对光圈的瞬态增益。
var _kick:=0.
## 低画质不绘制次级碎片。
var _reduced:=false


## [param now] 为舞台时钟，[param low] 关闭辅助散射，[param beat] 是音乐与心跳的峰值。
func begin(now:float,low:bool,beat:float) -> void:
	_clock=now
	_reduced=low
	_kick=beat
	_warnings.clear()
	_signals.clear()


## 在 [param cell] 周围画出实际危险边界；[param point] 是植株脚点，[param left] 是剩余秒数，[param warning] 切换急促预警。
func warn(cell:Vector2i,point:Vector2,left:float,warning:float) -> void:
	_warnings.append({"rc":cell,"point":point,"left":left,"urgent":warning})


## 主动作从 [param hand] 传到 [param head]，按 [param index] 错开带 [param hue] 的第一点炫光。
## [param since] 是起拍后秒数，灯点间不绘制连接玩家的线。
func signal_lamp(hand:Vector2,head:Vector2,hue:Color,since:float,index:int) -> void:
	if _signals.is_empty() and since<.53:
		_signals.append({"at":hand,"tint":hue,"power":1.-smoothstep(.04,.53,since),"hand":true})
	var delta:=since-float(index%4)*.054 # 初动时由一侧依次打开灯闸。
	if delta>0. and delta<.39:
		_signals.append({"at":head,"tint":hue,"power":sin(PI*pow(delta/.39,.6)),"hand":false})


## 借用 [param bursts] 的命中列表，关灯后继续刷新直至最后一簇雨星熄灭。
func finish(bursts:Array[Dictionary]) -> void:
	_hits=bursts
	queue_redraw()


## 以 [param point] 为中心，用 [param hue] 与 [param power] 绘制一瞬横向的玻璃反光。
func _glint(point:Vector2,hue:Color,power:float) -> void:
	if power<.012:
		return
	var hot:=hue.lerp(Color.WHITE,.76) # 抛光玻璃的白热灯芯。
	var w:=1.+power*1.2 # 透明区不切断零强度的末梢。
	for i:int in range(3,0,-1): # 由外到内形成短距离亮晕。
		draw_circle(point,(3.+7.*i)*power,Color(hue,power*.12/i))
	draw_colored_polygon(PackedVector2Array([point-Vector2(55.*power,0.),point-Vector2(0.,w),
		point+Vector2(55.*power,0.),point+Vector2(0.,w)]),Color(hot,power*.79))
	draw_colored_polygon(PackedVector2Array([point-Vector2(w,0.),point-Vector2(0.,16.*power),
		point+Vector2(w,0.),point+Vector2(0.,22.*power)]),Color(hot,power*.91))
	draw_circle(point,2.6*power,Color(Color.WHITE,power),true,-1.,true)


## [param warning] 的四角在战斗投影坐标中裁切，避免误报出界的格子。铲掉其中一株只关闭对应的提示。
func _danger(warning:Dictionary) -> void:
	var rc:Vector2i=warning.rc # 格序为行、列。
	var x0:=maxi(rc.y-1,0) # 左侧第一条边。
	var x1:=mini(rc.y+2,Deck.COLUMNS) # 最右边界。
	var y0:=maxi(rc.x-1,0) # 远侧第一行。
	var y1:=mini(rc.x+2,Deck.ROWS) # 近侧最后一行。
	var sec:float=warning.left # 精确爆破时刻。
	var urgent:float=warning.urgent # 末两秒向粉红收束。
	var strong:=1.-smoothstep(.0,.58,1.-fposmod(sec,1.)) # 每秒一次读秒心跳。
	var key:=Color("cc7bff").lerp(Color("ff5896"),urgent) # 保留紫灯的色相标识。
	var bright:=key.lerp(Color.WHITE,.47) # 亮角比危险区边缘更清楚。
	var corners:=[Deck.grid_point(x0,y0),Deck.grid_point(x1,y0),Deck.grid_point(x1,y1),Deck.grid_point(x0,y1)] # 实际受击范围。
	for n:int in 4: # 边线中段淡出，保持子弹可见。
		var a:Vector2=corners[n] # 当前角点。
		var b:Vector2=corners[(n+1)%4] # 与下一个角点相接。
		draw_line(a,b,Color(key,.12+urgent*.24),1.,true)
		for f:float in [0.,1.]: # 短边朝相邻两侧伸展。
			var start:=a.lerp(b,f) # 由角向里绘制。
			var end:=start.move_toward(a.lerp(b,1.-f),13.+urgent*12.) # 原位加长，不覆盖其他格。
			draw_line(start,end,Color(key,.19+urgent*.16),5.,true)
			draw_line(start,end,Color(bright,.56+strong*.32),1.48,true)
	var p:Vector2=warning.point-Vector2(.0,73.) # 提示悬在植株头顶。
	var r:=12.3+1.4*strong # 一秒一次微小呼吸。
	var size:=17+roundi(strong*3.) # 用实际字面宽度校准居中。
	var label:=str(clampi(ceili(sec),1,5)) # 只显示玩家需要的剩余秒数。
	var advance:=DIAL.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x # 每个数字有自己的字宽。
	draw_circle(p,r+2.,Color("100b20",.89),true,-1.,true)
	draw_arc(p,r,-PI*.5,-PI*.5+TAU*fposmod(sec,1.),43,Color(bright,.97),1.57,true)
	draw_string(DIAL,p+Vector2(-advance*.5,size*.363),label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,Color.WHITE)


## 灯片迸出的雨水。每次命中 [param burst] 的运动相位由实际落点确定，完全不消耗战斗随机数。
func _impact(burst:Dictionary) -> void:
	var point:Vector2=burst.point # 破裂起点。
	var age:float=burst.time # 距离实际伤害发生的时间。
	var blast:bool=burst.kind==0 or burst.kind==5 # 紫灯破碎的范围最大。
	var gold:bool=burst.kind==2 # 伴舞逆光出场。
	var life:=age/(1.14 if blast else (.75 if gold else .59)) # 各类型有不同的衰减长度。
	if life>=1.:
		return
	var color:=Color("d664ff") if blast else Color("ffbc46" if gold else "4275ff") # 冲击外圈。
	if burst.kind==5:
		color=Color("ff9553")
	var core:=Color("fff9e4" if gold or burst.kind==5 else "bef2ff") # 中心的过曝点。
	var power:=pow(1.-life,2.) # 首次折射后迅速衰减。
	var phase:=point.x*.329+point.y*.134 # 空间位置决定不同方向的喷雾。
	if life<.22:
		_glint(point-Vector2(.0,9.),color,power*(1.-smoothstep(.03,.22,life)))
	for i:int in (7 if _reduced else (44 if blast else 19)): # 近景的水珠可以短暂划过演员轮廓。
		var seed:=float(i)*2.399+phase # 固定方位，避免随帧闪烁。
		var amp:=.38+.62*absf(sin(seed*4.321)) # 水珠速度差异。
		var progress:=clampf(life*(1.+.65*absf(cos(seed*1.91))),0.,1.) # 每一滴独立落地。
		if progress>=.98:
			continue
		var reach:=Vector2.RIGHT.rotated(seed)*amp*(167. if blast else 51.) # 落点沿路面的透视压缩。
		reach.y*=.46
		var height:=amp*(136. if blast else 75.) # 喷流的弹道高度。
		var v:=reach-Vector2(.0,height*4.*(1.-2.*progress)) # 位置对归一化时间的导数。
		var offset:=reach*progress-Vector2(.0,height*4.*progress*(1.-progress)) # 重力使顶点处的水滴缩短。
		if gold:
			offset.y-=progress*72.
			v.y-=72.
		elif not blast:
			offset.y-=progress*119.
			offset.x*=1.-progress
			v+=Vector2(-2.*reach.x*progress,-119.)
		var q:=point+offset # 雨珠最前端。
		var line:=v.limit_length(326.)*(.018+.024*amp) # 暴露时间内的实际位移。
		var tone:=core.lerp(color,.67*absf(sin(seed))) # 一小部分水珠反射白光。
		var opacity:=(1.-progress)*(.47+.5*amp) # 落地前没入飞沫。
		draw_line(q,q-line,Color(tone,opacity*.68),.48+amp*.77,true)
		draw_circle(q,.54+amp*.89,Color(core,opacity),true,-1.,true)


## 只绘制当帧照明的细节，不改动战斗状态。
func _draw() -> void:
	for spark:Dictionary in _signals: # 手势与灯闸同步。
		_glint(spark.at,spark.tint,spark.power)
		if spark.hand and not _reduced:
			for i:int in 8: # 从手上扬的短暂水珠。
				var v:=Vector2.RIGHT.rotated(_clock*.79+TAU*i/8.) # 环状散开。
				var dot_at:Vector2=spark.at+v*(1.-spark.power)*43. # 逐渐脱离手指。
				draw_line(dot_at,dot_at+v*6.,Color(spark.tint,spark.power),1.3,true)
	for item:Dictionary in _hits: # 伤害命中后的一小段消散。
		_impact(item)
	for item:Dictionary in _warnings: # 倒数在最后覆盖，保留操作窗口。
		_danger(item)
