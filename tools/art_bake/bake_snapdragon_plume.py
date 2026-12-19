"""烘焙火龙草有限脉冲喷流的热量、烟、散射光和流速。"""
import argparse
import json
import math
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

FPS = 30
STEPS = 3
PITCH = 68
# RG 两通道编码的单帧流速上限，单位为源像素。
FLOW_LIMIT_PX = 20
# 棋盘采用格距单位。求解域四周留白，热气可以流出可见区域。
TOP = -1.56
BOTTOM = 1.00
TAIL = 1.0
LAYERS = (-0.82, 0.14, 1.06)
cv2.setNumThreads(1)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def diffuse(field, radius):
    return cv2.GaussianBlur(field, (0, 0), radius, borderType=cv2.BORDER_REPLICATE)


def transport(field, px, py):
    return cv2.remap(field, px, py, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)


class Jet:
    """单个深度截面的燃气、热量、烟和速度场。"""

    def __init__(self, count, layer):
        self.reach = count - 0.5
        self.duration = (count - 1) * .2
        self.layer = layer
        self.w = int(math.ceil((self.reach + 1.14) * PITCH / 4) * 4)
        self.h = int(math.ceil((BOTTOM - TOP + .70) * PITCH / 4) * 4)
        self.iy, self.ix = np.indices((self.h, self.w), dtype=np.float32)
        self.x = self.ix / PITCH - .40
        self.y = self.iy / PITCH + TOP - .38
        self.motion = np.zeros((self.h, self.w, 2), np.float32)
        # 依次输运燃料浓度、火舌温度、烟尘和卷入涡核的余热。
        self.gas = np.zeros((self.h, self.w, 4), np.float32)
        # 离散余弦变换求解压力方程，校正输运速度的散度。
        eigen = 2 * (np.cos(np.pi * self.ix / self.w) + np.cos(np.pi * self.iy / self.h) - 2)
        eigen[0, 0] = 1
        self.inv_lap = np.reciprocal(eigen)
        self.inv_lap[0, 0] = 0
        rng = np.random.default_rng(int((layer + 2) * 874) + 21 * count)
        noise = np.zeros((192, 192), np.float32)
        for samples, amount in ((10, .9), (21, .45), (43, .19)):
            lattice = rng.normal(size=(samples, samples)).astype(np.float32)
            tiled = np.tile(lattice, (3, 3))
            enlarged = cv2.resize(tiled, (576, 576), interpolation=cv2.INTER_CUBIC)
            noise += enlarged[192:384, 192:384] * amount
        self.curl_noise = np.dstack(((np.roll(noise, -1, 0) - np.roll(noise, 1, 0)),
                                     (np.roll(noise, 1, 1) - np.roll(noise, -1, 1)))) * 3.3
        self.eddies = []
        for j in range(14):
            born = j * .078
            self.eddies.append((born, rng.uniform(.07, .14), rng.uniform(.8, 1.28),
                                rng.uniform(-.045, .045), rng.uniform(.75, 1.25)))

    def step(self, t):
        x, y = self.x, self.y
        h = 1 / (STEPS * FPS)
        z = self.layer
        end = self.duration
        # 各射程的送气都从嘴部开始，短程较早断流。
        cutoff = .27 + end * .48
        supply = (1 - smooth(cutoff - .07, cutoff + .045, t)) * smooth(-.035, .04, t)
        front = max(0.015, 5.1 * (t - .096 * (1 - np.exp(-t / .096))))
        tip = self.reach - .22
        if front > tip - .26:
            front = tip - .26 + .26 * (1 - np.exp(-(front - tip + .26) / .26))
        rising = smooth(end + .06, end + .70, t)
        # 周围空气从两侧卷入，减速的浪头逐渐转向上方。
        span = np.maximum(x, 0)
        radial = .16 + .26 * np.minimum(span, 1.6) + .05 * np.maximum(span - 1.6, 0)
        axis = .022 * np.sin(6.8 * span - 11 * t + 1.7 * z) + .07 * np.sin(span * 3.2 - 9.2 * t + z) * np.minimum(span, 1) - .04 * span
        across = y - axis
        body = np.exp(-.5 * np.square(across / radial))
        wake = (1 - smooth(front + .02, front + .60, x)) * smooth(-.30, -.12, x)
        brake = 1 - smooth(tip - .46, self.reach + .04, x)
        carrier = (5.08 + .84 * np.exp(-3.0 * span)) * body * brake * wake
        carrier *= 1 - .76 * rising
        lateral = .53 * np.tanh(across / (.14 + .14 * span)) * body * wake * (1 - np.exp(-7 * span))
        lift = -(.12 + 1.05 * (1 - brake) + 1.45 * rising) * (.30 + .70 * body) * wake
        vertical = lateral + lift
        perturb = cv2.remap(self.curl_noise, self.ix * 1.36 - t * 213,
                            self.iy * 1.52 + t * 63, cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)
        turb = (.32 + 1.01 * smooth(.04, .85, span)) * (.45 + .55 * body) * wake
        carrier += turb * perturb[:, :, 0]
        vertical += turb * perturb[:, :, 1]
        # 浪头的两个涡核向内回卷，两侧剪切层不断脱落较小的旋涡。
        def vortex(cx, cy, radius, speed):
            dx, dy = x - cx, y - cy
            k = speed * np.exp(-.5 * (dx * dx + dy * dy) / (radius * radius)) / radius
            return -dy * k, dx * k

        tip_width = .055 + .12 * smooth(.02, .32, t) + .10 * smooth(.24, .80, t)
        for sign in (-1, 1):
            c_y = sign * tip_width - .10 * min(front, 1.6) - .48 * rising + .05 * z
            vx, vy = vortex(front - .08 + .035 * z, c_y, tip_width * (1.12 + sign * .12),
                            sign * (1.70 + .18 * z) * smooth(-.035, .15, t))
            carrier += vx
            vertical += vy
        for j, (born, radius, pace, offset, strength) in enumerate(self.eddies):
            elapsed = t - born
            if elapsed <= 0 or elapsed > .64 or born > cutoff + .21:
                continue
            sign = 1 if j % 2 else -1
            cx = min(front - .13, .04 + elapsed * 4.25 * pace)
            cy = sign * (.085 + .20 * max(cx, 0)) + offset - .43 * rising - .12 * elapsed
            radius += .12 * elapsed
            weight = smooth(0, .075, elapsed) * (1 - smooth(.38, .64, elapsed))
            vx, vy = vortex(cx, cy, radius, sign * 2.05 * strength * weight)
            carrier += vx
            vertical += vy
        # 速度随气流输运，涡量约束保留气体翻卷时的薄层。
        local = self.motion
        u = local[:, :, 0] + carrier
        v = local[:, :, 1] + vertical - .32 * self.gas[:, :, 1]
        mx = (self.ix - h * PITCH * u).astype(np.float32)
        my = (self.iy - h * PITCH * v).astype(np.float32)
        driven = np.dstack((carrier, vertical)).astype(np.float32)
        velocity = transport(local + driven, mx, my)
        u, v = velocity[:, :, 0].copy(), velocity[:, :, 1].copy()
        curl = .5 * (np.roll(v, -1, 1) - np.roll(v, 1, 1) - np.roll(u, -1, 0) + np.roll(u, 1, 0))
        mag = np.abs(curl)
        nx = .5 * (np.roll(mag, -1, 1) - np.roll(mag, 1, 1))
        ny = .5 * (np.roll(mag, -1, 0) - np.roll(mag, 1, 0))
        scale = .56 * curl / np.maximum(np.sqrt(nx * nx + ny * ny), .002)
        u += ny * scale
        v -= nx * scale
        divergence = u - np.roll(u, 1, 1) + v - np.roll(v, 1, 0)
        pressure = cv2.idct(cv2.dct(divergence) * self.inv_lap)
        u -= np.roll(pressure, -1, 1) - pressure
        v -= np.roll(pressure, -1, 0) - pressure
        self.motion = np.clip(np.dstack((u, v)) - driven, -2.6, 2.6) * .74
        mx = (self.ix - h * PITCH * (u * .45 + carrier * .55)).astype(np.float32)
        my = (self.iy - h * PITCH * (v * .60 + vertical * .40 - .56 * self.gas[:, :, 1])).astype(np.float32)
        self.displacement = np.dstack((self.ix - mx, self.iy - my)) * STEPS
        # 反向输运估计数值扩散，并把反补偿限制在相邻浓度的真实范围内。
        adv = transport(self.gas, mx, my)
        back = transport(adv, 2 * self.ix - mx, 2 * self.iy - my)
        corrected = adv + .43 * (self.gas - back)
        lo = transport(cv2.erode(self.gas, None), mx, my)
        hi = transport(cv2.dilate(self.gas, None), mx, my)
        self.gas = np.maximum(np.minimum(corrected, hi), lo)
        fuel, heat, soot, cinders = self.gas.transpose(2, 0, 1)
        fluid_time = smooth(end + .06, end + .75, t)
        fuel *= np.exp(-h * (.77 + 3.6 * fluid_time))
        heat *= np.exp(-h * (4.5 + 7.6 * fluid_time))
        soot *= np.exp(-h * (2.5 + 2.2 * fluid_time))
        # 火舌在燃料与空气混合处燃烧，沿深度积分时能同时读到近侧和远侧的热层。
        oxygen = np.exp(-np.square((fuel - .29 - .035 * z) / .17))
        reaction = 11.4 * fuel * oxygen * (1 - .80 * fluid_time)
        heat += h * reaction * 2.55
        soot += h * (.25 * reaction + .70 * heat) * (.52 + 1.23 * fluid_time)
        # 气流断开后，几条卷在涡核里的高温薄层比主焰多燃一会，再随余烟上升。
        trapping = smooth(end + .085, end + .27, t) * (1 - smooth(end + .35, end + .49, t))
        eddy = smooth(.25, .82, .5 + .5 * np.cos(x * 4.7 + y * 2.8 + z * .78 - t * 5.3))
        seam = smooth(.66, 1.05, heat) * oxygen * smooth(.10, .32, fuel)
        pockets = eddy * smooth(self.reach * .30, self.reach * .50, x) * (1 - smooth(-.04, .40, y))
        cinders *= np.exp(-h * (1.8 + 8.0 * smooth(end + .60, end + .94, t)))
        cinders[:] = np.maximum(cinders, np.minimum(1.0, heat) * trapping * seam * pockets)
        if t > end + .10:
            cinders[:] = transport(cinders, self.ix - .12 * h * PITCH, self.iy + .46 * h * PITCH)
        soot += h * cinders * .98
        nozzle_y = .015 * z + .020 * np.sin(t * 44 + z) + .012 * np.sin(t * 71 - z)
        nozzle_radius = .055 + .028 * (1 + np.sin(27 * t + 1.3 * z)) + .011 * np.sin(59 * t + z)
        jet = np.exp(-np.square((x - .027) / .088) - np.square((y - nozzle_y) / nozzle_radius))
        fuel[:] = np.maximum(fuel, jet * supply * (1.04 + .12 * np.sin(t * 35 + z)))
        heat[:] = np.maximum(heat, jet * supply * .97)

    def optical(self):
        fuel, heat, soot, cinders = self.gas.transpose(2, 0, 1)
        mixed = np.exp(-np.square((fuel - .34 - .03 * self.layer) / .16)) * smooth(.035, .19, fuel)
        burning = mixed * smooth(.05, .54, heat)
        density = smooth(.025, .29, fuel + heat * .58) * np.clip(.11 + .42 * heat + .52 * burning + .30 * fuel, 0, 1.35)
        brightness = np.clip(.08 + .50 * heat + .26 * burning + .37 * fuel, 0, 1)
        linger = .73 * smooth(.055, .59, cinders)
        brightness = (brightness * density + (.30 + .58 * np.sqrt(cinders)) * linger) / np.maximum(.0001, density + linger)
        density += linger
        return density, brightness, soot


