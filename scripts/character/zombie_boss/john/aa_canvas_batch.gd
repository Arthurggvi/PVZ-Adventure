## Ordered canvas triangle batching with analytic antialias fringes.
## Same centre lines, widths, colors, texture coordinates and draw order.
## A material/texture boundary flushes; additive callers can freely group their lines.
extends RefCounted
var _canvas:CanvasItem
var _texture:Texture2D
var _v:=PackedVector2Array()
var _c:=PackedColorArray()
var _uv:=PackedVector2Array()
var _i:=PackedInt32Array()
var _aa:float=1.
var submissions:int=0
var primitives:int=0
# Only a bounded set of immutable relative index patterns, shared by all strokes in
# this renderer. Each active batch still submits its exact original index count.
var _topologies:Dictionary={}
var _normals:=PackedVector2Array()
## 当前路径的每条原始单位线段方向；多层描边共用。
var _directions:=PackedVector2Array()
var _first_dir:Vector2
var _last_dir:Vector2
var _path_count:int=0
var _closed:bool=false

func begin(canvas:CanvasItem)->void:
	_canvas=canvas;_texture=null;submissions=0;primitives=0
	_reset()
	# Native antialiasing is approximately one screen pixel. Scale with the real canvas.
	var transform:Transform2D=canvas.get_global_transform_with_canvas()
	_aa=1./maxf(.25,(transform.x.length()+transform.y.length())*.5)

func _reset()->void:
	_v.clear();_c.clear();_uv.clear();_i.clear()

func _use(tex:Texture2D)->void:
	if tex==_texture:return
	flush()
	_texture=tex

func _vertex(p:Vector2,c:Color,uv:Vector2=Vector2.ZERO)->void:
	_v.append(p);_c.append(c)
	if _texture!=null:_uv.append(uv)

## Fixed 18-index strip interval: fringe, core, fringe. Preserve original winding.
func _topology(rows:int,closed:bool)->PackedInt32Array:
	var key:int=rows*2+int(closed)
	if _topologies.has(key):return _topologies[key]
	var order:=PackedInt32Array()
	var intervals:int=rows if closed else rows-1
	order.resize(intervals*18)
	var cursor:int=0
	for j:int in intervals:
		var first:int=j*4;var second:int=((j+1)%rows)*4
		for side:int in 3:
			var a:int=first+side;var b:int=second+side
			order[cursor]=a;order[cursor+1]=a+1;order[cursor+2]=b+1
			order[cursor+3]=a;order[cursor+4]=b+1;order[cursor+5]=b
			cursor+=6
	# Native paths have 2–65 sections. Do not grow a cache for arbitrarily long paths.
	if rows<=80:_topologies[key]=order
	return order

func _append_topology(base:int,rows:int,closed:bool)->void:
	var order:PackedInt32Array=_topology(rows,closed)
	var offset:int=_i.size()
	_i.resize(offset+order.size())
	for j:int in order.size():_i[offset+j]=base+order[j]

## Flush only at a real texture ordering boundary. Never reorder blended faces.
func flush()->void:
	if not _i.is_empty():
		var texture_rid:RID=_texture.get_rid() if _texture!=null else RID()
		RenderingServer.canvas_item_add_triangle_array(_canvas.get_canvas_item(),_i,_v,_c,_uv,PackedInt32Array(),PackedFloat32Array(),texture_rid)
		submissions+=1
	_reset()

func end()->void:
	flush();_canvas=null;_texture=null

func triangles(points:PackedVector2Array,order:PackedInt32Array,tints:PackedColorArray,tex:Texture2D=null,uv:PackedVector2Array=PackedVector2Array())->void:
	if order.is_empty():return
	_use(tex)
	var offset:int=_v.size()
	_v.append_array(points);_c.append_array(tints)
	if tex!=null:_uv.append_array(uv)
	for n:int in order:_i.append(offset+n)
	primitives+=1

func face(points:PackedVector2Array,order:PackedInt32Array,tint:Color,tex:Texture2D=null,uv:PackedVector2Array=PackedVector2Array())->void:
	var colors:=PackedColorArray();colors.resize(points.size());colors.fill(tint)
	triangles(points,order,colors,tex,uv)

func polygon(points:PackedVector2Array,colors:PackedColorArray)->void:
	triangles(points,Geometry2D.triangulate_polygon(points),colors)

func textured_rect(tex:Texture2D,rect:Rect2,color:Color)->void:
	var p:=rect.position;var e:=rect.end
	face(PackedVector2Array([p,Vector2(e.x,p.y),e,Vector2(p.x,e.y)]),PackedInt32Array([0,1,2,0,2,3]),color,tex,PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]))

## Four vertices per section: transparent fringe, core edge, core edge, transparent fringe.
func _section(p:Vector2,n:Vector2,half:float,fringe:float,color:Color)->void:
	var transparent:=Color(color,0.)
	_vertex(p+n*(half+fringe),transparent)
	_vertex(p+n*half,color)
	_vertex(p-n*half,color)
	_vertex(p-n*(half+fringe),transparent)

func _cap(p:Vector2,n:Vector2,half:float,fringe:float,color:Color)->void:
	_vertex(p+n*(half+fringe),Color(color,0.))
	_vertex(p+n*half,Color(color,0.))
	_vertex(p-n*half,Color(color,0.))
	_vertex(p-n*(half+fringe),Color(color,0.))

