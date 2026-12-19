// 只给倒拨留下三维舞台。三层的透明通道已预乘，牌栏和交互光标不进入底片。
shader_type canvas_item;
render_mode unshaded,blend_disabled;
uniform sampler2D shaft : filter_linear,repeat_disable; // 真实井壁。
uniform sampler2D board : filter_linear,repeat_disable; // 机台和远处的六翼。
uniform sampler2D air : filter_linear,repeat_disable; // 飞掠时切换到近镜的部分。
uniform bool nearby; // 不取没有提交过的近镜图。
vec3 develop(vec2 uv){
	vec4 plat=texture(board,uv); // 从实际渲染层取本帧。
	vec3 c=texture(shaft,uv).rgb*(1.-plat.a)+plat.rgb; // 在三维主视口里已经确定了前后遮挡。
	if(nearby){
		vec4 front=texture(air,uv); // 镜前物体的原始遮罩。
		c=c*(1.-front.a)+front.rgb;
	}
	return c;
}
void fragment(){
	vec2 step_uv=vec2(.00115,.0021)*.489; // 在网格对角线上取四次光，预滤低频反射的细密齿纹。
	vec2 opposite=vec2(-step_uv.x,step_uv.y); // 另一条对角线。
	vec3 color=develop(UV+step_uv)+develop(UV-step_uv)+develop(UV+opposite)+develop(UV-opposite); // 合成前在真实景深层累加。
	COLOR=vec4(color*.25,1.);
}
