## 原画网格播放器。每次只驻留当前动作的 CPU 数据和一个动态顶点缓冲。
extends MeshInstance2D

const ROOT := "res://assets/adventure/zombies/john/"
const MotionData := preload("res://scripts/character/zombie_boss/john/motion_data.gd")
## 当前动作已准备资源组；待机回退由本Boss的bank负责，不在播放器同步读取。
var bank: RefCounted
var clip: MotionData # 当前动作的轻量元信息。
var clip_name: String = "" # 资源键。
var raw := PackedByteArray() # 解压后的空间差分，不上传 GPU。
var base := PackedFloat32Array() # 第一帧原始坐标。
var vertices := PackedVector2Array() # 重用的动态网格顶点。
var accum := PackedInt32Array() # 单列垂直累加器。
var frame_index := -1 # 不重复上传相同采样。
var surface := ArrayMesh.new() # UV 和索引保持不变。
var _columns := 0 # 当前网格尺寸。
var _rows := 0
var _source := "" # 当前纹理名。
## CPU-side immutable source topology. Snapshot capture must never read back a GPU buffer.
var _source_uv:=PackedVector2Array()
var _source_indices:=PackedInt32Array()

## [param name] 为数值动作，[param art] 为四张原画之一；调用前必须交付完整[member bank]。
func select_clip(name: String, art: String) -> void:
	assert(bank != null)
	if name != clip_name:
		clip = bank.resource(ROOT + name + ".res") as MotionData
		assert(clip != null)
		raw = bank.bytes(ROOT + name + ".res")
		assert(raw.size() == clip.raw_size)
		base = clip.base_vertices.to_float32_array()
		clip_name = name
		frame_index = -1
		if _columns != clip.columns or _rows != clip.rows:
			_build_mesh(clip.columns, clip.rows)
	if _source != art:
		texture = bank.resource(ROOT + art + ".webp") as Texture2D
		assert(texture != null)
		_source = art

## 初始化一次共享拓扑。[param cols]、[param rows] 为采样网格尺寸。
func _build_mesh(cols: int, rows: int, aspect_scale:float=1.) -> void:
	_columns = cols
	_rows = rows
	vertices.resize(cols * rows)
	accum.resize(cols * 2)
	var uv := PackedVector2Array() # 原画采样 UV。
	var indices := PackedInt32Array() # 两三角形组成每个网格面。
	uv.resize(cols * rows)
	indices.resize((cols-1)*(rows-1)*6)
	var cursor:int=0
	for y in range(rows):
		for x in range(cols):
			var k := y * cols + x
			uv[k] = Vector2(float(x) / (cols - 1), float(y) / (rows - 1))
			vertices[k] = Vector2(uv[k].x * 550.0 - 275.0, uv[k].y * 550.0 - 550.0)
			if aspect_scale!=1.:vertices[k].x*=aspect_scale
			if x < cols - 1 and y < rows - 1:
				indices[cursor]=k;indices[cursor+1]=k+1;indices[cursor+2]=k+cols
				indices[cursor+3]=k+1;indices[cursor+4]=k+cols+1;indices[cursor+5]=k+cols
				cursor+=6
	var arrays := [] # 静态 UV、动态坐标缓冲。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	_source_uv=uv;_source_indices=indices
	surface = ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	mesh = surface

## Freeze the current CPU vertices and immutable topology; no render-thread synchronization.
func snapshot_arrays()->Array:
	var arrays:Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_TEX_UV]=_source_uv
	arrays[Mesh.ARRAY_INDEX]=_source_indices
	return arrays

## [param seconds] 为该姿态片段局部时间。只更新变化帧的顶点缓冲。
func sample(seconds: float) -> void:
	var index := clampi(roundi(seconds * clip.fps),0,clip.frame_count-1)
	if frame_index == index:
		return
	frame_index = index
	vertices=decode_frame(index)
	surface.surface_update_vertex_region(0,0,vertices.to_byte_array())

## Pure CPU decode. Cinematic interpolation uses this without two transient GPU uploads.
func decode_frame(index:int)->PackedVector2Array:
	var result:=PackedVector2Array()
	result.resize(_columns*_rows)
	var offset := index * _columns * _rows * 4 # 每顶点两个 int16。
	accum.fill(0)
	for y in range(_rows):
		var sx := 0 # 当前行水平差分累计。
		var sy := 0
		for x in range(_columns):
			var k := y * _columns + x
			var xi := x * 2
			accum[xi] += raw.decode_s16(offset + k * 4)
			accum[xi+1] += raw.decode_s16(offset + k * 4 + 2)
			sx += accum[xi]
			sy += accum[xi+1]
			result[k] = Vector2(base[k*2]+sx/32.0,base[k*2+1]+sy/32.0)
	return result

## [param uv] 为原画上的锚点。双线性采样当前实际形变网格。
func anchor(uv: Vector2) -> Vector2:
	return anchor_from(vertices,uv,position)

## Same bilinear sampling for an immutable predicted impact mesh.
func anchor_from(points:PackedVector2Array,uv:Vector2,offset:Vector2)->Vector2:
	var gx := clampf(uv.x,0,1)*(_columns-1)
	var gy := clampf(uv.y,0,1)*(_rows-1)
	var x := mini(floori(gx),_columns-2)
	var y := mini(floori(gy),_rows-2)
	var k := y*_columns+x
	return points[k].lerp(points[k+1],gx-x).lerp(points[k+_columns].lerp(points[k+_columns+1],gx-x),gy-y)+offset

## 卸载当前数值轨；纹理由 MeshInstance 的资源引用控制。
func release_clip() -> void:
	clip = null
	clip_name = ""
	raw = PackedByteArray()
	base = PackedFloat32Array()
	frame_index = -1

## 新技能接管时解除旧原画引用；动态拓扑本身可重用。
func release_visual()->void:
	release_clip();texture=null;_source=""

