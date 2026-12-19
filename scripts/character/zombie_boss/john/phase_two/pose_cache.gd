## Cache only two adjacent source frames and a few topology weight sets.
## Original meshes and their interpolation are retained, without intermediate GPU uploads.
extends RefCounted

var _clip:Resource
var _frames:Dictionary={}
var _weight_key:String=""
var _weights:=PackedVector3Array()

func interpolated(pose:Node2D,frame:float)->PackedVector2Array:
	if _clip!=pose.clip:
		_clip=pose.clip
		_frames.clear()
	var first:int=floori(frame)
	var second:int=mini(first+1,pose.clip.frame_count-1)
	for key:int in _frames.keys():
		if key!=first and key!=second:_frames.erase(key)
	if not _frames.has(first):_frames[first]=pose.decode_frame(first)
	var result:PackedVector2Array=_frames[first].duplicate()
	var fraction:float=frame-float(first)
	if fraction>.001 and second!=first:
		if not _frames.has(second):_frames[second]=pose.decode_frame(second)
		var next:PackedVector2Array=_frames[second]
		for i:int in result.size():result[i]=result[i].lerp(next[i],fraction)
	return result

## All three weights are independent of time and original source vertex positions.
func weights(columns:int,rows:int,head_uv:Vector2)->PackedVector3Array:
	var key:String="%d:%d:%.5f:%.5f"%[columns,rows,head_uv.x,head_uv.y]
	if key==_weight_key:return _weights
	_weight_key=key;_weights.resize(columns*rows)
	for y:int in rows:
		for x:int in columns:
			var uv:=Vector2(float(x)/float(columns-1),float(y)/float(rows-1))
			_weights[y*columns+x]=Vector3(exp(-pow((uv.x-head_uv.x)/.16,2.)-pow((uv.y-head_uv.y)/.15,2.)),exp(-pow((uv.y-.46)/.24,2.)),smoothstep(.63,.96,uv.y))
	return _weights
