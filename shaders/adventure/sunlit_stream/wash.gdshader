// 角色最下沿被薄水膜短暂盖过，湿边上方是随头顶枝叶变化的少量反光。只在角色覆盖的小块区域计算。
shader_type canvas_item;
render_mode unshaded, blend_mix;

#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"

uniform vec4 ignition; // 爆心、强度、热源半径。
uniform vec2 fireline; // 辣椒整行沸腾的水位和衰减值。
uniform vec4 frost; // 与浮萍和水面相同的霜线与融化时间。
uniform sampler2D figures : filter_linear, repeat_disable; // 角色实际姿态和轮廓。
uniform sampler2D creek : filter_linear, repeat_disable; // 水面的当帧实景色。
varying vec2 offset; // 画面像素，相对脚点。
varying vec2 uv; // 屏幕上的水面与演员取样点。
varying vec2 base; // 真实接水位置，米。
varying float swimmer; // 游泳状态使用更低的水线。
varying float light; // 与水面共同的冠层透光。
varying vec2 roof; // 沿日光入射方向把树冠投到头顶和叶尖。

void vertex() {
	swimmer = step(16.,INSTANCE_CUSTOM.z);
	base = INSTANCE_CUSTOM.zw-vec2(32.*swimmer,.0);
	offset = (vec2(UV.x,1.-UV.y)-.5)*vec2(112.,127.)-vec2(.0,42.);
	uv = (INSTANCE_CUSTOM.xy+offset)/vec2(1066.,600.);
	vec3 p = vec3(base.x+offset.x*.0098,-offset.y*.01,base.y); // 只给复合角色提供环境色，不改本体受击颜色。
	light = clearing(p);
	roof = (p.xz+vec2(travel,.0)-p.y*vec2(.62,-.78))*vec2(.076,.104)+vec2(.34,.53);
}

void fragment() {
	float alpha = texture(figures,uv).a; // 忽略原生透明区和暗部特效。
	float along = offset.x/(swimmer>.5?30.:38.); // 到椭圆水线边缘的横向距离。
	bool waterline = abs(along)<1.2 && offset.y>-21.; // 水线会伸到轮廓外，不依赖角色透明度。
	if (alpha==.0 && !waterline) {
		discard; // 外围透明像素无需采树影或处理热反光。
	}
	float ends = 1.-smoothstep(.76,1.,max(abs(offset.x)/56.,abs(offset.y+42.)/63.5)); // 边缘不重复染色。
	float fleck = textureLod(wood,fold(roof+vec2(.011*sin(seconds*.31),.0)),3.76).b; // 在受光侧留下柔和的小斑点。
	float sun = smoothstep(.18,1.17,light*(.743+.636*fleck)); // 自动适应前景树荫。
	vec3 tint = mix(vec3(.013,.196,.231),vec3(1.,.97,.656),sun); // 天光照亮正面或留下绿荫。
	tint = mix(tint,vec3(.068,.114,.31)+vec3(.38,.57,.79)*light,weather.y);
	float opacity = alpha*ends*(mix(.119,.083,sun)+.12*sun*sun*fleck+weather.y*.154+weather.x*.034); // 薄薄一层传递光色的边光。
	if (ignition.z+fireline.y+frost.w>.0) {
		vec2 reach = base+vec2(offset.x*.0071,offset.y*.0037); // 头顶比脚下的水线更远离爆心。
		vec2 dist = reach-ignition.xy; // 同一颗樱桃两侧的受光量不同。
		float thermal = ignition.z/(1.+dot(dist,dist)/max(.001,ignition.w*ignition.w)); // 避免改变高亮受伤状态。
		float wall = (reach.y-fireline.x)*2.91; // 相邻行只得到很少的橙光。
		float heat = min(1.,thermal+fireline.y/(1.+wall*wall)); // 热源重叠时作软限制。
		float chill = frost.w*smoothstep(.0,.86,frost.z-length(reach-frost.xy))*(1.-heat); // 霜线先抵达水面。
		float bounce = 1.-smoothstep(2.,89.,-offset.y); // 水上反射优先照亮靠水一侧的腹部与叶脉。
		float extra = clamp((.351*heat+.192*chill)*(.236+.764*bounce),.0,.39); // 留下贴图原有的深色轮廓。
		tint = mix(tint,mix(vec3(.748,.934,1.),vec3(1.,.589,.144),smoothstep(.0,.18,heat)),smoothstep(.0,.237,extra));
		opacity = min(.464,opacity+alpha*ends*extra);
	}
	if (waterline) {
		vec2 world = base+vec2(offset.x*.0104,offset.y*.0154); // 底部水线附近的局部投影。
		vec2 n = wind_slope(world); // 头顶阴影和水浪分开计算。
		vec3 cap = ripples(world); // 接水冲击。
		float lift = n.x*4.3+n.y*2.7-cap.y*5.1-6.*cap.z; // 上下拍打的细波。
		float foot = mix(-14.24+25.8*sqrt(max(.0,1.-along*along)),1.6-3.21*along*along,swimmer); // 叶缘随椭圆拱起。
		float ice = frost.w*smoothstep(.0,.66,frost.z-length(world-frost.xy)); // 水膜结住时停止拍打。
		float wet = offset.y-foot-lift*(1.-ice*.96); // 逆光薄膜的局部高度。
		float side = 1.-smoothstep(.72,1.+.14*swimmer,abs(along)); // 两侧消失。
		float wave = 1.-smoothstep(.14,1.73+cap.z,abs(wet)); // 一线水光。
		float band = smoothstep(-3.3,-.3,wet)*(1.-smoothstep(2.,5.,wet)); // 最靠近水面的深色层。
		float break_up = smoothstep(-.287,.34,n.x+n.y+.076); // 亮边时断时续。
		vec3 pool = textureLod(creek,uv+vec2(.0,.006),.0).rgb; // 脚边原有的水色。
		vec3 shine = mix(pool,mix(vec3(.767,1.,.923),vec3(.59,.834,1.),weather.y),wave*(.52+.47*sun)); // 破浪和白沫。
		shine = mix(shine,vec3(.837,.96,1.),ice*(.39+.326*break_up));
		float strength = max(.51*band*alpha,wave*(.38+.42*break_up))*side; // 实体边缘与波峰取较强的一项，避免双重曝光。
		tint = mix(tint,shine,smoothstep(.0,.19,strength));
		opacity = max(opacity,strength);
	}
	COLOR = vec4(tint,opacity);
}
