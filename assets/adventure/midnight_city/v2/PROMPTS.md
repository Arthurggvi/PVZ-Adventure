# 不日城0.2生产提示词

## 主城市方向

Use a coherent low-saturation blue-gray rainy midnight boulevard, sophisticated glass and concrete, warm interiors, only a few restrained lavender or rose highlights. Slight elevated sideways camera; road runs horizontally left-to-right, never toward a central vanishing point. Huge towers continue above the frame and distant towers fade into shared fog. No isolated buildings or glowing outline on every facade. One front-facing rectangular LED portrait screen belongs to the real facade.

## 母图定向修订

Preserve the existing coherent blue-gray city, building geometry, window layout and front-facing portrait screen. Extend the wet asphalt downward to a 2:1 landscape. The curb belongs around38% of image height; the lower62% is empty broad wet road. Keep the horizontal road and slight top-down view. No vehicles, board, people, HUD or foreground decoration. The wide road is the substantive change.

## 远城层

Create only the distant city and sky matte behind the street-facing block, same2:1 canvas and camera. Remove the close lobby, screen, lamps, facades, sidewalk and road. Reconstruct many varied slender towers in blue-gray atmospheric depth, a few tiny muted windows and a restrained beacon. Towers may extend above the frame; bottom dissolves into dark distance haze. Lower contrast and saturation than the foreground; no aerial view, vanishing-point avenue, foreground objects or text.

## 独立沥青材质

Create a seamless wet midnight asphalt surface plate,2:1, covering the entire canvas. Subtle steel-blue/charcoal, fine worn mineral grain, shallow broken damp texture, low saturation, recoverable dark detail. Remove buildings, sky, sidewalks, painted lines and baked light reflections; these are separate game layers. Uniform diffuse blue-gray ambience, no dominant highlight, neon, arrows, text, border or vignette.

## 种植面材质

Wide2:1 top-down continuous fine damp dark loam and low moss microtexture, charcoal umber and muted gray sage. Fine believable scale, subtle compression and damp highlights, uniform blue-gray night ambient. Low contrast behind small colorful plants. No grid, frame, larger objects, plants above moss, neon, lettering or vignette; seamless edges.

以下为抠层及车辆实际工作记录原文：



---

# 不日城临街建筑与人行道层 V2

生成方式：内置 image_gen 对母图进行一次透明抠图编辑，未使用 CLI，未切换模型，未改正式工程。PNG 为工具输出原样副本。

母图：exec-6e4b8d30-e4a1-4fde-a932-7c0c125c1396.png，1774 × 887。

## 完整编辑提示词

Edit target: the supplied 1774 x 887 rainy city panorama. TASK IS PRECISE BACKGROUND EXTRACTION ONLY, not redesign. Produce a true transparent RGBA foreground layer on the EXACT SAME 1774 x 887 full canvas. Preserve the original camera, coordinates, scale, all surviving pixel details, geometry, lighting and colors. Do not move, enlarge, reframe, rescale, simplify, reconstruct or spread apart any object. Keep the original crop at top, left and right edges. KEEP as one continuous connected streetscape layer: every NEAR street-front building that directly meets the sidewalk/curb, including the tall front facades already cut off at the top edge, original hotel entrance and canopy, all near building windows, the giant framed LED billboard with its original portrait image, its slim original border, street lamps, palms/planters, the entire sidewalk and curb. Spatial anchors MUST remain exactly unchanged: the main hotel entrance at approximately x375–552 and y240–314, the large LED screen inner rectangle at x1150–1462 and y133–248, and the continuous near curb at approximately y340. REMOVE ONLY and replace with genuine zero-alpha transparency: (1) every part of the asphalt roadway, lane markings, road reflections and foreground below the existing curb edge, leaving the lower roughly 60 percent of the canvas empty transparent; (2) all distant skyline buildings, distant towers and sky visible behind or in gaps BETWEEN the retained street-front structures. All original front-building edges and details must be retained precisely. Do not invent missing outlines or extend tall buildings upward: buildings cut by the original top edge remain cut. The distant blue-grey skyline visible in the upper central opening is removed to alpha so another parallax layer can show through. No new buildings, no new objects, no added ambient fog sheet, no shadows on transparent empty areas, no visible grey/white matte, no background color, no checkerboard, no text, no labels, no borders. This is a registered, pixel-position-preserving extraction from the original image for exact game compositing. Keep all removed regions completely transparent, with clean natural edge antialiasing only.

## 独立审稿

已对母图与输出分别调用 view_image。输出保留1774×887全画布，连续临街建筑、人行道、LED和路灯未重新排列；中心远景开口已去为alpha，沥青道路已移除，原被画布裁掉的高楼仍切顶。

对酒店入口、LED、左右立面做±8像素局部相关搜索，最佳位移为0或+1像素，垂直位移均0。没有发现明显平移、缩放或摄像机改变。注意这不是像素无损抠图：几个保留区域的RGB平均绝对差约8–16/255，提亮与细节重绘存在，正式合成时还需检查曝光一致性。

