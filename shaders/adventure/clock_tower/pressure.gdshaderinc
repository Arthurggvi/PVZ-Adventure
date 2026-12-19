// 冲击的投影场。坐标以同一幅门扉为准，远井取折射，金属只取局部入射光。
// 始终按真实画幅的高度量距离，七行和两侧加宽区使用同一长度单位。
uniform int wave_count; // 四个槽位中本帧有效的数量。
uniform vec4 impacts[4]; // 相对画幅的起点、已走过的秒数、强度。
uniform vec4 propagation[4]; // 单位方向、来源类型、波速，与 resonance.gd 对应。
uniform vec4 compression; // 蓄力吸光、到达峰值、圣光常明、回溯。
uniform vec2 fulcrum; // 真实瞳心，不限制在屏幕内。

// xy 为折射方向与位移，zw 为暖、冷两种侧光。以不同宽度的压缩和稀疏瓣描述波前。
// 不直接显示波面。只有穿过空气的远景和迎光的倒角响应。
vec4 transmission(vec2 uv) {
	vec4 field = vec4(.0); // 叠加各次抵达的折射和双色照明。
	for (int i=0;i<4;i++){ // 依次取样，空槽不计算。
		if(i>=wave_count) break;
		vec4 front=impacts[i]; // 本次发力的位置和时间。
		vec4 drive=propagation[i]; // 对应的航向与传播常数。
		int kind=int(drive.z+.5); // 同一作用源在所有表面上共用的类型。
		float t=front.z; // 距冲击的秒数，负值尚在蓄力。
		bool reverse=kind==8 && t<.0; // 张力倒流先于回拨落座。
		if(t<.0 && !reverse) continue;
		vec2 delta=(uv-front.xy)*vec2(1.7775,1.); // 距离按画幅高度归一。
		vec2 cross_axis=vec2(-drive.y,drive.x); // 飞行方向的垂线。
		float side=dot(delta,cross_axis); // 航线左右的有符号距离。
		float along=dot(delta,drive.xy); // 顺着航向的距离。
		float radius=length(delta); // 初始点源的扩散半径。
		vec2 normal=delta/max(radius,.002); // 波前单位法线，中心处限制分母。
		float extent=radius; // 传至当前片元的路径长度。
		float span=.094; // 压缩带的典型半宽。
		float ice=.05; // 冷光占比。
		float energy=front.w; // 随距离和时间逐渐衰减的强度。
		if(kind==1){
			// 钟槌向另一端的承重柱传递，远侧滞后，横向速度比纵向快。
			extent=length(vec2(.81*delta.x,1.12*delta.y))-.083*along;
			span=.077;
			normal=mix(normal,drive.xy,.37);
		}else if(kind==2){
			// 翼缘切开的空气向航道两侧分开，后缘落在羽尖之后。
			float ridge=side/sqrt(side*side+.003); // 下洗流在中线连续分开。
			extent=abs(side)*.859+along*.72+.19;
			normal=cross_axis*ridge*.731+drive.xy*.67;
			span=.183;
			ice=.851;
			energy*=1.-smoothstep(.217,1.187,abs(side));
		}else if(kind==4 || kind==6){
			// 拱顶解体时向下，断索时从整条托梁反冲至塔顶。
			extent=.514*radius+.467*along+.176*abs(side);
			normal=mix(normal,drive.xy,.631);
			span=.148;
			ice=kind==6?.927:.114;
		}else if(kind==5){
			energy*=1.-smoothstep(.033,.669,radius);
			span=.053;
		}else if(kind==7 || kind==10){
			span=.194;
			ice=.284;
		}else if(kind==8){
			ice=.963;
			if(reverse){
				// 三股冷光逐齿回吸，每次先染远梁，最后压回擒纵轴。
				float count=clamp((t+.953)/.319,.0,3.); // 已回拨和正在回拨的齿数之和。
				float step_at=fract(count); // 当前一齿的相对进度。
				float load=smoothstep(.0,.143,step_at)*(1.-smoothstep(.839,1.,step_at)); // 齿面短暂停留时的压力。
				normal=-normal;
				span=.147;
				t=.711*(1.-smoothstep(.047,.938,step_at));
				energy*=load*(.532+.192*floor(count));
			}
		}
		float lag=(extent-t*drive.w)/span; // 到波峰的有符号距离，以半宽为单位。
		if(lag>3.2 || lag< -5.6) continue;
		float lead=exp2(-1.39*lag*lag); // 较窄的压缩峰。
		float back=exp2(-.418*(lag+2.12)*(lag+2.12)); // 落后于峰面的稀疏带。
		energy*=(1.-smoothstep(.368,1.132,t))/(1.+.779*radius);
		float gradient=(lead-.693*back)*energy; // 两部分反向偏折光线。
		field.xy+=normal*gradient*(kind==2?.019:.013)*vec2(.5625,1.);
		field.zw+=vec2(1.-ice,ice)*energy*(lead+.347*back);
	}
	return field;
}
