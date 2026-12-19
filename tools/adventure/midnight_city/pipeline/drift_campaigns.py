"""不日城的城市媒体原稿。几何笔画以 512 × 192 为设计尺寸，二倍采样后写入灯箱。
字库只在美术机器上参与排字。人物与卡面的装饰层由 drift_pack.gd 单独取自 R11。

仅雨窗电影海报 drift_reunion.png 使用内置 imagegen，成图交给曲屏直接采样。
原始生成提示词
原创不日城记忆影院电影海报《再见一面》，2.67:1超宽横幅全出血平面印刷原稿。
左边48%是几乎纯深靛蓝负空间，只写四个极大的象牙白中文手写行草「再见一面」，横排一行、富有速度和干笔飞白，字形准确，在极小尺寸依旧醒目，下方一枚小小的朱砂方印。
全画面只有这四个字，无其他文字。
右半幅是一名原创成年东亚女性坐在深夜末班电车窗边向左看，极近特写，黑色波波头，脸占画高九成，一只明亮含泪的眼睛，表情是想念、孤独与克制。
雨水隔窗，映出粉红灯轨与冰青色城市灯火，一颗失焦的橙色落日光点。
复古科幻动画电影手绘赛璐璐，高反差、丝网印海报的大胆色块与极细腻透明雨痕，浪漫又冷寂，珊瑚粉强轮廓光。
核心文字和脸居于中央高度的70%之内。
无边框、无样机、无广告牌实体、无水印、无英文、无重复图。
"""
from functools import lru_cache
from pathlib import Path
from math import sin, cos, pi
import numpy as np
from PIL import Image, ImageDraw, ImageChops, ImageFilter, ImageFont
from drift_products import render_product

BOLD, SONG, KAI = "NotoSansSC-Medium.otf", "STZHONGS.TTF", "STXINGKA.TTF"  # 站牌、宋体字面、行楷笔锋。
DIDONE, SANS, SCRIPT = "BOD_BI.TTF", "GOTHICB.TTF", "BRUSHSCI.TTF"  # 西文的三种字面。
CREAM, GOLD, ICE, PINK = "#fff5dc", "#ffca70", "#77ffff", "#ff578b"  # 四种印刷用色。
Y, X = np.mgrid[0:192:.5, 0:512:.5].astype(np.float32)  # 整张设计稿的局部坐标。


@lru_cache(None)
def product(index):
    """[param index] 依次取香水、腕表、耳机，每件静物只渲染一次。"""
    return render_product(index)


def stock(base, light, x, y, spread=225):
    """在 [param base] 暗纸上将 [param light] 灯晕投到 [param x]、[param y]，衰减半径为 [param spread]。"""
    rgb = np.array(tuple(bytes.fromhex(base)), np.float32)  # 边缘反射。
    hue = np.array(tuple(bytes.fromhex(light)), np.float32)  # 柔光箱投色。
    pool = np.exp(-(((X-x+.28*(Y-y))/spread)**2+((Y-y)*1.21/spread)**2))  # 斜切椭圆。
    return Image.fromarray((rgb+(hue-rgb)*pool[...,None]).astype("uint8"))


def box(rect):
    """[param rect] 的逻辑顶点转换为双倍像素。"""
    return tuple(round(2*v) for v in rect)


def line(pic, points, color, weight=1):
    """在 [param pic] 上穿过 [param points] 各节点，使用 [param color] 与 [param weight] 笔宽。"""
    ImageDraw.Draw(pic).line([box(point) for point in points],color,round(weight*2),joint="curve")  # 各折角保持圆润。


