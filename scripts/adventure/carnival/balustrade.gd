## 组装舞台的硬景。弧阶、台缘和拱券使用同一世界坐标，布缝靠真实的轮廓遮挡。
extends RefCounted

## 主持台、镜头和脚跟共用的坐标系。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 只有装台时建网格，灯光和换景不拆掉三角面。
const Wood := preload("res://scripts/adventure/carnival/joinery.gd")

## 实木、铜和黑绒上的烤漆。
var _base := Wood.paint()
## 听到和弦才亮的灯槽。
var _strip := Wood.paint()
## 远端辐射灯鼓的透光片。
var _sun := ShaderMaterial.new()
## 倒影前方的半透明漆。
var _stage := ShaderMaterial.new()
## 低处前帷和两道后帷，各自占一个有体积的褶面。
var _velvet := Wood.paint()
## 一整套舞台共用这个空间。
var _world: Node

## 只在 [param mount] 内挂一次景。端点次序取决于背面是不是也暴露给摄影机。
func build(mount: Node) -> void:
	_world = mount
	_lacquer()
	_marble()
	_dais()
	_vaults()
	_canopy()
	_disc()

## [param late] 为深夜场标记。一道暗紫冷光照到红绒背后，追光本身仍可照出暖色。
func turn(late: bool) -> void:
	_base.albedo_color = Color("cec1fc") if late else Color.WHITE
	_velvet.albedo_color = Color("a67aed") if late else Color.WHITE
	_sun.set_shader_parameter(&"late",float(late))
	_stage.set_shader_parameter(&"late",float(late))

## [param color] 是台唇灯色，[param notes] 是打击与旋律，[param wash] 给出曝光和乐句位置。
## [param lid] 是机柜翻开的程度，控制琴台下方的两团暖光和冷光。
func light(color: Color, notes: Vector4, wash: Vector4, lid := 0.0) -> void:
	var band := color.lerp(Color("ffe69c"),0.31) # 黄铜打底。
	var lit := band*(0.47+0.19*notes.z+0.23*notes.x+0.44*wash.y-0.21*wash.z) # 给过场退火的冷光留下最低照度。
	_strip.albedo_color = Color(lit,1.0)
	_sun.set_shader_parameter(&"wash",wash)
	_sun.set_shader_parameter(&"notes",notes)
	_sun.set_shader_parameter(&"gel",color)
	_stage.set_shader_parameter(&"gel",color)
	_stage.set_shader_parameter(&"wash",wash)
	_stage.set_shader_parameter(&"band",lid*(0.47+0.39*notes.x+0.24*notes.z))

## 黑镜下的左右柜是按水平面翻转的真几何，薄漆只决定能透出多少。
func _lacquer() -> void:
	var floor_mesh := PlaneMesh.new() # 足够大的台板给侧机和低机留出出血。
	floor_mesh.size = Vector2(4180,2650)
	_stage.shader = preload("res://scripts/adventure/carnival/lacquer.gdshader")
	Wood.fit(_world,floor_mesh,_stage).position = Vector3(0,Plan.BOARDS,-485)

## 走台的六段同心弧。每级弧线前缘离本拍的实际靴跟十五单位。
func _marble() -> void:
	var stone := Wood.new() # 宽阶正面保留孔雀黑和珐琅红两个大面。
	var trim := Wood.new() # 灯片在局部隐藏到绒毯下面。
	for i: int in 6: # 一拍一级，由远往近。
		var step := Plan.step_at(Plan.STEPS[i]) # 踏步中心落点。
		var rear := Plan.step_at(Plan.STEPS[i-1]).z+15.0 if i>0 else -932.0 # 最末一段一直通向暗门。
		var front := step.z+15.0 # 过了靴尖才折向下一层。
		var ink := 0.81+0.037*i # 近处的端面更亮。
		for j: int in range(-20,20): # 每一级横向共四十块平面，转折不会影响脚印。
			var x := 20.0*j # 在投影后拉出弧度。
			var p := Vector3(x,step.y,front-0.00061*x*x) # 近边的左端点。
			var q := Vector3(x+20.0,step.y,front-0.00061*(x+20.0)*(x+20.0)) # 近边的右端点。
			var depth := Vector3.FORWARD*(front-rear) # 远边与上一级共用轮廓。
			var red := absf(x+10.0)<80.0 # 丑角的窄红毯。
			var top := Color("b12139") if red else Color("432134") # 面朝顶灯的颜色。
			var fold := Color("6b0c25") if red else Color("1b0d20") # 紧贴踏板的阴影。
			stone.face(p,q,q+depth,p+depth,Color(top*ink,1.0),fold)
			stone.face(p+Vector3.DOWN*10.0,q+Vector3.DOWN*10.0,q,p,Color("1d0818") if red else Color("0f0b1b"),fold)
			if red:
				continue
			var up := Vector3(0,0.15,0.2) # 收边位于立面前方。
			var down := Vector3(0,-2.4,0.2) # 高光只占踏板厚度的四分之一。
			trim.face(p+down,q+down,q+up,p+up,Color("e26548"),Color("fff3d6"))
	Wood.fit(_world,stone.bake(),_base)
	Wood.fit(_world,trim.bake(),_strip)

