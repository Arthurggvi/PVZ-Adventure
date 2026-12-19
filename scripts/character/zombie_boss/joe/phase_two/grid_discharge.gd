## Four continuously moving high-voltage fronts on the actual bridge rails.
## The current enters at the physical right terminal, runs along the conductor,
## arcs into each cell and leaves hot, decaying contact traces.
extends Node2D
const START:float=26.85
const STEP:float=.40
const ROW_DELAY:float=.083
var _records:Array[Dictionary]=[]
var _rows:Array[PackedVector2Array]=[]
var _ends:Array[Vector2]=[]
var _clock:float=0.
var _last:float=-1.
var _last_col:int=-1
var shock:float=0.
var _sources:Array[Vector4]=[]
var hits:int=0
var hit_callback:Callable
var flash:float=0.
var fronts:Array[Dictionary]=[]
func bind(game:MainGameManager,callback:Callable=Callable())->void:
	hit_callback=callback
	var mat:=CanvasItemMaterial.new();mat.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;material=mat
	for row:int in range(game.board.extent.x):
		var cells:Array[PlantCell]=game.board.row_cells(row)
		var end:Vector2=cells[-1].get_spawn_global_position()+Vector2(48.,-35.)
		_ends.append(end)
		var points:=PackedVector2Array()
		for j:int in range(cells.size()):
			var cell:PlantCell=cells[cells.size()-1-j]
			var pos:Vector2=cell.get_spawn_global_position()
			points.append(pos)
			_records.append({"point":pos,"row":row,"column":cell.row_col.y,"at":START+j*STEP+row*ROW_DELAY,"index":j})
		_rows.append(points)
	assert(_records.size()==44)
	print("JOE_GRID_PLAN cells=",_records.size()," lanes=",_ends.size()," right_to_left=true continuous_front=true")
func _point(row:int,u:float)->Vector2:
	var pts:PackedVector2Array=_rows[row]
	if u<0.:return _ends[row].lerp(pts[0],clampf(1.+u,0.,1.))
	if u>=pts.size()-1:return pts[-1]+Vector2(-44.*clampf(u-float(pts.size()-1),0.,1.),0.)
	var i:int=floori(u)
	return pts[i].lerp(pts[i+1],u-float(i))
func _envelope(age:float)->float:
	return exp(-maxf(0.,age)*12.) if age>=0. else .40*smoothstep(-.14,0.,age)
func lights()->Array[Vector4]:return _sources
func sample(t:float)->void:
	_clock=t;_sources.clear();fronts.clear();flash=0.
	shock=0.
	var column:int=floori((t-START)/STEP)
	if column>=0 and column<11:
		var a:float=t-START-float(column)*STEP
		shock=exp(-a*12.)*(1.65 if column==0 or column==10 else 1.)
		if column!=_last_col:
			_last_col=column;print("JOE_STORM_COLUMN ",column+1," time=",t)
	for rec:Dictionary in _records:
		if _last<float(rec.at) and t>=float(rec.at):
			hits+=1
			if hit_callback.is_valid():hit_callback.call(Vector2i(int(rec.row),int(rec.column)))
			print("JOE_GRID_HIT_REAL row=",int(rec.row)+1," col=",int(rec.column)+1," cue=",rec.at)
	for row:int in range(_rows.size()):
		var age:float=t-START-row*ROW_DELAY
		var u:float=age/STEP
		if u< -1.65 or u>11.7:continue
		var progress:float=clampf(u,-1.,11.)
		var point:Vector2=_point(row,progress)
		var active:float=smoothstep(-1.65,-.3,u)*(1.-smoothstep(10.8,11.7,u))
		var strike_age:float=fposmod(maxf(0.,age),STEP)
		var hit:float=_envelope(strike_age)*active if u>=0. and u<10.48 else 0.
		var peak:float=active*(1.22+hit*2.78)
		_sources.append(Vector4(point.x,point.y-39.,312.,peak))
		fronts.append({"row":row,"u":progress,"point":point,"power":active,"hit":hit,"age":age})
		flash=maxf(flash,hit*1.18)
	_last=t;queue_redraw()
func _draw()->void:
	# The new near/far plasma and impact nodes own all sweep geometry.
	pass
