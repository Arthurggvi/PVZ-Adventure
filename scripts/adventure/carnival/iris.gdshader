// 深夜场的孔雀羽是一排会看戏的包厢。只投影在六个小铜框上，不移动底画。
shader_type canvas_item;
render_mode unshaded;

uniform vec2 glance; // 眼球朝向预警或领头演员的局部位移。
uniform float lid; // 眼睑开度，闭合时为零。
uniform float brilliance; // 菱形瞳光的强度与面积。
uniform float aspect; // 羽框宽高补偿，使虹膜保持圆形。

void fragment() {
	vec2 uv = (UV - vec2(0.5)) * vec2(2.30, 2.75); // 以铜框的眼心为原点。
	float edge = 1.0 - uv.x * uv.x; // 沿横向收尖的眼睑半高。
	float outline = abs(uv.y) - edge; // 到上下外轮廓的有符号距离。
	float aa = max(0.017, fwidth(outline) * 0.76); // 依据屏幕像素宽度柔化铜边。
	float surface = (1.0 - smoothstep(-aa, aa, outline - 0.087)) * (1.0 - smoothstep(1.0, 1.045, abs(uv.x))); // 限制釉面和金线的外轮廓。
	// 上眼皮和下眼皮分开闭合。闭眼时留一条烫金的眼缝。
	float seam = edge * (0.19 - 0.19 * lid); // 眨眼时向下移动的闭合线。
	float cut = abs(uv.y - seam) - edge * lid; // 眼睑对虹膜的遮挡边界。
	vec3 leaf = mix(vec3(0.125,0.021,0.115),vec3(0.395,0.035,0.133),1.0-clamp(abs(uv.y),0.0,1.0)); // 眼皮的暗红珐琅渐变。
	vec2 q = vec2(uv.x * aspect,uv.y)-glance; // 跟随视线移动的瞳孔局部坐标。
	float r = length(q); // 到瞳心的距离。
	float thread = 0.5+0.5*cos(atan(q.y,q.x)*30.0+r*1.6); // 随虹膜转向的细密放射纹。
	float rim = exp(-abs(r-0.587)*7.7); // 瞳孔与虹膜之间的金环。
	vec3 red = mix(vec3(0.16,0.012,0.075),vec3(0.925,0.035,0.20),exp(-max(r-0.45,0.0)*1.96)); // 红色虹膜，中心留给菱形瞳光。
	red += vec3(0.055,0.029,0.018)*thread + rim*vec3(0.27,0.20,0.078);
	red = mix(red,vec3(0.16,0.012,0.112)+vec3(0.24,0.024,0.047)*r,1.0-smoothstep(0.44,0.60,r));
	float gem = abs(q.x)*1.41+abs(q.y); // 钻石轮廓，纵向略长。
	float flare = 1.0-smoothstep(0.30*brilliance,0.44*brilliance,gem); // 随舞台亮度变化的金色瞳光。
	red += exp(-gem*4.0)*vec3(0.85,0.38,0.15)*brilliance;
	red = mix(red,vec3(1.0,0.91,0.53),flare);
	red = mix(red,vec3(1.0,0.99,0.91),1.0-smoothstep(0.065,0.21,gem));
	vec3 enamel = mix(leaf,red,1.0-smoothstep(-aa,aa,cut+0.085)); // 闭眼处只取眼皮，露出处绘制虹膜。
	float line = lid<0.35 ? min(abs(outline),abs(uv.y-seam)) : abs(outline); // 闭眼时在中缝补烫金线。
	vec3 brass = mix(vec3(0.65,0.22,0.055),vec3(1.0,0.77,0.28),1.0-abs(uv.x)); // 铜质包边的中央高光。
	enamel = mix(enamel,brass,1.0-smoothstep(0.026,0.072+aa*0.7,line));
	COLOR = vec4(enamel,surface);
}
