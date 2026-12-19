## 定位轮与棘爪先后停住，送纸辊再让已付候选沿印刷线显墨。整条工序不改变主卡变换。
extends RiftForgeSequence

## 固定印筒的接触点，位于另设的供纸工装。
var nip:=Vector3.ZERO
## 纸面的横向和法向固定在辊床上。
var paper_axes:=Basis.IDENTITY
## 样架上防止卷边的两根压针。
var stand:Array[Node3D]=[]

## 从已保存的纸样输出取得原生印版，不通过工具转角决定选项。
func setup()->void:
	formed_at=1.45
	ready_at=1.65
	stock.prepare_plate(facts.get("output",{}))
	nip=rig.site.anchor("input")+Vector3(.21,.29,.20)
	paper_axes=Basis(Vector3.RIGHT,-.96)
	for side:int in [-1,1]: # 纸样架挡边位于纸幅两端，最终稳定承托纸面。
		var foot:=rig.m.joint(temp,stock.proof_point()+Vector3(side*.51,-.20,.05)) # 黄铜样架压针。
		rig.m.rod(foot,Vector3.ZERO,Vector3(0,.14,.061),.024,rig.m.BRASS,12)
		stand.append(foot)

## [param t] 两只选字轮先后制动；其后独立印筒驱动真实纸幅。
func sample(t:float)->void:
	var axes:=Basis(paper_axes.y,paper_axes.z,paper_axes.x) # 印筒转轴横过页宽。
	var feed:=phase(.72,1.16,t) # 纸面左侧最先离开印筒。
	var deliver:=phase(1.16,1.45,t) # 纸样卷边松开后才落到固定架。
	var register:=phase(0,.22,t) # 最前方两孔套在定位销上。
	drive(nip,axes,phase(0,.185,t)*(1.-phase(1.42,1.63,t)))
	var page:=stock.plate # 故意不读取或改变 main.position、main.quaternion、main.opening。
	if page==null: return
	var length_x:=page.extent.x # 来源和印刷前沿由同一真实纸长决定。
	var origin:=nip+paper_axes.x*(length_x*(.5-feed)+.19*(1.-register)) # 左端进入印筒，行进方向从右向左。
	page.position=origin.lerp(stock.proof_point(),deliver)+paper_axes.z*.16*sin(PI*deliver)
	page.global_basis=paper_axes.slerp(Basis.from_euler(Vector3(-.64,.05,-.055)),deliver)
	page.bend(.36,.098,.52*(1.-register)+1.24*sin(PI*deliver)-.26*sin(PI*phase(1.36,1.45,t)))
	page.print_to(feed*1.018,1.-phase(1.16,1.44,t))
	for i:int in 2: # 从齿比算出各自独立的转角，落爪后不再转动。
		var braking:=phase(.22+i*.036,.585+i*.118,t) # 大轮先止，小轮随后。
		var direction:=1. if i==0 else -1. # 啮合方向相反。
		head.joints["Wheel%d"%i].rotation.z=direction*braking*TAU*(2.0 if i==0 else 3.0)
		head.joints["Pawl%d"%i].rotation.z=.24*(1.-phase(.54+i*.117,.60+i*.117,t))+.11*sin(braking*TAU*12.)*(1.-braking)
		head.joints["Register%d"%i].position.y=.020+.073*(1.-phase(.09,.205,t)+phase(.705,.755,t))
	head.joints.PrintCylinder.rotation.x=-feed*length_x/.14
	head.joints.InkRoll.rotation.x=feed*length_x/.083
	hit(.096,t,"paper_feed",nip,.63)
	hit(.59,t,"brake_large",nip)
	hit(.704,t,"brake_small",nip,.83)
	hit(.736,t,"ink_roll",nip,.71)
	hit(1.39,t,"proof_drop",page.position,.61)

## 保存中的主卡尚未接受候选，结果仅为已经印好的纸样。
func form_result()->void:
	if stock.plate!=null: stock.plate.print_to(1.02)
