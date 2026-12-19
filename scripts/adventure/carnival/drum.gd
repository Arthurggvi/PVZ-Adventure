## 彩排时，左边的显像管变成滚筒，右边的镜头被开闸时喷出来的蛋打中。
## 每台摄影机只算画框里的圆周碰撞，独立于场下的战斗、节目随机数和存档。
extends Node2D

## 玻璃蛋分成四种糖果色，真正开出来的是右下角的金星。
var _eggs := load("res://assets/adventure/carnival/rush/eggs.webp") as Texture2D
## 读秒的铅字、晕圈和星芒。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 两道玻璃窗内的动画以恒定物理步长采样。
const SLICE := 1.0/72.0
## 左边整柜，右边零星几个。
var loose := false
## 与上一拍相比的最大碰撞速度，拟音师取走之后清空。
var smack := 0.0
## 位置、速度、角度、半径分别紧排，整幕不需要生成子节点。
var _points := PackedVector2Array()
## 台口外侧有空气喷嘴，打开时从底部向上加速。
var _speeds := PackedVector2Array()
## 玻璃蛋的旋转角度。
var _spin := PackedFloat32Array()
## 每只球的碰撞半径。
var _radii := PackedFloat32Array()
## 音响柜计数窗上一次读到的数。
var _number := -1
## 距离最近一次倒数的时间，供震动回弹。
var _strike := 0.0
## 喷气扇相位，只在正式打开的幕内行走。
var _clock := 0.0
## 这次曝光还没有模拟完的时长。
var _left := 0.0
## 关闸后整台电机停止。
var _dump := false

## [param camera] 为真时只摆几颗挡镜头的球。第一帧才填球。
func install(camera: bool) -> void:
	loose = camera
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hide()

## [param dt] 为表演时间，[param mode] 选择开关，[param count] 和实际报数共用同一只计数器。
func advance(dt: float, mode: StringName, count: int) -> void:
	if mode not in [&"hopper",&"count",&"chute"]:
		if visible:
			hide()
			smack = 0.0
		return
	if not visible:
		show()
		_load()
	_dump = mode==&"chute"
	var call := count if mode==&"count" else 0 # 气泵不能重复点火。
	if call!=_number:
		_number = call
		_strike = 0.0
		for j: int in _points.size(): # 每次转盘经过齿轮槽，球群被向上抛。
			var side := signf(270.0-_points[j].x) # 放球时拨向出口。
			_speeds[j] = Vector2(side*(95.0+float((j*29)%227)),(-431.0-(j*177)%363) if not _dump else -175.0)
	_left += minf(dt,0.165)
	while _left>=SLICE:
		_left -= SLICE
		_strike += SLICE
		_clock += SLICE
		_step()
	queue_redraw()

## 每台摄影机都有一套固定装填图，不影响当场抽奖。
func _load() -> void:
	_points.clear()
	_radii.clear()
	_speeds.clear()
	_spin.clear()
	_clock = 0.0
	_left = 0.0
	_number = -1
	for i: int in (6 if loose else 18): # 主柜由六列、三层错落堆叠。
		_points.append(Vector2(43+(i%6)*91,190-floori(i/6.0)*75))
		_radii.append((28.0 if loose else 31.0)+(i*7)%13)
		_speeds.append(Vector2.ZERO)
		_spin.append(i*0.63-1.74)

