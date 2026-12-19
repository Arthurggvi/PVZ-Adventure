## 现场逐格取样的五人歌舞。只记台上过去三分之一秒的原画名和落脚点，换服装也不复制图集。
## 调度用左、右屏中的一块作为逆光的镜框式剧场。
extends Node2D

## 舞台灯色和演员共享的乐句谱。
const Rhythm := preload("res://scripts/adventure/carnival/rhythm.gd")

## 读取已经登记的原画、脚点和等身高度。
const Star := preload("res://scripts/adventure/carnival/performer.gd")
## 连同本格共九格，最滞后的倒影晚八格。
const HOLD := 9
## 未够九格的歌舞会由第一张姿态补齐。
var _strip: Array[StringName] = []
## 仅保存舞台横移和鞋底高度。
var _marks := PackedVector2Array()
## 最近一格的帧号，用以识别减速、加速与暂停。
var _last := -1
## 舞步前摄的镜头时间。
var _clock := 0.0
## 原色为红，翡翠色片使用青色的反光。
var _cyan := false
## 沿哪一边顺次落脚。
var _sign := 1
## 延迟曝光期间只借用现场演员持有的图集，不复制纹理。
var _costume: Array[Texture2D] = []

## 转场后一律从新鞋跟开始排。
func clear() -> void:
	_last = -1
	_strip.clear()
	_marks.clear()
	hide()

## [param artist] 为圆台上的本尊，[param now] 为现场秒数，[param beat] 是舞步拍号。
## [param reversed] 控制相位，[param active] 决定录完这格是否曝光。
## [param music] 决定剪影和纸张用色，左右屏同拍使用同一组滤色片。
func project(artist: Star, now: float, beat: float, reversed: bool, active: bool, music: Rhythm) -> void:
	visible = active and artist.visible and not artist.pose.is_empty()
	if artist.pose.is_empty():
		return
	var index := floori(24.0*now) # 跳帧时延伸上一张原画，不能把重心插值回半空。
	if _last!=index:
		var count := HOLD if _last<0 else clampi(index-_last,1,HOLD) # 按真实间隔填补曝光。
		var p := Vector2(artist.position.x-800.0,artist.position.y-324.0) # 保留实际弹跳高度和移动方向。
		for k: int in count: # 低帧率时仍保证最后一格跟上实物。
			var live := k==count-1 or _strip.is_empty() # 落点处换成新动作。
			_strip.push_front(artist.pose if live else _strip[0])
			_marks.insert(0,p if live else _marks[0])
		_strip.resize(HOLD)
		_marks.resize(HOLD)
		_last = index
	if visible:
		_costume = artist.costume
		_clock = floorf(beat*8.0)/8.0 if music.live else float(index)/12.0
		_cyan = music.filter==&"jade"
		_sign = -1 if reversed else 1
		queue_redraw()

## [param order] 以中央角色为零，两翼依次错开。脚下的影子由同一帧投到舞池。
func _dancer(order: int) -> void:
	var slot := (2+order*_sign)*2 # 八格延迟中穿插同一张画的两个曝光。
	var sheet: Array = Star.Drawings.POSES[_strip[slot]] # 现场动画的重心登记。
	var cel: Rect2 = sheet[1] # 在透明图集内的切口。
	var film := _costume[sheet[0]] # 此件戏服只读一张已经载入的贴图。
	var factor := (154.0-absf(order)*10.0)/float(sheet[3]) # 越靠两边处在越后排的位置。
	var frame := Rect2(-sheet[2],cel.size) # 以场上靴跟为零点。
	var shoe := Vector2(270+order*101,200-absf(order)*5) # 滞后人影各有一块独立的踏板。
	var mark := _marks[slot]*(factor*1.83) # 透视后的起跳和落点。
	var point := shoe+mark # 脸和帽子同在一格，无需骨骼。
	var ink := Color("200620") if not _cyan else Color("170929") # 黑紫剪影。
	var foil := Color("f94742") if not _cyan else Color("04ecec") # 异色套印。
	draw_set_transform(shoe+Vector2(mark.x,-mark.y*0.53),0,Vector2(factor,-factor*0.53))
	draw_texture_rect_region(film,frame,cel,Color(0.011,0.003,0.04,0.41))
	draw_set_transform(point+Vector2(-5*_sign,-1),0,Vector2.ONE*factor)
	draw_texture_rect_region(film,frame,cel,foil)
	draw_set_transform(point+Vector2(2.4*_sign,-3),0,Vector2.ONE*factor)
	draw_texture_rect_region(film,frame,cel,Color(2.9,3.05,2.74))
	draw_set_transform(point,0,Vector2.ONE*factor)
	draw_texture_rect_region(film,frame,cel,ink if order!=0 else Color(1.17,1.13,1.07))
	draw_set_transform(Vector2.ZERO)

## 五个人的跟台影子由当次印刷的套色决定。在日轮前保留干净轮廓。
func _draw() -> void:
	if _strip.size()<HOLD:
		return
	var paper := Color("ffdec3") if not _cyan else Color("ffeebf") # 中间的纸白。
	var wash := Color("ed0453") if not _cyan else Color("02d7db") # 剧灯的硬阴影。
	var well := Color("63072d") if not _cyan else Color("222267") # 后方四角。
	var screen := Rect2(0,0,540,220) # 长宽比和两块投影幕一致。
	draw_rect(screen,well)
	var sun := Vector2(270,156) # 染色日轮和发散线共轴。
	for ray: int in 11: # 刻意保留切换时的一两格转动。
		var rad := TAU*(ray+0.28*sin(_clock*PI*0.5))/11.0 # 以日轮为轴线。
		var a := Vector2.from_angle(rad)*412 # 由投影机硬切四边。
		draw_colored_polygon(PackedVector2Array([sun,sun+a,sun+a.rotated(0.29)]),wash)
	draw_circle(sun,164,paper)
	draw_arc(sun,174,0,TAU,86,paper,5,true)
	draw_rect(Rect2(0,181,540,44),wash)
	for i: int in 8: # 八条向观众倾斜的镜面反射。
		draw_line(Vector2(i*75-3,185),Vector2(i*119-157,232),paper,1.6,true)
	for i: int in [-2,2,-1,1,0]: # 从后排向台前剪影遮挡。
		_dancer(i)
