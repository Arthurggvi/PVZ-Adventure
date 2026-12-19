## 保留批准预览导出的事件时钟，所有采样均以动作秒数计算，与帧率无关。
## 光弹行依次为出生时间、手侧、方向 x/y、速度、类型、种子、强度、原点 x/y；雷击保留预览字段。
extends RefCounted

## 推掌结束和蓄力开始时刻。
const START:=1.5
## 连续倾泻开始时刻。
const FIRE:=9.9
## 停止发射时刻。
const STOP:=15.5
## 收势完成时刻。
const END:=18.5
## 负荷折线的秒制关键点。
const TIMES:=[0.,1.5,2.6,4.6,5.2,6.4,7.05,8.2,9.55,9.9]
## 分段蓄力负荷值。
const LOAD:=[0.,0.,.13,.34,.27,.62,.54,.85,1.,.84]
## 仅CPU驻留的完整发射事件表。
var shots:Array=[]
## 仅CPU驻留的完整自击雷事件表。
var strikes:Array=[]

## 复制 [param data] 中的 [code]shots[/code] 与 [code]strikes[/code] 事件表；缺少字段时使用空表。
## 光弹事件须按出生时间升序排列，供 [method palm] 提前结束遍历。
func configure(data:Dictionary)->void:
	shots=data.get("shots",[]).duplicate();strikes=data.get("strikes",[]).duplicate()

## 清空两张 CPU 事件表，解除本次动作持有的数据引用。
func reset()->void:
	shots.clear();strikes.clear()

## 返回动作时刻 [param t] 在起始秒数 [param a] 与结束秒数 [param b] 间的平滑进度。
## 结果限定为 0 至 1；调用方须保证起点早于终点。
static func phase(t:float,a:float,b:float)->float:
	return smoothstep(a,b,t)

## 返回动作秒数 [param t] 对应的分段蓄力负荷；发射开始后保持 1，卸压由调用方处理。
static func charge(t:float)->float:
	if t>=FIRE:return 1.
	for i in range(TIMES.size()-1): # 当前蓄力关键点区间的起始索引。
		if t<=TIMES[i+1]:return lerpf(LOAD[i],LOAD[i+1],clampf((t-TIMES[i])/(TIMES[i+1]-TIMES[i]),0.,1.))
	return 0.

## 叠加动作秒数 [param t] 之前 0.1 秒内的掌心发射脉冲并返回总强度。
## [param side] 选择事件表中的手侧，0 为左手，1 为右手。
func palm(t:float,side:int)->float:
	var energy:=0. # 当前瞬态光强。
	for row:Array in shots: # 当前光弹发射事件。
		var age:=t-float(row[0]) # 出生以来的真实秒数。
		if age<0.:break
		if age>.10 or int(row[1])!=side:continue
		energy+=float(row[7])*exp(-age*38.)*(.52 if int(row[5])<2 else .83)
	return energy

## 返回动作秒数 [param t] 下所有近期自击雷的衰减强度；忽略未来及超过 0.7 秒的事件。
func hit(t:float)->float:
	var energy:=0. # 当前瞬态光强。
	for row:Array in strikes: # 当前自击雷事件。
		var age:=t-float(row[0]) # 出生以来的真实秒数。
		if age>=0. and age<.7:energy+=float(row[2])*exp(-age*10.)
	return energy

## 返回动作秒数 [param t] 下的相机像素位移：小幅持续震动叠加各次自击雷的有限冲量。
## 发射前和停射 0.55 秒后返回零位移；事件冲量只在各自记录的持续时间内生效。
func camera(t:float)->Vector2:
	if t<FIRE or t>STOP+.55:return Vector2.ZERO
	var a:=maxf(0.,t-FIRE) # 距离连续倾泻开始经过的秒数。
	var delta:=Vector2(2.2*sin(t*24.)+7.*exp(-a*7.)*sin(a*35.),1.7*sin(t*19.)+6.*exp(-a*7.)*cos(a*29.)) # 连续震动、首发反冲及自击雷冲量叠加后的相机位移。
	for row:Array in strikes: # 当前自击雷事件。
		var age:=t-float(row[0]) # 出生以来的真实秒数。
		if age<0. or age>float(row[5]):continue
		delta+=float(row[2])*Vector2(7.*exp(-age*10.)*sin(age*32.),9.*exp(-age*11.)*cos(age*31.))
	return delta
