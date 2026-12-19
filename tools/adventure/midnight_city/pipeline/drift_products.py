## 不日城三件无字商品的解析材质绘制。每盏灯、高光和机械刻度都由局部坐标计算。
import numpy as np
from PIL import Image


## 返回像素 [param x]、[param y] 经 [param angle] 弧度旋转后的局部坐标。
def _rot(x, y, angle):
    a, b = np.cos(angle), np.sin(angle)  # 正交变换基向量。
    return x*a+y*b, y*a-x*b


## 按离轴距离 [param d] 与展宽 [param radius]（正数，像素）计算高斯光强。
def _glow(d, radius):
    return np.exp(-(d/radius)**2)


## 返回 [param x]、[param y] 到半宽 [param w]、半高 [param h]、圆角半径 [param r] 的矩形有符号距离，内部为负。
def _box(x, y, w, h, r):
    u, v = abs(x)-w+r, abs(y)-h+r  # 从圆角的圆心起算。
    return np.hypot(u.clip(0), v.clip(0))+np.minimum(0, np.maximum(u, v))-r


## 按法线方位角 [param t]（弧度）返回暗旗、柔光箱和窄轮廓光在金属弧面上的总反射强度。
def _metal(t):
    return 0.12+0.36*(0.5+0.5*np.cos(7*t))**3+0.73*(0.5+0.5*np.sin(4*t+0.5))**8+1.27*(0.5+0.5*np.sin(9*t))**27


## 浮点缓冲分层曝光，距离场边缘留一像素的抗锯齿过渡。
class _Studio:
    ## 创建独立的黑底画布，画面中心为原点，纵轴向下。
    def __init__(self):
        ## 以 0 到 255 为常规范围，保留过曝值至最终导出时裁切。
        self.color = np.zeros((360, 640, 3), dtype=np.float32)
        ## 每个像素中心的纵横坐标，以像素为单位。
        self.y, self.x = np.mgrid[-180:180, -320:320].astype(np.float32)+0.5

    ## 将 [param rgb] 灯色按 [param energy] 分布叠加到画布。
    def light(self, rgb, energy):
        for c, v in enumerate(rgb):  # 按通道编号与灯色分量累加光能。
            self.color[:, :, c] += v*energy

    ## 按 [param dist] 有符号距离覆盖画布，用 [param luminance] 调制材质 [param rgb] 的亮度。
    def coat(self, dist, rgb, luminance=1.0):
        alpha = (0.5-dist).clip(0, 1)  # 轮廓覆盖率。
        factor = alpha*luminance  # 灯光与遮挡。
        for c, v in enumerate(rgb):  # 当前通道编号与该通道底色。
            plane = self.color[:, :, c]  # 当前颜色通道的可写视图。
            plane += (v*factor-plane*alpha)


