## 卡坯按层装配，换嵌片、锻星或退出弹药保持卡芯、印画和其它五金的实际节点。
extends RefCounted
class_name RiftPhysicalCard

## 本件卡的部件表。
var pieces:RiftPhysicalParts
## 卡坯承载体。
var body:Node3D
## 独立的正背印面与纸芯侧面。
var shell:MeshInstance3D
## 上次真实装配快照。
var previous:Dictionary={}

## [param carrier] 卡坯空间，[param registry] 稳定部件表，[param facts] 印刷事实，[param print] 可复用的正面合版。
func build(carrier:Node3D,registry:RiftPhysicalParts,facts:Dictionary,print:Texture2D=null)->void:
	body=carrier
	pieces=registry
	update(facts,print)

## [param facts] 新权威事实，[param print] 房间已有的合版；数组根据身份、份数与位置逐件维护。
func update(facts:Dictionary,print:Texture2D=null)->void:
	var finish:bool=previous.is_empty() or previous.get("rarity")!=facts.get("rarity") # 主框只随真实卡档变化。
	var reink:bool=finish or previous.get("art")!=facts.get("art") or previous.get("optional_rendering_disabled")!=facts.get("optional_rendering_disabled") # 仅换版时取图。
	if reink: _shell(facts,print,finish)
	if finish or previous.get("title")!=facts.get("title"):
		var title:=pieces.pivot(body,"title",-1,Vector3(0,-1.030,depth(facts)+.004)) # 铭牌和上下两个功能区保有净空。
		RiftPhysicalParts.strip(title)
		var profile:=RiftFinishProfile.resolve(facts) # 切角珍本用有衬线的烫印字，字高与实际铭牌相配。
		RiftPhysicalInserts.nameplate(title,profile)
		var face:Font=RiftPhysicalInk.folio_font(735) if profile.clipped_corners else null # 普通装裱继续采用通用铭牌体。
		title_on(title,str(facts.get("title","")),Vector3(0,0,.041),.201 if face else .188,1.62,face)
	if finish or previous.get("attribute")!=facts.get("attribute"):
		_badges(facts,finish)
	var stars:int=int(facts.get("stars",0)) # 旧存档的实有星数。
	if finish or stars!=int(previous.get("stars",0)):
		for i:int in maxi(stars,int(previous.get("stars",0))): # 原星仅在间距需要时平移。
			if i>=stars: pieces.retire("star",i)
			else:
				var mark:=pieces.pivot(body,"star",i,anchor(facts,"star",i)) # 实际冲压点。
				if mark.get_child_count()==0: RiftPhysicalInserts.star(mark)
	if finish or previous.get("affixes")!=facts.get("affixes") or previous.get("affix_limit")!=facts.get("affix_limit"):
		_row(facts,false)
	if finish or previous.get("socket_facts")!=facts.get("socket_facts") or previous.get("sockets")!=facts.get("sockets"):
		_row(facts,true)
	previous=facts.duplicate(true)

## [param facts] 当前卡，[param print] 共享正面，[param finish] 是否实际更换外装。保留纸芯节点。
func _shell(facts:Dictionary,print:Texture2D,finish:bool)->void:
	var profile:=RiftFinishProfile.resolve(facts) # 正背版和截面来自同一主卡评分。
	var top:float=profile.caliper*.5 # 实体接触面，工具从此处向前。
	if shell==null:
		shell=MeshInstance3D.new()
		shell.name="Stock"
		body.add_child(shell)
		pieces.bind("core",-1,shell)
	var front:=RiftPhysicalInk.print_mat("face",facts,print if print else RiftPhysicalInk.face(facts)) # 实印层保持原画对比度。
	if finish:
		var bevel:float=[.012,.016,.021,.025][profile.tier] # 厚装裱的肩部随截面加宽。
		shell.mesh=RiftPhysicalMesh.slab(2.4,3.36,profile.caliper,.145,bevel,profile.clipped_corners)
		shell.set_surface_override_material(2,RiftPhysicalFrame.edge_material(profile))
	shell.set_surface_override_material(0,front)
	shell.set_surface_override_material(1,RiftPhysicalInk.print_mat("back",facts))
	if not finish: return
	RiftPhysicalFrame.install(body,pieces,profile,top+.002)
	var reverse:=pieces.pivot(body,"back_plate") # 反向安装的包角与叶章有独立背板定位。
	reverse.rotation.y=PI
	RiftPhysicalFrame.install(reverse,pieces,profile,top+.001,true)
	for back:bool in [false,true]: # 正面章位于冠带，背章在中央留白。
		var role:String="back_emblem" if back else "emblem" # 两枚主章与品类印记分开。
		var z:float=top+.009 # 印章铆在纸面之外。
		var e:=pieces.pivot(reverse if back else body,role,-1,Vector3(0,0 if back else 1.446,z)) # 背章与背版重合处用加厚托盘。
		RiftPhysicalParts.strip(e)
		if profile.clipped_corners:
			RiftPhysicalFrame.jewel_emblem(e,profile,back)
		else:
			RiftPhysicalFrame.emblem(e,profile,2.06 if back else .88)

