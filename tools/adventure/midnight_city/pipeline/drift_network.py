## 不日城商业街区的离线排版。按现有屏幕的 UV 和播出顺序另烘图集，不依赖旧牌面。
import json
import math
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont
from drift_campaigns import crown, heart, link, product

## 跨街屏与建筑立面的剪辑表，数字是主画稿上的画格编号。近处三站分别投放独居、腕表和语音。
FILMS = {
    "afterlife": (6, 4, 45), "aurum2": (12, 13), "burger": (11, 18),
    "cattail": (32, 1, 33), "credits": (29,), "elysium": (8, 9, 10),
    "eve": (7, 44, 0), "fizz": (3, 18, 11), "hotel": (15,),
    "ice": (9, 8, 10), "koro": (31, 14), "memoria": (6, 29, 4),
    "metro": (27, 28, 5), "miro": (1, 33), "noodles": (11, 3),
    "nova": (35, 46, 7), "play": (32, 33, 1), "rebody": (0, 1, 44),
    "sonic": (4, 29, 45), "synapse": (45, 6, 4), "velvet": (44, 0, 1),
    "velvet_ai": (8, 10, 15), "eternal": (32, 1, 33),
}

## 各商号独立的中文题字、拉丁字标、主色和徽记。交通系统沿用站号和转乘语义。
SIGNS = {
    "arcade": ("光年", "ARCADE", "iris", "star"),
    "bank": ("金港", "PRIVATE BANK", "navy", "fan"),
    "burger": ("一人晚餐", "TABLE FOR ONE", "sun", "moon"),
    "cinema": ("再见一面", "ENCORE", "red", "star"),
    "club": ("晚香", "NOCTURNE", "rose", "bloom"),
    "credits": ("声音复刻", "INTERLINK", "blue", "wave"),
    "district": ("不日城", "CITY DRIFT", "navy", "star"),
    "dream_hotel": ("梦湾", "SUITES", "iris", "moon"),
    "eve": ("暮色", "EAU DE PARFUM", "pearl", "bloom"),
    "foodcourt": ("落日餐厅", "SUNSET", "red", "fan"),
    "future_food": ("晚樱", "PÂTISSERIE", "rose", "bloom"),
    "hotel": ("独居酒店", "SOLITAIRE", "gold", "key"),
    "implant_lab": ("听觉研究所", "INTERLINK", "blue", "wave"),
    "karaoke": ("独唱", "SOLO", "rose", "wave"),
    "mart": ("海风百货", "BREEZE", "jade", "fan"),
    "memory_shop": ("余音", "REPLAY", "navy", "wave"),
    "metro": ("午夜特急", "MIDNIGHT EXPRESS", "navy", "rail"),
    "neon_cinema": ("银幕", "CINÉMA", "blue", "star"),
    "nocturne_x": ("夜曲", "NOCTURNE", "iris", "moon"),
    "nova_link": ("心音", "INTERLINK", "navy", "wave"),
    "pharmacy": ("白露", "PHARMACY", "jade", "bloom"),
    "pulse": ("回声", "ECHO", "iris", "wave"),
    "sale": ("辉煌", "GLORY", "gold", "fan"),
    "taxi": ("湾岸夜行", "TAXI", "sun", "rail"),
    "way_east": ("东湾站", "EAST BAY", "navy", "rail"),
    "way_exit": ("海岸出口", "COAST EXIT", "jade", "rail"),
    "way_n7": ("七号线", "N7", "blue", "rail"),
    "way_n2": ("二号线", "N2", "navy", "rail"),
    "way_transfer": ("换乘", "TRANSFER", "iris", "rail"),
}

## 暗边、灯芯和字色。双端暗边连续，适用于四连屏滚动。
COLORS = {
    "navy": ("06162e", "185580", "acfaff"), "blue": ("081354", "254acb", "baffe9"),
    "iris": ("200b47", "702dad", "ffd3ff"), "rose": ("3e0729", "cb235d", "ffe6bd"),
    "red": ("540f25", "e43221", "ffefc2"), "pearl": ("d27f76", "ffe7bf", "480e2c"),
    "sun": ("ed742f", "ffcb65", "240b22"), "jade": ("023538", "008d81", "ccffdf"),
    "gold": ("1d0913", "653020", "ffda86"),
}
## 中文行书、标题宋体、装饰衬线和交通导视字。
BRUSH, SONG, SERIF, SANS = "STXINGKA.TTF", "STZHONGS.TTF", "BOD_B.TTF", "bahnschrift.ttf"