Alpha 0–255；主要内容alpha>15边界y=0..347；y>=360的道路空区仅145像素残留alpha=1，其余全0；中央远景开口抽查alpha全0。LED内屏alpha253–254。详见street_front_v2_review.json。



---

# 不日城车辆 V2：完整提示词与审稿记录

生成方式：内置 image_gen。一次生成、一次有针对性的修订；未使用 CLI，未切换模型。最终 PNG 为修订输出的原样副本。

## 首轮生成提示词

Use case: stylized-concept. Asset type: production-ready 2.5D game VEHICLE SPRITE ATLAS, a single ultrawide 3:1 transparent PNG, target 3072 x 1024. EXACTLY THREE separate complete objects, one per equal square column. Each object must be centered in its own column with at least 10% transparent margin on ALL four sides. Vehicle bodies and every rotor blade must remain entirely inside their own column; preserve wide empty alpha gaps between objects. This is a restrained, sophisticated rainy midnight city art direction: cold desaturated blue-grey ambient illumination, neutral charcoal shadows, subtle soft reflections from wet surroundings, a FEW small warm-white practical lamps. Solid believable metal volume, painted steel, weathered brushed chrome, dark rubber, rain-damp glazing. Absolutely NO saturated cyan/magenta neon edging, NO colored LED strips, NO iridescent/chameleon paint, NO bright outlines, NO decorative colored bloom. Rich subtle material detail without flashy effects. All three share a coherent SLIGHTLY ELEVATED SIDE VIEW, looking down about 15 degrees, predominantly side-facing LEFT with visible roof planes, slight three-quarter depth but no exaggerated isometric angle. Front noses point LEFT, tails/rear point RIGHT. LEFT COLUMN: a dark slate-blue heavy American tractor truck cab ONLY, a short powerful tractor unit with modest long hood, broad front grille, clearly modeled windshield and roof, near-side door and mirrors, realistic wheels, a compact rear coupling section but NO trailer and NO cargo bed. Cool grey steel and muted blue paint, gently brushed chrome, subtle raindrops, headlights are small warm-white lamps with only a very tight local halo. MIDDLE COLUMN: a long-wheelbase classic ivory-white luxury convertible facing LEFT, elegant restrained 1980s proportions, long flat hood, completely open empty dark navy/charcoal cockpit, fine chrome bumpers and believable tires, no driver or passengers; broad clear hood/rear deck for a game boss to stand on later. Paint stays off-white under cold rainy-night illumination, with subtle blue-grey reflected light, no pink/turquoise streaks. RIGHT COLUMN: a realistic compact television-news helicopter facing LEFT, charcoal navy lower hull with soft ivory-grey upper fuselage, believable cockpit glazing and panel seams, landing skids, full main rotor and tail rotor visible, rotor blades contained with generous margins. Small warm-white belly spotlight LAMP with no projected cone, subdued red navigation beacon, no text or station branding. Premium fine pre-rendered / hand-painted game environment quality, convincing depth and consistent camera, clear silhouette readable at gameplay scale. True RGBA transparent background around each object and through open structural gaps; keep transparency clean. Do not add sky, street, floor plane, rain streaks across the empty background, cast ground shadow, checkerboard pattern, color swatches, labels, captions, grid lines, box borders, logos, watermarks, people, or UI. Lighting must be low saturation and unified, never a black-and-white flat icon; retain crisp mechanical form and controlled highlights. All objects entirely uncut and separate.

## 修订提示词

Edit the provided transparent 3-column vehicle sprite atlas. Keep all three vehicle identities, left-facing directions, coherent slightly elevated side-view camera, muted blue-grey rainy-midnight lighting, ivory convertible, dark blue-grey truck, grey/navy news helicopter. Maintain the 3:1 image proportions, exactly three objects and genuine RGBA transparency. Correct these SPECIFIC faults: (1) Make every entire vehicle and rotor fit comfortably within its own equal square third of the image, with AT LEAST 10% transparent horizontal margins inside every cell. Reduce each vehicle's scale slightly and center it in its cell; no crossing the 1/3 and 2/3 vertical boundaries. (2) Remove the excessive chalky white speckles, gritty corrosion, and dirty scratch texture. These are well-maintained rain-damp vehicles with convincing smooth painted metal and subtle brushed chrome, soft broad reflections and precise panel seams; preserve material texture but use restraint. (3) Remove all white/cyan edge contamination, floating bright shapes above the convertible, and ragged matte fringes. Silhouettes must have clean natural antialiasing and proper opacity. Keep only small, tight, warm-white lamp highlights, no projected light beam. (4) Improve mechanical clarity while retaining unified subtle cool light: dark windows, ivory body softly shaded blue-grey, sturdy rubber tires, coherent rotor perspective. Do not add people, sky, backdrop, checkerboard, floor, cast ground shadows, text, logos, labels, grid lines, borders or new objects. Do not add vivid neon, colored light strips, saturated pink/turquoise reflections or shiny multicolored coating. Aim for a sophisticated finely pre-rendered 2.5D game sprite atlas that will blend into a low-saturation rainy Miami night street. Everything is complete and separated by generous real alpha space.

