// 回拨中的井壁会露出三秒前的真实刻影。临镜翅膀、按钮和主角永远在这些折射之前。
uniform sampler2D negative : filter_linear,repeat_disable; // 本场的低频曝光图集。
uniform vec4 frames; // 两张相邻底片、插值和可用度。没有记录时第四项为零。
vec3 expose_glass(float frame,vec2 uv){
	vec2 tile=vec2(mod(frame,6.),floor(frame/6.)); // 六行六列循环覆盖。
	vec2 inset=vec2(.5/448.,.5/252.); // 双线性采样不越过底片边缘。
	return texture(negative,(tile+clamp(uv,inset,1.-inset))/6.).rgb;
}
vec3 reverse_light(vec3 current,vec2 uv,float solid){
	vec2 q=bounds.xy+uv*bounds.zw-winding.xy; // 回拨中心由主眼或印座决定。
	vec4 fan=recoil_fan(q); // 实际擒纵三齿所在的逆向波面。
	float r=length(q); // 镜面上的径向距离。
	float a=atan(q.y,q.x+.001); // 每条径向铅缝的起始角。
	vec2 n=q/max(r,.001); // 沿视线回归的方向。
	vec2 side=vec2(-n.y,n.x); // 拨回时的切向。
	float eta=fan.w; // 局部受光时钟。
	float theta=a*2.06901426+.308*log(1.+r*.00389)+winding.w*.172; // 反转的十三面游丝向心收紧。
	float segment=fract(theta); // 镜束之间的铰链。
	float split=segment-.5; // 切向两端的折射率差异。
	float facet=cos(floor(theta)*2.4166097); // 相邻镜面前后错开。
	float stream=grain(vec2(floor(theta),1.72)); // 不同镜面上游丝的长度。
	float plain=smoothstep(119.,618.,r); // 留出本体的动作，主要在外侧呈现历史。
	float tick=pow(.5+.5*cos(TAU*winding.w),5.); // 擒纵器逐秒停止的短暂余辉。
	float stage=smoothstep(236.,387.,bounds.y+uv.y*bounds.w); // 保护实际种植区内仍在前进的单位。
	float window=eta*(.593+.407*plain)*(1.-stage*.427); // 最接近光心的地方先恢复清晰。
	vec2 travel=(n*(4.+4.*facet+9.*fan.y)+side*(11.*split+7.*facet))*window; // 每块切面中的一寸折射，单位像素。
	vec2 offset=uv-travel/bounds.zw; // 只倒映过去的舞台。
	vec3 old=mix(expose_glass(frames.x,offset),expose_glass(frames.y,offset),frames.z); // 由实际时刻按反向顺序显影。
	vec3 luma=vec3(.266,.624,.11); // 在当前工作色域中的银盐明度。
	float value=dot(old,luma); // 过去那一帧的明面。
	float iron=dot(current,luma); // 此刻金属面上的明度。
	float motion=smoothstep(.081,.693,length(old-current)); // 真正改变的影像优先进入折射。
	vec3 silver=mix(vec3(.026,.063,.141),vec3(.436,.724,.942),smoothstep(.08,.713,value)); // 旧影变作蓝银。
	silver=mix(silver,vec3(.996,.936,.831),smoothstep(.67,1.,value));
	silver=mix(silver,old*vec3(.841,.918,1.083),.457);
	vec3 nocturnal=mix(current*vec3(.43,.702,.913),vec3(.326,.511,.763)*iron,.37); // 真实物体保留边缘与深度。
	float weight=(.806+.141*motion+.129*fan.y)*mix(.963,.169,solid)*(1.-.872*stage)*frames.w; // 历史不吞掉现在的托盘。
	vec3 reflection=mix(nocturnal,silver,clamp(weight,.0,.95)); // 已消失的翅膀和灯影在此短暂重现。
	vec3 c=mix(current,reflection,window); // 读牌界面完全在本层之后绘制。
	float tint=abs(fract(theta*2.)-.5); // 一束由两条薄棱组成。
	float erosion=1.-smoothstep(.0,.006+1./max(91.,r),tint); // 近大远小的镜棱。
	float glint=pow(smoothstep(.05,.496,abs(split)),7.); // 外侧反光。
	float mask=smoothstep(166.,362.,r)*(.326+.674*stream)*(.244+.756*fan.y); // 只让当前的逆向焦散擦亮镜棱。
	c*=1.-.284*fan.z*window;
	c+=vec3(.237,.719,1.)*window*(.19+.439*motion)*fan.y*(.394+.604*value);
	c+=vec3(.441,.787,1.)*window*mask*(.349*glint+.42*erosion);
	c+=vec3(1.,.832,.557)*eta*fan.x*(.421+.276*iron);
	c+=vec3(.38,.742,1.)*tick*window*(.064+.183*exp(-.006*r));
	return c;
}