def label(pic, text, font, rect, ink=CREAM, stroke=0):
    """[param pic] 中把 [param text] 的 [param font] 实际墨迹对齐 [param rect]，用 [param ink] 填字，[param stroke] 微扩笔画。"""
    face = ImageFont.truetype(str(Path("C:/Windows/Fonts")/font),232)  # 高精度字形轮廓。
    ext = face.getbbox(text,stroke_width=stroke)  # 去掉排版留白，允许负轴承。
    mask = Image.new("L",(ext[2]-ext[0]+4,ext[3]-ext[1]+4))  # 灵活调整字面宽高。
    ImageDraw.Draw(mask).text((2-ext[0],2-ext[1]),text,255,font=face,stroke_width=stroke,stroke_fill=255)
    a,b,c,d = box(rect)  # 字面四边。
    pic.paste(ink,(a,b,c,d),mask.crop(mask.getbbox()).resize((c-a,d-b),Image.Resampling.LANCZOS))


def glint(pic, x, y, r=14, ink=CREAM):
    """[param pic] 内 [param x]、[param y] 的四芒高光，半径 [param r]，反射色 [param ink]。"""
    ImageDraw.Draw(pic).polygon([box((x+a*r,y+b*r)) for a,b in (
        (-1,0),(-.13,-.12),(0,-1.32),(.13,-.12),(1,0),(.13,.13),(0,1.32),(-.13,.13))],ink)


def link(pic, rect, ink=ICE):
    """INTERLINK 专用连字，T 与 E 共顶、R 与 L 共底。将 [param rect] 内的斜切笔画铺到 [param pic]，油墨为 [param ink]。"""
    x,y,w,h = rect  # 字标基线框。
    strokes = [((2,0),(2,25)), ((10,25),(10,0),(26,25),(26,0)),
               ((32,0),(72,0)), ((42,0),(42,25)), ((72,25),(55,25),(55,0)), ((55,12),(70,12)),
               ((80,25),(80,0),(94,0),(98,4),(98,9),(94,13),(80,13)), ((88,13),(99,25),(124,25)),
               ((106,25),(106,0)), ((131,0),(131,25)), ((139,25),(139,0),(155,25),(155,0)),
               ((164,25),(164,0)), ((182,0),(164,15)), ((171,10),(182,25))]  # 等线骨架，以 25 为字高。
    for path in strokes:  # 每条路径按同一切角投影。
        line(pic,[(x+(u+5-v*.2)*w/187,y+v*h/25) for u,v in path],ink,4.9*w/187)


def crown(pic, x, y, height):
    """以射线、菱形与共用竖画手绘「辉煌」。[param pic] 是底纸，[param x] [param y] 定位左上，[param height] 为字标高度。"""
    scale = height/100  # 金属铭牌比例。
    paths = [
        [(20,0),(20,33)],[(3,11),(11,25)],[(38,10),(28,25)],[(0,36),(38,36)],
        [(13,36),(13,65),(10,79),(0,94)],[(27,36),(27,86),(43,72)],
        [(46,25),(46,8),(94,8),(94,25)],[(43,32),(98,32)],[(65,17),(48,57),(95,57)],
        [(42,77),(102,77)],[(75,42),(75,100)],
        [(132,7),(132,58),(127,76),(113,96)],[(115,26),(121,49)],[(147,19),(134,39)],[(131,64),(149,86)],
        [(180,0),(172,11)],[(157,53),(157,12),(201,12),(201,53)],[(157,30),(201,30)],[(157,48),(201,48)],
        [(153,62),(205,62)],[(178,62),(178,94)],[(155,78),(202,78)],[(147,95),(210,95)]]  # 辉的光、军，煌的火、皇。
    for path in paths:  # 双刻面包边，水平笔画更细。
        points = [(x+scale*u,y+scale*v) for u,v in path]  # 变换后的描线位置。
        line(pic,points,GOLD,scale*(4.3 if path[0][1]==path[1][1] else 7.9))
        line(pic,points,CREAM,scale*1.6)
    for a,b in ((20,0),(94,8),(178,0),(75,77),(210,95)):  # 镶钻的光斑。
        glint(pic,x+scale*a,y+scale*b,scale*9)