## 从 Windows 本机字体目录加载 [param name]，只在离线制版时使用。
@lru_cache(None)
def _font(name):
    return ImageFont.truetype(str(Path("C:/Windows/Fonts") / name), 144)


## 将 [param copy] 的实际着墨范围放在 [param im] 的中心框 [param rect] 内，用 [param ink]、[param face] 排字。
def _type(im, copy, rect, ink, face=BRUSH):
    x, y, w, h = rect  # 中点和最大字框，单位为制版像素。
    font = _font(face)  # 共用大字号以保留飞白与发丝衬线。
    l, t, r, b = font.getbbox(copy)  # 去除字体内部留白。
    mask = Image.new("L", (r-l, b-t))  # 高分辨率字模。
    ImageDraw.Draw(mask).text((-l, -t), copy, 255, font=font)
    mask = mask.crop(mask.getbbox())  # 按实际墨迹裁去字面边距。
    k = min(w / mask.width, h / mask.height)  # 允许有限的长体字，避免把短字横向拉扁。
    mask = mask.resize((round(mask.width*k), round(min(h, mask.height*k*1.18))), Image.Resampling.LANCZOS)  # 超过宽度时适当收窄。
    im.paste(ink, (round(x-mask.width/2), round(y-mask.height/2),
                   round(x-mask.width/2)+mask.width, round(y-mask.height/2)+mask.height), mask)


## 返回 [param size] 的灯箱底和题字色，[param theme] 控制灯芯色温。
def _paper(size, theme):
    edge, lamp, ink = COLORS[theme]  # 亚克力下的暗区与照明区。
    w, h = size  # 制版尺寸，按最终分辨率两倍以上采样。
    x, y = np.linspace(-1, 1, w), np.linspace(-1, 1, h)[:, None]  # 对称坐标。
    gain = np.cos(x*np.pi/2)**2 * np.exp(-2.5*(y+.18)**2)  # 无接缝的横向渐变。
    a, b = (np.array(list(bytes.fromhex(c)), dtype=np.float32) for c in (edge, lamp))  # 印刷色。
    return Image.fromarray((a+(b-a)*gain[..., None]).astype(np.uint8)), "#"+ink


## 在 [param im] 上用 [param ink] 绘制商标 [param kind]，中心由 [param x]、[param y] 给出。
def _mark(im, kind, x, y, ink):
    d = ImageDraw.Draw(im)  # 统一直径约 120 像素的标志设计网格。
    if kind == "wave":
        for i, h in enumerate((8, 22, 47, 29, 14, 41, 57, 28, 9)):  # 一段相同的语音指纹。
            u = x+15*(i-4)  # 单条录音波形的横坐标。
            d.rounded_rectangle((u-5, y-h, u+5, y+h), 5, ink)
    elif kind == "rail":
        for n in (-1, 0, 1):  # 三股高速汇流轨迹。
            v = y+29*n  # 轨道标记的纵坐标。
            d.polygon([(x-62,v+10), (x+27,v-11), (x+61,v-11), (x+44,v+10)], ink)
    elif kind == "star":
        for r in (54, 62):  # 光环。
            d.ellipse((x-r,y-r,x+r,y+r), outline=ink, width=3)
        d.polygon([(x,y-72),(x+11,y-11),(x+46,y),(x+11,y+11),
                   (x,y+72),(x-11,y+11),(x-46,y),(x-11,y-11)], ink)
    elif kind == "moon":
        d.pieslice((x-57,y-56,x+57,y+58), 180, 360, ink)
        for i in range(5):  # 海水倒影。
            k = 57-2*i*i  # 每一道反光的半宽。
            d.line((x-k,y+10+i*9,x+k,y+10+i*9), ink, 7-i)
    elif kind == "key":
        d.ellipse((x-56,y-58,x+56,y+54), outline=ink, width=5)
        d.ellipse((x-21,y-34,x+21,y+8), ink)
        d.polygon([(x,y-20),(x-22,y+33),(x+22,y+33)], ink)
    else:
        for j in range(12):  # 同源的金扇或香花商标。
            a = j*math.pi/6 if kind == "bloom" else (j-5.5)*.211  # 花瓣或扇骨角度。
            v = y if kind == "bloom" else y+42  # 扇柄下移。
            r = 62 if kind == "bloom" else 81  # 扇尖留在滚动单元内，与相邻字标隔开。
            d.polygon([(x,v)]+[(x+s*math.sin(a+t), v-s*math.cos(a+t))
                               for s,t in ((r*.74,-.088),(r,0),(r*.74,.088))], ink)  # 尖端半径和两侧角差。


