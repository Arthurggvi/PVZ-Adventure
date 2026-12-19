"""核对生产弹体的挂载、枚举及订阅，测试可独立观察真实 SceneTree。"""
from collections import Counter
from pathlib import Path
import re
import sys


# Bullets 同时承载画布和局内共享结算器。只允许已核对的这一处非弹体挂载。
# 键使用完整项目路径，同一表达式增加第二处调用也需要复核。
NON_FLIGHT = {
    "adventure/abandoned_school/phase_pea_runtime": ("_art", "_impacts"),
    "adventure/abandoned_school/phase_projectile_buffer": ("_art",),
    "adventure/abandoned_school/phase_star_runtime": ("_art",),
    "adventure/research/cabbage_landing": ("runtime",),
    "adventure/research/cactus_battle_effects": ("effects",),
    "adventure/research/cactus_volley": ("runtime",),
    "adventure/research/corn_battle": ("runtime",),
    "adventure/research/repeater_field_runtime": ("runtime",),
    "adventure/research/snapdragon_kill_wave": ("queue",),
    "adventure/research/spike_promotion_effects": ("runtime",),
    "adventure/research/starfruit_battle_runtime": ("runtime",),
    "adventure/research/starfruit_visual": ("visual",),
    "adventure/research/torchwood_infusion": ("runtime",),
    "adventure/research/torchwood_pass_visual": ("canvas",),
    "adventure/research/umbrella_promotion_visual": ("canvas",),
    "character/plant/lightning_reed_presentation": ("effects",),
    "character/plant/snapdragon_wave_art": ("visual",),
    "character/zombie/zombie_027_explorer": ("effect",),
    "character/zombie_boss/john/john_stellar_hit": ("burn",),
    "fx/electric_pea_arc_visual": ("canvas",),
    "fx/snow_pea_blizzard_visual": ("visual",),
    "fx/snow_pea_splash_visual": ("visual",),
    "fx/snow_pea_statue_burst": ("visual",),
}
# 历史设计允许战斗弹体按舞台层级挂到行、Items 或 Bombs；静态声明本身不足以识别。
SPECIAL_MOUNTS = {
    "adventure/research/magnet_iron_throw": ("shot.game.bombs", "projectile"),
    "adventure/research/torchwood_loki_payload": ("parent", "next"),
    "character/components/attack_behavior_component/component_attack_zombie_fighter": ("row", "bullet"),
    "character/zombie_boss/cailleach/cailleach_skill_effects": ("game.bombs", "barrage"),
    "character/zombie_boss/001_doctor/skills/z_b_001_doctor_skill_ice_fire_ball": ("game.items", "ball"),
}
# 这三个工厂为同一发换形；替换成普通 attach 会丢掉观察身份和安全发布时点。
TRANSFORMS = {
    "bullet/torchwood_projectile_transfer": {"replace"},
    "adventure/research/torchwood_loki_payload": {"morph", "morph_electric"},
}
RUNTIME = "battle/projectiles/projectile_runtime"
LAYER = re.compile(r'(?:\bbullets\b|[%$]Bullets\b|[/"\']Bullets["\'])')
ASSIGN = re.compile(r'^\s*(?:@onready\s+)?(?:var\s+)?(\w+)\s*(?::\s*\w+)?\s*:?=(?!=)\s*(.+)')
# get_node("%Bullets")、普通属性链、直接 add_child 和字符串形式都需扫描。
OWNER = r'(?:[%$]?\w+(?:\([^()\n]*\))?)(?:\.\w+(?:\([^()\n]*\))?)*'
MOUNT = re.compile(
    rf'(?<![\w.])(?:(?P<owner>{OWNER})\.)?(?:add_child|add_sibling)(?:\.call(?:_deferred)?)?\s*\(\s*'
    rf'(?P<child>[\w.]+)|(?<![\w.])(?P<dynamic>{OWNER})\.call(?:_deferred)?\s*'
    r'\(\s*&?["\'](?:add_child|add_sibling)["\']\s*,\s*(?P<arg>[\w.]+)'
)
NATIVE_TYPE = re.compile(r'\b(?:Bullet\d\w*|Bullet(?:Linear|Lob|Track)\w+|CannonTurretMissile|'
                         r'HunterSnowball|ElectricPeaProjectile)\b')