func line(a:Vector2,b:Vector2,color:Color,width:float)->void:
	if color.a<=0. or width<=0. or a.distance_squared_to(b)<.000001:return
	_use(null);primitives+=1
	var direction:Vector2=(b-a).normalized()
	var n:Vector2=direction.orthogonal()
	var half:float=maxf(0.,width*.5-_aa*.5)
	var stroke:Color=Color(color,color.a*minf(1.,width/_aa))
	var base:int=_v.size()
	var cap:float=minf(_aa*.5,a.distance_to(b)*.45)
	_cap(a-direction*_aa*.5,n,half,_aa,stroke)
	_section(a+direction*cap,n,half,_aa,stroke)
	_section(b-direction*cap,n,half,_aa,stroke)
	_cap(b+direction*_aa*.5,n,half,_aa,stroke)
	_append_topology(base,4,false)

## Compute the exact authored join directions once, regardless of the number of
## glow/core strokes. All subsequent widths reuse this CPU-only path frame.
func _prepare_path(points:PackedVector2Array)->bool:
	_path_count=points.size()
	_closed=points[0].distance_squared_to(points[-1])<.00001
	if _closed:_path_count-=1
	if _path_count<2:return false
	var segment_count: int = _path_count if _closed else _path_count-1 # 原有闭合/开放路径段数。
	_directions.resize(segment_count)
	for k:int in segment_count: # 每条线段只归一化一次。
		_directions[k]=(points[(k+1)%_path_count]-points[k]).normalized()
	_first_dir=_directions[0]
	_last_dir=_directions[_path_count-2]
	_normals.resize(_path_count)
	for k:int in _path_count: # 原接缝规则，包括重复顶点退化处理。
		var d0:Vector2=_directions[(k+segment_count-1)%segment_count] if _closed or k>0 else Vector2.ZERO
		var d1:Vector2=_directions[k%segment_count] if _closed or k<_path_count-1 else Vector2.ZERO
		if d0.is_zero_approx():d0=d1
		if d1.is_zero_approx():d1=d0
		var n0:Vector2=d0.orthogonal();var n1:Vector2=d1.orthogonal()
		var m:Vector2=(n0+n1).normalized()
		if m.is_zero_approx():m=n1
		_normals[k]=m*(1./maxf(.4,m.dot(n1)))
	return true

func _stroke(points:PackedVector2Array,color:Color,width:float)->void:
	if color.a<=0. or width<=0.:return
	_use(null);primitives+=1
	var base:int=_v.size()
	var half:float=maxf(0.,width*.5-_aa*.5)
	var tint:Color=Color(color,color.a*minf(1.,width/_aa))
	if not _closed:_cap(points[0]-_first_dir*_aa*.5,_first_dir.orthogonal(),half,_aa,tint)
	for k:int in _path_count:_section(points[k],_normals[k],half,_aa,tint)
	if not _closed:_cap(points[_path_count-1]+_last_dir*_aa*.5,_last_dir.orthogonal(),half,_aa,tint)
	_append_topology(base,_path_count if _closed else _path_count+2,_closed)

func polyline(points:PackedVector2Array,color:Color,width:float)->void:
	if points.size()<2 or color.a<=0. or width<=0.:return
	if points.size()==2:line(points[0],points[1],color,width);return
	if _prepare_path(points):_stroke(points,color,width)

## Layer order and all original colors/widths remain identical.
func polyline_layers(points:PackedVector2Array,colors:Array[Color],widths:Array[float])->void:
	if points.size()<2:return
	assert(colors.size()==widths.size())
	if points.size()==2:
		for j:int in colors.size():line(points[0],points[1],colors[j],widths[j])
		return
	if not _prepare_path(points):return
	for j:int in colors.size():_stroke(points,colors[j],widths[j])

## Retain the original contour triangulation and its exact self-intersection fallback.
func strip(upper:PackedVector2Array,lower:PackedVector2Array,color:Color)->void:
	if upper.size()<2 or upper.size()!=lower.size():return
	var contour:=upper.duplicate();var reverse:=lower.duplicate();reverse.reverse();contour.append_array(reverse)
	var order:=Geometry2D.triangulate_polygon(contour)
	if not order.is_empty():face(contour,order,color);return
	for k:int in upper.size()-1:
		_triangle(upper[k],lower[k],upper[k+1],color)
		_triangle(lower[k],lower[k+1],upper[k+1],color)

func _triangle(a:Vector2,b:Vector2,c:Vector2,color:Color)->void:
	if absf((b-a).cross(c-a))<=.001:return
	var points:=PackedVector2Array([a,b,c])
	face(points,Geometry2D.triangulate_polygon(points),color)

func streak(a:Vector2,b:Vector2,color:Color,width:float)->void:
	var d:Vector2=b-a
	if d.length_squared()<.1:return
	var n:Vector2=d.normalized().orthogonal()*width*.5
	var points:=PackedVector2Array([a+n,a-n,b])
	triangles(points,Geometry2D.triangulate_polygon(points),PackedColorArray([color,color,Color(color,0.)]))
