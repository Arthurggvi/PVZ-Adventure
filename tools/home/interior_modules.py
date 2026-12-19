"""起居室、厨房餐区、卧室、卫生间与阁楼的独立室内模块。"""
import math
import random
from functools import partial

from starter_geometry import beam, box, extrude, quaternion_y, shade
from starter_gltf import Mesh, Scene
from starter_walls import Opening, build_wall

# 模块局部轴与主房间平行。开口的 +Z 指向已有地坪。
STAIR_X0, STAIR_X1 = -.445, .653
STAIR_END, STAIR_START = -1.65, 1.95


def _floor(scene, width, depth, tile=None, split=False):
    mesh, edge = Mesh(), Mesh()
    x, z = width * .5, depth * .5
    areas = [(-x, x, -z, z)]
    if split:
        areas = [(-x, STAIR_X0, -z, z), (STAIR_X1, x, -z, z),
                 (STAIR_X0, STAIR_X1, -z, STAIR_END), (STAIR_X0, STAIR_X1, STAIR_START, z)]
    rng = random.Random(209)
    for x0, x1, z0, z1 in areas:
        box(edge, (x0,-.169,z0), (x1,-.004,z1), "timber", .005, shade(.67, .024), longitudinal=2)
        if tile is None:
            quad = [(x0,0.,z0),(x1,0.,z0),(x1,0.,z1),(x0,0.,z1)]
            uv = [(.5 + a / width,.5 + b / depth) for a,_,b in quad]
            mesh.face(quad, (0,1,0), "oak_room", uv, shade(.96), "oak")
        else:
            cols = max(1, round((x1-x0)/.44))
            rows = max(1, round((z1-z0)/.44))
            for i in range(cols):
                low, high = x0 + (x1-x0)*i/cols, x0 + (x1-x0)*(i+1)/cols
                for j in range(rows):
                    near, far = z0 + (z1-z0)*j/rows, z0 + (z1-z0)*(j+1)/rows
                    variation = rng.uniform(.91, 1.01)
                    turns = rng.randrange(4)
                    corners = ((0,0),(1,0),(1,1),(0,1))
                    uv = corners[turns:] + corners[:turns]
                    mesh.face(((low,0.,near),(high,0.,near),(high,0.,far),(low,0.,far)),
                              (0,1,0), "wall_tile", uv, tuple(value * variation for value in tile))
    scene.node("FloorSection", mesh=edge)
    scene.node("FloorOak", mesh=mesh)


def build_level_room(identifier, config):
    width, depth, entry, facing, walls, tile = config
    scene = Scene(identifier, room_floor=True)
    scene.node("EntryAnchor", position=entry, rotation=quaternion_y(facing))
    _floor(scene, width, depth, tile)
    x, z = width * .5, depth * .5
    wall = partial(build_wall, scene)
    enclosed = {name for name, _ in walls}
    near = -z + (.32 if "WallBack" in enclosed else 0.)
    far = z - (.32 if "WallFront" in enclosed else 0.)
    sides = {
        "WallFront": (-x,x,(0.,0.,z-.16),0.),
        "WallBack": (-x,x,(0.,0.,-z+.16),math.pi),
        "WallLeft": (near,far,(-x+.16,0.,0.),-math.pi/2),
        "WallRight": (-far,-near,(x-.16,0.,0.),math.pi/2),
    }
    if identifier == "Bathroom":
        # 与卧室共用同一条墙轴。独立装配时仍有自己的完整隔墙。
        sides["WallLeft"] = (near,far,(-x-.16,0.,0.),-math.pi/2)
    for name, openings in walls:
        wall(name, *sides[name], gaps=openings, paint=(.96,.98,.93), tiled=identifier == "Bathroom")
    if identifier == "Lounge":
        wall("ViewWallEntry", *sides["WallRight"], gaps=(Opening("interior", -entry[2], 1.12, 0., 2.26),))
    elif identifier == "KitchenDining":
        wall("ViewWallEntry", *sides["WallLeft"], gaps=(Opening("interior", entry[2], 1.12, 0., 2.26),))
    else:
        # 原侧墙延伸到房间边沿，新入口墙只填到它们的内侧。
        low = -x if identifier == "Bathroom" else -x + .32
        wall("ViewWallEntry", low,x-.32,(0.,0.,z-.16),0.,
             gaps=(Opening("interior", entry[0], 1.12, 0., 2.26),))
        if identifier == "Bathroom":
            # 单独展示时包住浴室内侧隔墙的原墙脚，保留门洞位置。
            sill = Mesh()
            box(sill, (-x-.323,-.170,near), (-x+.015,-.004,far),
                "timber", .008, shade(.67,.022), longitudinal=2)
            scene.node("ViewSill", mesh=sill)
    return scene


