shader_type canvas_item;
render_mode unshaded,blend_disabled;
uniform sampler2D screen_tex:hint_screen_texture,filter_linear;
uniform vec2 subject=vec2(.5);
uniform float breath=0.;
uniform float strike=0.;
uniform float shock=0.;
uniform float end_grade=0.;
void fragment(){
 vec2 uv=SCREEN_UV;
 vec2 d=(uv-subject)*vec2(1.78,1.);
 float r=length(d);
 // 位移从真实光源扩散，不使用白色蒙版或白色整屏闪烁。
 float wave=exp(-pow((r-shock*1.08)/.13,2.))*strike;
 vec2 axis=normalize(d+vec2(.00001));
 vec2 s=clamp(uv-axis*wave*.009,SCREEN_PIXEL_SIZE*.5,vec2(1.)-SCREEN_PIXEL_SIZE*.5);
 vec3 c=texture(screen_tex,s).rgb;
 float local=exp(-r*r*17.);
 vec3 scatter=vec3(0.);
 for(int j=1;j<=4;j++){
  float off=float(j)*.004*strike;
  scatter+=max(texture(screen_tex,clamp(s+vec2(off,0.),0.,1.)).rgb-.72,0.);
  scatter+=max(texture(screen_tex,clamp(s-vec2(off,0.),0.,1.)).rgb-.72,0.);
 }
 c+=scatter*local*strike*.26*vec3(.53,.77,1.);
 c+=vec3(.16,.39,.74)*local*strike*.32;
 float vignette=smoothstep(.27,.80,length((uv-.5)*vec2(1.3,1.)));
 c*=1.-vignette*(.10*breath+.10*end_grade);
 c=mix(c,c*vec3(.93,.96,1.),end_grade*.20);
 COLOR=vec4(clamp(c,0.,1.),1.);
}