## 在 [param s] 中绘制香氛的深色厚壁、八边形切角、弯月液面和拉丝瓶盖。
def _perfume(s):
    x, y = s.x, s.y-31  # 瓶身中心。
    gold = (255, 170, 68)  # 玫瑰金。
    ivory = (255, 231, 189)  # 棚拍灯箱。
    rng = np.random.default_rng(49)  # 固定的离焦点光。
    for _ in range(20):  # 两侧玫红反照。
        px, py = rng.choice([-1, 1])*rng.uniform(96, 216), rng.uniform(-125, 74)  # 两侧离焦灯的中心。
        r = rng.uniform(3, 22)  # 失焦半径。
        d = np.hypot(x-px, y-py)  # 到灯心的距离。
        s.light((194, 24, 53), (0.24*_glow(d, r)+0.11*_glow(d-r, 1.8))*rng.uniform(0.25, 1.))
    s.light((222, 37, 30), _glow(x, 95)*_glow(y-68, 72))
    s.light(gold, _glow(x, 116)*_glow(y-124, 3)*0.72)
    s.light((202, 31, 14), _glow(x, 87)*_glow(y-131, 9))

    # 分段金圈的反射由圆柱表面法向决定。
    # 瓶颈各段的半宽、半高、圆角、纵向中心和底色。
    for w, h, r, cy, base in [(40, 21, 5, -125, gold), (51, 6, 3, -125, ivory), (33, 9, 2, -140, gold), (74, 23, 6, -164, gold)]:
        v = y-cy  # 距当前段中心的高度。
        u = x/w  # 归一化的柱面横坐标。
        # 两条灯光间留出暗侧。
        lux = 0.38+0.47*u**2+0.8*_glow(u+0.53, 0.21)+1.18*_glow(u-0.48, 0.052)-0.32*_glow(u-0.24, 0.18)
        if w == 74:
            lux *= 0.80+0.20*np.cos(108*np.arcsin(u.clip(-1, 1)))
        s.coat(_box(x, v, w, h, r), base, lux)
        s.coat(_box(x, v+h-2, w-3, 1.1, 1), ivory, 0.8+0.36*lux)
        s.coat(_box(x, v-h+2, w-3, 1.1, 1), ivory, lux)
    s.coat(_box(x, y+191, 69, 5, 4), ivory, 1.03+0.19*np.cos(x/9))
    # 大切面与嵌套内壁。每个侧面的反射独立。
    u, v = abs(x), abs(y)  # 瓶身折叠至第一象限。
    edge = np.maximum(np.maximum(u-114, v-119), 0.707*(u+v-209))  # 八边形外表面距离。
    facet = np.where(u-114>v-119, x/114, np.sign(y)*2.)  # 区分横竖切面的反射方向。
    # 由切面与嵌套厚度调制反射。
    lux = 0.28+0.31*np.cos(edge*0.39+facet*3)+0.4*_glow(edge+3, 2)+0.27*np.sin(facet*4+y*0.051+x*0.037)
    s.coat(edge, (205, 18, 56), 0.23+lux)
    s.coat(abs(edge+1.3)-1.26, ivory, 0.55+lux)
    s.coat(abs(edge+5)-0.8, gold, 0.65+lux)
    s.coat(abs(edge+13)-2., (252, 66, 32), 0.7+lux)
    s.coat(abs(edge+17)-0.8, ivory, 0.51+lux)
    inner = _box(x, y, 93, 98, 20)  # 圆角玻璃内腔边缘。
    s.coat(inner, (121, 21, 47), 0.3+0.41*_glow(x+56, 36)+0.86*_glow(inner, 7))
    meniscus = y+65-4*np.cos(x*0.028)  # 静置的液面。
    amber = 0.13+0.54*_glow(x+36, 78)+0.67*_glow(y-65, 42)+0.25*_glow(x-49, 17)  # 液体中透射的琥珀背光。
    s.coat(np.maximum(inner, -meniscus), (221, 51, 17), amber)
    mask = (0.5-inner).clip(0, 1)  # 瓶壁下的液体高光。
    s.light(gold, mask*(0.79*_glow(meniscus, 1.25)+0.41*_glow(inner+5, 4)+0.37*_glow(y-73+0.0031*x*x, 18)))
    s.light(ivory, (1-edge).clip(0, 1)*(0.89*_glow(x+104, 2)+0.51*_glow(x-102, 3)+0.43*_glow(y+112, 3)+0.8*_glow(y-112, 2.8)))
    # 金属镶边的珐琅香氛封签，中央保留玫瑰形镂刻。
    k = y-4  # 封签中心的纵坐标偏移。
    r = np.hypot(x, k)  # 封签半径。
    a = np.arctan2(k, x)  # 封签方位角。
    s.coat(r-45, gold, 0.54+_metal(a))
    s.coat(r-42, (55, 6, 27), 0.48+0.31*np.sin(a))
    s.coat(abs(r-38)-0.52, ivory, 0.54)
    for j in range(8):  # 涡旋花瓣。
        p, q = _rot(x, k, j*np.pi/4)  # 单片花瓣局部坐标。
        s.coat(abs(np.hypot(p-9, q*0.57)-9)-0.74, gold, 0.83+_metal(a)*0.41)
    s.coat(r-5, ivory)
    # 四个星芒的中心。
    for ox, oy in [(-104, -69), (54, -110), (103, 74), (-36, -33)]:
        a, b = x-ox, y-oy  # 玻璃边缘的柔和星芒。
        s.light(ivory, 0.94*(_glow(a, 2)*_glow(b, 16)+_glow(b, 1)*_glow(a, 28))+0.6*_glow(np.hypot(a, b), 6))