def heart(pic, x, y, width):
    """[param pic] 上的香水题签按笔势错落排列，[param x] [param y] 为左上，[param width] 为整行宽度。"""
    k = width/264  # 题签缩尺。
    for ch,u,v,w,h in zip("我心依旧",[0,60,115,184],[8,26,0,6],[80,61,85,72],[95,62,94,70]):  # 各字独立重心和字面。
        label(pic,ch,KAI,(x+u*k,y+v*k,x+(u+w)*k,y+(v+h)*k),CREAM,3)
    for start,end,weight in ((13,158,2.7),(158,236,1.4),(236,282,.6)):  # 由浓至淡的飞白。
        line(pic,[(x+u*k,y+(99+6*sin(u*.019)-u*.025)*k) for u in range(start,end+1)],GOLD,weight)
    seal = (x+248*k,y+78*k,x+269*k,y+103*k)  # 调香师印记。
    ImageDraw.Draw(pic).rectangle(box(seal),"#ff3625")
    label(pic,"香",SONG,(seal[0]+2,seal[1]+2,seal[2]-2,seal[3]-2))


def still(key):
    """[param key] 选择玻璃、鎏金或声学产品，保留背光和玻璃透射色。"""
    kind = 0 if key in (0,44) else 2 if key in (29,45) else 1  # 静物编号。
    pic = stock(*[("240016","d2264b"),("070311","794318"),("050635","173fc0")][kind],398,80,207)  # 棚拍底板。
    d = ImageDraw.Draw(pic)  # 美术图元。
    if kind==0:
        for n in range(39):  # 像丝缎的贝塞尔投影线。
            line(pic,[(u,145-32*sin(u*.016+n*.014)+n*.48+.00058*(u-216)**2) for u in range(0,551,4)],"#fa634b" if n%7==0 else "#a51632",.5)
        heart(pic,28,35,256)
        label(pic,"EAU   DE   MÉMOIRE", "BOD_R.TTF",(65,18,234,32),GOLD)
        label(pic,"记 忆 香 水" if key==44 else "那 天 的 雨",SONG,(72,154,228,177))
    elif kind==1:
        for n in range(88):  # 表圈刻度。
            a = n*pi/44  # 刻度方位。
            line(pic,[(382+r*cos(a),95+r*sin(a)) for r in (109,129 if n%4==0 else 115)],GOLD if n%4==0 else "#a0622e",2)
        crown(pic,46,27,93)
        label(pic,["掌声按月续费","只为你停留","终身分期"][{13:1,31:2}.get(key,0)],SONG,(51,143,243,171),CREAM,3)
    else:
        for n in range(7):  # 导声管偏心圆。
            r = 60+n*13  # 外轮廓间隔。
            d.ellipse(box((382-r,100-r,382+r,100+r)),outline="#357dff",width=2)
        link(pic,(23,64,235,48))
        label(pic,"声 音 复 刻" if key==45 else "想听谁的声音",SONG,(42,135,241,163),CREAM,3)
    obj = product(kind)  # 纯黑摄影台只留下物体与焦散。
    layer = Image.new("RGB",pic.size)  # 对位的亮度通道。
    layer.paste(obj,box(([383,380,386][kind]-160,6)))
    # 玻璃边缘保留亮线，棚拍物体遮挡背光，不把深蓝表盘染成黄铜。
    matte = layer.convert("L").point(lambda n:min(n*38,255)).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(4))  # 物体与棚拍黑台的遮光界线。
    if kind==0:
        # 香水瓶边的离焦光只加亮底纸，不能把黑色摄影棚一起抠进来。
        matte = Image.new("L",pic.size)
        bottle = ImageDraw.Draw(matte)  # 厚壁瓶身、喷头与两层金盖的遮挡。
        bottle.rounded_rectangle(box((326,52,440,171)),radius=20,fill=255)
        bottle.rectangle(box((364,30,402,54)),fill=255)
        bottle.rounded_rectangle(box((346,8,420,36)),radius=5,fill=255)
        matte = matte.filter(ImageFilter.GaussianBlur(2))  # 羽化灯罩外轮廓。
    pic.paste(layer,(0,0),matte)
    return ImageChops.lighter(pic,layer)


