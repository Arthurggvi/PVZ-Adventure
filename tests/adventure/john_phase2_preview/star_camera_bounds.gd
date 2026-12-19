## Stellar cinematic only. Constrain the actual camera footprint in BoardArt local space.
## Uses the final canvas transform (including viewport stretch, roll and background movement).
extends RefCounted

const MARGIN_LOCAL:float=7.0
const EPSILON:float=.10
const MAX_PASSES:int=3
var _renderer:Sprite2D
var _cam:Camera2D
var _frames:int=0
var _corrected:int=0
var _min_clearance:float=INF
var _max_zoom_adjust:float=1.
var _violations:int=0

func bind(renderer:Sprite2D,camera:Camera2D)->void:
	_renderer=renderer;_cam=camera
	assert(is_instance_valid(_renderer) and is_instance_valid(_cam))
	assert(_renderer.texture!=null)

## The visible rectangle is in viewport coordinates, not physical capture pixels.
func footprint()->Rect2:
	var viewport:Rect2=_renderer.get_viewport_rect()
	var inv:Transform2D=_renderer.get_global_transform_with_canvas().affine_inverse()
	var p:Vector2=inv*viewport.position
	var result:=Rect2(p,Vector2.ZERO)
	for v:Vector2 in [Vector2(viewport.end.x,viewport.position.y),viewport.end,Vector2(viewport.position.x,viewport.end.y)]:
		result=result.expand(inv*v)
	return result

func clearance()->float:
	var actual:Rect2=footprint()
	var board:Rect2=_renderer.get_rect()
	return minf(minf(actual.position.x-board.position.x,actual.position.y-board.position.y),
		minf(board.end.x-actual.end.x,board.end.y-actual.end.y))

## Solve scale first, then camera translation. Never scale/mirror the actual battle map.
func enforce(t:float)->void:
	var safe:Rect2=_renderer.get_rect().grow(-MARGIN_LOCAL)
	var original_zoom:Vector2=_cam.zoom
	var changed:bool=false
	for pass_index:int in range(MAX_PASSES):
		var actual:Rect2=footprint()
		var ratio:float=maxf(actual.size.x/safe.size.x,actual.size.y/safe.size.y)
		if ratio>1.:
			_cam.zoom*=ratio*1.0005
			_cam.force_update_scroll()
			actual=footprint();changed=true
		var half:Vector2=actual.size*.5
		var lo:Vector2=safe.position+half
		var hi:Vector2=safe.end-half
		var desired:Vector2=actual.get_center().clamp(lo,hi.max(lo))
		var delta:Vector2=desired-actual.get_center()
		if delta.length_squared()>.0001:
			_cam.global_position+=_renderer.global_transform.basis_xform(delta)
			_cam.force_update_scroll();changed=true
		var b:Rect2=footprint()
		if safe.grow(EPSILON).encloses(b):break
	_frames+=1
	if changed:_corrected+=1
	_max_zoom_adjust=maxf(_max_zoom_adjust,_cam.zoom.x/original_zoom.x)
	var c:float=clearance()
	_min_clearance=minf(_min_clearance,c)
	if c<MARGIN_LOCAL-EPSILON:
		_violations+=1
		push_error("STAR_CAMERA_BOUNDARY_FAIL t=%s clearance=%s footprint=%s map=%s"%[t,c,footprint(),_renderer.get_rect()])
		assert(false,"Stellar camera must remain within the real board")
	if _frames==1:
		print("STAR_CAMERA_GUARD_START viewport=",_renderer.get_viewport_rect()," board_local=",_renderer.get_rect()," clearance=",c)

func report()->void:
	print("STAR_CAMERA_GUARD_COMPLETE frames=",_frames," corrected=",_corrected," violations=",_violations," min_clearance_local=",_min_clearance," max_zoom_adjust=",_max_zoom_adjust)
	assert(_frames>0 and _violations==0 and _min_clearance>=MARGIN_LOCAL-EPSILON)

