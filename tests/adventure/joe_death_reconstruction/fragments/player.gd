## 独立机械壳体播放器；与rig同父节点、position/scale相同，仅读取实际world骨骼。
extends Node2D
const Motion=preload("physics.gd")
## 六件固定节点；state公开分离/落地信息，主时钟由父导演独占。
var pieces:Array[Dictionary]=[]
var state:Dictionary={}
var _anchors:Dictionary={}
var _root:String
var _locked:bool=false
var _event:float=-1.
var _floor:float=0.
## 各件对应的真实机械骨轴，胸框使用胸廓边缘，避免骨盆落坠拖动胸纹理。
const AXES:Array=[['chest_left','chest_right'],['chest_left','chest_right'],['near_shoulder','near_elbow'],['near_elbow','near_wrist'],['near_elbow','near_wrist'],['spine_root','spine_top']]

## 创建透明源纹理的正面、暗侧壁与背面；没有实心矩形，也不复制整个人物。
func bind()->void:
	for child:Node in get_children():child.queue_free()
	pieces.clear();_locked=false;visible=false
	_root=get_script().resource_path.get_base_dir()+"/"
	var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(_root+"fragment_manifest.json"))
	var meta:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(_root+"../assets/joe_pose_04_anchors.json"))
	_anchors=meta.anchors
	for data:Dictionary in manifest.parts:
		var holder:=Node2D.new()
		holder.name=String(data.id);holder.z_index=-1 if float(data.depth_hint)<0. else 12
		add_child(holder)
		var image:=Image.new()
		image.load_png_from_buffer(FileAccess.get_file_as_bytes(_root+String(data.tight_file)))
		var texture:ImageTexture=ImageTexture.create_from_image(image)
		var centroid:Vector2=_point(data.alpha_centroid)
		var corner:Vector2=Vector2(float(data.source_bbox[0]),float(data.source_bbox[1]))-centroid
		for layer:int in range(3):
			var face:=Sprite2D.new()
			face.texture=texture;face.centered=false;face.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
			face.position=corner+Vector2(2.2,2.4)*(1.-float(layer)*.5)
			face.modulate=[Color(.13,.10,.17,1.),Color(.29,.22,.32,1.),Color.WHITE][layer]
			holder.add_child(face)
		var outline:PackedVector2Array=_contact_outline(image,corner)
		pieces.append({"data":data,"node":holder,"center":centroid,"outline":outline})

## 碰地取紧裁纹理真实alpha外包络；孔洞不改变最低点，背/侧壁偏移由物理层一并计算。
func _contact_outline(image:Image,corner:Vector2)->PackedVector2Array:
	var points:=PackedVector2Array()
	for y:int in range(image.get_height()):
		for x:int in range(image.get_width()):
			if image.get_pixel(x,y).a<.06:continue
			for offset:Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
				points.append(corner+Vector2(x,y)+offset)
	return Geometry2D.convex_hull(points)

## JSON像素对转Vector2，避免Variant数学推断改变坐标单位。
func _point(pair:Array)->Vector2:return Vector2(float(pair[0]),float(pair[1]))

## 以两枚实际世界锚点构造源像素到世界的相似变换，固定此件纹理尺度。
func _axis_transform(first:String,last:String,world:Dictionary)->Transform2D:
	var a:Vector2=_point(_anchors[first])
	var b:Vector2=_point(_anchors[last])
	var va:Vector2=b-a
	var wa:Vector2=world[first]
	var wb:Vector2=world[last]
	var scale_value:float=wa.distance_to(wb)/maxf(va.length(),.001)
	var rotation_value:float=(wb-wa).angle()-va.angle()
	var x:Vector2=Vector2.RIGHT.rotated(rotation_value)*scale_value
	var y:Vector2=Vector2.DOWN.rotated(rotation_value)*scale_value
	return Transform2D(x,y,wa-x*a.x-y*a.y)

