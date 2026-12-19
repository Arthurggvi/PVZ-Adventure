## 固定棋盘下的城市弱透视契约；坐标为世界像素，行程为公路近端参考单位。
extends RefCounted

const VIEW := Vector2(1422.0,800.0)
const DECK := Rect2(230.0,336.0,720.0,360.0)
const CURB_Y: float = 390.0
const ROAD_CENTER_X: float = 670.0
const ROAD_FAR_SCALE: float = 3.0/8.0
const ROAD_NEAR_SCALE: float = 1.15
## 由参考深度的倒数派生投影倍率；远端、中景、临街、近处分别使用同一行程。
const FAR_SCALE: float = 1.0/14.0
const MIDDLE_SCALE: float = 1.0/6.0
const STREET_SCALE: float = ROAD_FAR_SCALE
const NEAR_SCALE: float = 1.65

## 路程转为周期内投影位移，不积累过大的浮点坐标。
static func phase(distance: float, scale: float, period: float) -> float:
	return fposmod(distance*scale,period)

## [param lane_fraction] 真实地面横向等宽的位置，0=远路缘，1=近端。
## 返回该位置的屏幕投影倍率及 y，供兼容模式与 GPU 同步。
static func lane_projection(lane_fraction: float) -> Vector2:
	var s := 1.0/lerpf(1.0/ROAD_FAR_SCALE,1.0/ROAD_NEAR_SCALE,clampf(lane_fraction,0.0,1.0))
	var depth := (s-ROAD_FAR_SCALE)/(ROAD_NEAR_SCALE-ROAD_FAR_SCALE)
	return Vector2(s,lerpf(CURB_Y,VIEW.y,depth))