NATIVE_VALUE = re.compile(r'get_bullet_scenes\(|res://scenes/bullet/|\b(?:bullet_scene|MISSILE_SCENE)\b')
CALLABLE_MOUNT = re.compile(r'Callable\(\s*([^,\n]+)\s*,\s*&?["\'](?:add_child|add_sibling)["\']')
FIELD = re.compile(r'(\w+)="([^"]*)"')


# 跳过引号中的括号与井号，折叠函数、方法调用和赋值的续行。
LEXEME = re.compile(r"""("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\#.*|[()[\]{}])""")
BOUND_METHOD = re.compile(rf'(?P<owner>{OWNER})\.(?:add_child|add_sibling)\s*(?:\.bind\s*\(|$)')


def statements(text):
    parts = []
    depth = 0
    start = 0
    for number, raw in enumerate(text.splitlines(), 1):
        code = raw
        for token in LEXEME.finditer(raw):
            mark = token[0]
            if mark.startswith("#"):
                code = code[:token.start()]
                break
            if mark in ("(", "[", "{"):
                depth += 1
            elif mark in (")", "]", "}"):
                depth = max(0, depth - 1)
        if not parts:
            start = number
        code = code.rstrip()
        continued = code.endswith("\\")
        if continued:
            code = code[:-1]
        parts.append(code.lstrip() if parts else code)
        if not depth and not continued:
            yield start, " ".join(parts)
            parts.clear()
    if parts:
        yield start, " ".join(parts)


OBSERVE = r'get_children|get_child_count|get_child|find_children|child_entered_tree|child_exiting_tree|child_order_changed'
OBSERVED_CALL = re.compile(rf'(?P<owner>{OWNER})\.(?:{OBSERVE})\b')
QUOTED_OBSERVATION = re.compile(rf'''["'](?:{OBSERVE})["']''')
LAYER_LOOP = re.compile(r'''for\s+(\w+)(?:\s*:\s*\w+)?\s+in\s+\[[^\]]*["']Bullets["']''')
LAYER_COMPARISON = re.compile(r'(?<![\w.])(\w+)\s*[!=]=\s*[\w.]*\bbullets\b')
NODE_LOOKUP = re.compile(r'get_node(?:_or_null)?\(\s*(?:NodePath\(\s*)?(\w+)\s*\)')


def observes_layer(code, owners, keys):
    """节点数组、相邻节点和信号订阅均须经过工程门面。"""
    for hit in OBSERVED_CALL.finditer(code):
        parent = hit["owner"]
        if LAYER.search(parent) or parent in owners:
            return True
    if QUOTED_OBSERVATION.search(code):
        if LAYER.search(code) or any(hit[1] in keys for hit in NODE_LOOKUP.finditer(code)):
            return True
        # 捕获 connect/call/辅助方法的实际接收者参数；跳过字符串中的文字。
        words = set(re.findall(r'\b\w+\b', re.sub(r"""(["'])(?:\\.|(?!\1).)*\1""", "", code)))
        return bool(owners & words)
    return False


