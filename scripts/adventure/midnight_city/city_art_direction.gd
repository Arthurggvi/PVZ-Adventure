## Route-local final art direction, no combat state or resource ownership.
## Smooth, cyclic interpolation preserves both camera and audio continuity.
extends RefCounted
const PERIOD := 1800.0
# [route metres, shot, focal, tilt, exposure, halation, air, shutter, quiet, transit]
# Centers: media around x=-100/-216, quiet avenue -380, gold tower -675,
# nightlife x=710, open transit x=495, holographic facade x=170.
const SHOTS := [
	[95.0,"commerce",705.0,6.4,1.04,1.18,.94,1.08,.04,.92],
	[225.0,"commerce",685.0,3.0,1.02,1.14,.97,1.04,.08,.91],
	[380.0,"solitude",555.0,-22.0,.96,.76,1.40,.88,.99,.55],
	[675.0,"canyon",820.0,9.0,1.07,1.12,1.02,1.04,.28,.72],
	[875.0,"solitude",610.0,-8.0,.97,.75,1.23,.92,.87,.64],
	# Dense science-fiction commerce district (world x=640..900).
	[935.0,"neon",655.0,-5.0,1.01,1.34,1.25,1.06,.03,.96],
	[1005.0,"neon",670.0,0.5,1.03,1.40,1.38,1.09,.02,1.05],
	[1075.0,"neon",710.0,4.0,1.01,1.38,1.28,1.10,.01,1.06],
	[1130.0,"neon",650.0,-5.0,1.02,1.32,1.20,1.04,.03,1.02],
	# Preserve the visible window of the real transit live-news display.
	[1216.5,"commerce",706.0,1.35,1.06,1.03,1.05,1.04,.16,1.04],
	[1305.0,"overlook",555.0,-22.5,1.10,.86,1.48,.95,.64,1.12],
	[1480.0,"overlook",575.0,-12.0,1.08,.92,1.35,.99,.42,1.10],
	[1630.0,"spectacle",620.0,-6.0,1.06,1.20,1.10,1.11,.07,.98],
	[1730.0,"spectacle",690.0,1.0,1.03,1.13,1.02,1.07,.04,.92],
]
static func sample(route: float) -> Dictionary:
	var p:=fposmod(route,PERIOD)
	var n:=SHOTS.size()
	var a: Array=SHOTS[n-1]
	var b: Array=SHOTS[0]
	var lo:=float(a[0])-PERIOD
	var hi:=float(b[0])
	if p>=float(a[0]):
		lo=float(a[0])
		hi=float(b[0])+PERIOD
	elif p>=float(SHOTS[0][0]):
		for i: int in range(n-1):
			if p<float(SHOTS[i+1][0]):
				a=SHOTS[i]
				b=SHOTS[i+1]
				lo=float(a[0])
				hi=float(b[0])
				break
	var t:=smoothstep(lo,hi,p)
	# 俯瞰与新闻镜头都必须保留准确端点。短距离大角度过渡
	# 使用连续加减速的梯形角速度，避免 smoothstep 的中段峰值超限。
	var span:=maxf(hi-lo,.001)
	var slope:=absf(float(b[3])-float(a[3]))/span
	var tilt_blend:=t
	if slope*1.5>.285:
		var u:=clampf((p-lo)/span,0.0,1.0)
		var ease:=clampf(1.0-slope/.292,.025,.48)
		if u<ease:
			tilt_blend=u*u/(2.0*ease*(1.0-ease))
		elif u>1.0-ease:
			tilt_blend=1.0-(1.0-u)*(1.0-u)/(2.0*ease*(1.0-ease))
		else:
			tilt_blend=(u-.5*ease)/(1.0-ease)
	return {"shot":a[1] if t<.5 else b[1],"focal":lerpf(a[2],b[2],t),
		"tilt":lerpf(a[3],b[3],tilt_blend),"exposure":lerpf(a[4],b[4],t),
		"halation":lerpf(a[5],b[5],t),"air":lerpf(a[6],b[6],t),
		"shutter":lerpf(a[7],b[7],t),"quiet":lerpf(a[8],b[8],t),
		"transit":lerpf(a[9],b[9],t)}
