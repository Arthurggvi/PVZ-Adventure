## 双屏共用的节目母带，实际镜头与实时脸部另在同一离屏画布取样，不再挂标题牌。
extends Node2D

## 印刷字和共享道具。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 计算投影后屏幕上各机关的实际坐标。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 滚轮抽中主持人时沿用她的正式表情。
const Actor := preload("res://scripts/adventure/carnival/performer.gd")
## 取自本工程实际展示场景的演员照片。
var _cast := load("res://assets/adventure/carnival/house/bills.webp") as Texture2D
## 导播夹错的起床照，只用舞台原画。
var _morning := load("res://assets/adventure/carnival/rush/toothpaste.webp") as Texture2D
## 假通讯录逐格打出联系人，下一页却是她自己的起床照。没有真实输入或设备访问。
const HISTORY := "王师傅　语音"
## 原生群演底片的索引与节目轮带分开。零专指主持人。
const STOCK := [1,2,3,4,5,6,7,8,9,10,16,19,22,24,25,23]
## 只把本场可能出现的面孔卷进滚轮，追悼会也使用同一册照相簿。
const ORDER := [1,52,3,53,5,54,25,55,4,56,6,57,8,58,2]
## 台下原画的近景取框，不能只看见道具认不出本尊。
var _players := {
	52:[load("res://assets/adventure/carnival/rush/parcel.webp") as Texture2D,Rect2(346,21,201,201)],
	53:[load("res://assets/adventure/carnival/rush/coaster.webp") as Texture2D,Rect2(316,20,157,157)],
	54:[load("res://assets/adventure/carnival/rush/flyer.webp") as Texture2D,Rect2(324,161,157,157)],
	55:[load("res://assets/adventure/carnival/rush/bull.webp") as Texture2D,Rect2(61,16,181,181)],
	56:[load("res://assets/adventure/carnival/rush/atlas.webp") as Texture2D,Rect2(74,96,258,258)],
	57:[load("res://assets/adventure/carnival/rush/punch.webp") as Texture2D,Rect2(39,40,181,181)],
	58:[load("res://assets/adventure/carnival/rush/paparazzo.webp") as Texture2D,Rect2(46,30,177,177)],
	25:[load("res://assets/adventure/carnival/rush/penny.webp") as Texture2D,Rect2(199,197,174,174)],
}
## 天气频道的四块手持牌和舞台滑轨共用一张底片。
var _almanac := load("res://assets/adventure/carnival/house/almanac.webp") as Texture2D
## 左屏岛图只保留天气图标和两字预告，嘉宾只从字幕听她讲插科打诨。
var _map := load("res://assets/adventure/carnival/rush/barometer.webp") as Texture2D
## 四张会惹事的气象道具。第一列指定图集位置。
const FORECAST := {&"fog":[0,"大雾"],&"ice":[1,"冰雹"],&"wind":[2,"顺风"],&"sun":[3,"晴朗"]}
## 爵乐厅的嵌金字幕框。只在主持人念到临时改的奖名时套印朱墨。
var _medal := load("res://assets/adventure/carnival/rush/medal.webp") as Texture2D
## 开转后每只滚筒距离锁定的累计秒数。
const STOPS := [0.96,1.53,2.35]
## 玻璃开口比例。两侧各裁五十点，等比保留人脸与滚筒的每一格。
const SIZE := Vector2(540,201)
## 预报整张纸板按屏幕宽度排版，云朵吐出的冰雹也从这个坐标系定位。
const MAP_FRAME := Transform2D(Vector2(0.84,0),Vector2(0,1),Vector2(2,0))
## 只借用剧院的事故胶片，节目结束立刻归还。
var plate: Texture2D
## 拍下的候选人用同一底片上的局部画幅表示，撤离也保留原来那一张。
var nominees: Array[Rect2] = []
## 当前频道。控制信号故障时只切换上屏，不影响真实世界的战斗。
var channel := &"live"
## 六个印刷字，七为按下，八为照片，再往后是临时贴上去的一条黑胶带。
var page := 0
## 与三只卷轴一一对应的翻面数，主持人自抽时才亮。
var caught := 0
## 名牌翻页的时间，切大屏机位不影响现场的翻字节拍。
var credit_age := 0.0
## 嘉宾介绍的临时凸版。只有换字才拨动一次机械轴。
var guest_card := &"":
	set(value):
		if value!=guest_card:
			credit_age = 0.0
		guest_card = value
