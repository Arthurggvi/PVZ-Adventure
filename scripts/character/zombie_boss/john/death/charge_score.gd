## 约翰死亡专轨的真实秒数。重写落膝与内爆之间的谱面，爆后视效仍以原来的爆龄采样。
extends RefCounted

## 两次触地后，炉眼开始向胸口供料。
const DRAW := 3.80
## 撑地手第一次截断热流。
const SHEAR := 7.20
## 远肩被引力拖回胸口。
const SHOULDER := 9.85
## 最后一次反撑失败，全部进料口闭合。
const BREAK := 12.40
## 收成针点后仅剩机械停转的余振。
const PIN := 14.85
## 谱面的真正主击，原生清场、声轨和摄影都在此交接。
const HIT := 15.65
## 主击后的原生装甲轨迹与结算保持原速。
const END := 20.60
## 原网格落地与飞散片段间的形变采样边界，单位为源动画秒。
const CLIP_HIT := 6.65

## [param elapsed] 是真实死亡时间。额外的九秒属于蓄力；首段接地与随后飞散均按一倍速。
static func source_time(elapsed: float) -> float:
	if elapsed <= DRAW:
		return elapsed
	if elapsed < HIT:
		return lerpf(DRAW,CLIP_HIT,(elapsed-DRAW)/(HIT-DRAW))
	return CLIP_HIT+(elapsed-HIT)

## [param t] 为真实秒数。第一次只扯起一侧炉灰，在断流后喘息，第二次卷过全桥，第三次回抽至静止。
static func tide(t: float) -> float:
	var first := smoothstep(DRAW,6.85,t)*(1.-smoothstep(SHEAR,SHEAR+.52,t)) # 被前臂截断的单侧压力。
	var second := smoothstep(7.60,10.50,t)*(1.-smoothstep(10.62,11.58,t)) # 绕过肩甲后逐步泄压。
	var third := smoothstep(11.16,13.33,t)*(1.-smoothstep(13.68,PIN+.22,t)) # 最后一轮回抽将高光和灰带剥离。
	return .57*first + .87*second + third
