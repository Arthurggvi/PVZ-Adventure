// 流动跟灯。位于布景和棋盘演员之间，舞台灯镜、空气中的遮扉和靴下的椭圆共用世界坐标。
shader_type canvas_item;
render_mode unshaded;

uniform vec2 shoe = vec2(800.0,324.0); // 跟灯追踪的脚底。
uniform vec2 origin = vec2(1082.0,-37.0); // 上方灯筒当帧的镜片投影。
uniform vec4 energy; // 电平、鼓击、白色撞光、锁红程度。
uniform float time; // 实秒，暂停冻结。
uniform float dim; // 倒地后被熄灭的主灯比例。

void fragment() {
	vec2 p = UV*vec2(1600.0,1080.0)-vec2(0.0,180.0); // 台板像素，包含伸出画面的上侧。
	float t = (p.y-origin.y)/max(1.0,shoe.y-origin.y); // 锥轴位置。
	float d = p.x-mix(origin.x,shoe.x,t); // 水平截距。
	float r = 93.0+15.0*energy.y+32.0*energy.z; // 光斑宽度。
	float e = d/(11.0+max(0.0,t)*r); // 灯罩光孔。
	float x = abs(e); // 边缘模长。
	float air = (0.26*(1.0-smoothstep(0.88,1.06,x))+0.21/(0.32+x*x))*(1.0-smoothstep(0.985,1.032,t))*smoothstep(-0.02,0.07,t); // 同时保留切光边和雾。
	float blades = 0.92+0.058*sin(e*31.0+time*0.71)+0.037*sin(e*66.0-time*0.55); // 旋转遮扉。
	float lens = 1.0/(1.0+dot(p-origin,p-origin)*0.0027); // 反光碗中心的辉斑。
	float plate = length((p-shoe)/vec2(r+17.0,24.0)); // 透视斑。
	float floor_lux = 0.3*(1.0-smoothstep(0.93,1.05,plate))+0.9*exp2(-2.6*plate*plate); // 中央落点的细边环。
	float spark = (air*blades*(0.36+0.31*exp2(-6.1*t))+floor_lux*0.39+lens*1.76)*(energy.x+0.31*energy.y+0.55*energy.z); // 聚光跟随三条控制线。
	vec3 warm = mix(vec3(1.0,0.77,0.43),vec3(1.0,0.93,0.82),energy.z); // 奶油色脚光。
	vec3 key = mix(warm,vec3(1.0,0.14,0.13)+vec3(0.0,0.66,0.53)*energy.z,energy.w); // 触发红色以后不再交还彩色闸刀。
	float fall = smoothstep(350.0,470.0,p.y); // 牌面和植物所在高度减轻暗角。
	float slit = smoothstep(92.0,650.0,abs(p.x-800.0)); // 后墙保留一线泛白。
	float glass = smoothstep(126.0,202.0,abs(p.x-800.0))*(1.0-smoothstep(295.0,332.0,p.y)); // 镜柜自发光，红气氛只进到玻璃边。
	float grade = energy.w*(0.115+0.21*slit+0.055*energy.y)*(1.0-fall*0.36)*(1.0-0.78*glass); // 猩红棚压在地板底下。
	vec3 shade = vec3(0.53,0.0,0.006)*grade; // 赤色空气。
	float mask = clamp(dim*(1.0-0.65*fall)+grade,0.0,0.96); // 熄灯保持角色边线清晰。
	float weight = min(0.99,mask+spark*0.61); // 锁定原生透明混合。
	COLOR = vec4((key*spark+shade)/max(0.0001,weight),weight);
}
