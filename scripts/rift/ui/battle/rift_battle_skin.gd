## 战斗沿用选关页的蕨叶与织纹。主题持有纹理，场景退场后释放。
extends RefCounted
class_name RiftBattleSkin

## 暖灰主字。
const INK: Color = RiftRouteConfig.INK
## 常规正文。
const TEXT: Color = INK
## 次要字与无底工具。
const MUTED: Color = RiftRouteConfig.MUTED
## 展开层底色。
const PAPER: Color = Color("#202b23")
## 牌背暗缘。
const WOOD: Color = Color("#354037")
## 选关牌背的灰绿细边。
const COPPER: Color = Color("#9b9f86")
## 主操作深苔绿。
const MOSS: Color = Color("#3f5142")
## 指向态。
const FELT: Color = Color("#556353")
## 主要焦点。
const LIGHT: Color = Color("#e9ebdc")
## 合法提示。
const POSITIVE: Color = Color("#b9cbaa")
## 错误与灰烬印。
const NEGATIVE: Color = Color("#e3ae94")
## 不阻止场景释放唯一的净牌背。
static var _art_ref: WeakRef

## 无参数。统一使用选关的实际字面及动态汉字回退，标题和数字仅改大小。
static func theme() -> Theme:
	var out: Theme=Theme.new() # 本场私有主题，随战斗场景释放。
	var face: Font=RiftRouteConfig.font() # 选关衬线字体及其中文回退。
	out.default_font=face
	out.default_font_size=18
	for variation: StringName in [&"RiftHeading",&"RiftNumber",&"AssemblyHeading",&"AssemblyNumber"]: # 历史调用使用的不同标签名均映射到相同字面。
		out.set_type_variation(variation,&"Label")
		out.set_font(&"font",variation,face)
	for kind: StringName in [&"Label",&"Button",&"OptionButton"]: out.set_color(&"font_color",kind,INK) # 需要暖灰正文的原生控件。
	out.set_color(&"default_color",&"RichTextLabel",INK)
	out.set_font(&"normal_font",&"RichTextLabel",face)
	var specimen: Texture2D=_blank_back() # 同一战场中的牌与展开面共用。
	if specimen: out.set_icon(&"specimen",&"RiftBattleArt",specimen)
	out.set_stylebox(&"scroll",&"VScrollBar",panel(Color("#202922"),Color.TRANSPARENT,3))
	for state: String in ["grabber","grabber_highlight","grabber_pressed"]: # 不同滚轮状态沿用同一低对比滑块。
		out.set_stylebox(state,&"VScrollBar",panel(Color("#677663"),Color.TRANSPARENT,3))
	return out

## 无参数。合拢原牌上、下两段无字画面：蕨叶和布面由原画采样，中央剑与环完整移除。
static func _blank_back() -> Texture2D:
	if _art_ref and _art_ref.get_ref()!=null: return _art_ref.get_ref() as Texture2D
	var original: Texture2D=RiftRouteConfig.texture("back_combat") # 选关战斗牌背的原始共享纹理。
	if original==null: return null
	var image: Image=original.get_image() # 仅首次进场取可裁切的本地像素。
	if image==null or image.is_empty(): return null
	if image.is_compressed() and image.decompress()!=OK: return null
	image.convert(Image.FORMAT_RGBA8)
	var clean: Image=Image.create_empty(700,630,false,Image.FORMAT_RGBA8) # 原坐标像素合成的无字牌面。
	clean.blit_rect(image,Rect2i(0,0,700,315),Vector2i.ZERO)
	clean.blit_rect(image,Rect2i(0,735,700,315),Vector2i(0,315))
	clean.resize(256,240,Image.INTERPOLATE_LANCZOS)
	clean.generate_mipmaps()
	var art: ImageTexture=ImageTexture.create_from_image(clean) # 只由在场控件强持有的合成纹理。
	_art_ref=weakref(art)
	return art