## 现场唯一可抢上屏的数字。没有实际读数时，两台都留给表演。
var _bulletin := ""
## 录播背景材质。
var _glass: ShaderMaterial
## 追悼会只给剧照层褪色。
var _silver := ShaderMaterial.new()
## 只在替身说话时把真人同步的嘴片拨给它。
var cardboard := 0
## 四分屏式售价与包邮戳分两次上镜，出戏即清空。
var price := 0
## 本镜经过的节目秒数。
var age := 0.0
## 统一的表演时钟。
var clock := 0.0
## 红眼换景后使用紫红色背景。
var late := false
## 滚筒终点的三个物种。
var reels: Array = []
## 滚筒从左到右锁止的数量。
var stopped := 0
## 记录棘爪锁上的真实时间，掉帧后仍显示回冲。
var _locked := [0.0,0.0,0.0]
## 讣告演员编号。
var obituary := 1
## 死者本人来迟了时，照片会先从相框里溜走。等于零时端坐不动。
var vacate := 0.0
## 预报晴天时，镜头先从地图里把婚车开上舞台。
var motorcade := -1.0
## 天气局当前预告。
var forecast := &""
## 压轴读秒的数字。
var count := 0
## 带有惊叫、失态等表情的推近倍率。
var zoom := 1.0
## 重拍期间换整幅极端表情，和普通唇片互斥。
var accent := false
## 声表机械指针的当前行程。未录音时只依口型开合排练强弱，啸叫拍撞到最右端。
var meter := 0.0
## 掌声继电器。零为听筒，第一挡未接通，第二挡有观众响应。
var help := 0
## 现场赔偿条款的红印从拍桌那一格开始，零表示合同还没有盖章。
var seal := 0.0
## 滚屏故障强度，手拍电视机也可触发。
var glitch := 0.0
## 使用本场道具，绘制时不再查找纹理或向脚本常量挂图。
var _scenery := Art.new()
## 滚轮中的主持人近景和现场演员用相同的表情页。
var _faces := load(Actor.FACES_PATH) as Texture2D
## 屏幕节目使用的靶盘原画。
var _roundel := load("res://assets/adventure/carnival/rush/roundel.webp") as Texture2D
## 屏幕节目使用的礼炮原画。
var _fanfare := load("res://assets/adventure/carnival/rush/fanfare.webp") as Texture2D
## 屏幕节目使用的百合花原画。
var _lilies := load("res://assets/adventure/carnival/rush/lilies.webp") as Texture2D
## 屏幕节目使用的婚车原画。
var _honeymoon := load("res://assets/adventure/carnival/rush/honeymoon.webp") as Texture2D
## 屏幕节目使用的电话转盘原画。
var _rotary := load("res://assets/adventure/carnival/rush/rotary.webp") as Texture2D
## 屏幕节目使用的掌声原画。
var _applaud := load("res://assets/adventure/carnival/rush/applaud.webp") as Texture2D

## 片源和字体同属场景，退场时没有常驻的离屏视口。
func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_silver.shader = preload("res://scripts/adventure/carnival/obituary.gdshader")
	var field := ColorRect.new() # 网点和转场测试信号。
	field.show_behind_parent = true
	_glass = Art.gel(field,preload("res://scripts/adventure/carnival/on_air.gdshader"),Rect2(Vector2.ZERO,SIZE))
	add_child(field)
	tune(&"live")

## 传入 [param code] 的实况台词编号和 [param figure] 的现场读数；终幕通用反应保留普通台标。
func news(code: StringName, figure: float) -> void:
	match code:
		&"R01",&"R02",&"R09",&"R10",&"R27",&"R28":
			_bulletin = "× %d"%figure
		&"R07",&"R08",&"R11",&"R12":
			_bulletin = "−%d"%figure
		&"R13",&"R14",&"R15",&"R16":
			_bulletin = str(int(figure))
		&"R23",&"R24":
			_bulletin = "%.1f 秒"%figure
		&"R05",&"R06":
			_bulletin = "0"
		_:
			_bulletin = ""

## 切换 [param feed]，只在真实换源时重设片头时钟，防止每句字幕都重播片头。
func tune(feed: StringName) -> void:
	if channel != feed:
		age = 0.0
	channel = feed
	if channel!=&"knockoff":
		price = 0
		cardboard = 0
	if channel not in [&"award",&"laureate",&"nominees",&"corpse"]:
		plate = null
		nominees.clear()
	if channel!=&"phone":
		help = 0
	if channel!=&"ledger":
		seal = 0.0
	if channel!=&"forecast":
		motorcade = -1.0
	if channel!=&"wreath":
		vacate = 0.0
	if channel!=&"history":
		page = 0
	if channel!=&"slot":
		caught = 0
	if channel!=&"news":
		_bulletin = ""
	if channel!=&"open":
		guest_card = &""
	material = _silver if feed == &"wreath" else null
	var tube := 0 # 0 彩色，1 测试条，2 关闭，3 黑白。
	var c := Color("112537") if not late else Color("2a0f31") # 主持人眼睛的暗部反色。
	var rays := Color("2d8483") if not late else Color("bd2359") # 复古胶印第二色。
	if channel in [&"bars",&"blank",&"wreath"]:
		tube = [&"bars",&"blank",&"wreath"].find(channel)+1
	elif channel==&"wake":
		c = Color("121224")
		rays = Color("596174")
	elif channel in [&"slot",&"luck",&"award",&"corpse",&"loss",&"summon",&"count"]:
		c = Color("461027")
		rays = Color("bd4128")
	elif channel in [&"knife",&"win",&"news",&"solo",&"rose"]:
		c = Color("370b2f")
		rays = Color("b61e57")
	elif channel in [&"weather",&"forecast"]:
		c = Color("0d2141")
		rays = Color("2778ae")
	_glass.set_shader_parameter(&"base_color",c)
	_glass.set_shader_parameter(&"ray_color",rays)
	_glass.set_shader_parameter(&"mode",tube)
	_glass.set_shader_parameter(&"late",float(late))
	_glass.set_shader_parameter(&"pole",Vector2(0.50,0.5))
	queue_redraw()

