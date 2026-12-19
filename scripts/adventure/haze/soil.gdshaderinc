// 不同尺度的旧弹坑，坑沿外高内陡，背面有崩口。
float basin(vec2 p,vec2 center,vec2 radii,float offset){
	float r=length((p-center)*radii)+offset;
	return -.39*(1.-smoothstep(.42,1.03,r))+.18*(1.-smoothstep(.0,.27,abs(r-1.07)));
}
// 开场近景枯草和弹壳与大地使用同一高度函数，锚点固定在表面。
float field_height(vec2 p,out float delta){
	float swell=textureLod(grain,p*.043,1.).r;
	float clod=textureLod(grain,p*.128,1.).r;
	float bump=textureLod(relief,p*.147,2.).r;
	delta=(clod-.5)*.23;
	float lift=basin(p,vec2(-9.8,-5.04),vec2(.331,.45),delta);
	lift+=basin(p,vec2(-2.7,1.83),vec2(1.73,2.17),delta);
	lift+=basin(p,vec2(2.34,-2.4),vec2(.79,.65),delta);
	lift+=basin(p,vec2(-4.59,-8.1),vec2(.59,.46),delta);
	lift+=basin(p,vec2(.8,-16.),vec2(.22,.25),delta);
	return (swell-.461)*.27+(clod-.48)*.18+(bump-.5)*.15+lift*.39;
}