## 在 [param s] 中绘制腕表的太阳纹、机芯小盘、表冠及链节反照。
def _watch(s):
    x, y = _rot(s.x, s.y, -0.56)  # 腕表局部坐标。
    y = y/0.90  # 斜视造成表盘短轴压缩。
    gold = (255, 183, 77)  # 镀金底色。
    white = (255, 241, 191)  # 抛光高光。
    ink = (16, 24, 39)  # 冷调珐琅。
    u, v = abs(x), abs(y)  # 表带左右和上下对称坐标。
    s.light(gold, 0.21*_glow(np.hypot(x, y)-122, 32))
    # 逐节表带在远离表面处陷入暗部。
    t = (v+3)%23-11.5  # 单个链节内的纵向位置。
    taper = ((177-v)/39).clip(0, 1)  # 表带末端的淡出强度。
    # 链节中心距与半宽。
    for off, w in [(55, 17), (29, 8), (0, 19)]:
        p = u-off  # 链节局部横坐标。
        s.coat(np.maximum(_box(p, t, w, 11, 3), 83-v), gold,
               taper*(0.13+0.22*_metal(p/w)+0.64*_glow(t+9, 1)+0.93*_glow(abs(p)-w+3, 2)))
    s.coat(_box(x-137, y, 13, 21, 5), gold, _metal(y/27)+0.3*(1+np.sin(y*2)))
    s.coat(_box(x-150, y, 2, 15, 2), white, 0.66)
    a = np.arctan2(y, x)  # 表盘方位角。
    r = np.hypot(x, y)  # 到指针轴心的距离。
    sheen = _metal(a)  # 表圈基础反射。
    # 由外向内按圈层半径、材质底色和受光强度绘制。
    for rad, col, light in [(136, gold, 0.42+sheen), (133, gold, 0.19+0.22*sheen+0.21*np.cos(a*132)),
                          (128, white, 0.4+sheen), (126, gold, 0.31+_metal(a+0.4)),
                          (116, white, 0.41+sheen), (114, ink, 0.5), (110, gold, 0.6+sheen),
                          (108, ink, 0.51+0.44*np.sin(a*3)+0.28*np.sin(a*197)+0.3*_glow(r-68, 25))]:
        s.coat(r-rad, col, light)
    # 极坐标复制刻度，细刻度在斜视透视下保持等宽。
    # 刻度数、半宽、中心半径和半长。
    for n, w, mid, length in [(60, 0.76, 103, 3), (12, 3.6, 95, 10)]:
        d = (a*n/np.pi+1)%2-1  # 相对最近刻度的归一化角度偏差。
        marker = _box(d*mid*np.pi/n, r-mid, w, length, 0.55)  # 单根刻度轮廓。
        s.coat(marker, gold, 0.86+sheen)
        s.coat(marker+1.5, white)
    # 小盘中心及半径。
    for cx, cy, sz in [(0, 48, 31), (-51, -6, 23), (51, -6, 23)]:
        p, q = x-cx, y-cy  # 小盘内坐标。
        d, b = np.hypot(p, q), np.arctan2(q, p)  # 小盘的半径与方位角。
        s.coat(d-sz, gold, 0.39+_metal(b))
        s.coat(d-sz+2, ink, 0.68+0.31*np.cos(b*32))
        s.coat(abs(d-sz+6)-1.1, white, 0.63+0.37*np.cos(b*24))
        s.coat(abs(d-sz*0.47)-2-0.98*np.sin(19*b), gold, 0.69+0.33*np.cos(b*5))
        s.coat(d-4, white, 0.83)
        s.coat(_box(p, q+7, 0.97, 12, 1), gold)
    # 各指针方向、长度、半宽及镀层颜色。
    for angle, length, width, col in [(-2.58, 65, 5, gold), (-0.5, 85, 3.8, gold), (1.94, 98, 1.3, (255, 60, 27))]:
        p, q = _rot(x, y, angle)  # 以指针长轴为基准的坐标。
        blade = _box(p-length*0.42, q, 0.58*length, width, 1)  # 针尖与配重组成的轮廓。
        s.coat(blade-1, ink)
        s.coat(blade, col, 0.72+0.55*(q<0))
        if width>2:
            s.coat(blade+2, white)
    s.coat(r-8, gold)
    s.coat(r-4, ink)
    s.light(white, (r<110)*0.18*_glow(y+0.56*x+52, 22))
    # 表圈逆光闪点。
    for px, py in [(-100, -74), (93, 85)]:
        p, q = x-px, y-py  # 闪点局部坐标。
        s.light(white, 1.3*(_glow(p, 1.4)*_glow(q, 20)+_glow(q, 1)*_glow(p, 42))+0.5*_glow(np.hypot(p, q), 11))


