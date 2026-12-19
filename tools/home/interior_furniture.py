"""厨房、卧室和卫生间的独立家具使用共享木纹、织物、金属和陶瓷材料。"""
import math

from starter_geometry import beam, box, cross, cylinder, shade, unit

SAGE = (.68, .91, .89)
PORCELAIN = (.91, .94, .90)
BRASS = (1., .74, .40)


def pottery_surface(mesh, x, z, rings, paint=PORCELAIN, *, sides=22, ring_colors=None, closed=False):
    """由米制椭圆截面生成陶器。逐圈着色时沿剖面长度连续铺纹理。"""
    directions = [(math.cos(i * math.tau / sides), math.sin(i * math.tau / sides)) for i in range(sides)]
    outlines = [[(x + w * c, y, z + d * s) for c, s in directions] for y, w, d in rings]
    # 闭合剖面的首尾圈重合，跨接缝估算排水孔的圆角法线。
    neighbors = [rings[-2] if closed else rings[0], *rings, rings[1] if closed else rings[-1]]
    normals = []
    for row, (_, w, d) in enumerate(rings):
        previous, following = neighbors[row], neighbors[row + 2]
        dy, dw, dd = (b - a for a, b in zip(previous, following))
        normals.append([unit(cross((dw*c, dy, dd*s), (-w*s, 0., d*c))) for c, s in directions])
    distances = [0.]
    if ring_colors is not None:
        for first, second in zip(rings, rings[1:]):
            distances.append(distances[-1] + math.dist(first, second))
    for row, (lower, upper) in enumerate(zip(outlines, outlines[1:])):
        lower_v, upper_v = (.22, .73) if ring_colors is None else (
            distances[row] / distances[-1], distances[row + 1] / distances[-1])
        colors = None if ring_colors is None else (
            ring_colors[row], ring_colors[row + 1], ring_colors[row + 1], ring_colors[row])
        for i, a in enumerate(lower):
            j = (i + 1) % sides
            vertex_normals = (normals[row][i], normals[row+1][i], normals[row+1][j], normals[row][j])
            u, next_u = i / sides, (i + 1) / sides
            mesh.face((a, upper[i], upper[j], lower[j]), vertex_normals[0], "porcelain",
                      ((u, lower_v), (u, upper_v), (next_u, upper_v), (next_u, lower_v)),
                      paint, normals=vertex_normals, colors=colors)
    if closed:
        return
    for row, normal in ((0, (0., -1., 0.)), (-1, (0., 1., 0.))):
        uv = [(.5 + .43 * math.cos(i*math.tau/sides), .5 + .43 * math.sin(i*math.tau/sides)) for i in range(sides)]
        mesh.face(outlines[row], normal, "porcelain", uv, paint if ring_colors is None else ring_colors[row])


def _tap(mesh, x, y, z, face_x):
    """水嘴从工作台后边升起，再向盆中弯折。"""
    points = [(x, y, z), (x, y + .128, z), (x + face_x * .052, y + .199, z),
              (x + face_x * .143, y + .184, z), (x + face_x * .154, y + .137, z)]
    cylinder(mesh, (x, y, z), (x, y + .034, z), .038, "metal", BRASS, "satin", 12)
    for start, end in zip(points, points[1:]):
        cylinder(mesh, start, end, .014, "metal", BRASS, "satin", 10)


def kitchen_counter(mesh):
    """水槽与灶台嵌在同一组收纳柜上。"""
    for z in (-2.65, -1.76, -.89):
        box(mesh, (1.10, .10, z), (1.676, .859, z + .85), "plaster", .022, SAGE)
        for yy in (.18, .49):
            box(mesh, (1.077, yy, z + .045), (1.123, yy + .266, z + .805), "plaster", .013, (.51,.68,.62))
            box(mesh, (1.060, yy + .031, z + .085), (1.094, yy + .237, z + .765), "plaster", .010, (.61,.80,.71))
            cylinder(mesh, (1.065, yy + .181, z + .435), (1.021, yy + .181, z + .435), .020,
                     "metal", BRASS, "satin", 10)
    box(mesh, (1.17, .013, -2.64), (1.678, .12, -.043), "timber", .012, shade(.66))
    bounds = ((1.029, 1.678, -2.69, -2.251), (1.029, 1.678, -1.70, -.012),
              (1.029, 1.089, -2.251, -1.70), (1.592, 1.678, -2.251, -1.70))
    for x0, x1, z0, z1 in bounds:
        box(mesh, (x0, .845, z0), (x1, .913, z1), "granite", .018, shade(.83, -.024), longitudinal=2)
    pottery_surface(mesh, 1.342, -1.976, ((.729,.187,.187),(.811,.246,.234),(.905,.262,.287),(.918,.276,.299),
                                  (.921,.260,.277),(.89,.221,.229),(.764,.200,.188)))
    _tap(mesh, 1.633, .916, -1.97, -1)
    box(mesh, (1.103, .914, -.962), (1.660, .946, -.27), "graphite", .011, shade(.83), "satin")
    for x, z in ((1.31,-.77),(1.50,-.77),(1.31,-.47),(1.50,-.47)):
        cylinder(mesh, (x, .945, z), (x, .955, z), .086, "rubber", shade(.9), sides=18)
        cylinder(mesh, (x, .955, z), (x, .960, z), .048, "graphite", shade(1.0), sides=16)


