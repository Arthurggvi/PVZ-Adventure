## 左右两架会掀盖的玩具乐池。琴键从机柜里推出，乐手和后墙隔着真纵深。
extends RefCounted

## 画片和琴架共用双面色漆。
const Wood := preload("res://scripts/adventure/carnival/joinery.gd")
## 复用开场牙琴的白瓷和黑檀两个截面。
const Ivory := preload("res://scripts/adventure/carnival/ivory.gd")
## 唱针只读，机柜不能自行走时。
const Rhythm := preload("res://scripts/adventure/carnival/rhythm.gd")
## 长音、踢腿、喇叭直冲镜头、压低身段。上一行萨克斯，下一行小号。
var _brass := load("res://assets/adventure/carnival/rush/brass.webp") as Texture2D
## 各半音在白键等距坐标中的槽位。
const KEYS := [-3.0,-2.5,-2.0,-1.5,-1.0,0.0,0.5,1.0,1.5,2.0,2.5,3.0]
## 按半拍点名。每次乐手大幅度前倾或抬腿之后，留半拍给对面回话。
const REPLY := [[3,0,2,2,1,1,0,3,0,0,1,3,2,2,0,3],[3,3,0,0,3,0,2,2,1,1,0,0,2,2,1,3]]
## 用机柜合页下方的局部坐标摆设各层。
var bank := Node3D.new()
## 低音是左侧，高音在右。
var _part := 0
## 由左到右十二枚可按动的键。
var _keys: Array[MeshInstance3D] = []
## 按下时的反光材质。
var _ivory: Array[StandardMaterial3D] = []
## 主奏在前，两道影子在后。
var _company: Array[MeshInstance3D] = []
## 三个独立的画片窗口。
var _ink: Array[StandardMaterial3D] = []
## 扇窗分色只随起音变化。
var _foil := Wood.paint()

## [param mount] 是与机柜相同的舞台。[param sign_x] 为负时安排萨克斯，正时为小号。
func build(mount: Node, sign_x: int) -> void:
	_part = 0 if sign_x<0 else 1
	bank.name = &"Reeds" if _part==0 else &"Trumpets"
	mount.add_child(bank)
	bank.hide()
	_niche()
	var white := Ivory.crown(false) # 长键共享。半音比它短，按下的支点相同。
	var sharp := Ivory.sharp() # 黑键与长键的前端有高度差。
	for i: int in KEYS.size(): # 一组七白五黑。
		var wax := Wood.paint() # 每键独立反光。
		var short: bool = KEYS[i]!=roundf(KEYS[i]) # 两键之间。
		var key := Wood.fit(bank,sharp if short else white,wax) # 未按下时的键长相同。
		key.position.x = KEYS[i]*62.0
		key.scale = Vector3(62,13 if short else 9,25)
		_keys.append(key)
		_ivory.append(wax)
	var plane := QuadMesh.new() # 吹奏原画保留纸边退距。
	plane.size = Vector2.ONE
	for seat: int in 3: # 两道跟拍的剪影分别落后半拍和一拍。
		var ink := Wood.paint() # 只裁纸面，遮挡交给舞台相机。
		ink.albedo_texture = _brass
		ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		ink.alpha_scissor_threshold = 0.46
		ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ink.uv1_scale = Vector3(0.25,0.5,1.0)
		_ink.append(ink)
		_company.append(Wood.fit(bank,plane,ink))

