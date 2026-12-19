## 终局故障专用的非同步导轨级联。与常规技能的同步44格扫描完全分开。
extends Node2D
const START:float=26.85
const DELAY:Array[float]=[.77,.35,0.,.49]
const SPEED:Array[float]=[.35,.31,.30,.34]
const RELAYS:Array[int]=[0,4,10]
var _rows:Array[PackedVector2Array]=[]
var _ends:Array[Vector2]=[]
var _records:Array[Dictionary]=[]
var fronts:Array[Dictionary]=[]
var _sources:Array[Vector4]=[]
var flash:float=0.
var _last:float=-INF
var hits:int=0
func bind(game:MainGameManager)->void:
	for row:int in range(game.board.extent.x):
		var cells:Array[PlantCell]=game.board.row_cells(row)
		_ends.append(cells[-1].get_spawn_global_position()+Vector2(48.,-35.))
		var points:=PackedVector2Array()
		for j:int in range(cells.size()):
			points.append(cells[cells.size()-1-j].get_spawn_global_position())
		_rows.append(points)
		for relay:int in RELAYS:
			_records.append({"point":points[relay],"row":row,"column":cells.size()-1-relay,"index":relay,
				"at":START+DELAY[row]+float(relay)*SPEED[row]})
	print("JOE_REBUILD_TERMINALS contacts=",_records.size()," independent_feeders=true")
func _point(row:int,u:float)->Vector2:
	var pts:PackedVector2Array=_rows[row]
	if u<0.:return _ends[row].lerp(pts[0],clampf(1.+u,0.,1.))
	if u>=pts.size()-1:return pts[-1]+Vector2(-44.*clampf(u-float(pts.size()-1),0.,1.),0.)
	var i:int=floori(u)
	return pts[i].lerp(pts[i+1],u-float(i))
func lights()->Array[Vector4]:return _sources
func sample(t:float)->void:
	fronts.clear();_sources.clear();flash=0.
	for rec:Dictionary in _records:
		if _last<float(rec.at) and t>=float(rec.at):
			hits+=1;print("JOE_REBUILD_RELAY_LOST row=",rec.row," col=",rec.column," time=",rec.at)
	for row:int in range(_rows.size()):
		var a:float=t-START-DELAY[row]
		var u:float=a/SPEED[row]
		if u<-.85 or u>11.1:continue
		var pos:Vector2=_point(row,clampf(u,-1.,11.))
		var active:float=smoothstep(-.85,.0,u)*(1.-smoothstep(10.15,11.1,u))
		var hit:float=0.
		for relay:int in RELAYS:
			var age:float=a-float(relay)*SPEED[row]
			if age>=0.:hit=maxf(hit,exp(-age*12.))
			elif age>-.10:hit=maxf(hit,.22*smoothstep(-.1,0.,age))
		# 每条支路仅在自己的真实中继断开时产生高能回击。
		var power:float=active*(.38+.62*hit)
		fronts.append({"row":row,"u":clampf(u,-1.,11.),"point":pos,"power":power,"hit":hit,"age":a})
		_sources.append(Vector4(pos.x,pos.y-39.,220.,active*(.65+hit*2.15)))
		flash=maxf(flash,hit*.92)
	_last=t
