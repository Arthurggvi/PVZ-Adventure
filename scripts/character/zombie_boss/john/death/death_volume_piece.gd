## Closed, bevelled industrial assembly. Each face has actual 3D vertices
## and an outward normal. Project, cull and depth-sort before one triangle submission.
extends Node2D
const MaterialShader=preload("res://scripts/character/zombie_boss/john/death/death_fragment.gdshader")
var art:Texture2D
var faces:Array[Dictionary]=[]
var thickness:float=0.
var center:Vector2
var name_id:String
var shader:ShaderMaterial
var _basis:=Basis.IDENTITY
var _size:float=1.
var _tide:float=0.
var _axis:=Vector2.ZERO
var _depth:float=0.
var _heat:float=0.
var _alpha:float=1.
var _time:float=0.
var _view_z:float=0.
var _live:bool=false
var _vertex_count:int=0
const Wake=preload("res://scripts/character/zombie_boss/john/death/capture_wake.gd")
var _history:=PackedVector2Array()
func _triangle(a:Vector3,b:Vector3,c:Vector3,uvs:PackedVector2Array,wanted:Vector3)->void:
	var normal:Vector3=(b-a).cross(c-a).normalized()
	if normal.length_squared()<.001:return
	if normal.dot(wanted)<0.:
		var tmp:Vector3=b;b=c;c=tmp
		var tmp_uv:Vector2=uvs[1];uvs[1]=uvs[2];uvs[2]=tmp_uv
		normal=-normal
	faces.append({"v":[a,b,c],"uv":uvs,"normal":normal})
func setup(row:Dictionary,pose:Node2D,board:Sprite2D,disk:Texture2D,impact:PackedVector2Array=PackedVector2Array())->void:
	var mesh:Node2D=pose.mesh
	art=mesh.texture;name_id=row.name
	var root_scale:float=pose.global_scale.x/board.global_scale.x
	thickness=float(row.thickness)*root_scale*1.10
	var uv_center:=Vector2(float(row.center[0]),float(row.center[1]))
	center=board.to_local(pose.to_global(mesh.anchor(uv_center) if impact.is_empty() else mesh.anchor_from(impact,uv_center,Vector2.ZERO)))
	# Texture contours are authored in normalized source UV. Each ring is a
	# beveled cross section, with two large metal sidewalls and a separate backplate.
	for contour:Array in row.contours:
		var tex:=PackedVector2Array();var outline:=PackedVector2Array()
		for p:Array in contour:
			var q:=Vector2(float(p[0]),float(p[1]));tex.append(q)
			var v:Vector2=board.to_local(pose.to_global(mesh.anchor(q) if impact.is_empty() else mesh.anchor_from(impact,q,Vector2.ZERO)))-center
			outline.append(v)
		if outline.size()<3:continue
		var idx:PackedInt32Array=Geometry2D.triangulate_polygon(tex)
		if idx.is_empty():continue
		var rings:Array[PackedVector3Array]=[]
		var factors:PackedFloat32Array=PackedFloat32Array([.94,1.,.97,.84]) if bool(row.get("rounded",false)) else PackedFloat32Array([.965,1.,.983,.93]) # 正面倒角向原剪影外扩，背面保留压铸斜度。
		var zs:Array[float]=[0.,thickness*.17,thickness*.79,thickness] # 前倒角、暗夹层与后翻边分别接光。
		for j:int in range(4):
			var ring:=PackedVector3Array()
			for v:Vector2 in outline:ring.append(Vector3(v.x*factors[j],v.y*factors[j],zs[j]))
			rings.append(ring)
		for k:int in range(0,idx.size(),3):
			var i:int=idx[k];var j:int=idx[k+1];var l:int=idx[k+2]
			_triangle(rings[0][i],rings[0][j],rings[0][l],PackedVector2Array([tex[i],tex[j],tex[l]]),Vector3(0,0,-1))
			_triangle(rings[3][i],rings[3][j],rings[3][l],PackedVector2Array([tex[i]+Vector2(4,0),tex[j]+Vector2(4,0),tex[l]+Vector2(4,0)]),Vector3(0,0,1))
		var signed:float=0.;var perimeter:float=0.
		for j:int in range(outline.size()):
			var k:int=(j+1)%outline.size()
			signed+=outline[j].cross(outline[k]);perimeter+=outline[j].distance_to(outline[k])
		var travelled:float=0.
		for j:int in range(outline.size()):
			var k:int=(j+1)%outline.size()
			var edge:Vector2=outline[k]-outline[j]
			var out:Vector2=edge.orthogonal().normalized()*(1. if signed>0. else -1.) # Godot 的 orthogonal 为顺时针法线，正环外侧在右。
			var n:=Vector3(out.x,out.y,0.)
			var u:float=2.+travelled/maxf(perimeter,1.)
			travelled+=edge.length()
			var v:float=2.+travelled/maxf(perimeter,1.)
			for l:int in range(3):
				var y0:float=zs[l]/thickness;var y1:float=zs[l+1]/thickness
				_triangle(rings[l][j],rings[l][k],rings[l+1][k],PackedVector2Array([Vector2(u,y0),Vector2(v,y0),Vector2(v,y1)]),n)
				_triangle(rings[l][j],rings[l+1][k],rings[l+1][j],PackedVector2Array([Vector2(u,y0),Vector2(v,y1),Vector2(u,y1)]),n)
		_vertex_count+=outline.size()*4
	# These are real armour shells, never a thick rectangular extrusion of a
	# human body part. The original silhouettes and metal rims define the geometry.
	shader=ShaderMaterial.new();shader.shader=MaterialShader
	shader.set_shader_parameter("platform_tex",board.get("platform_texture"))
	shader.set_shader_parameter("disk_tex",disk);material=shader
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	print("JOHN_DEATH_SOLID_PART ",name_id," thickness=",thickness," faces=",faces.size()," ring_vertices=",_vertex_count," armor_shell=true")
func present(pos:Vector2,rotation3:Basis,size:float,tide:float,axis:Vector2,depth:float,heat:float,alpha:float,time:float,view_z:float,inv:Transform2D,blast_age:float,history:PackedVector2Array)->void:
	position=pos;_basis=rotation3;_size=size;_tide=tide;_axis=axis
	_depth=depth;_heat=heat;_alpha=alpha;_time=time;_view_z=view_z;_history=history
	shader.set_shader_parameter("board_x",inv.x);shader.set_shader_parameter("board_y",inv.y)
	shader.set_shader_parameter("board_origin",inv.origin);shader.set_shader_parameter("depth",depth)
	shader.set_shader_parameter("piece_center",pos);shader.set_shader_parameter("sink_axis",axis)
	shader.set_shader_parameter("heat",heat);shader.set_shader_parameter("opacity",alpha);shader.set_shader_parameter("age",time);shader.set_shader_parameter("blast_age",blast_age)
	_live=true;queue_redraw()
