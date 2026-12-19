## 一扇带厚度的漆木转播屏。内外两端、前后盖和玻璃同轴，影像本身是有透视的实平面。
extends RefCounted

## 剧院留给节目机关的镜框平面。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 有色截面和双面烤漆材料。
const Wood := preload("res://scripts/adventure/carnival/joinery.gd")

## 琴盖和真实幕后的演出共用舞台拍号。
const Band := preload("res://scripts/adventure/carnival/bandstand.gd")
## 一套独立键盘和一位主奏。
var _pit := Band.new()

## 屏幕在正面机画幅里的挂点，抽奖时左台向内移。
var position := Vector2.ZERO
## 拍打、强风带来的短时滚转，单位为弧度。
var rotation := 0.0
## 单侧受力时的透视缩短。
var scale := Vector2.ONE
## 左侧为负，右侧为正。
var _side := 1
## 玻璃中点到吊架的偏移。
var _center := Vector3.ZERO
## 一张玻璃的横轴、竖轴和朝向。
var _pane := Basis.IDENTITY
## 原型和镜面之间只共享网格及视频材质。
var _body := Node3D.new()
## 地板下的虚像，用不透明物件遮蔽关系和漆面共同裁切。
var _ghost := Node3D.new()
## 两道压条接真灯，远端铜面不亮。
var _rim := Wood.paint()

## [param mount] 是实体舞台，[param side] 选择吊架，[param lens] 是事先接好的节目片源。
func hang(mount: Node, side: int, lens: ShaderMaterial) -> void:
	_side = side
	position = Plan.HINGE+Vector2(side*Plan.SPAN,0)
	_center = Plan.panel(side,Vector2(0.5,0.5))
	var h := Plan.panel(side,Vector2(1,0))-Plan.panel(side,Vector2(0,0)) # 画面上沿从左到右。
	var v := Plan.panel(side,Vector2.ZERO)-Plan.panel(side,Vector2(0,1)) # 竖边保持垂直。
	_pane = Basis(h,v,h.cross(v).normalized())
	_body.name = &"BoxLeft" if side<0 else &"BoxRight"
	_ghost.name = &"EchoLeft" if side<0 else &"EchoRight"
	mount.add_child(_body)
	mount.add_child(_ghost)
	var glass := QuadMesh.new() # 本来就是梯形在真透视中的投影，片面不再做第二次透视。
	glass.size = Vector2.ONE
	for wall: Node3D in [_body,_ghost]: # 镜像只取玻璃和机身轮廓。
		var screen := Wood.fit(wall,glass,lens) # 发光的一面。
		screen.transform = Transform3D(_pane,Vector3.ZERO)
	_case()
	_pit.build(mount,side)
	place(0.0,0.0,Color.WHITE)

## [param gap] 为沿边垂距，[param z] 是相对玻璃的厚度。按短边切去四角，得到八个截面顶点。
func _section(gap: float, z: float) -> PackedVector3Array:
	var half_x := 0.5+gap/_pane.x.length() # 等厚接缝。
	var half_y := 0.5+gap/_pane.y.length() # 竖向留白。
	var bevel := maxf(0.0,gap*0.85) # 靠近玻璃的那一圈切口最小。
	var dx := bevel/_pane.x.length() # 横向退让。
	var dy := bevel/_pane.y.length() # 纵向退让。
	var outline := PackedVector3Array() # 从左下角开始绕面一周。
	for sign_y: int in [-1,1]: # 上边顺序反过来。
		outline.append(_pane*Vector3(sign_y*half_x,sign_y*(half_y-dy),z))
		outline.append(_pane*Vector3(sign_y*(half_x-dx),sign_y*half_y,z))
		outline.append(_pane*Vector3(-sign_y*(half_x-dx),sign_y*half_y,z))
		outline.append(_pane*Vector3(-sign_y*half_x,sign_y*(half_y-dy),z))
	return outline

