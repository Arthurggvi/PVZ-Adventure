## 接驳线上的机械报信器。原生预备、大波和末波仍然控制计时与声音，警示灯沿来敌方向走。
extends Node3D

## 悬索位置取自这座升降台的实际后缘。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 两扇活动窗用和桥脚相同的凸轮曲线。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 装配时借用本台的材质和构件。
const Assembly := preload("res://scripts/adventure/clock_tower/assembly.gd")
## 游戏管理器仍会依次显隐这些原生提示，保留失败画面。
var words: Array[TextureRect] = []
## 共享金属反射与七条来敌轨的信号输入。
var surface: ShaderMaterial
## 上下向外开启的两扇铜窗。
var leaves: Array[Node3D] = []
## 上一个可见提示的编号，负数表示待机。
var shown := -1
## 闸扇实际开度，收窗时保持最后一组灯光。
var stroke := .0
## 原生大波和末波共用的流水灯秒数。
var age := .0
## 预备的两拍分别为负一和负半，种植归零，大波一半，末波全红。
var urgency := .0

## 在 [param bench] 的右侧吊耳 [param seat] 上装配信号箱。[param native] 保留原生控件的生命周期，只在本局代替五张字图。
func hang(bench: Assembly,seat: Node3D,native: UIRemindWord) -> void:
	seat.add_child(self)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	surface = bench.surface
	var facing := Deck.camera().basis*Basis(Vector3.UP,-.243)*Basis(Vector3.RIGHT,.098) # 从来敌轨上方向场内偏转。
	transform = Transform3D(facing,Vector3(12.106,5.222,-2.071))
	bench.put(self,"signal_case",Vector3.ZERO)
	var yoke := Deck.CENTER+Vector3(13.527,1.562,-5.71) # 吊索下端两只铆座。
	for side: int in [-1,1]: # 斜撑与轴两端固定在同一根横梁上。
		var root := yoke+Vector3(side*.735,.0,.731) # 避开回转链条。
		var top := transform*Vector3(2.329*side,-.814,-.738) # 箱体下方的青铜挂耳。
		bench.link(seat,"rod",root,top,.115)
		bench.link(seat,"gold_rod",root.lerp(top,.147),root.lerp(top,.815),.143)
		leaves.append(bench.put(self,"signal_leaf",Vector3(.0,side*.581,.47),1.,Basis(Vector3.BACK,PI if side<0 else .0)))
	set_process(false)
	words = [native.ready_plant,native.set_plant,native.plant,native.approaching,native.final_wave]
	for word: TextureRect in words: # 原生补间继续控制显示顺序与停留时长。
		word.self_modulate = Color.TRANSPARENT
		word.visibility_changed.connect(_read)
	_read()

## 按真实显隐切换预备灯、嫩芽、敌袭与末波旗。连续的预备三拍之间不重复开合。
func _read() -> void:
	shown = -1
	for i: int in range(words.size()): # 只读取实际显示的提示，不能按波次猜测。
		if words[i].is_visible_in_tree():
			shown = i
			break
	if shown>=0:
		urgency = float(shown-2)*.5
		age = .0
	set_process(shown>=0 or stroke>.0)

## [param delta] 与本场战斗共用暂停和倍速。旗帜亮起时灯沿七条轨道迎向玩家，闭闩后不再逐帧更新。
func _process(delta: float) -> void:
	age += delta
	stroke = move_toward(stroke,1. if shown>=0 else .0,delta/(.253 if shown>=0 else .317))
	var open := Motion.cam(stroke) # 窗扇止于接近直角，向前翻开的边沿仍在支架内。
	var angle := 1.547*open # 叶片夹角由同一根丝杆带动。
	leaves[0].basis = Basis(Vector3.RIGHT,angle)*Basis(Vector3.BACK,PI)
	leaves[1].basis = Basis(Vector3.RIGHT,-angle)
	surface.set_shader_parameter("warning_dial",Vector3(open,urgency,age))
	if shown<0 and stroke<=.0:
		set_process(false)
