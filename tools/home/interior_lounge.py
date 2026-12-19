"""起居室和阁楼的独立家具与软装。"""
from interior_furniture import table
from starter_geometry import box, cylinder, shade


def lounge_rug(mesh):
    """起居室的浅色织物地毯。"""
    box(mesh, (-1.10,.009,-.90), (1.07,.034,.83), "weave", .010, (.86,.90,.84), longitudinal=2)


def lounge_sofa(mesh):
    """原木底架、双座软垫和两只靠枕。"""
    for x in (-1.15,.54):
        for z in (-2.41,-1.74):
            box(mesh, (x-.048,.01,z-.048), (x+.048,.241,z+.048), "timber", .016, shade(.81))
    box(mesh, (-1.235,.202,-2.53), (.655,.384,-1.62), "timber", .030, shade(.82), longitudinal=0)
    box(mesh, (-1.25,.351,-2.54), (.674,.893,-2.275), "plaster", .073, (.78,.82,.66), longitudinal=0)
    for x in (-1.272,.577):
        box(mesh, (x,.365,-2.49), (x+.152,.691,-1.594), "plaster", .052, (.77,.81,.66), longitudinal=2)
    for x in (-1.104,-.256):
        box(mesh, (x,.359,-2.335), (x+.82,.531,-1.664), "plaster", .072, (.84,.88,.73), longitudinal=0)
    box(mesh, (-1.046,.583,-2.413), (-.587,.80,-2.208), "weave", .044, (.90,.79,.59))
    box(mesh, (.139,.551,-2.394), (.539,.759,-2.187), "weave", .049, (.59,.84,.86))


def lounge_coffee_table(mesh):
    """保留桌面上的两本书和一只陶瓷杯。"""
    table(mesh, (-.317,-.254), .493, .327, .432, "timber")
    box(mesh, (-.538,.433,-.329), (-.256,.460,-.142), "plaster", .005, (.73,.85,.72))
    box(mesh, (-.475,.458,-.293), (-.303,.482,-.115), "card", .006, shade(.86))
    cylinder(mesh, (-.044,.432,-.311), (-.044,.518,-.311), .071, "porcelain", shade(.96), sides=18)


def attic_desk(mesh):
    """适合低檐的书桌，桌上留两本手册。"""
    for x in (-2.465, -1.317):
        for z in (-.746,-.060):
            box(mesh, (x-.046,.009,z-.051), (x+.046,.652,z+.051), "timber", .016, shade(.83))
    box(mesh, (-2.55,.633,-.836), (-1.229,.703,.026), "timber", .024, shade(.97), longitudinal=0)
    box(mesh, (-2.51,.477,-.738), (-1.264,.644,-.586), "timber", .018, shade(.85), longitudinal=0)
    box(mesh, (-2.419,.699,-.696), (-2.115,.734,-.383), "plaster", .008, (.81,.88,.84))
    box(mesh, (-2.177,.730,-.602), (-1.893,.751,-.364), "plaster", .006, (.89,.80,.64))


def attic_table_lamp(mesh):
    """细金属杆、暖色灯罩和独立圆底座。"""
    cylinder(mesh, (-1.511,.704,-.628), (-1.511,.719,-.628), .057, "metal", (.90,.69,.46), "satin", 18)
    cylinder(mesh, (-1.511,.704,-.628), (-1.511,.908,-.628), .014, "metal", (.90,.69,.46), "satin")
    cylinder(mesh, (-1.511,.877,-.628), (-1.511,1.095,-.628), .086, "plaster", (1., .89,.68), "lamp", sides=18)


def attic_stool(mesh):
    """三腿圆凳。"""
    for x,z in ((-2.013,.562),(-1.618,.547),(-1.832,.854)):
        box(mesh, (x-.029,.008,z-.03), (x+.029,.368,z+.03), "timber", .009, shade(.79))
    cylinder(mesh, (-1.831,.362,.640), (-1.831,.423,.640), .27, "timber", shade(.97), sides=24)


def attic_chest(mesh):
    """加厚木盖配前置金属搭扣的储物箱。"""
    box(mesh, (1.29,.029,.36), (2.48,.49,1.08), "timber", .036, shade(.79), longitudinal=0)
    box(mesh, (1.25,.459,.33), (2.518,.534,1.124), "timber", .028, shade(.95), longitudinal=0)
    for x in (1.43,2.24):
        box(mesh, (x,.192,.328), (x+.083,.318,.373), "metal", .008, (.93,.78,.50), "satin")


def attic_rug(mesh):
    """阁楼的方形灰蓝织物地毯。"""
    box(mesh, (1.19,.012,-1.07), (2.30,.035,.04), "weave", .009, (.83,.87,.92))