def script_errors(text, name):
    """按作用域追踪局部父层、已知弹体/工厂的别名；输出可直接复查的位置。"""
    if name == RUNTIME:
        return []
    errors = []
    allowances = Counter(NON_FLIGHT.get(name, ()))
    members, factories, bullets = set(), set(), set()
    owners, scenes, projectiles = set(), set(), set()
    layer_keys = set()
    transforms = TRANSFORMS.get(name, set())
    routed = Counter()
    method = ""
    for number, code in statements(text):
        if declaration := re.match(r'^(?:static )?func (\w+)\(', code):
            method = declaration[1]
            owners, scenes, projectiles = members.copy(), factories.copy(), bullets.copy()
            layer_keys = set()
        if method in transforms:
            if re.search(r'\bsource\.queue_free\(|\b(?:_commit|_publish)\.call_deferred\(', code):
                errors.append((number, code.strip()))
            routed[method] += len(re.findall(r'\bProjectileRuntime\.replace_deferred\(', code))
        if keys := LAYER_LOOP.search(code):
            layer_keys.add(keys[1])
        for same in LAYER_COMPARISON.finditer(code):
            owners.add(same[1])
        match = ASSIGN.match(code)
        if match:
            variable, value = match.groups()
            local = code.startswith(("\t", " "))
            if any(hit[1] in layer_keys for hit in NODE_LOOKUP.finditer(value)):
                owners.add(variable)
            if LAYER.search(value) or value.strip() in owners:
                # get_node_or_null/坐标换算等的结果可能另有类型；只继承父层本身。
                if re.search(r'(?:\bbullets\b|[%$]Bullets\b|["\'](?:[^"\']*/)?%?Bullets["\']\))\s*(?:as \w+)?\s*$', value) or value.strip() in owners:
                    owners.add(variable)
                    if not local:
                        members.add(variable)
            if NATIVE_VALUE.search(value):
                scenes.add(variable)
                if not local:
                    factories.add(variable)
            if (NATIVE_TYPE.search(code.partition("=")[0]) or
                    (".instantiate(" in value and
                     (NATIVE_VALUE.search(value) or value.split(".", 1)[0] in scenes))):
                projectiles.add(variable)
                if not local:
                    bullets.add(variable)
        # 全部函数参数在赋值外也可以传入 projectile；仅把强类型参数列入。
        for arg in re.finditer(r'\b(\w+)\s*:\s*([A-Z]\w*)', code):
            if NATIVE_TYPE.fullmatch(arg[2]):
                projectiles.add(arg[1])
        if observes_layer(code, owners, layer_keys):
            errors.append((number, code.strip()))
        for hit in MOUNT.finditer(code):
            owner = (hit["owner"] if hit["child"] else hit["dynamic"]) or ""
            child = hit["child"] or hit["arg"]
            if (LAYER.search(owner) or owner in owners or child in projectiles or
                    (owner, child) == SPECIAL_MOUNTS.get(name)):
                if allowances[child]:
                    allowances[child] -= 1
                else:
                    errors.append((number, code.strip()))
        for cb in (*CALLABLE_MOUNT.finditer(code), *BOUND_METHOD.finditer(code)):
            if LAYER.search(cb[1]) or cb[1].strip() in owners:
                errors.append((number, code.strip()))
    for name in sorted(transforms):
        if routed[name] != 1:
            errors.append((1, f"{name}: expected one ProjectileRuntime.replace_deferred"))
    return errors


def scene_errors(text, path):
    """拦截静态预放弹体、预放 Bullets 子节点及指向挂载方法的资源连接/动画。"""
    resources = set()
    errors = []
    for number, line in enumerate(text.splitlines(), 1):
        if line.startswith("[ext_resource"):
            fields = dict(FIELD.findall(line))
            if fields.get("path", "").startswith("res://scenes/bullet/"):
                resources.add(fields.get("id"))
        elif line.startswith("[node "):
            fields = dict(FIELD.findall(line))
            instance = re.search(r'instance=ExtResource\("([^"]+)"\)', line)
            if "Bullets" in fields.get("parent", "").split("/") or (
                    instance and instance[1] in resources and not path.startswith("scenes/bullet/")):
                errors.append((number, line))
        elif line.startswith("[connection "):
            fields = dict(FIELD.findall(line))
            source = fields.get("from", "").replace("%", "").split("/")
            if ("Bullets" in source and fields.get("signal") in
                    {"child_entered_tree", "child_exiting_tree", "child_order_changed"}):
                errors.append((number, line))
            elif fields.get("method") in {"add_child", "add_sibling"}:
                errors.append((number, line))
        elif re.search(r'(?:\bmethod\s*=\s*|["\']method["\']\s*:\s*)&?["\'](?:add_child|add_sibling)["\']', line):
            errors.append((number, line))
    return errors


def main():
    root = Path(__file__).resolve().parents[2]
    failures = 0
    checked = 0
    for folder, extension in (("scripts", "*.gd"), ("scenes", "*.tscn"), ("resources", "*.tres")):
        for file in sorted((root / folder).rglob(extension)):
            name = file.relative_to(root).as_posix()
            text = file.read_text(encoding="utf-8-sig")
            if folder == "scripts":
                errors = script_errors(text, file.relative_to(root / folder).with_suffix("").as_posix())
            else:
                errors = scene_errors(text, name)
            for number, code in errors:
                print(f"{name}:{number}: {code}")
            failures += len(errors)
            checked += 1
    print(f"projectile mounts and observers: {checked} files, {failures} violations")
    return int(bool(failures))


if __name__ == "__main__":
    sys.exit(main())
