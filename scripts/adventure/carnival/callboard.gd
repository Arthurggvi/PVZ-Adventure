## 本关独用的报场牌。开场跟随原生三拍，旗帜与末波在台缘亮相，始终给格子和字幕让位。
extends Node2D

## 上半幅带羽翼的开演牌，下半幅是固定在脚灯槽上的丝带。
const CREST := preload("res://assets/adventure/carnival/house/call.svg")
## 同剧院节目牌共用印刷和金色灯珠。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 原生提示保持原来的计时、淡出、音效和倍率。
var _words: Array[TextureRect]
## 当前显示的字牌序号，负数为关灯。
var _index := -1
## 本拍内的游戏秒，暂停时不走。
var _age := 0.0
## 最近一次换灯的格数。
var _step := -1

## [param native] 仍接收战斗管理器的完整调用。只遮住本场实例上原有的五张字图。
func hang(native: UIRemindWord) -> void:
	_words = [native.ready_plant,native.set_plant,native.plant,native.approaching,native.final_wave]
	process_mode = Node.PROCESS_MODE_PAUSABLE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	native.add_child(self)
	for word: TextureRect in _words: # 以实际出现和收走的帧为准，不另开定时器。
		word.self_modulate = Color.TRANSPARENT
		word.visibility_changed.connect(_read_word)
	_read_word()

## 锁定当前词，关灯时不保留逐帧开销。
func _read_word() -> void:
	_index = -1
	for i: int in _words.size(): # 最后一波接在大波之后，两拍中间保留原生的空隙。
		if _words[i].is_visible_in_tree():
			_index = i
			break
	visible = _index>=0
	set_process(visible)
	if visible:
		_age = 0.0
		_step = -1
		_process(0.0)

## [param delta] 与原生提示共用游戏倍率。入场压低后迅速回弹，定格时仅保留灯列轮转。
func _process(delta: float) -> void:
	_age += delta
	var wave := _index>=3 # 旗帜波期间仍可操作。
	var size := get_viewport_rect().size # 舞台逻辑像素换算到真实画布。
	var at := Vector2(800,354 if wave else 552) # 旗帜波只占鞋底到地板镶条之间。
	var zoom := 0.862 if wave else (0.98 if _index==2 else 0.856) # 开演一拍略强。
	var p := floori(_age*24) # 大字牌只用前三个关键姿势。
	if wave:
		var opacity := _words[_index].modulate.a # 原生淡入淡出含暂停和倍率。
		modulate.a = minf(1.0,opacity*2.0)
		zoom += 0.034*clampf(_words[_index].scale.x-1.0,0.0,2.0)
	else:
		modulate.a = 1.0
		if p<2:
			zoom *= 0.69
			at.y += 21
		elif p<4:
			zoom *= 1.07
			at.y -= 4
	var screen := size/Vector2(1600,900) # 消除战斗 UI 层自身的逻辑缩放。
	transform = get_parent().get_global_transform_with_canvas().affine_inverse()*Transform2D(0.0,screen*zoom,0.0,screen*at)
	var step := floori(_age*10.0) # 闪灯只要每秒十拍。
	if _step!=step:
		_step = step
		queue_redraw()

## 在 [param at] 画一颗灯泡，[param lit] 为真才点亮灯芯和晕光。
func _bulb(at: Vector2, lit: bool) -> void:
	draw_circle(at,6.0,Art.INK)
	draw_circle(at,5.2,Color("d98136"))
	draw_circle(at,4.3,Color("501927"))
	if lit:
		Art.halo(self,at,21,Color("ff9c35d5"))
		draw_circle(at,3.7,Color("fff6b4"))

## 字的正面和背面的投影分开，保持小字号下的字腔清楚。
func _draw() -> void:
	if _index<0:
		return
	if _index>=3:
		draw_texture_rect_region(CREST,Rect2(-300,-35,600,76),Rect2(0,360,1200,152))
		var warning := "一大波演员即将上场！" if _index==3 else "最后一波！" # 沿用主持人口中的演员称谓。
		Art.print_at(self,Vector2(6,0),warning,33 if _index==3 else 38,Art.IVORY,353,3)
		for side: int in [-1,1]: # 两侧灯珠同时追闪。
			_bulb(Vector2(193*side,0),_step%2==0)
			Art.gleam(self,Vector2(231*side,1),8 if _step%2 else 13,Art.GOLD)
		return
	draw_texture_rect_region(CREST,Rect2(-300,-88,600,176),Rect2(0,0,1200,352))
	var banner: String = ["R E A D Y","S E T","S H O W T I M E"][_index] # 铜牌花饰内的小字。
	var call: String = ["预 备","就 位","开 演"][_index] # 三拍都留出对称中轴。
	Art.print_at(self,Vector2(0,-37),banner,15,Art.GOLD,109,1)
	Art.print_at(self,Vector2(0,12),call,68,Color("29091a"))
	Art.print_at(self,Vector2(0,8),call,68,Art.IVORY,225,2)
	for side: int in [-1,1]: # 预备一灯，就位两灯，开演全亮。
		for i: int in 3: # 羽翼端和灯泡相互呼应。
			_bulb(Vector2(121*side,17-i*17),i<=_index)
		Art.gleam(self,Vector2(96*side,7),14 if _step%2 else 10,Art.GOLD)
		Art.gleam(self,Vector2(221*side,-28),11 if _step%2 else 17)
