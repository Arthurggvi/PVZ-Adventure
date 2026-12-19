## 开场掠飞和仲裁者入场共用的时间及横向投影。不依赖纹理、音效和画质。
extends RefCounted

## 发令后，先给号角一拍，再从视口右侧起飞的战斗秒。
const START_DELAY := 0.055
## 从右侧完全出画的位置飞到左侧完全出画的位置所用的战斗秒。
const CROSS_SECONDS := 1.06
## 开场领机的名义高度，占逻辑视口短边的比例。
const HEIGHT_RATIO := 0.54


## 返回 [param view] 下开场领机的名义高度，单位为逻辑视口像素。
static func height_at(view: Rect2) -> float:
	return HEIGHT_RATIO * minf(view.size.x, view.size.y)


## 返回归一时间 [param progress] 对应的归一位移，入画与离画较缓，掠过中段时加快。
static func travel_at(progress: float) -> float:
	return progress - 0.13 * sin(TAU * progress) / TAU


## 返回 [param view] 内已飞过 [param travel] 比例的中心 X。[param height] 为当次机体名义高度。
static func center_x(view: Rect2, height: float, travel: float) -> float:
	var margin: float = height * 0.75 # 滚转后的机尾和旋翼仍可在画面外完全进出。
	return view.end.x + margin - travel * (view.size.x + 2.0 * margin)


## 从发令后的 [param elapsed] 推算 [param view] 内进入遮挡区的 X。
## 仲裁者先在其后准备完整机身，真正揭示边缘由该帧领机的剪影驱动。
static func staging_x(view: Rect2, elapsed: float) -> float:
	var progress: float = clampf((elapsed - START_DELAY) / CROSS_SECONDS, 0.0, 1.0) # 开场发令时尾迹仍在屏幕外。
	var height: float = height_at(view) # 与实绘领机使用相同尺寸。
	return center_x(view, height, travel_at(progress)) - height * 0.17
