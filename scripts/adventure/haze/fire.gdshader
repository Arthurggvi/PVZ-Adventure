// 同一处地火有多条上升的火舌，底部被潮湿的泥脊遮住，火星顺着风被吹开。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float clock;
varying vec4 source;
void vertex(){
	source=COLOR;
}
void fragment(){
	vec2 p=UV;
	p.y=1.-p.y;
	float cycle=clock*.82+source.r*23.;
	vec2 flow=vec2(p.x*.366,p.y*.391-cycle*.32);
	float a=texture(grain,flow*.92).r;
	float b=texture(grain,flow*2.21+a*.109+vec2(-cycle*.053,0.)).r;
	float c=texture(grain,flow*4.59+b*.116).r;
	float bend=.146*p.y+.196*(a-.5);
	float x=abs((p.x-.5)+bend+.135*(b-.5));
	float y=(p.y-.221)*1.32+.029*(c-.5);
	float flame=1.-2.91*x*x-.51*abs(x)-y*1.78;
	float edge=a*.73+b*.51+c*.28-.88;
	float intensity=(flame+.79*edge)*smoothstep(-.153,-.015,y+.091*edge-.43*x*x);
	intensity*=1.-smoothstep(.28,.49,x);
	intensity*=1.-smoothstep(.65,.93,p.y);
	float alpha=smoothstep(.043,.32,intensity);
	vec3 fire=mix(vec3(.51,.026,.004),vec3(1.,.269,.009),smoothstep(.22,.586,intensity));
	fire=mix(fire,vec3(1.,.92,.52),smoothstep(.53,.97,intensity));
	COLOR=vec4(fire,alpha*source.a);
}