## [param kind] paper 为植纹展开页，tray、note 为轻量信息面，[param margin] 内容边距。
static func surface(kind: String="paper",margin: float=8.0) -> StyleBox:
	if kind!="paper": return panel(Color("#19231ef9"),Color(COPPER,.29 if kind=="tray" else .12),margin)
	var art: Texture2D=_blank_back() # 已去中央图案的选关纹理。
	if art==null: return panel(PAPER,Color(COPPER,.46),margin)
	var box: StyleBoxTexture=StyleBoxTexture.new() # 为当前面板独立设置九宫格与留白。
	box.texture=art
	box.modulate_color=Color("#ced5c9")
	for side: int in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]: # 四边均保留原叶纹角。
		box.set_texture_margin(side,30)
		box.set_content_margin(side,margin)
	return box

## [param fill] 衬色，[param edge] 细边，[param margin] 内容留白。
static func panel(fill: Color=PAPER,edge: Color=COPPER,margin: float=6.0) -> StyleBoxFlat:
	var box: StyleBoxFlat=RiftAssemblyTheme.flat(fill,edge,3) # 控件独有的细线表面。
	for side: int in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]: box.set_content_margin(side,margin) # 各边采用相同内距，单位为视口像素。
	if fill.a>.8:
		box.shadow_color=Color(0,0,0,.19)
		box.shadow_size=5
		box.shadow_offset=Vector2(0,2)
	return box

## [param score] 真实稀有度评分，与装配台使用同一个换算。
static func tier(score: int) -> Color:
	return RiftAssemblyTheme.tier(score)

## [param c] 绘制宿主，[param r] 包角外廓，[param chamfer] 切角，[param fill] 面色，[param rim] 断面色。
static func plate(c: Control, r: Rect2, chamfer: float, fill: Color, rim: Color) -> void:
	var a: Vector2 = r.position # 左上角。
	var b: Vector2 = r.end # 右下角。
	var d: float = minf(chamfer, minf(r.size.x, r.size.y) * 0.4) # 小节点同样可裁切。
	var outline: PackedVector2Array = PackedVector2Array([ # 顺时针切角顶点，闭合后描边。
		Vector2(a.x+d,a.y),Vector2(b.x-d,a.y),Vector2(b.x,a.y+d),Vector2(b.x,b.y-d),
		Vector2(b.x-d,b.y),Vector2(a.x+d,b.y),Vector2(a.x,b.y-d),Vector2(a.x,a.y+d)])
	c.draw_colored_polygon(outline, fill)
	outline.append(outline[0])
	c.draw_polyline(outline, rim, 1.0, true)

## [param c] 宿主，[param area] 图槽，[param tex] 原画，[param tint] 状态调色，保留原图比例。
static func picture(c: Control, area: Rect2, tex: Texture2D, tint: Color = Color.WHITE) -> void:
	if tex == null or tex.get_width() < 1 or tex.get_height() < 1: return
	var extent: Vector2 = tex.get_size() * minf(area.size.x / tex.get_width(), area.size.y / tex.get_height()) # 等比图幅。
	c.draw_texture_rect(tex, Rect2(area.get_center()-extent*.5,extent),false,tint)