def release_sparks(t, step, last, layer, heat, cover, sparks, random):
    # 只从当时仍在发亮的燃气上沿抛出火星，此后单独随上升气流冷却。
    if step in [round((last + dt) * FPS) for dt in (.10, .22, .32, .43, .55)]:
        min_cover, min_heat = (.28, .41) if t > last + .37 else (.52, .54)
        points = np.argwhere((cover > min_cover) & (heat > min_heat * cover) & (layer.y < .14)
                             & (layer.x > layer.reach * .40) & (layer.x < layer.reach - .16))
        if len(points):
            upper = np.quantile(points[:, 0], .36)
            points = points[points[:, 0] <= upper]
            iy, ix = points[random.integers(len(points))]
            speed = layer.displacement[iy, ix] * FPS / PITCH
            vx = np.clip(speed[0] * .42 + .55, .20, 1.0)
            vy = min(-.85, speed[1] * .35 - 1.25)
            sparks.append([float(ix), float(iy), vx, vy, t, random.uniform(.31, .48)])
    for spark in sparks:
        px, py, vx, vy, born, life = spark
        age = (t - born) / life
        if age >= 1:
            continue
        speed = np.hypot(vx, vy)
        x0, y0 = int(px) - 5, int(py) - 5
        patch = np.s_[y0:y0+11, x0:x0+11]
        if x0 < 0 or y0 < 0 or x0 + 11 > cover.shape[1] or y0 + 11 > cover.shape[0]:
            continue
        dx, dy = layer.ix[patch] - px, layer.iy[patch] - py
        along = (dx * vx + dy * vy) / speed
        across = (-dx * vy + dy * vx) / speed
        fleck = np.exp(-((along / (2.0 - .66 * age)) ** 2 + (across / (.94 - .24 * age)) ** 2))
        fleck *= .94 * (1 - smooth(.56, 1, age)) * smooth(-.05, .15, age)
        heat[patch] = heat[patch] * (1 - fleck) + (.99 - .43 * age) * fleck
        cover[patch] = cover[patch] * (1 - fleck) + fleck
        spark[0] += vx * PITCH / FPS
        spark[1] += vy * PITCH / FPS
        spark[2] = .87 * vx + .13 * .18
        spark[3] -= .42 / FPS