## [param now] 以实景时间为准，同构图机位同时闭眼三格。
static func blink(now: float) -> bool:
	return fmod(now+0.31,3.42)<0.125

## [param dt] 为当前镜头增量，[param now] 为总时钟。以 [param _expression] 交给独立脸部摄影机，[param mouth] 用于电平表。
func expose(dt: float, now: float, _expression: int, mouth: int) -> void:
	var previous := floori(clock * 18) # 字幕机以每秒 18 格更新，和嘴部曝光独立。
	clock = now
	age += dt
	credit_age += dt
	if channel in [&"bars",&"phone",&"wire"]:
		var demand := 0.05 if mouth==0 else 0.34+absf(sin(mouth*0.74))*0.45 # 只在事故中让观众看见仍开着的声音通道。
		if glitch>0.34:
			demand = 1.0
		meter = move_toward(meter,demand,(7.0 if demand>meter else 2.36)*dt)
	else:
		meter = 0.0
	_glass.set_shader_parameter(&"clock",clock)
	_glass.set_shader_parameter(&"glitch",glitch)
	if previous != floori(clock*18):
		queue_redraw()

## 普通转播画面保留放射底纹。大奖、追悼会和试播画面各走自己的构图。
func _draw() -> void:
	if channel == &"blank":
		return
	if channel==&"knockoff":
		_five_and_ten()
		return
	if channel in [&"award",&"corpse",&"laureate",&"nominees"]:
		_laurel()
		return
	if channel == &"history":
		_history()
		return
	# 机内的唱片纹、滚筒与相框用 640 点胶片，无形变地取中间部分。
	draw_set_transform(Vector2(-50,0))
	if channel==&"phone":
		_telephone()
		return
	if channel==&"wire":
		_listener()
		return
	if channel==&"ledger":
		_clause()
		return
	if channel == &"bars":
		draw_rect(Rect2(84,137,472,42),Art.INK)
		for i: int in 42: # 测试卡的假静音电平表在台词之间也会回落。
			var lit := float(i)/42<meter # 啸叫切出时最后六格全部过载。
			draw_rect(Rect2(92+i*11,145,8,26),(Color("ff1a48") if i>34 else Color("80ff7f")) if lit else Color("382537"))
		return
	_engrave()
	match channel:
		&"open":
			if guest_card!=&"":
				_guest()
		&"news":
			if not _bulletin.is_empty():
				var stamp := minf(1.0,age*8.0) # 短促弹入，不另写一行解释。
				var tilt := 0.04-0.19*stamp # 微倾票价在镜面上的压印。
				draw_set_transform(Vector2(270,99),tilt,Vector2.ONE*(1.0+0.43*(1.0-stamp)))
				Art.print_at(self,Vector2(9,8),_bulletin,152,Color("e20046"),457,9)
				Art.print_at(self,Vector2.ZERO,_bulletin,152,Art.IVORY,457,4)
		&"slot": _reels()
		&"wreath": _memorial()
		&"forecast",&"bulletin":
			draw_set_transform_matrix(MAP_FRAME)
			_weather()
		&"solo":
			for i: int in 16: # 错腿黑齿从画外压入特写。
				var x := i*42.0 # 画格横坐标。
				draw_colored_polygon(PackedVector2Array([Vector2(x,0),Vector2(x+11,0),Vector2((x-320)*0.68+320,42)]),Color("2b092d9c"))
		_:
			if channel == &"knife":
				_scenery.prop(self,3,Vector2(142,94),160,-0.61,Color(1,0.91,1,0.43))
			elif channel == &"rose":
				_scenery.prop(self,4,Vector2(141,99),163,0.52,Color(1,1,1,0.69))

## 丝印星芒和轨道在镜头后面，不能盖住眼睛和嘴。
func _engrave() -> void:
	for i: int in 16: # 相位均匀分散，避免全屏闪烁。
		var p := Vector2(20+posmod(181*i+43,600),16+posmod(i*61+3,169)) # 离散位置固定。
		Art.gleam(self,p,5+(1+sin(clock*2.2+i))*4.0,Color("ffe5adad"))