## [param c] 牌的宿主，[param data] 当前真实物件，[param hot] 指向或焦点，[param down] 原生按压。
static func token(c: Control,data: Dictionary,hot: bool,down: bool) -> void:
	if c.size.x<12 or c.size.y<12: return
	var kind: String=str(data.get("kind","base")) # 决定实物牌、弹槽或灰烬印。
	if kind == "ammo":
		_quick_round(c, data, hot, down)
		return
	var selected: bool=bool(data.get("selected",false)) # 宿主维护的选中状态。
	var card: Rect2=Rect2(Vector2(1,2 if down else 0),c.size-Vector2(2,3)) # 仅绘制下沉，原生控件热区固定。
	var art: Texture2D=data.get("icon") as Texture2D # 实例的真实立绘。
	var tint: Color=Color("#b3b9ad") if bool(data.get("disabled",false)) else Color.WHITE # 不可用的卡片轻微褪色。
	var small: bool=card.size.y<47 # 紧凑本体索引保留立绘优先。
	var ammo: bool=kind in ["slot","ammo"] # 弹药和槽共享暗色底托。
	var warm: Color=Color("#d2a485") # 只为灰烬角印使用的暖色。
	if not ammo and c.has_theme_icon(&"specimen",&"RiftBattleArt"):
		c.draw_texture_rect(c.get_theme_icon(&"specimen",&"RiftBattleArt"),card,false,Color("#eeeeea") if hot else Color.WHITE)
	else:
		c.draw_rect(card,Color("#27332af2") if hot or selected else Color("#202920d9"))
		c.draw_rect(card.grow(-.5),Color(COPPER,.53 if selected else .24),false,1)
	var area: Rect2=card.grow(-2) # 成本字占角，品种画占据中下部。
	if not small and art!=null and not str(data.get("count","")).is_empty():
		area.position.y+=5
		area.size.y-=6
	if art!=null and art.get_size()==Vector2(96,96):
		var crop: Rect2=Rect2(2,7,92,82) if ammo else Rect2(6,6,84,84) # 原立绘透明边；32种植物/18种弹药实测。
		var extent: Vector2=crop.size*minf(area.size.x/crop.size.x,area.size.y/crop.size.y) # 扣除透明边后等比放大的像素尺寸。
		c.draw_texture_rect_region(art,Rect2(area.get_center()-extent*.5,extent),crop,tint)
	elif art!=null: picture(c,area,art,tint)
	elif kind=="slot":
		var center: Vector2=card.get_center() # 槽内加号中心，使用局部坐标。
		c.draw_line(center-Vector2(3,0),center+Vector2(3,0),Color(MUTED,.65),1,true)
		c.draw_line(center-Vector2(0,3),center+Vector2(0,3),Color(MUTED,.65),1,true)
	else: glyph(c,str(data.get("uid","")),area.get_center(),TEXT)
	if kind=="ash":
		var mark: Vector2=card.position+Vector2(6,7) # 灰烬印记的局部中心。
		c.draw_colored_polygon(PackedVector2Array([mark+Vector2(0,-3),mark+Vector2(2,1),mark+Vector2(0,3),mark+Vector2(-2,1)]),warm)
	if not small and int(data.get("stars",0))>1:
		var dots: int=mini(int(data.stars),5) # 实际星印收在左下，精确等级亦见词条。
		for n: int in dots: c.draw_circle(Vector2(card.position.x+5+n*3.4,card.end.y-5),1.1,Color(LIGHT,.85),true,-1,true) # 从左至右排列当前星级的圆点。
	var cost: String=str(data.get("count","")) # 当前权威容量的展示文本。
	if not cost.is_empty() and cost!="+" and not small:
		badge(c,cost,Vector2(card.end.x-3,card.position.y+1),LIGHT,true)
	if selected or hot:
		c.draw_rect(card.grow(-.6),Color(LIGHT,.76 if selected else .42),false,1)
		if selected: c.draw_line(Vector2(card.get_center().x-8,card.end.y),Vector2(card.get_center().x+8,card.end.y),LIGHT,1.5,true)