def shore(key):
    """[param key] 控制海报时相，同一位独行旅客从金色黄昏等到蓝色午夜。"""
    night = key in (9,33,15,32)  # 影院与远洋酒店共用午夜底片。
    dawn = key in (1,7,8,11)  # 海湾日落。
    pic = stock("080b32" if night else "340e4c","159dee" if night else "ff4b58" if dawn else "8548ff",410,154,300)  # 随时间从珊瑚红移到冰蓝。
    d = ImageDraw.Draw(pic)  # 剪影、玻璃、天光。
    for y in range(15,192):  # 太阳的圆弧与水面碎光。
        r = 72**2-(y-88)**2  # 水线以上的太阳宽度平方。
        col = (125,248,255) if night else (255,242-y//2,max(69,237-y))  # 日面垂直色温。
        if r>0 and (y<92 or y%10>1):
            line(pic,[(395-r**.5,y),(395+r**.5,y)],col,1.15)
        if y>130:
            line(pic,[(0,y),(512,y)],"#0b0927",1.05)
            x = 395+sin(31*y)*23  # 波峰中心。
            w = 83-abs(y-131)*.78+16*sin(17*y)  # 每行的反光轴。
            if y%3==0:
                line(pic,[(x-w,y),(x+w,y)],"#42a7da" if night else "#ed4278")
    for j in range(47):  # 远方已经满房的海岸线。
        x,h = 245+j*6, 130-(j*57%29)*(1 if abs(j-24)>10 else .21)  # 沿岸楼顶。
        d.rectangle(box((x,h,x+7,132)), "#151238")
        if j%5==1:
            line(pic,[(x+2,h+1),(x+2,h+5)],GOLD)
    body = "#130c25"  # 在落地窗前等电话的一个人。
    d.ellipse(box((388,71,401,87)), body)
    d.polygon([box(p) for p in [(384,89),(395,84),(405,89),(410,118),(405,121),(402,105),
        (406,137),(401,136),(400,165),(395,165),(394,133),(389,164),(384,165),(387,132),(380,134),(385,104),(382,120),(379,119)]],body)
    line(pic,[(393,85),(382,95),(368,93),(360,97)],body,3)
    d.rectangle(box((280,160,512,192)),body)
    if key in (10,15,11):
        for x in [305,477]:  # 全景套房的金属窗框。
            d.rectangle(box((x,0,x+10,186)),"#130b1a")
            line(pic,[(x,0),(x,158)],GOLD)
        line(pic,[(300,117),(477,117)],body,3)
    title,sub = {1:("再见一面","记 忆 影 院"),7:("独享","PRIVATE   BEACH"),8:("Solitude","O C E A N   D R I V E"),
                 9:("Blue Hour","海 景 套 房"),10:("一人入住","双 人 海 景 房"),11:("一人晚餐","TABLE    FOR    ONE"),
                 15:("长住","M O O N   S U I T E"),32:("再见一面","记 忆 影 院"),33:("明晚再见","同 一 时 间")}[key]  # 情境与片名。
    label(pic,title,SCRIPT if key in (8,9) else KAI if key in (1,32,33) else SONG,(26,35,275,126),CREAM,3)
    label(pic,sub,SANS if sub.isascii() else SONG,(58,140,247,165),ICE if night else GOLD,2)
    glint(pic,294,34,12)
    return pic


def auto(key):
    """[param key] 选择车漆。投射出完整轮毂、地面反光及车窗的跑车剪影。"""
    hot = key==46  # 两种车漆。
    hue = PINK if hot else ICE  # 霓虹反射面。
    pic = stock("180025" if hot else "021535","fe1351" if hot else "00c4cf",365,112,183)  # 车漆反光映在背后的墙面上。
    d = ImageDraw.Draw(pic)  # 侧向车身。
    label(pic,"Drift",SCRIPT,(20,26,231,140),CREAM,5)
    label(pic,"夜 驰   •   限 量 版",SONG,(34,146,198,168),hue,3)
    for k in range(11):  # 流线反光。
        x = 211+(k*77)%113  # 速度线左侧端头。
        line(pic,[(x,14+15*k),(492,13+15*k)],hue,.5)
    contour = [(214,129),(226,100),(278,90),(335,60),(397,59),(452,83),(489,84),(495,129),(481,139),(235,139)]  # 跑车外轮廓。
    d.polygon([box(p) for p in contour],"#090724")
    line(pic,contour[:7],CREAM,4)
    d.polygon([box(p) for p in [(299,88),(339,66),(386,65),(416,84)]],hue)
    line(pic,[(380,64),(395,86)],"#190627",6)
    line(pic,[(226,108),(440,89),(489,90)],hue,3)
    line(pic,[(227,104),(254,104),(237,111)],CREAM,4)
    line(pic,[(481,93),(467,104)],"#ff371e",6)
    for x in (270,441):  # 轮毂拉丝与凹轮胎。
        for r,ink in [(31,"#040421"),(22,hue),(18,"#151128"),(12,hue),(9,"#0c1523")]:  # 内外钢圈。
            d.ellipse(box((x-r,132-r,x+r,132+r)),ink)
        for a in range(5):  # 轮辐。
            line(pic,[(x,132),(x+20*cos(1.257*a),132+20*sin(1.257*a))],hue,2)
    glint(pic,233,107,16)
    return pic


def station(key):
    """[param key] 区分环城公路、轨道和港口，方向与文字独立成组。"""
    token,title,en,base = {24:("C1","都心環状","INNER LOOP","005548"),25:("B","湾岸線","BAYSHORE","08428e"),
        26:("N7","急行","EXPRESS","cb291d"),27:("02","青海","AOMI","232c51"),28:("N7","末班车","LAST TRAIN","1b3798"),
        30:("09","港区","PORT","8c2b0f")}[key]  # 交通标识号与地名。
    pic = stock(base,"166286" if key in (24,25,27,28) else "ef5920",187,95)  # 冷色铁路与暖色港区的底灯。
    ImageDraw.Draw(pic).rounded_rectangle(box((20,24,147,166)),47,outline=CREAM,width=9)
    label(pic,token,SANS,(34,58,133,127),CREAM,5)
    label(pic,title,BOLD,(169,30,401,119),CREAM,3)
    label(pic,en,SANS,(176,138,395,165))
    line(pic,[(420,96),(488,96)],CREAM,10)
    line(pic,[(456,60),(490,96),(456,131)],CREAM,10)
    return pic


def edition(key):
    """[param key] 36 至 43 的右侧留给游戏中带视差的透明卡面。"""
    name,face,subtitle,hue,night,back = [
        ("Tiramisu",SCRIPT,"甜 梦 定 制",GOLD,"380622","ff5095"),("春 信",KAI,"家 书 代 写",GOLD,"8b0016","ff8944"),
        ("永 生 花",SONG,"永 不 凋 零",CREAM,"052e33","22ba94"),("未 读",KAI,"米 露 邮 局",ICE,"181155","4b81ff"),
        ("Koro",DIDONE,"私 人 授 时",GOLD,"190620","cf6131"),("EVE", "BOD_CB.TTF","极 夜 特 急",CREAM,"011968","49b8ff"),
        ("泡沫",KAI,"玻 璃 海",ICE,"041463","08cfc6"),("MOI","BOD_BLAI.TTF","告 别 事 务 所","#fbc6ff","29032f","b924ee")
    ][key-36]  # 角色主题与印刷信息。
    pic = stock(night,back,391,92,240)  # 人物肩后留出逆光。
    d = ImageDraw.Draw(pic)  # 角色背板金边。
    for k in range(5):  # 烫金或镀铬圆弧。
        r = 126+k*8  # 圆弧半径。
        d.arc(box((389-r,97-r,389+r,97+r)),123,260,hue,width=2 if k else 6)
    glint(pic,246,31,13,hue)
    glint(pic,215,161,7,hue)
    label(pic,name,face,(26,30,234,123),CREAM,3)
    label(pic,subtitle,SONG,(37,142,205,171),hue,3)
    return pic


def foil(key):
    """按 [param key] 选择公共信号或只在小窗出现的极简字标。"""
    if key in (4,6):
        pic = stock("0e043d","0b54e8",280,175)  # 飞艇的背光自下而上。
        for j in range(2):  # 连结两座互不闭合的圆环。
            x = 234+j*44  # 共轴双环。
            ImageDraw.Draw(pic).arc(box((x-39,-20,x+39,55)),j*180+19,j*180+329,ICE if j else PINK,width=11)
        if key==4:
            link(pic,(60,74,392,71))
        else:
            label(pic,"你有一条语音",SONG,(68,72,451,148),CREAM,3)
        return pic
    if key in (12,14):
        pic = stock("150818","93481e",319,63)  # 与金融塔的轴承对齐的镀金色。
        crown(pic,127,21,119)
        label(pic,"掌 声 按 月 续 费" if key==14 else "H A U T E   H O R L O G E R I E","BOD_R.TTF" if key==12 else SONG,(121,154,396,175))
        return pic
    name,sub,font,night,back,ink = {
        2:("00:00","不 日 城 晚 间 新 闻","BOD_B.TTF","0d0824","af122b",CREAM),
        3:("Zest","血 橙 汽 水",SCRIPT,"ff153b","ffa021",CREAM),
        5:("不日城","D   R   I   F   T","STXINWEI.TTF","110b34","bf084c",CREAM),
        16:("入梦","梦 境 租 赁",KAI,"390530","ed155a",CREAM),
        17:("回音","声 音 复 刻",SONG,"081450","392ef9",ICE),
        18:("Dolce","私 人 甜 点",SCRIPT,"b00841","ff6598",CREAM),
        19:("重逢","记 忆 剧 场","STXINWEI.TTF","60074d","dd1956",CREAM),
        20:("有人在吗","语 音 陪 伴",KAI,"140d66","ff176f",CREAM),
        21:("不眠","深 夜 电 台",KAI,"0c0821","0744e1",ICE),
        22:("代恋","情 感 托 管",SONG,"6e045d","e34534",CREAM),
        23:("连线","城 际 通 话","STXINWEI.TTF","041438","0078bb",ICE),
        34:("LIVE","不 日 城 新 闻","GOTHICBI.TTF","b0012b","f6353e",CREAM)
    }[key]  # 远望可读的店名和品类。
    pic = stock(night,back,321,130)  # 小尺寸灯箱统一从右端打光。
    small = key in (16,17,19,21,22,23)  # 窄幅屏用较大的主字。
    label(pic,name,font,(46,15 if small else 25,467,131),ink,4)
    label(pic,sub,SANS if sub.isascii() else SONG,(118,146,392,178),ink,3)
    for u in (81,432):  # 小号铭牌两端的反光点。
        glint(pic,u,161,9,ink)
    return pic


def artwork(dest):
    """在 [param dest] 保存横幅，返回供楼群重新排版的原稿。游戏不排字、不加载系统字库。"""
    atlas = Image.new("RGB",(4096,1152))  # 8 列 6 行的灯箱大图。
    for key in range(48):  # 槽位与 drift_streets 中的网格材质一一对应。
        if key in (0,13,29,31,44,45,47):
            poster = still(key)  # 静物顶光。
        elif key in (1,7,8,9,10,11,15,32,33):
            poster = shore(key)  # 同一旅客在不同时段的站位。
        elif key in (24,25,26,27,28,30):
            poster = station(key)  # 独立交通指示牌。
        elif 36<=key<=43:
            poster = edition(key)  # 人物单独由曲屏着色器合成。
        elif key in (35,46):
            poster = auto(key)  # 不同车漆的广告片。
        else:
            poster = foil(key)  # 广播标识和近处店招。
        reduced = poster.resize((512,192),Image.Resampling.LANCZOS)  # 笔画抗锯齿。
        glow = reduced.filter(ImageFilter.GaussianBlur(5))  # 亚克力内部的底层泛光。
        atlas.paste(ImageChops.screen(reduced,glow.point(lambda a:int(a*.18))),(key%8*512,key//8*192))
    atlas.save(dest/"drift_marquees.webp",lossless=True)
    return atlas