func _project(v:Vector3)->Vector2:
	var factor:float=1./maxf(.38,1.+(v.z+_view_z)*.0032) # 近镜头大肩甲可占到原尺寸 2.6 倍，侧壁仍有透视厚度。
	var p:=Vector2(v.x,v.y)*_size*factor
	return p+_axis*p.dot(_axis)*_tide*2.4
func _draw()->void:
	if not _live or art==null:return
	var visible_faces:Array[Dictionary]=[]
	for f:Dictionary in faces:
		var n:Vector3=_basis*Vector3(f.normal)
		# Orthographic-facing cull on a closed volume, no collapse to a line.
		if n.z>.045:continue
		var a:Vector3=_basis*Vector3(f.v[0]);var b:Vector3=_basis*Vector3(f.v[1]);var c:Vector3=_basis*Vector3(f.v[2])
		# 每面复用顶点色传递当前镜头空间法线，让照明随翻滚与盘面方向变化。
		var col:=Color(n.x*.5+.5,n.y*.5+.5,n.z*.5+.5,1.) # 前盖、后盖和各段侧壁独立着色。
		visible_faces.append({"a":a,"b":b,"c":c,"uv":f.uv,"color":col,"z":(a.z+b.z+c.z)/3.})
	visible_faces.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a.z)>float(b.z))
	var verts:=PackedVector2Array();var uvs:=PackedVector2Array();var colors:=PackedColorArray();var ids:=PackedInt32Array()
	# Continuous analytic history; no frame-rate dependent threshold or straight-line wake.
	Wake.append(_history,position,_size,_time,_heat,name_id,verts,uvs,colors,ids)
	for f:Dictionary in visible_faces:
		var idx:int=verts.size()
		verts.append_array(PackedVector2Array([_project(f.a),_project(f.b),_project(f.c)]))
		uvs.append_array(f.uv);colors.append_array(PackedColorArray([f.color,f.color,f.color]))
		ids.append_array(PackedInt32Array([idx,idx+1,idx+2]))
	if not ids.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),ids,verts,colors,uvs,
			PackedInt32Array(),PackedFloat32Array(),art.get_rid())