def bake(count):
    view_w = int(round((count - .5) * PITCH)) + 2
    view_h = int(round((BOTTOM - TOP) * PITCH)) + 1
    frames = round(((count - 1) * .2 + TAIL) * FPS) + 1
    layers = [Jet(count, z) for z in LAYERS]
    tiles, sparks = [], []
    random = np.random.default_rng(195 + count)
    for n in range(frames):
        for k in range(STEPS):
            for sheet in layers:
                sheet.step((n + k / STEPS) / FPS)
        cover = np.zeros(layers[0].x.shape, np.float32)
        energy = np.zeros_like(cover)
        smoke = np.zeros_like(cover)
        velocity = np.zeros((*cover.shape, 2), np.float32)
        weight = np.zeros_like(cover)
        for i, sheet in enumerate(layers):
            depth, heat, soot = sheet.optical()
            absorb = 1 - np.exp(-depth * (.86 if i == 0 else .70))
            emitting = np.clip(heat * (.83 if i == 0 else 1.0) + .048, 0, 1)
            energy = energy * (1 - absorb) + emitting * absorb
            cover = cover * (1 - absorb) + absorb
            smoke += soot * .65
            influence = depth + soot * .65 + .02
            velocity += sheet.displacement * influence[:, :, None]
            weight += influence
        release_sparks(n / FPS, n, (count - 1) * .2, layers[1], energy, cover, sparks, random)
        x, y = layers[0].x, layers[0].y
        rolled_edge = .042 + np.minimum(.34, .43 * np.abs(y + .12))
        fringe = smooth(-.025, .035, x) * (1 - smooth(count - .59 - rolled_edge, count - .46 - rolled_edge, x))
        cover *= fringe
        energy *= fringe
        smoke *= fringe
        shifted = np.roll(energy, int(PITCH * .32), 0)
        glow = diffuse(energy, PITCH * .115) * .67 + diffuse(shifted, PITCH * .23) * .79
        field = np.stack((cover, energy, np.clip(smoke, 0, .85), glow), axis=-1)
        i0, j0 = int(round(.38 * PITCH)), int(round(.40 * PITCH))
        cropped = field[i0:i0+view_h, j0:j0+view_w]
        raw = np.round(np.clip(cropped, 0, 1) * 255).astype('uint8')
        # 裁掉透明空间并记录原点。四分之一分辨率的流速供子帧沿同一团气体插值。
        mask = np.max(raw, axis=2) > 2
        ys, xs = np.where(mask)
        x0, y0, x1, y1 = (max(0, xs.min()-2), max(0, ys.min()-2),
                           min(view_w, xs.max()+3), min(view_h, ys.max()+3)) if xs.size else (0, 0, 1, 1)
        raw = raw[y0:y1, x0:x1].copy()
        optical = (velocity / weight[:, :, None])[i0+y0:i0+y1, j0+x0:j0+x1]
        h, w = raw.shape[:2]
        small = cv2.resize(optical, (math.ceil(w/4), math.ceil(h/4)), interpolation=cv2.INTER_AREA)
        motion = np.zeros((*small.shape[:2], 4), np.uint8)
        motion[:, :, :2] = np.round(np.clip(0.5 + small / (2 * FLOW_LIMIT_PX), 0, 1) * 255)
        motion[:, :, 3] = 255
        tiles.append((Image.fromarray(raw), Image.fromarray(motion), int(x0), int(y0)))
    return tiles


