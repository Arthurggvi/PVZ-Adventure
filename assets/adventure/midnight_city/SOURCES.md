# 不日城环境素材 · 0.1.0

日期：2026-12-12。四张原画由内置 image_gen 生成；正式运行使用等分辨率 WebP。

- skyline.webp：2172×724，389042字节，SHA256 263966e332ec3399bea6e9808f49611846e1b67eb0c3df785ca98976ae056015。
- facades.webp：2172×724，透明RGBA，530934字节，SHA256 a0feaf4278cfe52c3ff0ede940d1d40cde1858c3e5e138a575386c6d05e483d2。三份724×724图集区。
- vehicles.webp：2172×724，透明RGBA，393150字节，SHA256 b007696113309de526e6462110b5ca207031931947543f6cafcd57810dfdaa4d。原车头、象牙白敞篷车与新闻直升机共用一个图集，裁剪区域分别(0,80,720,580)/(728,250,710,320)/(1454,150,718,455)。
- tower.webp：1024×1536，透明RGBA，152822字节，SHA256 7a005178b36f0d5c26e90a28d9fbbb1616d0c6bc2c0284d80e5264c90be457b0。裁剪区域(240,0,544,1536)，保持比例。
- 发光纹理：运行时GradientTexture2D；道路微纹理：固定种子的NoiseTexture2D。
- skyline并非严格无缝；远景接缝由独立近景建筑及雾层掩盖。
- 新组件不依赖仓外原画或录制工具。

# 不日城 AI 美术素材 · v0.1.0

Generated with the built-in `image_gen` tool on 2026-12-12. No CLI fallback was used. Output is 2172 × 724 for both images. The source images remain intact; delivered assets are unmodified copies.

## midnight-skyline.png

Use case: stylized-concept. Asset type: production-ready 2D videogame distant city parallax background texture. Create an ultra-wide 3:1 panoramic illustration, target 3072 x 1024 pixels. Subject: an extravagant Miami Art Deco metropolis at midnight, seen straight-on in side elevation from a slightly elevated viewpoint. A long uninterrupted skyline of beautifully designed 1930s streamlined hotel facades, rounded corners and horizontal window bands; behind those, a sparse second row of elegant 1980s glass towers. Strong cinematic luminous atmosphere: razor bright cyan and electric turquoise architectural neon, vivid rose-magenta signage, warm champagne interiors, white-hot highlights at light sources, deep midnight indigo black sky (#0b1026), wet humid air scattering restrained luminous halos. Highest-end painted environment art with tactile stucco, chrome and dark glazing, intricate facade details and confident architecture, dramatic light/dark separation. Dense and opulent but tasteful, nuanced colors, visually spectacular light. Architecture fills the lower three quarters, dark open sky occupies the upper quarter. Left and right edges have similar color and medium building density, arranged for a side-scrolling panorama. Building facades continue beyond the bottom edge. Composition strictly reads as a lateral scrolling game background: no central vanishing point, no view down a road, no roadway or pavement in foreground, no ground plane, no vehicles, no people, no plants in foreground, no floating platforms, no UI, no captions, no title, no logo, no watermarks. Neon signs may be abstract geometric shapes and light bars with no readable words. No sun, no giant moon, no retro grid horizon, no generic cyberpunk Asian signage, no apocalyptic setting, no black silhouette-only facades. Keep the dazzling neon and layered atmospheric depth.

## midnight-facades-atlas.png

Use case: stylized-concept. Asset type: transparent PNG modular building sprite atlas for a premium 2D video game, midnight Miami Art Deco and vaporwave. Ultra-wide 3:1 canvas, target 3072x1024. Three DIFFERENT fully separated architectural facade cutouts, each occupies approximately one third of image, with wide transparent gaps of 80px between them. All bottom edges align on a common baseline 96% down. All roofs, sides, and ground level facades completely visible with comfortable transparent margins. No overlap. First building: six-story cream Art Deco hotel, elegant rounded corner glazing, horizontal balcony bands, extremely luminous cyan/turquoise neon tracing its stepped crown and wraparound curves, a narrow geometric sign tower. Second building: compact four-story glamorous nightclub/cinema with a streamlined vertical rose-magenta neon crown, glossy metallic trim, opulent champagne interiors and dramatically glowing entrance, one large EMPTY DARK RECTANGULAR advertising screen occupying the upper central facade (this black rectangle is intended to receive a live video texture in-game; keep it flat face-on). Third building: an elegant modern media building, eight stories, dark glass, strong white and cyan architectural strip lighting, broad EMPTY DARK RECTANGULAR LED display in middle facade, 16:9 horizontal shape, blank flat screen. All buildings drawn as front elevations from very slightly above, no extreme perspective; elegant coherent professionally painted game environment art, realistic materials, sharp shapes with painterly detail, no cartoon faces. Color palette midnight indigo shadows, white-hot cyan light cores, electric magenta glow, warm peach stone, champagne lit windows. VERY STRONG LUMINOUS LIGHT, confident bloom hugging luminous surfaces and colored bounced light across plaster. Preserve alpha around every building. True transparent background; no sky, no ground, no road, no pavement strips between the buildings, no shadows cast outside sprites, no pedestrians, no vehicles, no palm trees, no captions, no logos, no labels, no text, no watermark. Keep big clean lit architectural shapes and neon with dark separators; not a dim silhouette.

## Integration notes

- The skyline is a panorama, not mathematically seamless. Place a near building or controlled crossfade over its join.
- The atlas can be addressed as three 724 × 724 cells. It has real alpha transparency. Use AtlasTexture regions directly; do not remove the alpha.
- Second and third atlas cells contain empty dark panels intended for dynamic in-engine screen content. Approximate screen rectangles are in `midnight-art-manifest.json`; verify against final scaling.
- Strong bloom is already painted into the emissive edges. In-engine additive light should move independently for passing signs, headlights, road reflection and helicopter searchlight.
- Original art was generated without roads, vehicles, characters, gameplay or user interface; those remain independent scene layers.


## 车辆补充提示词

透明3格车辆图集，3:1布局；左格朝左行驶的复古镀铬青蓝重型牵引车车头，无拖车，三分之四俯视，青蓝玫红高亮反射；中格象牙白复古豪华无人敞篷轿车，朝左，长车头、镀铬、深蓝座舱；右格乳白/深蓝新闻直升机，朝左，略侧俯视，尾桨主桨清晰、探灯白亮。精细2.5D预渲染游戏sprite，强白热灯源和彩色反照，无文字/水印/UI。每件物体居于自己的正方形切片，保持透明间隔。


## 独立地标提示词

透明高塔sprite，高宽比约1:2，精细2.5D预渲染，与ArtDeco楼体保持一致；纤细广播/观景塔、复杂ArtDeco流线塔身、环形观景层，强青蓝白热轮廓和少量玫红环灯，白色镀铬/暗蓝金属，天线顶红灯，窄塔基，正面微俯视。真实alpha，无人物、无文字、无夜空或周边地面建筑。