## [param index] 的证件像置入 [param box]，滚筒由 [param mask] 在图集坐标内裁掉窗外部分。
func _photo(index: int, box: Rect2, mask := Rect2()) -> void:
	var cell := maxi(0,STOCK.find(index)) # 只使用本场确有照片的演员。
	var source := Rect2(cell%4*256+1,floori(cell/4.0)*256+1,254,254) # 普通演员证件照。
	var image: Texture2D = _cast # 原生展示场景的实拍。
	if index == 0:
		image = _faces
		source = Rect2(617,559,469,467)
	elif _players.has(index):
		image = _players[index][0]
		source = _players[index][1]
	_print(image,source,box,mask)
	if index==55:
		_print(_roundel,Rect2(0,0,256,256),
			Rect2(box.position+box.size*Vector2(.012,.455),box.size*.545),mask)
	elif index==57:
		_print(_fanfare,Rect2(0,0,256,256),
			Rect2(box.position+box.size*Vector2(.0,.405),box.size*.595),mask)

## 把 [param image] 的 [param source] 画入 [param box]，服从遮幅 [param mask]。空遮幅显示全图。
func _print(image: Texture2D, source: Rect2, box: Rect2, mask: Rect2) -> void:
	if mask.has_area():
		var visible_box := box.intersection(mask) # 滚筒转到窗口中间才露出整张脸。
		if visible_box.size.y<1.0 or visible_box.size.x<1.0:
			return
		var density := source.size/box.size # 从屏幕像素换回原画。
		source.position += (visible_box.position-box.position)*density
		source.size = visible_box.size*density
		box = visible_box
	draw_texture_rect_region(image,box,source)

## 左至右的棘爪真实落在第 [param n] 轮。第零次启动也适用于拍机重抽。
func brake(n: int) -> void:
	stopped = n
	if n==0:
		caught = 0
		age = 0.0
	else:
		_locked[n-1] = age
	queue_redraw()

## 第 [param i] 轮的 [param center] 落在中奖线上，画出从上方卷入且在底边卷走的相邻两张底片。
func _strip(i: int, center: Vector2) -> void:
	var aperture := Rect2(center-Vector2(61,66),Vector2(122,132)) # 纸卷窗口。
	var remain := maxf(0.0,STOPS[i]-age) # 本轮离锁止的设计余时，最后三分之一秒制动。
	var travel := (remain*remain/0.68 if remain<0.34 else remain-0.17)*(8.4-0.55*i) # 剩余图案数。
	var bounce := 0.0 # 棘爪扣住后回冲两格。
	if i<stopped:
		travel = 0.0
		bounce = [9.0,-4.0,1.5,0.0][clampi(floori((age-_locked[i])*18),0,3)]
	var focus := roundi(travel) # 最接近中心的证件照。
	for index: int in range(focus-1,focus+2): # 每一幅底片由下一张接替。
		var actor: int = reels[i] if index==0 else ORDER[posmod(index*4+i*7+2,ORDER.size())] # 零格为真实结果。
		var dy := (index-travel)*127.0+bounce # 底片纵向移出，再裁切图集。
		_photo(actor,Rect2(center+Vector2(-59,dy-59),Vector2(118,118)),aperture)
	for side: int in [-1,1]: # 两边的窄阴影让搪瓷向内卷。
		for j: int in 5: # 暗部逐级变浅。
			var y := -66+j*4 if side<0 else 62-j*4 # 纸卷内沿。
			draw_rect(Rect2(center+Vector2(-61,y),Vector2(122,4)),Color(0.24,0.07,0.15,0.35-j*0.07))

## 三只真正独立停转的滚筒；末次停转才显现结果。
func _reels() -> void:
	if reels.size()<3:
		return
	var jackpot: bool = stopped==3 and reels[0]==reels[1] and reels[1]==reels[2] # 主持人自己也算中奖。
	for i: int in 3: # 由左至右的滚筒。
		var p := Vector2(157+i*163,100) # 中轴。
		var locked := i<stopped # 锁住的底片直接取结果。
		var border := Rect2(p-Vector2(74,82),Vector2(148,164)) # 黄铜外壳和搪瓷内芯。
		draw_rect(border.grow(3),Art.INK)
		draw_rect(border,Art.GOLD if locked else Color("a96f4b"))
		draw_rect(border.grow(-3),Color("82321c"))
		draw_rect(border.grow(-11),Art.INK)
		draw_rect(border.grow(-13),Color("ffedbd") if locked else Color("ebc397"))
		if caught>i and reels[i]==0:
			draw_texture_rect_region(_morning,Rect2(p-Vector2(60,66),Vector2(120,132)),Rect2(608,19,753,772))
		else:
			_strip(i,p)
		for side: int in [-1,1]: # 上下的两道小灯泡和左右的红三角。
			for j: int in 8: # 交错亮起，锁止后定色。
				var bulb := p+Vector2(-59.5+17*j,side*75) # 同一组灯在中奖后一起闪烁。
				var on := locked if not jackpot else floori(clock*6)%2==0 # 尾灯只跟真实头奖走。
				if not locked:
					on = (j+roundi(clock*11)+i)%3==0
				draw_circle(bulb,3.2,Art.IVORY if on else Color("481534"))
				if on:
					Art.halo(self,bulb,11.0,Color("ffda628c"))
			var tooth := p+Vector2(72*side,0) # 红色搪瓷指针。
			draw_colored_polygon(PackedVector2Array([tooth+Vector2(0,-10),tooth-Vector2(17*side,0),tooth+Vector2(0,10)]),Color("df2140"))
	for x: int in [71,569]: # 星星随最后一格回弹。
		Art.gleam(self,Vector2(x,100),(17 if jackpot else 12)+sin(clock*8)*3,Art.GOLD)
		for side: int in [-1,1]: # 外侧两枚小星芒。
			Art.gleam(self,Vector2(x,100+side*45),9,Art.IVORY)

