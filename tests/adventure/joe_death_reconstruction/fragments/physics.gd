## 六块源纹理壳体的确定性抛体、一次弹跳及有限滚动；单位均为角色本地像素。
extends RefCounted
## 释放比主爆晚20ms，最大肩罩在1.40秒首次真实触地。
const RELEASE:float=0.02
const LAND_AT:Array[float]=[1.34,1.47,1.40,1.53,1.58,1.36]

## 同一冻结源基底下的可见轮廓最低点；碰地使用实际壳形而非矩形中心。
static func support(piece:Dictionary,angle:float)->float:
	var bottom:float=-INF
	var basis:Transform2D=piece.basis
	for point:Vector2 in piece.outline:
		bottom=maxf(bottom,(basis*point).rotated(angle).y)
		bottom=maxf(bottom,(basis*(point+Vector2(2.2,2.4))).rotated(angle).y)
	return bottom

## 求解首次触地初速；继续段只提前触地目标，不缩放释放、重力、反弹或滚动时钟。
static func prepare(piece:Dictionary,index:int,continuing:bool=false)->void:
	var unit:float=(piece.basis.x.length()+piece.basis.y.length())*.5/(270./416.)
	var light:float=1.-sqrt(clampf(float(piece.data.mass_relative)/.46,0.,1.))
	var direction:Array=piece.data.preferred_eject_direction_xyz
	piece.gravity=440.*unit
	var landing_delay:float=LAND_AT[index]-(.20 if continuing else 0.) # 继续段肩罩在主爆后1.20秒触地。
	piece.land_at=landing_delay # 供导演报告同一实际落地事件。
	piece.hit=landing_delay-RELEASE
	piece.spin=(1. if index%2==0 else -1.)*(2.0+4.1*light)
	piece.vx=float(direction[0])*lerpf(78.,155.,light)*unit
	var target_y:float=float(piece.floor)-support(piece,float(piece.spin)*float(piece.hit))
	piece.vy=(target_y-float(piece.start.y)-.5*float(piece.gravity)*pow(float(piece.hit),2.))/float(piece.hit)
	piece.bounce=sqrt(8.*lerpf(3.1,7.0,light)*unit/float(piece.gravity))

## elapsed 从释放起算；此函数不积累delta，暂停/重复采样不会更换轨迹或消除残骸。
static func frame(piece:Dictionary,elapsed:float)->Dictionary:
	var age:float=maxf(0.,elapsed)
	var hit:float=piece.hit
	var start:Vector2=piece.start
	var point:Vector2
	var angle:float
	if age<hit:
		angle=float(piece.spin)*age
		point=start+Vector2(float(piece.vx)*age,float(piece.vy)*age+.5*float(piece.gravity)*age*age)
	else:
		var contact_age:float=age-hit
		var roll:float=minf(contact_age,1.4)
		angle=float(piece.spin)*hit+float(piece.spin)*.16*(1.-exp(-4.*roll))/4.
		point=Vector2(start.x+float(piece.vx)*hit+float(piece.vx)*.28*(1.-exp(-3.6*roll))/3.6,float(piece.floor)-support(piece,angle))
		if contact_age<float(piece.bounce):
			point.y+=.5*float(piece.gravity)*contact_age*(contact_age-float(piece.bounce))
	return {"position":point,"angle":angle,"landed":age>=hit,"settled":age>=hit+1.4}