## 在 [param s] 中绘制错身的两只耳机，叠加铬边、釉面以及硅胶导音塞。
def _earbuds(s):
    blue = (35, 198, 240)  # 青色氧化层。
    white = (199, 248, 255)  # 冷白轮廓光。
    ink = (9, 22, 37)  # 消光金属。
    # 左右方向、旋角弧度及耳机中心高度。
    for side, theta, cy in [(-1, -0.48, -62), (1, 0.53, -24)]:
        x, y = _rot((s.x-side*126)*side, s.y-cy, theta)  # 耳机局部坐标。
        # 半透明软塞与穿孔声网。
        p, q = _rot(x+64, y+6, 0.14)  # 软塞沿出音方向的坐标。
        d = np.hypot(p/0.87, q)-51  # 胶帽轮廓。
        s.light(blue, 0.19*_glow(np.hypot(x, y)-67, 39))
        s.coat(d, blue, 0.12+0.7*_glow(d, 4)+0.47*_glow(q+36, 11))
        d = np.hypot((p+33)*2.2, q)-32  # 发声孔轮廓。
        s.coat(d, white, 0.65)
        s.coat(d+2, ink, 0.71+0.26*np.cos(p*2)*np.cos(q*2))
        # 横向条形柔光和端部金属充电触点。
        u, v = x-29, y-90  # 握柄中心坐标系。
        edge = _box(u, v, 24, 91, 21)  # 握柄倒角轮廓。
        reflection = 0.19+_glow(u-17, 3)+0.56*_glow(u+13, 9)+0.17*_glow(u-3, 6)  # 电镀亮条。
        s.coat(edge, blue, reflection+0.43*_glow(edge, 2))
        s.light(white, (edge<0)*(_glow(u+16, 2)*0.91+0.62*_glow(u-18, 1)))
        s.coat(np.maximum(edge, 68-v), white, reflection+0.4*_glow(v-70, 1.5))
        s.coat(_box(u, v-57, 3, 7, 3), ink)
        # 球面釉层上的两条偏轴曲线来自灯箱在镜面上的倒影。
        d = np.hypot(x, y*0.94)-73  # 釉面外壳轮廓。
        s.coat(d, blue, 0.14+0.96*_glow(d, 5)+0.58*_glow(y+47-0.005*x*x, 21)+0.4*_glow(x-58, 9))
        s.light(white, (d<0)*(_glow(y+57-0.006*x*x, 3)+0.7*_glow(d+3, 2)))
        p, q = _rot(x-17*side, y-2, -0.32)  # 触摸面板局部坐标。
        b = np.arctan2(q, p*1.17)  # 抛光边框反射角。
        r = np.hypot(p*1.17, q)  # 面板椭圆半径。
        s.coat(r-55, ink, 0.64)
        s.coat(r-53, white, 0.23+_metal(b))
        s.coat(r-48, ink)
        s.coat(r-46, blue, 0.08+0.31*_metal(b)+0.54*_glow(r-42, 8))
        s.coat(r-39, ink, 1+0.55*np.sin(b*3))
        s.light(white, (r<39)*0.31*_glow(q+17+p*0.48, 12))
        s.coat(_box(p, q, 7, 23, 7), blue, 0.23+0.54*_glow(p-6, 1.4))
        s.coat(_box(p, q, 5, 21, 5), ink, 0.34+0.4*np.sin(2*p)*np.cos(2*q))
        s.light(white, 0.94*_glow(p-27, 25)*_glow(q+40, 1.4))
        s.light(blue, 0.26*_glow(s.y-144, 4)*_glow(s.x-side*120, 71))


## 按 [param index] 取 0 香水、1 腕表、2 耳机，返回 640×360 黑底 RGB 商品层。其余索引抛出 ValueError。
def render_product(index: int) -> Image.Image:
    if index not in (0, 1, 2):
        raise ValueError("商品索引必须为 0、1 或 2")
    s = _Studio()  # 单件商品的独立画布。
    (_perfume, _watch, _earbuds)[index](s)
    fade = np.minimum((311-abs(s.x))/36, (178-abs(s.y))/10).clip(0, 1)  # 控制图层四边归零，避免叠加时出现边线。
    return Image.fromarray((s.color*fade[:, :, None]).clip(0, 255).astype(np.uint8))