def kitchen_dining_table(mesh):
    """带托梁、腿榫和餐具浅盘的木餐桌。"""
    table(mesh, (-.23, 1.31), .60, .44, .755, "timber")
    pottery_surface(mesh, -.24, 1.31, ((.755,.109,.103),(.817,.159,.154),(.83,.149,.145),(.776,.097,.091)), (.82,.96,1.))


def kitchen_bench(mesh):
    """窄长的双腿木凳。"""
    box(mesh, (-.76, .444, 2.005), (.30, .515, 2.34), "timber", .022, shade(.91), longitudinal=0)
    for x in (-.67, .21):
        box(mesh, (x - .049, .01, 2.034), (x + .049, .469, 2.306), "timber", .018, shade(.78))


def kitchen_spice_rack(mesh):
    """让带陶罐的原搁板由四条窄木腿和横档支高。"""
    box(mesh, (.18,1.43,-.391), (.96,1.489,-.156), "timber", .015, shade(.87), longitudinal=0)
    box(mesh, (.23,.206,-.189), (.907,.253,-.148), "timber", .008, shade(.82), longitudinal=0)
    # 略向前张开的腿与后侧直腿把原斜撑连成落地木架。
    for x in (.25,.886):
        box(mesh, (x-.022,0.,-.187), (x+.022,1.448,-.142), "timber", .008, shade(.78))
        beam(mesh,(x,.003,-.426),(x,1.448,-.354),.044,.045,"timber",shade(.80),axis=(1,0,0))
        beam(mesh,(x,1.266,-.164),(x,1.43,-.351),.044,.037,"timber",shade(.77),axis=(1,0,0))
    for x, tint in ((.32,PORCELAIN),(.557,(.74,.85,.78)),(.792,(.98,.85,.70))):
        pottery_surface(mesh,x,-.267,((1.489,.066,.059),(1.571,.082,.068),(1.590,.077,.064),
                              (1.583,.064,.053),(1.515,.055,.048)),tint)