## 原作的演员剧照只进入银框的内窗。本人登场时先往上偷瞄一眼再从下沿溜走。
func _memorial() -> void:
	draw_texture_rect(_lilies,Rect2(45,0,550,221),false)
	var dy := 121.0*smoothstep(0.09,0.42,vacate)-13.0*sin(minf(1.0,vacate/0.21)*PI) # 头先抬起，滑出画框后维持空白。
	_photo(obituary,Rect2(265,65+dy,110,116),Rect2(266,52,108,128))
	for side: int in [-1,1]: # 两侧各有一支长烛和短烛，烛光按曝光格跳动。
		var flame := 0.89+0.15*sin(floorf(clock*12.0)*2.43+side) # 不消耗节目随机数。
		Art.gleam(self,Vector2(320+side*115,47),16.0*flame,Color("ffffffbd"))
		Art.halo(self,Vector2(320+side*115,47),32.0*flame,Color("ffffffa0"))
		Art.halo(self,Vector2(320+side*94,106),24.0*flame,Color("ffffff8c"))

## 天气牌的轴心随十二格步态上下弹动。
func _map_pin() -> Vector2:
	var step := floori(age*12)%10 # 雹云每一格有明确的悬停点。
	return Vector2(449,99+int([0,-2,-4,-4,-3,0,3,4,3,1][step]))

## 开闸时将云朵嘴心投回左屏。与 [code]splay.gdshader[/code] 中的横纵缩放互逆。
func hail_source() -> Vector2:
	return Plan.monitor(-1,(MAP_FRAME*(_map_pin()+Vector2(-9,19)))/SIZE)

## 电视台气象图标和台下的雾、冰雹、风、空报取自同一张签。
func _weather() -> void:
	draw_texture_rect(_map,Rect2(-6,-2,654,224),false)
	var radar := Vector2(312,106) # 沿岛屿逐段扫过一条测云线。
	for n: int in 3: # 中心刻度只保留浅白细线。
		draw_arc(radar,36.0+41.0*n,0,TAU,57,Color("fff1cb72"),1.32,true)
	var endpoint := age*3.3 # 机头的扫描角。
	for n: int in 21: # 越靠近刚刚扫过的一边，余晖越亮。
		var ray := Vector2.from_angle(endpoint-n*0.026)*119.0 # 与同心圆共用半径。
		draw_line(radar,radar+ray,Color(0.8,0.99,0.75,0.037*(21-n)),3.4,true)
	if channel==&"bulletin":
		for i: int in 3: # 每次扫描只送一枚报点，节目真正开奖前不显示结果。
			var distance := fposmod(age*0.68+i*0.331,1.0) # 三圈回波。
			draw_arc(radar,11.0+distance*77.0,0,TAU,36,Color(1,0.82,0.548,1.0-distance),4,true)
		Art.gleam(self,radar,17,Art.IVORY)
		return
	var bulletin: Array = FORECAST[forecast] # 与机关共用的一张签。
	var id: int = bulletin[0] # 从左至右，从上到下。
	var center := _map_pin() # 吐雹的云朵在摄影机前。
	var frame := floori(age*12) # 局部天气图样揭晓时只跳三格。
	var radius := 88.0*float([0.65,1.12,0.95,1.0][mini(3,frame)]) # 真实投掷从体形恢复后的图标发出。
	center.y += 8.0
	if forecast==&"wind" or forecast==&"fog":
		center.x += sin(age*(4.2 if forecast==&"wind" else 1.8))*13.0
	var cell := Rect2(id%2*384,floori(id/2.0)*384,384,384) # 按抽签索引同一张气象图集。
	var ratio := 1.0-0.54*smoothstep(0.0,0.28,motorcade) # 车开近时太阳让位。
	var extent := Vector2(1.1,0.975)*radius*ratio # 玻璃投影后接近正圆。
	center.y -= (1.0-ratio)*82
	draw_texture_rect_region(_almanac,Rect2(center-extent,extent*2),cell)
	draw_set_transform(Vector2(176,110),-0.081,Vector2.ONE*clampf(age*7.8,0.012,1.0))
	Art.print_at(self,Vector2(6,6),bulletin[1],78,Color("e10053"),201,9)
	Art.print_at(self,Vector2.ZERO,bulletin[1],78,Art.IVORY,201,4)
	if motorcade>=0.0 and motorcade<0.782:
		var p := motorcade # 牌里一辆缩小的同款宣传车，在侧幕接上全尺寸的实体道具。
		var size := Vector2(428,142) # 手绘侧视，车灯朝左。
		draw_set_transform_matrix(MAP_FRAME)
		var top := Vector2(685.0-1545.0*p,66.0+2.6*sin(97*p)) # 先入主画面，再从左下消失。
		draw_texture_rect(_honeymoon,Rect2(top,size),false)