def pack(profiles, destination):
    # 焰体和速度矩形各留一像素采样间隔，按高度装箱，清单保留棋盘原点。
    width = 2048
    items, metadata = [], {}
    for count, frames in profiles.items():
        metadata[str(count)] = [[0] * 8 for _ in frames]
        for index, (field, motion, x0, y0) in enumerate(frames):
            rect = metadata[str(count)][index]
            rect[2:6] = [field.width, field.height, x0, y0]
            items += [(field, rect, 0), (motion, rect, 6)]
    items.sort(key=lambda item: -item[0].height)
    placed, shelves = [], []
    for img, rect, offset in items:
        w, h = img.width + 2, img.height + 2
        for shelf in shelves:
            if shelf[1] + w <= width and h <= shelf[2]:
                break
        else:
            top = shelves[-1][0] + shelves[-1][2] if shelves else 0
            shelf = [top, 0, h]
            shelves.append(shelf)
        rect[offset:offset+2] = [shelf[1]+1, shelf[0]+1]
        placed.append((img, tuple(rect[offset:offset+2])))
        shelf[1] += w
    extent = shelves[-1][0] + shelves[-1][2]
    atlas = Image.new('RGBA', (width, extent))
    for img, origin in placed:
        atlas.paste(img, origin)
    atlas.save(destination / 'breath_convection.png', compress_level=8)
    manifest = {'fps': FPS, 'pixels_per_cell': PITCH, 'flow_limit_px': FLOW_LIMIT_PX, 'top': TOP, 'bottom': BOTTOM, 'profiles': metadata}
    # 每帧占一行，便于核对后续修改。
    path = destination / 'breath_convection.json'
    with path.open('w', encoding='utf-8', newline='\n') as file:
        file.write(json.dumps(manifest, separators=(',', ':')).replace('],[', '],\n[') + '\n')
    print('Packed', len(placed)//2, 'frames into', atlas.size, flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    plant_art = Path(__file__).resolve().parents[2] / 'assets/adventure/plants/snapdragon'
    parser.add_argument('destination', nargs='?', type=Path, default=plant_art, help='图集和帧清单的输出目录')
    destination = parser.parse_args().destination
    pack({size: bake(size) for size in (2, 4, 6)}, destination)
