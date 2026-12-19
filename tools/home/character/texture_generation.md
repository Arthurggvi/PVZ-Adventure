# 园丁 2.1 头身版的贴图绘制

使用内置 ImageGen 图像编辑。第一张输入是本角色固定 UV 分格的注册图。第二张输入是用户给出的游戏比例与卡通绘制参考。第三张输入是用户给出的园丁立绘，用于保留园丁身份与衣着。

## 脸部图集

~~~text
Edit the first supplied image, a wide 3:1 technical character-face texture atlas with three equal face tiles: normal open eyes, closed blink, crying. Preserve its exact layout, the positions and bounding sizes of the two eyes in every tile, the tiny lower mouth and nose marks, and the uniform flat muted pale blush backdrop RGB 241, 211, 206. The graphic features sit low on the canvas as in the supplied atlas. Use image 2 only as a rendering-style reference for low-set big-iris Japanese game chibi eyes and image 3 only as the identity guide for this original chestnut-haired amber-eyed gardener. Repaint the marks with elegant professional anime game texture art: very large warm amber irises with dark cocoa plum upper shade, a controlled single luminous amber lower area, a small creamy catchlight in the same direction in both eyes, a clearly weighted dark upper eyelid cutting through the top of the iris and a nearly absent lower line, minimal muted blush and a microscopic quiet mouth. In the third cell retain restrained cool blue cartoon tear streaks, distressed brows and small crying mouth. Preserve the closed normal blink shape in the middle cell. Flat paint only, no visible head shape, no hair, ears, accessories, outline of a head, border, separators, grid markings, text, watermarks, shadows or material noise. This is a UV-ready 2D paint texture to wrap onto a 3D face. Keep all three equal cells and wide layout; do not add decor or shift any feature.
~~~

## 发束图集

~~~text
Edit the first image, a technical UV color atlas with exactly four equal columns and three equal rows at a 4:3 aspect ratio. Retain the exact full-bleed 4 by 3 grid so it can be sampled by the hair meshes. Each tile is a simple continuous color surface, with hair flow from top/root to bottom/tip. Make the entire new atlas a professional hand-painted anime game character hair texture for the original gardener in reference image 3. Take only the clear directional cel high-light style from reference image 2, no characters or game UI. Rich but muted chestnut milk-chocolate brown and cool plum brown shadow at the roots; clean restrained midtones and a few slim diagonally flowing tapered satin color shapes aligned top-to-bottom with each strand. Shape each small highlight differently, natural variation centered in the upper-middle of each tile, with some tiles having almost no highlight. The first tile in the top left is unaccented uniform scalp base with very subtle tonal falloff. Other cells: no obvious hair strand silhouettes, no hair head, no actual hair objects, no separate wisps, no outlines, no tiling borders, no margins, no white strokes, no glyphs, no text, no labels. Maintain opaque pixels edge-to-edge. Do not draw photoreal fibers or wet reflections. This image is color data for curved ribbon-shaped 3D hair meshes, not an illustration.
~~~

脸部母版按三列一行重采样为 1536×512，发束母版按四列三行重采样为 1024×768。仅重采样与分格打包。两张 PNG 由默认园丁场景和 Blender 源文件共用。