## [param c] 弹药源卡，[param data] 同一真实 UID 的装配归属，[param hot] 指向或焦点，[param down] 原生按压。
static func _quick_round(c: Control, data: Dictionary, hot: bool, down: bool) -> void:
	var fitted: bool = not str(data.get("owner", "")).is_empty() # 装入的弹药仍可拖动。
	var selected: bool = bool(data.get("selected", false)) # 点击拿起也有清晰铜边。
	var box := Rect2(Vector2(1, 2 if down else 0), c.size - Vector2(2, 3)) # 受力时只移动实物内层。
	var edge := Color("ccb07d") if hot or selected else Color("7d7254") # 低对比的收纳护边。
	plate(c, box, 4, Color("172119") if fitted else Color("29372a"), edge)
	c.draw_line(box.position + Vector2(6, 2), Vector2(box.end.x - 6, box.position.y + 2), Color(edge, 0.38), 1, true)
	var tint := Color("b8b6a2") if fitted and not hot and not selected else Color.WHITE # 嵌入后的弹药略收光。
	picture(c, box.grow(-5), data.get("icon") as Texture2D, tint)
	badge(c, str(data.get("count", "")), Vector2(box.end.x - 3, box.position.y), Color("deceac"), true)
	if fitted:
		var pin: Vector2 = Vector2(box.position.x + 8, box.end.y - 7) # 装配扣以实际植物的缩略印章标记归属。
		c.draw_line(box.position + Vector2(5, box.size.y - 4), box.end - Vector2(5, 4), Color(edge, 0.56), 1.2, true)
		c.draw_circle(pin, 7, Color("101a13"), true, -1, true)
		c.draw_circle(pin, 7, edge, false, 1, true)
		picture(c, Rect2(pin - Vector2.ONE * 6, Vector2.ONE * 12), data.get("mount_icon") as Texture2D)
## [param c] 宿主，[param value] 真实值，[param corner] 角锚，[param color] 字色，[param right] 右对齐。
static func badge(c: Control,value: String,corner: Vector2,color: Color,right: bool=false) -> void:
	var font: Font=c.get_theme_default_font() # 与选关相同的衬线字面。
	var wide: float=ceilf(font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x) # 数字或短文本的实际像素宽度。
	var at: Vector2=corner+Vector2(-wide if right else 0,font.get_ascent(14)) # 容量数字的基线起点。
	c.draw_string_outline(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,14,3,Color("#19231dcf"))
	c.draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,14,color)

## [param c] 图标宿主，[param key] 行动身份，[param center] 中心，[param ink] 印色。
static func glyph(c: Control, key: String, center: Vector2, ink: Color) -> void:
	c.draw_set_transform(center)
	match key:
		"start","engage","fight":
			c.draw_colored_polygon(PackedVector2Array([Vector2(-5,-8),Vector2(8,0),Vector2(-5,8)]),ink)
		"back","exit","recall","return":
			c.draw_polyline(PackedVector2Array([Vector2(7,-6),Vector2(7,1),Vector2(-7,1),Vector2(-2,-4)]),ink,2,true)
			c.draw_line(Vector2(-7,1),Vector2(-2,6),ink,2,true)
		"intel","enemy","inspect":
			c.draw_arc(Vector2(-2,-2),5.7,0,TAU,20,ink,1.8,true)
			c.draw_line(Vector2(2,2),Vector2(8,8),ink,2.5,true)
		"cancel","close":
			c.draw_line(Vector2(-6,-6),Vector2(6,6),ink,2,true)
			c.draw_line(Vector2(-6,6),Vector2(6,-6),ink,2,true)
		_:
			c.draw_polyline(PackedVector2Array([Vector2(-4,-7),Vector2(4,0),Vector2(-4,7)]),ink,2,true)
	c.draw_set_transform(Vector2.ZERO)

## [param btn] 翻页耳，[param direction] 负向或正向。边距不扩大原生按钮的实际热区。
static func navigation_ear(btn: Button, direction: int) -> void:
	btn.text = "‹" if direction<0 else "›"
	btn.flat = true
	btn.accessibility_name = Global.localization.revision_text("ui.rift.ui.battle.rift_battle_skin.navigation_ear", "上一段") if direction<0 else Global.localization.revision_text("ui.rift.ui.battle.rift_battle_skin.navigation_ear", "下一段")
	var empty: StyleBoxEmpty = StyleBoxEmpty.new() # 窄耳不继承装配台按钮厚边距。
	for key: String in ["normal","hover","disabled","pressed","focus"]: btn.add_theme_stylebox_override(key,empty) # 所有状态沿用无底点击区。
	btn.add_theme_font_size_override("font_size",22)
	btn.add_theme_color_override("font_color",MUTED)