## 嘉宾姓名在三只滚轮上乱转，最后连拍三声问号。无需知道或暴露玩家的真实姓名。
func _guest() -> void:
	var alphabet := "马戏团特邀嘉宾今夜丑小狸阳光" # 全部来自本场字库。
	for i: int in 3: # 三块活动铅字。
		var number := posmod(floori(credit_age*18)+i*4,alphabet.length()) # 错开起转字。
		var letter := alphabet[number] # 把人名搞错才是这个镜头的结论。
		var tile := Vector2(161+159*i,101) # 与抽奖的机械机构同轴。
		if guest_card==&"missing" and credit_age>i*0.09:
			letter = "？"
		elif guest_card==&"dismissed":
			letter = ["不","重","要"][i]
		draw_rect(Rect2(tile-Vector2(72,89),Vector2(144,178)),Art.INK)
		draw_rect(Rect2(tile-Vector2(68,84),Vector2(136,168)),Color("ffebbb"))
		Art.print_at(self,tile+Vector2(24 if letter=="？" else 0,0),letter,120,Color("ba0b2f"))

## 演播室的虚构搜索机。硬切两个色块，打字、按放大镜、曝光三拍均服从台词节奏。
func _history() -> void:
	if page>=8:
		draw_texture_rect(_morning,Rect2(0,-12,540,225),false)
		if page==9:
			draw_set_transform(Vector2(284,68),0.102)
			draw_rect(Rect2(-149,-21,298,44),Color("140d17"))
			draw_rect(Rect2(-147,-21,136,3),Color("463649"))
			draw_set_transform(Vector2.ZERO)
		return
	var pressed := page==7 # 黑底靶心变成白色，随即接照片。
	var pink := Color("f00048") # 按键和机械框的描边。
	draw_rect(Rect2(0,0,540,202),Color("ffe28d") if not pressed else pink)
	for i: int in 11: # 模拟黑色警戒印刷条。
		var start := Vector2(-133+i*72,0) # 两边多出一条给片门切。
		var end := start+Vector2(138,207) # 底部被截在玻璃内。
		draw_line(start,end,Color("ea1844") if not pressed else Art.INK,32,true)
	var bar := Rect2(52,49,434,106) # 只留搜索串和放大镜，没有其他菜单文字。
	draw_rect(bar.grow(8),Art.INK)
	draw_rect(bar,Color("fff7d7"))
	draw_rect(Rect2(391,48,98,108),Art.INK)
	Art.print_at(self,Vector2(225,98),HISTORY.left(page),49,Art.INK,302)
	if page<=6 and fmod(clock,0.4)<0.31:
		var extent := Art.TYPE.get_string_size(HISTORY.left(page),HORIZONTAL_ALIGNMENT_LEFT,-1,49).x # 光标随实际排版前进。
		draw_rect(Rect2(230+extent*0.5,72,4,57),pink)
	var center := Vector2(431,89)+Vector2(5,6)*float(pressed) # 按下时沉入画面。
	var lamp := Art.IVORY if pressed else Color("ffe156") # 铜口。
	draw_arc(center,23,0,TAU,34,lamp,8,true)
	draw_line(center+Vector2(15,15),center+Vector2(41,41),lamp,12,true)
	if pressed:
		Art.gleam(self,center,27,Art.IVORY)

## 霓虹转盘。读出对端是谁之后换成拍手牌；拨号孔跟着当下说话的电平依次点亮。
func _telephone() -> void:
	var step := floori(clock*18.0) # 接电话前有两次打铃震动。
	var ring := 1.0-smoothstep(0.0,0.94,age) # 接起就不会再响。
	var center := Vector2(431,113)+Vector2(cos(step*1.63)*9.0,sin(step*2.0)*7.0)*ring # 原画拨盘在 1258、471。
	var size := Vector2(572.0,279.0) # 听筒上沿出画，正面台标和转盘不能裁断。
	draw_texture_rect(_rotary,Rect2(center-Vector2(405,148),size),false)
	for i: int in 10: # 留下右下角的止拨杆。
		var angle := deg_to_rad(7.1-i*32.615) # 逆时针经过拨号孔。
		var at := center+Vector2.from_angle(angle)*97.5 # 光弧在原画圆盘内。
		if float(i)/10.0<meter:
			Art.halo(self,at,21.5,Color("ffb13ada"))
			draw_circle(at,11.6,Art.IVORY,true,-1,true)
			draw_circle(at,6.4,Color("ff3758"),true,-1,true)
	if help==0:
		Art.print_at(self,center,"妈",81,Color("a90531"),96)
	else:
		var glow := clampf(0.5+0.5*sin(clock*10.6),0,1) # 求救时明暗交替，有人举手则通电。
		var width := 154.0 if help==2 else 126+15*glow # 亮牌与两侧包厢使用同样的图案。
		draw_texture_rect(_applaud,Rect2(center-Vector2.ONE*0.5*width,Vector2.ONE*width),false)
		Art.gleam(self,center+Vector2(43,-54),16.0+24.0*glow,Art.IVORY)