## 半弹性接触。单次步进的最大位移小于最小球半径。上盖倾斜带动球群翻滚。
func _step() -> void:
	for i: int in _points.size(): # 先按当前重力与转盘速度自由运动。
		var v := _speeds[i] # 瓶内的水平气流有轻微延迟。
		var p := _points[i] # 圆心。
		var r := _radii[i] # 旋转与碰撞共用。
		var phase := 6.0*_clock+p.x*0.013 # 底部喷气方向从左向右扫。
		v.y += (1820.0+(1220.0 if _dump else 0.0))*SLICE
		if not _dump and p.y>163.0 and sin(phase)>0.28 and v.y>-11.0:
			v.y = -354.0-289.0*sin(phase)
			v.x += cos(phase)*263.0
		p += v*SLICE
		if p.x<r or p.x>540.0-r:
			v.x = (-0.8 if p.x>270 else 0.8)*absf(v.x)
			p.x = clampf(p.x,r,540.0-r)
		var bottom := 245.0 if not _dump else 540.0 # 开闸时整层掉出画框。
		if p.y<r-18.0 or p.y>bottom-r:
			smack = maxf(smack,absf(v.y))
			v.y = (-0.72 if p.y>110.0 else 0.84)*absf(v.y)
			p.y = clampf(p.y,r-18.0,bottom-r)
		if loose and not _dump:
			# 右机位的鱼眼罩顶在面前，玻璃蛋擦镜滚过，不在脸上半透明叠印。
			var edge := p-Vector2(230,106) # 中间为凸出的遮光罩。
			var guard := 72.0+0.80*r # 球壳在镜头边缘略有遮挡。
			if edge.length_squared()<guard*guard:
				var normal := edge.normalized() # 擦镜后按入射角反弹。
				p = Vector2(230,106)+normal*guard
				v -= normal*minf(0.0,normal.dot(v))*1.76
		_spin[i] += v.x*0.63*SLICE/r
		_points[i] = p
		_speeds[i] = v.limit_length(919.0)
	for i: int in _points.size(): # 两球质量相近，沿圆心连线修正穿透与回弹。
		for j: int in range(i): # 每对只算一次。
			var axis := _points[i]-_points[j] # 碰撞法线。
			var d := _radii[i]+_radii[j] # 允许的最小圆心距。
			if axis.length_squared()>=d*d:
				continue
			var length := maxf(0.001,axis.length()) # 避免重合时除零。
			axis /= length
			var push := axis*(d-length)*0.5 # 对半修正位置。
			_points[i] += push
			_points[j] -= push
			var speed := axis.dot(_speeds[j]-_speeds[i]) # 相互分离时只修正位置。
			if speed>0:
				smack = maxf(smack,speed)
				_speeds[i] += axis*0.87*speed
				_speeds[j] -= axis*0.87*speed

## 把玻璃柜、碰撞层、计数窗依次投到选择的屏幕里。
func _draw() -> void:
	if not loose:
		draw_rect(Rect2(0,0,540,220),Color("1e0a21"))
		for j: int in 9: # 后排橱窗里的固定样品。
			draw_texture_rect_region(_eggs,Rect2(-11+j*62,44+sin(j*3.0)*57,72,72),
					Rect2(j%2*627,floori(j/2.0)%2*627,627,627),Color(0.45,0.136,0.32))
	for j: int in _points.size(): # 前景蛋壳贴着两边框滑开。
		var center := _points[j] # 当前位置，不取画面时间重算。
		var r := _radii[j]*1.037 # 贴图含极细的空边。
		var tile := (j*3+floori(j/4.0)+(1 if loose else 0))%4 # 连续两层错色。
		draw_set_transform(center,_spin[j])
		draw_texture_rect_region(_eggs,Rect2(-r,-r,r*2,r*2),Rect2(tile%2*627,floori(tile/2.0)*627,627,627))
	draw_set_transform(Vector2.ZERO)
	if loose:
		return
	for i: int in 2: # 玻璃上沿斜过的两道白痕。
		draw_line(Vector2(73+i*61,0),Vector2(10+i*61,220),Color("fff5cb27"),57 if i==0 else 15)
	if _number==0 and not _dump:
		return
	var pop := 1.0-smoothstep(0.0,0.192,_strike) # 沿玻璃向观众撞来。
	var at := Vector2(270,111) # 左屏幕的出货孔。
	draw_set_transform(at,0.18*pop,Vector2.ONE*(1.0+0.6*pop))
	draw_circle(Vector2.ZERO,103,Art.INK,true,-1,true)
	draw_circle(Vector2.ZERO,96,Art.GOLD,false,5.0,true)
	draw_circle(Vector2.ZERO,87,Color("c60734") if not _dump else Art.INK,true,-1,true)
	for i: int in 20: # 每拍有一圈灯按顺序追亮。
		var bulb := Vector2.RIGHT.rotated(i*PI*0.1)*93.0 # 圆孔内沿。
		draw_circle(bulb,3.13,Art.IVORY if posmod(i+floori(_clock*16.0),4) else Art.RED,true,-1,true)
	if _number>0:
		Art.print_at(self,Vector2(7,-3),str(_number),166,Color("440720"))
		Art.print_at(self,Vector2(0,-9),str(_number),166,Art.IVORY,0,4)
	else:
		Art.halo(self,Vector2.ZERO,108.0,Color(1.0,0.53,0.21,0.82*pop))
	draw_set_transform(Vector2.ZERO)
