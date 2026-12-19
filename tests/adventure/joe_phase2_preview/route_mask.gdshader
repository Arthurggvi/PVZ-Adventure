shader_type canvas_item;
render_mode unshaded,blend_add;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
varying vec2 world;
varying vec4 tint;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;tint=COLOR;}
void fragment(){
 vec2 uv=(world+vec2(200.,0.))/vec2(1500.,750.);
 float valid=float(all(greaterThanEqual(uv,vec2(0.)))&&all(lessThanEqual(uv,vec2(1.))));
 vec2 ray=(uv-vec2(.58,.43))*vec2(960.,480.);
 float impact=39./sqrt(1.-2./39.)*length(ray)/length(vec2(637.5,length(ray)));
 float horizon=smoothstep(5.23,5.35,impact);
 float bridge=texture(platform_tex,clamp(uv,0.,1.)).a;
 COLOR=vec4(tint.rgb,tint.a*valid*horizon*(1.-bridge*.92));
}