## [param radius] 在水平面给出椭圆半径，[param h] 为舞台标高，返回一圈以观众席为起点的轮廓。
func _oval(radius: Vector2, h: float) -> PackedVector3Array:
	var rim := PackedVector3Array() # 从台口正中出发，左右对称。
	for i: int in 96: # 镜头推进到靴跟时仍保持弧边。
		var a := TAU*i/96.0 # 与主轴的夹角。
		rim.append(Vector3(sin(a)*radius.x,h,cos(a)*radius.y))
	return rim

## 圆台上没有悬浮字和灯泡。弦月唇下亮出一条金线，脚灯投在暗绯色的整块天鹅绒上。
func _dais() -> void:
	var plinth := Wood.new() # 台阶。
	var band := Wood.new() # 唇线光。
	var ring := _oval(Vector2(174,103),Plan.BOARDS) # 最下层底圈与镜面相切。
	var rounds := [ # 沿台面剖开的层次，最后的高点为原点。
		[174,103,-9.5,Color("21081a")],[164,93,-7.7,Color("712039")],
		[164,93,-2.1,Color("1b0716")],[165,94,-0.8,Color("feeed4")],
		[161,90,0,Color("ef7852")],[155,86,0,Color("210817")],
		[152,84,0,Color("fec385")],[134,74,0,Color("62172b")],
		[131,72,0,Color("c65043")],[1,0.6,0,Color("76142a")]
	]
	for i: int in rounds.size(): # 不同面的灯片不能改变圆台本来的体积。
		var row: Array = rounds[i] # 平面截形。
		var next := _oval(Vector2(row[0],row[1]),row[2]) # 外圈或内圈。
		var spanner := band if i in [3,6] else plinth # 随音乐明暗的发光条。
		for j: int in ring.size(): # 对应圆周等分处连面。
			var k := (j+1)%ring.size() # 最后一面回到正中。
			var tint: Color = row[3] # 暗面从左右两端逐渐消失。
			var gain := 0.74+0.26*absf(cos(TAU*j/ring.size())) # 手绘明暗块。
			spanner.face(ring[j],ring[k],next[k],next[j],Color(tint*gain,1.0),Color("d52e47") if i==9 else tint)
		ring = next
	plinth.cap(ring,Color("d52e47"))
	Wood.fit(_world,plinth.bake(),_base)
	Wood.fit(_world,band.bake(),_strip)

## [param r] 是半圆券中心到内口的距离，[param z] 给出进深。侧柱一直落到台板上。
func _arch(r: float, z: float) -> PackedVector3Array:
	var path := PackedVector3Array([Vector3(-r,Plan.BOARDS,z)]) # 左柱脚。
	for j: int in 61: # 顶点为圆券最高点。
		var a := j*PI/60.0 # 只绕上半圆铺展。
		path.append(Vector3(-cos(a)*r,168.0+sin(a)*r,z))
	path.append(Vector3(r,Plan.BOARDS,z))
	return path