## 铜壁，红漆地台，背后一扇日出窗。没有散落的小灯和第二块报幕牌。
func _niche() -> void:
	var panel := Wood.new() # 受光壁面。
	var trim := Wood.new() # 箱体的结构面。
	var center := Vector3(0,-76,-149) # 辐条的根藏在琴面下。
	var inner := Color("ff902b") if _part==0 else Color("10cee3") # 左右冷暖应答。
	var rim := Color("bd073f") if _part==0 else Color("2a1466") # 暗角。
	panel.face(Vector3(-243,-98,-151),Vector3(243,-98,-151),Vector3(243,108,-151),Vector3(-243,108,-151),rim,Color("260b28"))
	for i: int in 11: # 弧顶的斜面都收向主奏。
		var a := PI*i/11.0 # 当前扇面的右边。
		var b := PI*(i+1)/11.0 # 当前扇面的左边。
		var r := Vector3(236*cos(a),178*sin(a),0) # 铜箔右上角。
		var l := Vector3(236*cos(b),178*sin(b),0) # 铜箔左上角。
		var color := inner if i%2==0 else inner.lerp(Color.WHITE,0.57) # 相隔一面接受直光。
		panel.face(center+r*0.009,center+l*0.009,center+l,center+r,color,color.lerp(rim,0.37 if i%2==0 else 0.12))
		trim.face(center+r,center+l,center+l*1.025,center+r*1.025,Color("ffd37b"),Color("a73829"))
	Wood.fit(bank,panel.bake(),_foil)
	trim.face(Vector3(-243,-73,-39),Vector3(243,-73,-39),Vector3(243,-73,-152),Vector3(-243,-73,-152),Color("6a1126"),Color("f54748"))
	trim.face(Vector3(-243,-104,-39),Vector3(243,-104,-39),Vector3(243,-73,-39),Vector3(-243,-73,-39),Color("2f081a"),Color("b22e38"))
	for side: int in [-1,1]: # 侧墙压住纸灯片。
		var x := side*242.0 # 侧壁内缘。
		trim.face(Vector3(x,-101,-153),Vector3(x,-101,-40),Vector3(x,108,-40),Vector3(x,108,-153),Color("9f1833"),Color("28061d"))
		trim.face(Vector3(x,-104,-39),Vector3(x+side*12,-104,-39),Vector3(x+side*12,110,-39),Vector3(x,110,-39),Color("2a0b1a"),Color("a82132"))
		trim.face(Vector3(x,-100,-38),Vector3(x+side*3,-100,-38),Vector3(x+side*3,109,-38),Vector3(x,109,-38),Color("ec6928"),Color("ffe2a7"))
	Wood.fit(bank,trim.bake(),Wood.paint())

## 只在开盖期间以 [param music] 给出的开度、乐句和两个音区的强度驱动手摇机构。
func play(music: Rhythm) -> void:
	var progress := smoothstep(0.22,0.96,music.lift) # 键床等机盖让开后再推出。
	var first := music.head+_part*12 # 左边是低音估计，右边是高音估计。
	var hit := 0.0 # 此侧最重的一根键。
	for i: int in _keys.size(): # 十二个半音各自按下和回弹。
		var value := music.pressure[first+i]*(1.0/255.0) # 已带短促回弹的谱面压力。
		var short: bool = KEYS[i]!=roundf(KEYS[i]) # 短键的前端更靠后。
		hit = maxf(hit,value)
		_keys[i].position.y = (-60.0 if short else -67.0)-value*(6.0 if short else 5.0)
		_keys[i].position.z = lerpf(-105.0,-3.5,progress)
		_keys[i].rotation.x = 0.183+0.145*value
		var base := Color.WHITE if short else Color("ffe1cc") # 黑檀的固有色已经烘进网格。
		var glow := Color(6.8,1.8,2.1) if short else (Color("ff2240") if _part==0 else Color("12f7ff")) # 暗键先亮，白键染上跟灯色。
		_ivory[i].albedo_color = base.lerp(glow,minf(1.0,1.55*value))
	var glow_level := (0.59+0.29*hit+0.25*music.thump)*progress # 纸窗的亮度先收再放。
	_foil.albedo_color = Color(glow_level,glow_level,glow_level)
	for seat: int in _company.size(): # 两侧陪衬在主奏后面错开一个身位。
		var actor := _company[seat] # 画片与地台的接缝由琴键挡住。
		actor.visible = progress>0.079
		var lead := seat==0 # 避开左右边墙。
		var index := clampi(floori(music.jazz*2.0)-seat,0,15) # 落在八拍的哪一张。
		var cel: int = REPLY[_part][index] # 两个席位的节奏相反。
		var drive := 1.0-smoothstep(0.08,0.46,music.phase) # 起音先探头。
		var size := (182.0 if lead else 126.0)*(0.89+0.11*progress+0.048*drive) # 挺身到喇叭冲观众的一刻。
		var span := size*(1.0-0.038*drive)*(0.68+0.32*progress) # 保持落脚，起音时压膝。
		var x := 0.0 if lead else (-148.0 if seat==1 else 148.0) # 中央留出接话空间。
		var z := (-69.0+drive*12.0 if lead else -114.0) # 侧席永远在后。
		actor.position = Vector3(x,-68.0+span*0.461,z)
		actor.scale = Vector3(-size if _part==1 and cel==1 else size,span,1.0)
		_ink[seat].uv1_offset = Vector3(cel*0.25,_part*0.5,0)
		_ink[seat].albedo_color = Color.WHITE if lead else Color("743553")