## [param facts] 当前类别与实际数值，[param finish] 是否替换本体工艺。
func _badges(facts:Dictionary,finish:bool)->void:
	var profile:=RiftFinishProfile.resolve(facts) # 普通墨印标记，高档为独立冲模。
	var class_badge:=pieces.pivot(body,"class_badge",-1,Vector3(-.765,1.419,depth(facts)+.005)) # 左上标识装配角色。
	if finish:
		RiftPhysicalParts.strip(class_badge)
		RiftPhysicalInserts.badge(class_badge,profile)
		title_on(class_badge,"弹药" if facts.get("kind")=="projectile" else "基座",Vector3(0,0,.037),.117,.43)
	var values:Array=facts.get("attribute",[]) # 兼容早期只提供品名的展示调用方。
	if values.size()!=2 or str(values[1]).is_empty():
		pieces.retire("attribute")
		return
	var attribute:=pieces.pivot(body,"attribute",-1,Vector3(.765,1.419,depth(facts)+.005)) # 右上只刻真实可比较属性。
	RiftPhysicalParts.strip(attribute)
	RiftPhysicalInserts.badge(attribute,profile)
	title_on(attribute,"%s %s"%values,Vector3(0,0,.037),.111,.48)

## [param facts] 当前槽数、实际安装件，[param ammo] 是否处理弹药而非词条。
func _row(facts:Dictionary,ammo:bool)->void:
	var role:String="ammo" if ammo else "affix" # 单个可取出的物件角色。
	var seat:String="socket" if ammo else "affix_seat" # 底座在物件取出后留在原位。
	var lock_name:String="ammo_latch" if ammo else "latch" # 两种卡扣有各自的真实位置。
	var n:int=row_count(facts,ammo) # 包括实际可用的空位。
	var spacing:float=minf(1.,_row_pitch(n,ammo)/(.418 if ammo else .446)) # 满槽时留出各组爪钩之间的间隙。
	var footprint:=Vector3(spacing,1,1) # 横向压窄保持圆钉和槽位中央对齐。
	var grade_changed:bool=previous.get("rarity")!=facts.get("rarity") # 只重铸换档后的宿主座底。
	var profile:=RiftFinishProfile.resolve(facts) # 已装嵌件仍取自身工艺。
	pieces.reorder(role,_identities(previous,ammo),_identities(facts,ammo))
	for i:int in maxi(n,row_count(previous,ammo)): # 只删除新状态不再具有的槽位。
		if i>=n:
			for key:String in [seat,role]: pieces.retire(key,i) # 入位实体和底座一起撤除。
			for side:int in 2: pieces.retire(lock_name,i*2+side) # 撤掉旧的导向舌。
			continue
		var pos:=anchor(facts,seat,i) # 插入中心，+Z 为朝向观察者的外侧。
		var well:=pieces.pivot(body,seat,i,pos) # 锁脚、弹片和内衬各自成件。
		well.scale=footprint
		if grade_changed: RiftPhysicalParts.strip(well)
		if well.get_child_count()==0: RiftPhysicalInserts.well(well,ammo,profile)
		for side:int in 2: # 锁脚中心独立，朝内弯曲。
			var shift:=Vector3((-.148 if side==0 else .148)*(1 if ammo else 1.18),.004,.043) # 保留夹钳从下缘进入的空间。
			var lock:=pieces.pivot(body,lock_name,i*2+side,pos+shift*footprint) # 真正旋转的卡扣。
			lock.scale=footprint
			if lock.get_child_count()==0: RiftPhysicalInserts.latch(lock,side)
		var current:=entry(facts,ammo,i) # 空槽保持为空，不伪造弹药。
		if current.is_empty():
			pieces.retire(role,i)
			continue
		var item:=pieces.pivot(body,role,i,pos+Vector3.BACK*.012) # 每个现存零件独立退出。
		item.scale=footprint
		var prior:Dictionary=item.get_meta("spec",{}) # 同档升质保留基座与所有铸件的节点。
		if prior==current: continue
		if not ammo and not prior.is_empty() and prior.get("rarity")==current.get("rarity"):
			var panel:=item.get_node_or_null("EnamelInlay") as MeshInstance3D # 珐琅局部换印，包头不参与滚压。
			if panel!=null:
				panel.set_surface_override_material(0,RiftPhysicalInk.print_mat("affix",current))
				item.set_meta("spec",current.duplicate(true))
				continue
		RiftPhysicalParts.strip(item)
		item.set_meta("spec",current.duplicate(true))
		if ammo: RiftPhysicalInserts.ammo(item,current)
		else: RiftPhysicalInserts.affix(item,current)

