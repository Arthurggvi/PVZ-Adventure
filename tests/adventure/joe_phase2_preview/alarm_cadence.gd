## Single source of truth for audible and visible emergency cadence.
extends RefCounted
const START:float=11.22
const PERIOD:float=1.40
const ON_END:float=.91
static func phase(t:float)->float:return fposmod(maxf(0.,t-START),PERIOD)
static func duty(p:float)->float:
	return smoothstep(0.,.075,p)*(1.-smoothstep(.74,ON_END,p))