## 从玻璃内缘开始，一道哑光边、一层通电夹片、一条厚黑斜面，最后是厚机身和铸铜尾盖。
func _case() -> void:
	var main := Wood.new() # 暗漆不跟着灯芯闪烁。
	var live := Wood.new() # 夹片由外部调光。
	var current := _section(-0.9,0.49) # 压住最后一列像素。
	var parts := [ # 每圈的外扩量、厚度、明面与暗面。
		[2.2,2.5,Color("130d1b"),Color("140921")],
		[3.3,2.8,Color("cd946a"),Color("8a4834")],
		[5.5,3.2,Color("270f20"),Color("2c1222")],
		[7.5,3.2,Color.WHITE,Color("ffe7d8")],
		[10.4,3.5,Color("360c20"),Color("23071a")],
		[15.0,-3.6,Color("581127"),Color("180819")],
		[15.0,-29.0,Color("23081b"),Color("100817")],
		[14.7,-31.7,Color("8d432f"),Color("5f1e30")],
		[14.2,-43.0,Color("2c0c1e"),Color("100715")],
		[7.0,-54.0,Color("200819"),Color("120819")]
	]
	for i: int in parts.size(): # 转角各拐一次，紧接着的整面铺色。
		var row: Array = parts[i] # 截面定义。
		var next := _section(row[0],row[1]) # 下一圈边。
		var tool := live if i==3 else main # 唯一的灯带为一条连续的面。
		tool.skin(current,next,PackedColorArray([row[2],row[3],row[2],row[3],row[2],row[2],row[2],row[3]]))
		current = next
	var inset := _section(3.0,-54.8) # 内盖的暗棱，翻过头顶才能看见。
	var gilt := _section(1.0,-54.8) # 金边略窄，保持反光是一整条。
	var bevel := _section(-5.5,-54.5) # 从金线过渡到酒红暗面。
	main.skin(current,inset,[Color("53122b"),Color("281124")])
	main.skin(inset,gilt,[Color("d76032"),Color("fec671"),Color("dd6e3d"),Color("ffd58b")])
	main.skin(gilt,bevel,[Color("230c21")])
	var shade := Color("380b23") if _side<0 else Color("1a122f") # 背面沾到乐池两种不同的纸光。
	var reflection := Color("9f1b2d") if _side<0 else Color("155778") # 靠转轴一侧较亮。
	var a := _pane*Vector3(-0.49,-0.474,-54.61) # 手刷暗面沿折线走完一整块。
	var b := _pane*Vector3(0.49,-0.474,-54.61) # 右前角。
	var c := _pane*Vector3(0.49,0.474,-54.61) # 右后角。
	var d := _pane*Vector3(-0.49,0.474,-54.61) # 左后角。
	main.cap(bevel,shade)
	main.face(a,b,c,d,shade,reflection)
	var frame := main.bake() # 玻璃反射不需要另一组顶点。
	var material := Wood.paint() # 两只暗漆板使用相同的静态材料。
	Wood.fit(_body,frame,material)
	Wood.fit(_ghost,frame,material)
	Wood.fit(_body,live.bake(),_rim)

## 以 [param fold] 弧度绕内侧门轴开合。落靴回弹、风和移机都在这次求值中复位。
## [param hit] 是打击强度，[param key] 是两块玻璃相同的一层主色。
func place(fold: float, hit: float, key: Color) -> void:
	var rest := Plan.HINGE+Vector2(_side*Plan.SPAN,0) # 静止时台口的位置。
	var moved := (position-rest)/Plan.MAGNIFY # 换算吊轨的水平和垂直行程。
	var elbow := _pane.x*(-0.5*_side) # 内侧竖边，朝向舞者。
	var yaw := Basis(Vector3.UP,_side*fold) # 对称开启的活页。
	var center := _center+elbow-yaw*elbow+Vector3(moved.x,-moved.y,0.0) # 屏幕运动后的中心。
	var spin := Basis(Vector3.FORWARD,rotation)*yaw # 镜头平面里的受力方向。
	var hardware := Transform3D(spin.scaled(Vector3(scale.x,scale.y,1.0)),center) # 位置和角度只安装一次。
	_body.transform = hardware
	_mirror()
	_rim.albedo_color = Color(key.lerp(Color("ff684f"),0.34)*(0.36+0.48*hit),1.0)

## 在正常机位变换之后按 [param music] 的开度绕上沿折起。背后琴台只跟大轴转，不随上盖一起翻。
func raise_lid(music: Band.Rhythm) -> void:
	_pit.bank.visible = music.lift>0.065
	if not _pit.bank.visible:
		return
	var rail := _pane.x.normalized() # 屏顶实际有小仰角。
	_pit.bank.transform = _body.transform*Transform3D(Basis(rail,Vector3.UP,_pane.z),Vector3.ZERO)
	_pit.play(music)
	var hinge := _pane.y*0.552-_pane.z*51.0 # 合页藏在机壳背面。
	var tip := Basis(rail,-1.97*music.lift) # 最终停在超过直角的位置，背面不会遮住铜管。
	_body.transform *= Transform3D(tip,hinge-tip*hinge)
	_mirror()

## [param attached] 同时控制柜体和地板下的镜像，拆屏后不留一片亮着的玻璃。
func attached_to_rig(attached: bool) -> void:
	_body.visible = attached
	_ghost.visible = attached
	if not attached:
		_pit.bank.hide()

## 铜壳和玻璃在地板下的虚像随同一条铰链运动。
func _mirror() -> void:
	_ghost.transform = Transform3D(Basis.from_scale(Vector3(1,-1,1)),Vector3(0,2.0*Plan.BOARDS,0))*_body.transform