## 发言前说麦克风已关，红灯却随她开口一路跳进过载区。
func _listener() -> void:
	var base := Vector2(381,243) # 电平表的表轴在玻璃以下。
	draw_rect(Rect2(48,0,544,220),Color("240b19"))
	draw_arc(base,204.0,-2.443,-0.697,58,Art.IVORY,68.0,true)
	draw_arc(base,204.0,-1.196,-0.699,24,Color("ee1144"),68.0,true)
	for i: int in 19: # 常态区用墨线，过载区用逆白线。
		var v := Vector2.from_angle(-2.401+i*0.092) # 指向刻度的单位向量。
		var length := 28.0 if i%3==0 else 12.0 # 轻重刻度相间。
		draw_line(base+v*223,base+v*(223-length),Art.INK if i<14 else Art.IVORY,3.0,true)
	var axis := Vector2.from_angle(-2.385+meter*1.627) # 表针只受实际口型驱动。
	draw_line(base,base+axis*214,Art.INK,9.7,true)
	draw_line(base,base+axis*214,Color("ff3636"),4.5,true)
	var lens := Vector2(164,90) # 直播红灯的玻璃中心。
	draw_circle(lens,69,Color("9c4a25"),true,-1,true)
	draw_circle(lens,64,Art.IVORY,true,-1,true)
	draw_circle(lens,59,Art.INK,true,-1,true)
	draw_circle(lens,53,Color("d40525"),true,-1,true)
	Art.halo(self,lens,73+meter*57,Color("ff0734eb"))
	Art.oval(self,lens-Vector2(16,22),Vector2(19,10),Art.IVORY)
	Art.print_at(self,Vector2(169,185),"直播",41,Color("ffdfb3"),130,4)
	for i: int in 24: # 从低到高点亮灯条。
		var power := float(i)/24.0<meter # 说话时出卖她的第二道指示灯。
		draw_rect(Rect2(258+i*11,159,8,27),(Color("ff2346") if i>=18 else Art.IVORY) if power else Color("562437"))

## 贵得吓人的一纸合同只读关键的两字。盖下来的印章跟着空中翻跟头的场务。
func _clause() -> void:
	draw_rect(Rect2(43,0,556,220),Color("461329"))
	var shock := 1.0-smoothstep(0.0,0.193,age) # 抖开纸面后停在可读的角度。
	draw_set_transform(Vector2(321,109),-0.05+0.149*shock,Vector2.ONE*(1.0+0.56*shock))
	draw_rect(Rect2(-218,-162,459,370),Art.INK)
	draw_rect(Rect2(-224,-170,451,362),Color("ffeed0"))
	draw_rect(Rect2(-211,-144,425,314),Color("b17b50"),false,4)
	for i: int in 5: # 背景小条款在大字两侧。
		for side: int in [-1,1]: # 只留下排版节奏。
			draw_rect(Rect2(side*155-37,-34+19*i,47+((i*47)%32),6),Color("cc9a67"))
	Art.print_at(self,Vector2(5,-62),"演员死了",24,Art.INK)
	Art.print_at(self,Vector2(4,13),"赔钱",92,Art.INK)
	draw_arc(Vector2(3,16),105.0,-2.04,3.27,70,Color("ed143b"),5.0,true)
	if seal>0:
		var c := Color("dc0d31") # 盖章的鲜红印泥。
		draw_set_transform(Vector2(442,94),0.29,Vector2.ONE*(1.04+0.64*(1.0-seal)))
		draw_rect(Rect2(-102,-59,204,118),Color("ffe6baec"))
		draw_rect(Rect2(-99,-57,198,114),c,false,9)
		draw_rect(Rect2(-90,-48,180,96),c,false,2)
		Art.print_at(self,Vector2.ZERO,"上场",72,c)