## 审稿结论

首轮因表面白色颗粒/腐蚀过重、敞篷车上缘碎亮边与列内留白不足而未采用。修订图机械形体更明确、漆面更平整，冷灰湿金属光色符合参考。三件完整主体分别占据独立一列。

透明区存在少量 alpha 1–4/255 的 RGB 残值；RGBA 不存在实色底，但忽略 alpha 的查看器会把这些 RGB 噪声显示得很明显。正式合成需保留透明通道并用紧贴素材的 AtlasTexture 区域。详细包围盒、哈希、裁切建议见 vehicles_v2_review.json。仍须根据正式场景截图检查综合色温、对比和接地阴影。



---

## 当前采用版本：车辆V3（透视退回后的定向修正）

下文V3取代前述V2车辆；V2提示保留为被退回版本的真实过程。正式纹理名仍为 `vehicles.webp`。

# 不日城车辆 V3 · 透视定向修正

使用内置 image_gen 对 vehicles_v2.png 一次定向编辑；未使用 CLI，未切换模型。PNG为生成原件；WebP仅无损编码转换，未裁切、缩放、调色或修补alpha。正式文件校验与裁切范围见同目录 SOURCES.md；本节保留实际提示词与审核边界。

## 完整提示词

Edit target: the supplied vehicle sprite atlas. Make a precise CAMERA PERSPECTIVE correction to the first TWO vehicles only, while preserving the third helicopter. Output the SAME 2172 x 724 full transparent RGBA canvas, three separate objects in the same positions and approximately the same bounding footprints. No non-uniform stretching. The current truck and white convertible show too much side and not enough top for their game scene. Re-render their geometry with a slightly higher camera, looking DOWN approximately 25–28 degrees above the horizontal: substantially more visible truck roof and hood top, clearly wider/deeper visible convertible hood and rear deck, more visible empty interior floor and both rows of seats, and appropriately foreshortened side panels. Both vehicles still face horizontally LEFT; keep original general yaw and scale, no nose pointing toward bottom-left, no dramatic isometric view, no top-down blueprint. Keep convincing proportions and mechanical solidity. LEFT TRUCK: retain same restrained slate blue-grey tractor cab, chrome details, mirrors, wheels and short rear coupling, no trailer. Keep complete cab comfortably within x112..678 and y154..606 where possible; preserve its lower/front-wheel anchor. MIDDLE CONVERTIBLE: retain the exact classic long-wheelbase ivory-white design and empty dark charcoal cockpit, facing left. Keep car near x758..1408 and y292..558, centered around x1083 y425; if a slight envelope expansion is needed for correct perspective, keep it inside its middle third rather than squashing geometry. Make the broad top planes clearly more visible than in input. RIGHT HELICOPTER: preserve its existing pose, design, camera, size and location at x1494..2096 and y208..574 as closely as possible; do not reorient it. Preserve low-saturation blue-grey environmental illumination with very few small warm-white practical lamps. No vivid neon outline, no saturated cyan or magenta reflection, no iridescent paint, no excessive dirt or white speckled corrosion. Preserve fine smooth painted metal, subdued brushed chrome and dark rubber. Background must be genuinely and completely transparent, with only clean anti-aliasing at object edges: REMOVE the low-alpha cloudy/grey residue from the input; no fog sheet, no floor, no platform, no projected light cones, no ground shadow, no checkerboard, no text, no labels, no frame and no new objects. Every wheel and rotor tip remains entirely visible and isolated. This is a perspective fix for matching a 2.5D game platform, not a restyle.

## 审稿记录

已对输入和输出分别执行 view_image。车头顶面、发动机盖、敞篷车发动机盖、座舱内部与后甲板均明确增加可见面积；图像形体重新绘制，未进行非等比缩放。仍维持冷灰/象牙白和小范围暖白灯。具体摄影机角度无法从单张生成图独立精确测量，25–28度仅是提示目标，不应对外宣称已精确标定。

输出保持2172×724 RGBA，但三物体的实际包围盒有变化，因此旧三区裁切不再安全。尤其敞篷车旧范围会裁到轮胎，直升机虽姿态保持却有少量位置/尺度变动，旧左边界可能裁掉旋翼。请使用review给出的新区间，并保持实际素材比例放置。V2中显著的透明区残余RGB云状内容未在V3目视审稿中出现。

生成阶段未修改native或环境代码；审核采用后，按受控传输流程安装为正式 vehicles.webp，原文件另行备份。


### V3正式纹理与裁切

- vehicles.webp：2172×724 RGBA，无损WebP，567772字节；SHA256 `86f5df48364ae12769f5793a311d73c91a6c11959aa4eb11ecbb60da01fa955a`。
- 生成PNG：945367字节；SHA256 `25a30a9b2083103bf15008fbb09a737a1e7d0cda6388cd239c08e4ed9815cba6`。WebP解码RGBA与PNG逐像素相同。
- 安全区域：车头Rect2(100,132,590,500)，敞篷车Rect2(726,272,696,328)，直升机Rect2(1456,204,632,376)。新形体超出旧框，旧裁切已退回。