def ground_modules():
    living = [
        ("WallFront", (Opening("window",.12,1.30,1.04,2.24),)),
        ("WallBack", ()),
        ("WallLeft", (Opening("window",.41,1.45,1.00,2.23),)),
    ]
    kitchen = [
        ("WallFront", (Opening("window",-.47,1.38,1.10,2.30),)),
        ("WallBack", ()),
        ("WallRight", (Opening("window",1.67,1.21,1.06,2.22),)),
    ]
    sleeping = [
        ("WallBack", (Opening("window",-.69,1.53,1.19,2.39),)),
        ("WallLeft", ()),
        ("WallRight", ()),
    ]
    bath = [
        ("WallBack", (Opening("window",0.,.89,1.47,2.35),)),
        ("WallLeft", ()),
        ("WallRight", ()),
    ]
    yield "room_lounge", build_level_room("Lounge", (3.,6.,(1.5,0.,.91),math.pi/2,living,None))
    yield "room_kitchen", build_level_room("KitchenDining", (4.,6.,(-2.,0.,-.57),-math.pi/2,kitchen,(1.,.97,.88)))
    yield "room_bedroom", build_level_room("Bedroom", (4.,4.,(-.86,0.,2.),0.,sleeping,None))
    yield "room_bathroom", build_level_room("Bathroom", (2.,4.,(-.07,0.,2.),0.,bath,(.80,.92,.99)))


def build_attic():
    scene = Scene("Attic", room_floor=True)
    scene.node("EntryAnchor", position=(.10,0.,-2.16))
    _floor(scene, 5.6, 5.8, split=True)
    knee_height, ridge_height = 1.96, 2.77
    half_run = 2.74
    for name, z, angle in (("WallFront",half_run,0.),("WallBack",-half_run,math.pi)):
        side = build_wall(scene, name, -2.8,2.8,(0.,0.,z),angle,height=knee_height,paint=(.98,.97,.93))
        rafter = Mesh()
        # 椽下留出楼梯出口的立身净高，坡面仅做局部室内板衬。
        for x in (-2.49, -1.30, 0., 1.30, 2.49):
            beam(rafter,(x,knee_height+.029,.018),(x,ridge_height,-half_run),
                 .09,.122,"timber",shade(.76),axis=(1,0,0))
        rafter.face(((-2.66,knee_height+.018,-.032),(2.66,knee_height+.018,-.032),
                     (2.66,knee_height+.266,-.83),(-2.66,knee_height+.266,-.83)),
                    (0,-1,-.29),"timber",((0,0),(1,0),(1,1),(0,1)),shade(.86))
        scene.node(name + "InteriorRafters",side,rafter)
    for name, x, angle in (("WallLeft",-2.64,-math.pi/2),("WallRight",2.64,math.pi/2)):
        inner_run = half_run - .16
        side = build_wall(scene, name,-inner_run,inner_run,(x,0.,0.),angle,
                          (Opening("window",-.05,1.18,.94,1.80),),height=knee_height,paint=(.94,.98,.94))
        head = Mesh()
        extrude(head, ((-inner_run,knee_height),(inner_run,knee_height),(0,ridge_height)),
                -.158,.158, "plaster",shade(.90))
        for sign in (-1, 1):
            beam(head,(sign*half_run,knee_height+.019,-.17),(0,ridge_height+.025,-.17),
                 .102,.109,"timber",shade(.77))
        scene.node(name + "GableTie",side,head)
    divider = Mesh()
    left, right = STAIR_X0 - .12, STAIR_X1 + .12
    for x in (left, right):
        for z in (STAIR_START + .04, 1.13, .10, -.86, STAIR_END + .043):
            box(divider,(x-.038,0.,z-.045),(x+.038,.865,z+.045),"timber",.009,shade(.78))
        beam(divider,(x,.841,STAIR_END+.01),(x,.841,STAIR_START + .071),.072,.084,"timber",shade(.91),axis=(1,0,0))
        beam(divider,(x,.392,STAIR_END+.044),(x,.392,STAIR_START + .04),.040,.050,"timber",shade(.84),axis=(1,0,0))
    beam(divider,(left-.031,.846,STAIR_START+.04),(right+.031,.846,STAIR_START+.04),
         .073,.088,"timber",shade(.91))
    scene.node("LandingRail",mesh=divider)
    scene.node("Stairwell", mesh=_stairwell())
    return scene