## 按 [param key] 和 [param shape] 生成条屏或侧挂灯牌，保留快门下仍可辨认的短题字。
def _sign(key, shape):
    title, word, theme, mark = SIGNS[key]  # 商号识别。
    font = SANS if key.startswith("way_") or mark == "wave" else SERIF  # 字标与导视系统。
    han = SONG if font == SANS or mark == "key" else BRUSH  # 远处的路牌和站名用印刷字。
    if shape == "blade":
        card, ink = _paper((192, 532), theme)  # 狭长灯箱。
        if key == "way_n2":
            _type(card, word, (96,87,152,109), ink, SANS)
        else:
            _mark(card, mark, 96, 85, ink)
        dy = 298 / len(title)  # 预留底部商标区。
        for i, glyph in enumerate(title):  # 竖排字号随字数收放。
            _type(card, glyph, (96, 162+(i+.5)*dy, 143, dy*.89), ink, han)
        _type(card, "METRO" if key == "way_n2" else word, (96,490,164,32), ink, font)
        return card
    card, ink = _paper((704, 176), theme)  # 横屏的完整循环单元。
    if key == "sale":
        _mark(card, mark, 88, 87, ink)
        crown(card, 85, 14, 53)
        _type(card, "掌声按月续费", (544,109,238,42), ink, SONG)
        _type(card, "G L O R Y", (544,59,215,37), ink, SERIF)
    elif key.startswith("way_"):
        _mark(card, mark, 96, 88, ink)
        _type(card, title, (345,89,312,100), ink, han)
        _type(card, word, (599,86,157,94), ink, SANS)
    elif key in ("district", "metro", "taxi"):
        _mark(card, mark, 96, 88, ink)
        _type(card, title, (356,72,340,100), ink, han)
        _type(card, word, (356,149,294,24), ink, SANS)
        _mark(card, mark, 611, 88, ink)
    elif mark == "wave" or key in ("cinema", "hotel", "dream_hotel", "club"):
        _mark(card, mark, 102, 85, ink)
        if word == "INTERLINK":
            link(card, (94,14,233,39))
        else:
            _type(card, word, (424,66,471,80), ink, font)
        _type(card, "  ".join(title), (424,135,389,40), ink, han)
    else:
        _type(card, title, (163,87,272,113), ink, han)
        _mark(card, mark, 369, 88, ink)
        _type(card, word, (562,87,221,83), ink, SERIF)
    return card


## 竖版三联片。画面推进时题签留在广告动画的固定区，收尾才揭示消费条件。
PRODUCTS = {
    "perfume": (0, "rose", ("那天的雨", "记忆香水", "留住一个人")),
    "rebody": (0, "iris", ("我还记得", "你的气味", "记忆香水")),
    "neon_credit": (1, "navy", ("拥有此刻", "掌声按月续费")),
    "velvet_ai": (1, "gold", ("辉煌腕表", "终身分期", "掌声按月续费")),
    "sonic": (2, "blue", ("想听谁的声音", "声音复刻", "再听一次")),
    "credits": (2, "navy", ("声音复刻",)),
}