## 三道由远到近逐次挡住的拱门。摄影机移到侧面时，藏在红绒之后的铜面会逐一露出。
func _vaults() -> void:
	var arch := Wood.new() # 铜梁、背面与内侧厚度。
	var gilt := Wood.new() # 镜头看进去时只留两道灯。
	for i: int in 3: # 三个封闭的独立门洞。
		var r := [202.0,247.0,322.0][i] as float # 后门最小。
		var z := -1170.0+i*373.0 # 柱距与走台节拍无关。
		var points := _arch(r,z-82.0) # 每道门从背面起算。
		var trim := [ # 半径变化、纵深与明面颜色。
			[0,0,Color("300d22")],[6,5,Color("c54d31")],[10,5,Color("ffe9bc")],
			[20,12,Color("580c28")],[27,10,Color("93302d")],[31,-9,Color("3f1425")],
			[39,-7,Color("dc6741")],[57,-34,Color("471024")],[67,-82,Color("1c0818")]
		]
		for j: int in trim.size(): # 每两条平行轮廓合成一道券脚。
			var section: Array = trim[j] # 本节剖面。
			var next := _arch(r+section[0],z+section[1]) # 下一道轮廓。
			var tool := gilt if j==2 and i!=1 else arch # 偏中一座刻意留黑。
			for k: int in range(points.size()-1): # 半括号两端在台面之下，无需闭合。
				var ink: Color = section[2] # 门洞内由远及近的受光面。
				var dim := 0.7+0.3*absf(sin(PI*(k-1.0)/60.0)) # 头顶比地面反光更亮。
				tool.face(points[k],points[k+1],next[k+1],next[k],Color(ink*dim,1.0),ink)
			points = next
	Wood.fit(_world,arch.bake(),_base)
	Wood.fit(_world,gilt.bake(),_strip)

## 侧帷真实起褶，前帷的悬链下沿从边幕升向中轴。宽褶自身受光，缎面只留一圈滚边。
func _canopy() -> void:
	var velvet := Wood.new() # 左右翼的厚绒。
	var braid := Wood.new() # 下缘滚边。
	for side: int in [-1,1]: # 顶部的弧线往中央抬起。
		for layer: int in 3: # 三道前后互相遮蔽的垂幔。
			var start := [245.0,339.0,248.0][layer] as float # 两柱之间的黑暗缺口。
			var z := [-1340.0,-648.0,-235.0][layer] as float # 向观众方向错开。
			var end := Vector3.ZERO # 上一褶的下缘。
			var brow := Vector3.ZERO # 上一褶的顶部。
			for j: int in 161: # 垂直绒幕，越靠下越被两侧束起。
				var dx := j*12.4 # 未收绒时的材料长度。
				var flute := dx*0.048+sin(dx*0.013) # 每道褶的低谷各不相同。
				var plait := sin(flute)+0.29*cos(2.0*flute) # 折痕的深浅。
				var tip := Vector3(side*(start+dx),1105,z+plait*32) # 吊点。
				var base := Vector3(side*(start+dx+56.0),-38,z+plait*41) # 第一排观众看不到的底边。
				if j>0:
					var edge := 0.47+0.5*cos(flute-1.1) # 起绒的一面有软阴影。
					var light := Color("13091a").lerp(Color("be1431"),clampf(edge,0,1)) # 缝内保留中性的深紫。
					velvet.face(end,base,tip,brow,light.darkened(0.68),light)
				end = base
				brow = tip
		for layer: int in 2: # 悬垂横帷以整块弧线遮住摄影边界。
			var z := -114.0+layer*145.0 # 靠前的一片更薄。
			var p := Vector3.ZERO # 上一段下摆。
			var q := Vector3.ZERO # 上一段延展。
			for j: int in 121: # 每边三道大垂弧，主角正上方无流苏。
				var x := j*13.0 # 从中央向外展开。
				var wave := absf(sin(x*PI/522.0)) # 一道幕的弦长。
				var h := 425.0+layer*78.0-169.0*pow(wave,0.68) # 横帷开口。
				var base := Vector3(x*side,h,z+37*wave) # 弧线与纵深同时起伏。
				var top := Vector3(x*side,h+443,z-43) # 隐藏上边。
				if j>0:
					var ink := Color("710920").lerp(Color("de1433"),wave*0.72) # 重叠面受顶灯。
					velvet.face(p,base,top,q,ink,Color("1c0918"))
					braid.face(p+Vector3.DOWN*5,base+Vector3.DOWN*5,base,p,Color("712734"),Color("f7aa60"))
				p = base
				q = top
	Wood.fit(_world,velvet.bake(),_velvet)
	Wood.fit(_world,braid.bake(),_base)

## 远台太阳机。剧院中央的底片是一道大图形，走台时被门券和琴键逐层遮住。
func _disc() -> void:
	_sun.shader = preload("res://scripts/adventure/carnival/heliograph.gdshader")
	var circle := QuadMesh.new() # 画幅上下多出镜头摇动所需的出血。
	circle.size = Vector2(4500,2800)
	Wood.fit(_world,circle,_sun).position = Vector3(0.0,144,-1760)