def _stairwell():
    """阁楼独立取景的下行踏步和封底，视线不会穿进一楼。"""
    mesh = Mesh()
    base, top = -.46, -.170
    # 木底框包围楼板下方，保持房间轮廓完整。
    box(mesh, (-2.79,base,-2.89),(2.79,base+.043,2.89),
        "timber",.017,shade(.53,.015),longitudinal=0)
    for x in (-2.78, 2.78):
        box(mesh,(x-.018,base+.025,-2.886),(x+.018,top,2.886),
            "timber",.009,shade(.56,.020),longitudinal=2)
    for z in (-2.88, 2.88):
        box(mesh,(-2.77,base+.025,z-.017),(2.77,top,z+.017),
            "timber",.009,shade(.58,.020),longitudinal=0)
    for x in (STAIR_X0-.015, STAIR_X1+.015):
        box(mesh,(x-.018,base+.045,STAIR_END),(x+.018,-.012,STAIR_START),
            "timber",.004,shade(.49,.028),longitudinal=2)
    for index in range(3):
        high = -.178 * index
        z = STAIR_END + .20 * index
        box(mesh,(STAIR_X0+.016,high-.055,z),(STAIR_X1-.016,high-.004,z+.201),
            "timber",.008,shade(.82 - index*.092),longitudinal=0)
        box(mesh,(STAIR_X0+.029,max(base+.044,high-.178),z+.164),
            (STAIR_X1-.029,high-.043,z+.199),"timber",.005,shade(.56 - index*.063),longitudinal=0)
    box(mesh,(STAIR_X0+.010,base+.043,STAIR_END+.59),(STAIR_X1-.010,base+.072,STAIR_START-.004),
        "timber",.005,shade(.43,.028),longitudinal=2)
    return mesh


def build_stairs():
    scene = Scene("InteriorStairs")
    mesh = Mesh()
    tread = (STAIR_START - STAIR_END) / 18.
    riser = 3.2 / 18.
    for index in range(18):
        top, front = (index + 1) * riser, STAIR_START - index * tread
        tail = front - tread
        box(mesh,(STAIR_X0+.025,top-.054,tail),(STAIR_X1-.026,top,front+.016),
            "timber",.012,shade(.91 + (index % 4) * .023),longitudinal=0)
        box(mesh,(STAIR_X0+.037,top-riser,front-.037),(STAIR_X1-.038,top-.05,front+.002),
            "timber",.005,shade(.74),longitudinal=0)
    for x in (STAIR_X0-.025, STAIR_X1+.025):
        beam(mesh,(x,.026,STAIR_START-.066),(x,3.074,STAIR_END+.039),.139,.080,"timber",shade(.74),axis=(1,0,0))
        for index in (0,4,8,12,16,17):
            y, z = (index+1)*riser, STAIR_START - (index+.41)*tread
            box(mesh,(x-.033,y-.063,z-.036),(x+.033,y+.824,z+.036),"timber",.009,shade(.77))
        beam(mesh,(x,.998,STAIR_START-.41*tread),(x,4.015,STAIR_END+.59*tread),
             .086,.094,"timber",shade(.93),axis=(1,0,0))
    scene.node("StepsAndBalustrade",mesh=mesh)
    deck = Mesh()
    left, right = STAIR_X0-.10, STAIR_X1+.10
    back = -2.53
    box(deck,(left,3.031,back),(right,3.199,STAIR_END+.015),
        "timber",.017,shade(.81,.014),longitudinal=2)
    for x in (left+.04, right-.04):
        box(deck,(x-.025,3.20,back+.055),(x+.025,4.019,back+.109),
            "timber",.008,shade(.81))
        beam(deck,(x,3.98,back+.076),(x,4.014,STAIR_END+.045),.071,.078,
             "timber",shade(.89),axis=(1,0,0))
    beam(deck,(left+.034,3.978,back+.081),(right-.034,3.978,back+.081),
         .081,.083,"timber",shade(.89))
    for x in (-.34, -.12, .10, .32, .54):
        box(deck,(x-.019,3.205,back+.058),(x+.019,3.985,back+.103),
            "timber",.005,shade(.79))
    scene.node("ViewLanding",mesh=deck)
    return scene