## [param facts] 实际记录，[param ammo] 弹药用 UID、词条用目录 id，空位没有身份。
func _identities(facts:Dictionary,ammo:bool)->Array[String]:
	var ids:Array[String]=[] # 兼容旧嵌件仅有贴图的情况。
	for i:int in row_count(facts,ammo): # 槽位的重排与阵列长度一致。
		var e:=entry(facts,ammo,i) # 已脱离的部件不参与映射。
		ids.append(str(e.get("uid",e.get("id",e.get("art","")))) if not e.is_empty() else "")
	return ids

## [param facts] 真实物件，[param ammo] 弹药行或词条行，[param index] 排位，兼容只保留图的旧调用。
static func entry(facts:Dictionary,ammo:bool,index:int)->Dictionary:
	var row:Array=facts.get("socket_facts",[]) if ammo else facts.get("affixes",[]) # 新记录含独立嵌件工艺。
	if index>=0 and index<row.size(): return row[index]
	var legacy:Array=facts.get("sockets",[]) # 旧资料只有原图，没有可推知的嵌件品质。
	return {"art":legacy[index]} if ammo and index>=0 and index<legacy.size() and legacy[index]!=null else {}

## [param facts] 权威容量或旧描述，[param ammo] 弹槽行或附魔行。
static func row_count(facts:Dictionary,ammo:bool)->int:
	if ammo: return maxi(Array(facts.get("socket_facts",[])).size(),Array(facts.get("sockets",[])).size())
	return maxi(int(facts.get("affix_limit",0)),Array(facts.get("affixes",[])).size())

## [param facts] 卡档位决定实际表面高度。
static func depth(facts:Dictionary)->float:
	return RiftFinishProfile.resolve(facts).caliper*.5

## [param facts] 商品事实，[param tag] 星、词条、弹槽或表面，[param index] 索引；接受尚待安装的落点。
static func anchor(facts:Dictionary,tag:String,index:int)->Vector3:
	var z:=depth(facts) # 档位改变纸芯厚度。
	if tag in ["socket","ammo","affix","affix_seat"]:
		var ammo:bool=tag in ["socket","ammo"] # 两排装配座不能混用受力位置。
		var n:int=maxi(index+1,row_count(facts,ammo)) # 未装入零件也有预留中心。
		return Vector3((index-(n-1)*.5)*_row_pitch(n,ammo),-1.36 if ammo else -.768,z+.020+(.043 if tag=="affix" else (.067 if tag=="ammo" else 0.)))
	if tag=="star":
		var capacity:int=maxi(1,int(facts.get("star_limit",12))) # 读取权威上限，旧描述沿用十二位的印带。
		var ordinal:int=ceili(index*.5)*(-1 if index%2==1 else 1) # 自中央左右交替冲印，原有金属星永不滑位。
		return Vector3(ordinal*minf(.175,1.72/capacity),1.186,z+.007)
	return Vector3(0,0,z+.002)

## [param count] 座位总数，[param ammo] 是否为弹仓；四弹槽和五附魔座均不超过卡坯内框宽度。
static func _row_pitch(count:int,ammo:bool)->float:
	return minf(.401 if ammo else .447,1.88/maxi(1,count))

## [param parent] 卡板或书封，[param title] 实际品名，[param at] 印刷锚点，[param h] 字高，[param width] 可用横向净空，[param face] 独立工艺的字形。
static func title_on(parent:Node3D,title:String,at:Vector3,h:float,width:float,face:Font=null)->Label3D:
	var label:=RiftPhysicalInk.lettering(parent,title,at,h,Color("efe1be")) # 暗色铭带上优先保证标题对比度。
	if face!=null: label.font=face
	var font:=label.font if label.font!=null else ThemeDB.fallback_font # 字体的真实字宽约束长标题。
	var length:float=font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,label.font_size).x*label.pixel_size # 当前实印宽度。
	if length>width: label.pixel_size*=width/length
	return label