## 金底凸版，旧奖名在事故之后被朱红的印章重重盖住。
func _laurel() -> void:
	draw_texture_rect(_medal,Rect2(0,-6,540,218),false)
	if channel==&"nominees" and plate!=null and not nominees.is_empty():
		_gallery()
		return
	var old := channel==&"corpse" # 后一个名字压在前一个上面。
	var center := Vector2(270,98) # 丝带预留一行大字。
	var dim := Color("956646") if old else Color("ffe497") # 旧墨透过印章露出来。
	var title := "年度颁奖" if channel==&"award" else "群体表演奖" # 只出现一个奖名。
	Art.print_at(self,center+Vector2(1,4),title,85,Color("862918"),356,6)
	Art.print_at(self,center,title,85,dim,356)
	if old:
		var scale_in := maxf(0,1.0-age*9) # 盖章头两格从画外重击下来。
		draw_set_transform(center,-0.136,Vector2.ONE*(1.0+scale_in*0.86))
		draw_rect(Rect2(-173,-55,346,115),Color("950316f4"))
		draw_rect(Rect2(-173,-55,346,115),Color("ff2844"),false,4.8,true)
		draw_rect(Rect2(-166,-48,332,101),Color("ff5846"),false,1.7,true)
		Art.print_at(self,Vector2(0,-3),"遗体奖",94,Art.IVORY,312,3)
		draw_set_transform(Vector2.ZERO)
	var sweep := fmod(age*0.76,1.0) # 沿片头金线划过的两道灯火。
	for side: int in [-1,1]: # 两点逆向交错。
		var p := center+Vector2((sweep-0.5)*467,88.0-42.0*pow(sweep*2.0-1.0,4))*side # 金线外缘。
		Art.gleam(self,p,15+7*cos(age*18.0))
		Art.halo(self,p,46,Color("ffd5839c"))

## 获奖者证件照逐张摔进金框。厚纸互相压一角，玻璃反光从第一张扫到最后一张。
func _gallery() -> void:
	var count := nominees.size() # 有空位就把镜头留给其他人。
	var pitch := minf(123.0,283.0/maxi(1,count-1)) # 四个人也能各自露脸。
	for i: int in count: # 追光和快门每隔四格打一次。
		var t := age-i*0.178 # 第一张来自左边，之后左右轮换。
		if t<0:
			break
		var side := 1 if i%2==0 else -1 # 控制纸张歪斜。
		var punch := 1.0-smoothstep(0.0,0.138,t) # 快门落定时纸张回缩。
		var x := 270+(i-(count-1)*0.5)*pitch # 照片中心。
		var center := Vector2(x,104.0-8*side-32*punch) # 外侧两张略错开。
		var glow := maxf(0,1.0-absf(t-0.156)*7.0) # 单次曝光过亮后回到原色。
		var scale_in := 1.0+0.83*punch+0.17*(4-count)/3.0 # 一人获奖时独占整块银幕。
		draw_set_transform(center,side*(0.142+0.33*punch),Vector2.ONE*scale_in)
		draw_rect(Rect2(-57,-59,114,132),Color("0b020fc2"))
		draw_rect(Rect2(-57,-65,112,129),Art.IVORY)
		draw_rect(Rect2(-50,-58,98,96),Art.INK)
		draw_texture_rect_region(plate,Rect2(-48,-56,94,92),nominees[i])
		draw_rect(Rect2(-50,-58,98,96),Color(1,1,1,glow*0.82))
		draw_set_transform(Vector2(0,50).rotated(side*0.142)*scale_in+center,0.785,Vector2.ONE*scale_in)
		draw_rect(Rect2(-5,-5,10,10),Color("df1540"))
		draw_set_transform(Vector2.ZERO)
		Art.gleam(self,center+Vector2(42*side,-39),36*glow)

## 手摇的九块九广告。与台上正在开口的纸片共用嘴形。
func _five_and_ten() -> void:
	draw_rect(Rect2(0,0,540,201),Color("efcf8c"))
	for i: int in 76: # 纸箱内层瓦楞。
		draw_line(Vector2(i*8.0-50,0),Vector2(i*8.0,201),Color("87391b30"),2,true)
	var rocking := sin(floorf(age*12)*0.741)*0.046 # 手工摇摆。
	var focus := Vector2(254 if price==0 else 136,93) # 一半画面给价格标签。
	_scenery.paper(self,focus+Vector2(0,335).rotated(rocking),485.0,rocking,cardboard)
	if price>0:
		draw_set_transform(Vector2(351,84),-0.117)
		draw_rect(Rect2(-138,-70,276,140),Color("341427"))
		draw_rect(Rect2(-134,-73,268,133),Color("d91137"))
		draw_rect(Rect2(-127,-66,254,119),Art.IVORY,false,2,true)
		Art.print_at(self,Vector2(0,-6),"9.9",139,Art.IVORY,236,6)
	if price>1:
		draw_set_transform(Vector2(426,154),0.19)
		draw_rect(Rect2(-78,-31,156,64),Art.INK)
		draw_rect(Rect2(-75,-33,148,59),Color("ffe459"))
		Art.print_at(self,Vector2(0,-6),"包邮",51,Art.INK)
	draw_set_transform(Vector2.ZERO)