def table(mesh, center, half_x, half_z, height, finish):
    x, z = center
    box(mesh, (x - half_x, height - .066, z - half_z),
        (x + half_x, height, z + half_z), finish, .027, shade(.97), longitudinal=0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            dx, dz = sx * (half_x - .10), sz * (half_z - .10)
            beam(mesh, (x + dx * 1.095, .005, z + dz * 1.08), (x + dx, height - .062, z + dz),
                 .073, .072, "timber", shade(.80))
    for sz in (-1, 1):
        deep = z + sz * (half_z - .125)
        box(mesh, (x - half_x + .077, height - .162, deep - .028),
            (x + half_x - .077, height - .064, deep + .028), "timber", .010, shade(.77), longitudinal=0)


def bedroom_bed(mesh):
    """原木床架、鼠尾草色床罩和两只枕头。"""
    for x in (-1.09, .21):
        for z in (-1.60, .25):
            box(mesh, (x - .074, 0., z - .074), (x + .074, .36, z + .074), "timber", .019, shade(.82))
    box(mesh, (-1.18, .218, -1.673), (.35, .402, .412), "timber", .034, shade(.81), longitudinal=2)
    box(mesh, (-1.18, .386, -1.673), (.35, .642, -1.584), "timber", .021, shade(.84), longitudinal=0)
    box(mesh, (-1.18, .626, -1.678), (.35, 1.011, -1.61), "timber", .042, shade(.95), longitudinal=0)
    box(mesh, (-1.12, .386, -1.626), (.297, .565, .351), "weave", .072, shade(.98))
    box(mesh, (-1.137, .546, -1.038), (.31, .647, .344), "plaster", .044, (.49,.64,.50), longitudinal=2)
    box(mesh, (-1.15, .599, .185), (.322, .657, .362), "plaster", .022, (.37,.55,.47), longitudinal=0)
    for x in (-1.044, -.371):
        box(mesh, (x, .554, -1.540), (x + .56, .682, -1.134), "plaster", .059, (.97,.94,.85))
    for x in (-.96, -.43, .10):
        box(mesh, (x-.007,.643,-.978), (x+.007,.650,.161), "plaster", .002, (.45,.61,.51), longitudinal=2)


def bedroom_nightstand(mesh):
    """带黄铜拉手的双抽屉床边柜。"""
    box(mesh, (.62, .075, -1.669), (1.34, .643, -.997), "timber", .033, shade(.82))
    for y in (.19,.37):
        box(mesh, (.673, y, -.999), (1.287, y+.156, -.966), "timber", .012, shade(.91), longitudinal=0)
        cylinder(mesh, (.983,y+.082,-.969), (.983,y+.082,-.931), .019, "metal", BRASS, "satin", 12)


def bedroom_table_lamp(mesh):
    """原暖色灯罩与黄铜灯杆配上可独立站立的圆底座。"""
    cylinder(mesh, (.998,.645,-1.33), (.998,.665,-1.33), .082, "metal", BRASS, "satin", 20)
    cylinder(mesh, (.998,.645,-1.33), (.998,.939,-1.33), .022, "metal", BRASS, "satin")
    cylinder(mesh, (.998,.921,-1.33), (.998,1.174,-1.33), .129, "plaster", (.96,.90,.73), "lamp", sides=24)


def bedroom_rug(mesh):
    """蓝色窄幅织物地毯。"""
    box(mesh, (.78, .014, -.643), (1.39, .035, .834), "weave", .009, (.71,.85,1.))


def bathroom_tub(mesh):
    """带黄铜脚和水龙头的独立白陶浴缸。"""
    pottery_surface(mesh, .316,-.979, ((.117,.252,.682),(.209,.306,.762),(.506,.345,.828),(.558,.348,.844),
                               (.583,.327,.826),(.582,.309,.806),(.524,.285,.777),(.238,.228,.622)))
    for x in (.205,.525):
        for z in (-1.524,-.453):
            cylinder(mesh, (x,.026,z), (x,.172,z), .048, "metal", BRASS, "satin", 12)
    _tap(mesh, .623, .575, -1.414, -1)


def bathroom_vanity(mesh):
    """盥洗柜连同陶瓷盆、龙头和支架上的镜子。"""
    box(mesh,(-.941,.104,-.267),(-.436,.676,.425),"timber",.025,shade(.78))
    for z in (-.204,.352):
        for x in (-.868,-.502):
            box(mesh,(x-.028,.009,z-.032),(x+.028,.142,z+.032),"timber",.007,shade(.71))
    for z in (-.236,.086):
        box(mesh,(-.450,.183,z),(-.408,.599,z+.303),"plaster",.010,(.53,.74,.70))
        cylinder(mesh,(-.409,.488,z+.22),(-.370,.488,z+.22),.016,"metal",BRASS,"satin",10)
    box(mesh,(-.963,.651,-.295),(-.394,.708,.456),"granite",.013,shade(.81))
    pottery_surface(mesh, -.562,.079, ((.66,.179,.233),(.802,.238,.269),(.826,.243,.275),(.831,.215,.238),(.724,.159,.182)))
    _tap(mesh, -.767,.826,.074, 1)
    for z in (-.250,.379):
        box(mesh,(-.938,.700,z-.024),(-.886,1.553,z+.024),"timber",.008,shade(.82))
    box(mesh, (-.937,1.009,-.281), (-.869,1.69,.416), "timber", .025, shade(.77))
    box(mesh, (-.878,1.057,-.231), (-.858,1.637,.366), "glaze", .005, (.78,.87,.90), "satin")


def bathroom_toilet(mesh):
    """圆形白陶便器配方形水箱与黄铜按钮。"""
    cylinder(mesh, (.469,.027,.939), (.469,.337,.939), .153, "porcelain", sides=20)
    pottery_surface(mesh, .471,.942, ((.235,.165,.225),(.388,.205,.293),(.430,.211,.304),
                               (.423,.168,.251),(.311,.104,.165)))
    box(mesh, (.220,.294,1.159), (.652,.744,1.438), "porcelain", .036, shade(.99))
    box(mesh, (.209,.722,1.152), (.667,.777,1.452), "porcelain", .018, shade(.99))
    cylinder(mesh, (.460,.777,1.306), (.460,.796,1.306), .027, "metal", BRASS, "satin", 12)