## 首爆冻结：优先明确的source->world矩阵，随后机械骨轴，最后实际脚底参考。
func _capture(rig_state:Dictionary)->void:
	var world:Dictionary=rig_state.get("world",{})
	_floor=to_local(Vector2(world.get("deck",global_position))).y
	var inverse:Transform2D=global_transform.affine_inverse()
	for i:int in range(pieces.size()):
		var piece:Dictionary=pieces[i]
		var mapping:Transform2D
		if rig_state.get("fragment_transform") is Transform2D:
			mapping=rig_state.fragment_transform
		elif world.has(AXES[i][0]) and world.has(AXES[i][1]):
			mapping=_axis_transform(AXES[i][0],AXES[i][1],world)
		elif world.has("far_sole_contact") and world.has("near_sole_contact"):
			mapping=_axis_transform("far_sole_contact","near_sole_contact",world)
		else:
			var unit:float=270./416.
			var center:float=(float(_anchors.near_heel[0])+float(_anchors.far_heel[0]))*.5
			mapping=global_transform*Transform2D(Vector2(unit,0.),Vector2(0.,unit),Vector2(-center,-425.)*unit)
		var local:Transform2D=inverse*mapping
		piece.basis=Transform2D(local.x,local.y,Vector2.ZERO)
		piece.start=local*Vector2(piece.center);piece.floor=_floor
		var continuing:bool=is_equal_approx(_event,2.65) # 与统一时间表的继续段main_at匹配。
		Motion.prepare(piece,i,continuing)
	_locked=true

## t与main_at均为真实导演秒；首爆+.02释放，不缩放整个人物、不淡出残骸。
func sample(t:float,main_at:float,rig_state:Dictionary)->void:
	if pieces.is_empty():return
	if not is_equal_approx(_event,main_at):_locked=false;_event=main_at
	var age:float=t-main_at
	if age<0.:
		_locked=false;visible=false;state={"released":false,"landed":[]};return
	if not _locked:_capture(rig_state)
	visible=age>=Motion.RELEASE
	var landed:Array[String]=[]
	var impact_times:Dictionary={}
	var origins:Dictionary={}
	for i:int in range(pieces.size()):
		var piece:Dictionary=pieces[i]
		var motion:Dictionary=Motion.frame(piece,age-Motion.RELEASE)
		var basis:Transform2D=piece.basis
		var holder:Node2D=piece.node
		holder.transform=Transform2D(basis.x.rotated(float(motion.angle)),basis.y.rotated(float(motion.angle)),motion.position)
		piece.current_angle=motion.angle
		origins[piece.data.id]=piece.start;impact_times[piece.data.id]=main_at+float(piece.land_at)
		if motion.landed:landed.append(String(piece.data.id))
	state={"released":visible,"landed":landed,"impact_times":impact_times,"origins":origins,"floor_y":_floor}
	queue_redraw()

## 每件一个柔边桥面投影；升高时变宽变淡，触地后保留窄接触影，没有额外粒子。
func _draw()->void:
	if not visible or not _locked:return
	for piece:Dictionary in pieces:
		var holder:Node2D=piece.node
		var height:float=maxf(0.,_floor-holder.position.y-Motion.support(piece,float(piece.get("current_angle",0.))))
		var unit:float=(piece.basis.x.length()+piece.basis.y.length())*.5
		var width:float=clampf(sqrt(float(piece.data.effective_area_px))*.45*unit,3.,14.)+height*.024
		var extent:Vector2=Vector2(width,1.1+height*.012)
		var center:Vector2=Vector2(holder.position.x,_floor+.8)
		var dark:Color=Color(.012,.009,.018,.24/(1.+height*.035))
		for edge:int in range(16):
			var a:float=TAU*float(edge)/16.
			var b:float=TAU*float(edge+1)/16.
			draw_polygon(PackedVector2Array([center,center+Vector2(cos(a),sin(a))*extent,center+Vector2(cos(b),sin(b))*extent]),PackedColorArray([dark,Color(dark,0.),Color(dark,0.)]))