## 给 [param key] 的第 [param shot] 个竖版镜头拍静物，物体底色只提亮暗纸。
def _still(key, shot):
    kind, theme, lines = PRODUCTS[key]  # 货品、布景和本次投放的文案。
    im, ink = _paper((396,688), theme)  # 竖版双倍制版。
    d = ImageDraw.Draw(im)  # 背光光圈。
    for n in range(5):  # 变焦时退到商品背后的同心纹路。
        r = 171+13*n+shot*7  # 光圈半径。
        d.ellipse((198-r,348-r,198+r,348+r), outline=("#fc6382","#b38958","#4179ff")[kind], width=2)
    if kind == 0:
        heart(im, 17, 9, 157)
    elif kind == 1:
        crown(im, 42, 9, 54)
    else:
        link(im, (16,19,166,31))
    _type(im, lines[shot], (198,609,321,56), "#ffefd4" if kind < 2 else ink, SONG)
    h = ((382,454,354),(362,493,322),(256,334,279))[kind][shot]  # 全貌、特写和收束。
    film = product(kind).resize((round(h*16/9),h), Image.Resampling.LANCZOS)  # 原版黑底底片。
    light = Image.new("RGB", im.size)  # 只在中景窗口曝光。
    light.paste(film, ((im.width-film.width)//2, 350-h//2))
    return ImageChops.lighter(im, light)


## 电影、酒店和特急的系列海报。每张画面只留一个人，叙事靠光线和景别变化。
CINEMA = {
    "velvet": ("独居酒店", "SOLITAIRE", ("海景客房", "单人入住", "请勿打扰")),
    "eternal": ("再见一面", "ENCORE", ("一张票", "最后一场", "明晚再见")),
    "metro": ("午夜特急", "MIDNIGHT EXPRESS", ("不日城", "东湾站", "末班车")),
    "whale": ("潮汐", "TIDAL", ("海湾剧院", "深夜场", "独奏会")),
    "neon_whale": ("深蓝", "BLUE HOUR", ("海湾剧院", "深夜场", "独幕剧")),
}


## 绘制 [param key] 的第 [param shot] 张电影海报。剪影由同一海平线和透视消失点构造。
def _poster(key, shot):
    title, word, lines = CINEMA[key]  # 主标题、外文片名、底部字幕。
    night = key in ("whale", "neon_whale", "metro")  # 月光或落日。
    dark = "#090e26" if night else "#250d26"  # 近景剪影用色。
    glow = "#c7ffff" if night else "#fff0b6"  # 天体与海面的反光。
    stops = [0,180,347,413,457,535,688]  # 天穹、雾层、海平面与前景暗部。
    colors = (["0c103a","303a99","2bd5ea","f3affe","303891","110e36","06091b"] if night else
              ["200f35","963679","ff5a4b","ffd076","ef4a61","582142","14091d"])  # 纵深色带。
    rgb = np.array([list(bytes.fromhex(c)) for c in colors])  # 三通道节点色。
    sky = np.stack([np.interp(np.arange(688),stops,col) for col in rgb.T],axis=1)  # 单列天光。
    base = Image.fromarray(sky.astype(np.uint8)[:,None,:]).resize((396,688))  # 天光底片。
    im = base.copy()  # 保留原有海面以遮挡下沉的日轮。
    d = ImageDraw.Draw(im)  # 远日、城市与候车人。
    u, v, r = 137+24*shot, 277+31*shot, (82,113,136)[shot]  # 天体逐张沉入远海。
    d.ellipse((u-r,v-r,u+r,v+r),glow)
    if v+r >= 419:
        im.paste(base.crop((0,419,396,688)), (0,419))
    for j in range(28):  # 风纹压窄垂直光柱。
        x = u+round(28*math.sin(j*9.3))  # 波心。
        w = round((32+19*math.sin(j*2.3))*(1-j/31))  # 倒影半宽。
        d.line((x-w,423+j*3,x+w,423+j*3),glow,2)
    for i in range(22):  # 向中心逐层降低的天际线。
        x = i*19-7  # 楼群水平位置。
        h = int((14+abs(x-185)*.44)*(.61+.39*math.sin(i*7.71)))  # 天际线高度。
        if abs(x-u)>56:
            d.rectangle((x,416-h,x+21,418), "#383675" if night else "#7a244c")
            d.line((x+7,416-h,x+7,405-h),dark,2)
            d.line((x+2,421-h,x+14,421-h),glow,2)
    if key == "velvet":
        for x in (0,310):  # 落地窗两侧垂落的帷幕。
            d.rectangle((x,0,x+86,540), dark)
            for k in (9,31,63):  # 侧光下的褶皱。
                d.line((x+k,0,x+k,540),"#66223c",3)
        d.line((0,481,396,481),dark,5)
    elif key == "metro":
        for x in (-350,24,372,746):  # 高架轨道汇入远处的东湾站。
            d.line((199,415,x,545),dark,8)
        for x,y in ((258,397),(302,380),(390,346)):  # 接触网支撑。
            d.line((x,y+76,x,y-54,x-101,y-54),dark,5)
        d.line((0,188,396,337),dark,3)
        d.line((0,217,396,326),dark,2)
    elif key == "eternal":
        for x in (22,366):  # 倾向海面的棕榈，弧形叶片。
            d.line((x-24,530,x,265),dark,14)
            for j in range(10):  # 每片叶先扬后垂。
                a = (j-4.5)*.38  # 叶片方向。
                d.polygon([(x,265),(x+48*math.sin(a),245-53*math.cos(a)),
                           (x+109*math.sin(a),309-89*math.cos(a)),
                           (x+60*math.sin(a),274-56*math.cos(a))], dark)
    else:
        for n in range(4):  # 剧院海报中的轨道弧光。
            d.arc((-70-n*20,151-n*12,475+n*13,494+n*13),173,354,glow,2)
    x = (246,218,172)[shot]  # 同一位旅人掠过日光。
    d.ellipse((x-10,425,x+8,446),dark)
    d.polygon([(x-6,442),(x+5,442),(x+6,447),(x+15,450),(x+21,480),(x+16,483),
               (x+10,460),(x+14,481),(x+30,502),(x-14,500),(x-9,460),(x-15,485),
               (x-20,483),(x-14,450),(x-6,447)],dark)
    d.line((x-9,533,x-7,484,x+6,484,x+11,533),dark,7)
    d.line((x-20,482,x-25,496,x-11,496,x-15,482),dark,2)
    d.rounded_rectangle((x-31,494,x-8,527),4,dark)
    d.line((x-17,455,x-14,450,x-8,448),glow,2)
    d.rectangle((0,531,396,688),dark)
    _type(im, title, (198,89,342,105), glow, SONG if key=="metro" else BRUSH)
    _type(im, word, (198,161,297,28), glow, SERIF)
    _type(im, "  ".join(lines[shot]), (198,608,282,44), glow, SONG)
    return im


## 取 [param art] 中编号为 [param number] 的一幅。对 [param shape] 为 16:9 的屏向上下延展色光。
def _frame(art, number, shape):
    x, y = number % 8 * 512, number // 8 * 192  # 主画稿是八列六行。
    pic = art.crop((x,y,x+512,y+192))  # 保留完整题签。
    if shape == "landscape":
        back = pic.resize((512,288)).filter(ImageFilter.GaussianBlur(26))  # 延展棚拍光线。
        # 在边沿约 5% 处柔和衔接，不改变商品的比例。
        fade = np.minimum(np.arange(192),np.arange(191,-1,-1))  # 到两侧边缘的距离。
        mask = Image.fromarray(np.minimum(fade*22,255).astype(np.uint8)[:,None]).resize(pic.size)  # 边缘羽化。
        back.paste(pic,(0,48),mask)
        return back
    return pic


## 将原生 RGB 主画稿 [param art] 重排为独立的商业图集，写入 [param dest]，不更动已有的排播数据。
def build_network(art, dest):
    if art.size != (4096,1152) or art.mode != "RGB":
        raise ValueError("不日城横幅原稿应为 RGB 4096 × 1152")
    layout = Path(__file__).resolve().parents[4] / "scripts/adventure/midnight_city/commercial_layout.gd"  # 原屏幕布局。
    if not layout.is_file():
        # 没有商业楼群的工程无需重排副图集，也不覆盖库内已经烘好的成品。
        if dest.is_file():
            return
        raise FileNotFoundError(layout)
    line = next(s for s in layout.read_text(encoding="utf-8").splitlines() if s.startswith("const CAMPAIGNS:"))  # 单行 JSON。
    campaigns = json.loads(line.partition("=")[2])  # 原排播表，每次仅离线读取。
    atlas = Image.new("RGB", (4096,4096))  # 与既有半像素 UV 保持一致。
    for name, frames in campaigns.items():  # 每种尺寸采用单独构图。
        key, shape = name.split("|")  # 商号和牌面尺寸类别。
        for shot, frame in enumerate(frames):  # 保持原始的帧数和顺序。
            if shape in ("wide","landscape"):
                card = _frame(art, FILMS[key][shot], shape)  # 宽银幕。
            elif shape == "portrait":
                card = _still(key,shot) if key in PRODUCTS else _poster(key,shot)  # 竖版海报。
            else:
                card = _sign(key,shape)  # 条屏或窄灯箱。
            u,v,du,dv = frame["uv"]  # 纹理坐标落在首、尾像素中心。
            x,y = round(4096*u-.5),round(4096*v-.5)  # 内容起点。
            w,h = round(4096*du+1),round(4096*dv+1)  # 原播出窗口。
            face = card.resize((w,h), Image.Resampling.LANCZOS)  # 双倍原稿缩印。
            tile = np.pad(np.asarray(face), ((8,8),(8,8),(0,0)), mode="edge")  # 外扩八像素，防止相邻海报串色。
            atlas.paste(Image.fromarray(tile),(x-8,y-8))
    atlas.save(dest, format="WEBP", lossless=True, method=4)
