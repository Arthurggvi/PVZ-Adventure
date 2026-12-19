## 热辊和印筒的机械装配，分别使用水平小车与分级棘轮制动。
extends RefCounted

## [param head] 淬质工具，热辊沿世界工件的 X 向横移，局部 Z 轴为辊轴。
static func foil(head:RiftForgeHeads)->void:
	var m:=head.m # 当前房间的固定材质。
	var side_profile:=PackedVector2Array([Vector2(-.40,.09),Vector2(-.41,.155),Vector2(-.32,.22),Vector2(-.10,.25),Vector2(-.04,.42),Vector2(.07,.45),Vector2(.14,.24),Vector2(.33,.21),Vector2(.40,.15),Vector2(.38,.089),Vector2(.29,.078),Vector2(.19,.14),Vector2(-.17,.15),Vector2(-.28,.072)]) # 叉形热框两侧悬臂。
	for s:int in [-1,1]: # 两颊跨过压印前沿，让工作线露出来。
		head.cheek("RollerYoke",head.root,Vector3(0,0,s*.25),side_profile,.046,m.IRON)
		m.rod(head.root,Vector3(-.35,.14,s*.25),Vector3(.35,.14,s*.25),.029,m.BRASS)
		m.bolt(head.root,Vector3(.33,.141,s*.25+.019),.034)
	var carriage:=head.pivot("Carriage",head.root,Vector3.ZERO) # 轴承小车在两个导杆上滑动。
	var roll:=head.pivot("HotRoll",carriage,Vector3(0,.077,0)) # 纵向接触线在热辊底部。
	var spindle:=m.joint(roll,Vector3.ZERO) # 标准横辊转九十度，轴心朝 Z。
	spindle.rotation.y=PI*.5
	head.roller(spindle,"BurnishedCopper",.42,.077,m.COPPER)
	var reel:=head.pivot("Takeup",carriage,Vector3(-.105,.205,0)) # 弃箔绕另一轴收回，转速与热辊不同。
	var reel_spindle:=m.joint(reel,Vector3.ZERO) # 收箔芯及端部挡圈。
	reel_spindle.rotation.y=PI*.5
	head.roller(reel_spindle,"FoilReel",.46,.058,m.GOLD)
	for s:int in [-1,1]: # 压辊快换轴承及手拧锁环。
		m.rod(carriage,Vector3(0,.076,s*.204),Vector3(0,.076,s*.255),.056,m.STEEL)
		m.rod(carriage,Vector3(-.105,.205,s*.21),Vector3(-.105,.205,s*.255),.083,m.BRASS)

## [param head] 印样机。滚筒、齿盘、定位销和棘爪都保有独立轴及工作面。
static func printer(head:RiftForgeHeads)->void:
	var m:=head.m # 铜筒与黑色墨辊共享同一轴承结构。
	var frame:=PackedVector2Array([Vector2(-.27,.01),Vector2(-.26,.27),Vector2(-.19,.39),Vector2(-.08,.46),Vector2(.12,.45),Vector2(.24,.32),Vector2(.27,.13),Vector2(.21,.025),Vector2(.126,.016),Vector2(.105,.17),Vector2(-.10,.17),Vector2(-.13,.025)]) # 侧板下方给纸张留出送出空间。
	for s:int in [-1,1]: # 版筒两端铸座。
		var side:=head.cheek("PressCheek",head.root,Vector3(s*.43,0,-.02),frame,.085,m.IRON) # 厚板与放大的空口。
		side.rotation.y=PI*.5
		m.rod(head.root,Vector3(s*.43,.167,-.02),Vector3(s*.499,.167,-.02),.103,m.BRASS)
	var drum:=head.pivot("PrintCylinder",head.root,Vector3(0,.14,0)) # 印筒下缘贴纸后才显墨。
	head.roller(drum,"EngravedDrum",.76,.14,m.COPPER)
	for k:int in 8: # 细版条绕印筒，方向区分印纸与热压机。
		var a:=TAU*k/8.0 # 条纹随轴转动。
		m.rod(drum,Vector3(-.29,.14*cos(a),.14*sin(a)),Vector3(.29,.14*cos(a+.3),.14*sin(a+.3)),.012,m.BRASS,8)
	var ink:=head.pivot("InkRoll",head.root,Vector3(0,.30,-.144)) # 向版筒上墨的羊毛轮。
	head.roller(ink,"InkPad",.66,.083,m.LEATHER)
	for i:int in 2: # 错开的两个棘盘先后制动。
		var at:=Vector3(-.23+.44*i,.34+.01*i,.237) # 锁轮立在读者一侧，齿隙可见。
		var radius:=.178 if i==0 else .127 # 齿比随实际直径。
		var wheel:=head.pivot("Wheel%d"%i,head.root,at) # 同轴棘盘、轮毂及辐条。
		RiftForgeCast.ratchet(m,wheel,Vector3.ZERO,radius,15 if i==0 else 11)
		m.wheel(wheel,Vector3(0,0,.039),radius*.84,m.BRASS if i==0 else m.STEEL)
		var pawl:=head.pivot("Pawl%d"%i,head.root,at+Vector3(-radius*.8,radius*.94,.015)) # 棘爪卡住齿谷。
		head.cheek("PawlBeak",pawl,Vector3.ZERO,PackedVector2Array([Vector2(-.038,.025),Vector2(.035,.039),Vector2(.122,-.034),Vector2(.120,-.077),Vector2(.081,-.047),Vector2(-.028,-.018)]),.042,m.STEEL)
		m.bolt(pawl,Vector3(0,0,.025),.031)
	for s:int in [-1,1]: # 独立定位销贴到纸边孔。
		var pin:=head.pivot("Register%d"%(0 if s<0 else 1),head.root,Vector3(s*.337,.020,.085)) # 退销后连续牵纸。
		m.rod(pin,Vector3.ZERO,Vector3.UP*.10,.024,m.GOLD,10)
