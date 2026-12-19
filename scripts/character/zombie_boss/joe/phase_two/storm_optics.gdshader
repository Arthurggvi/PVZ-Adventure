shader_type canvas_item;
render_mode unshaded,blend_disabled;
uniform sampler2D screen_tex:hint_screen_texture,filter_linear;
uniform vec4 strikes[4]; // screen UV, active power, backstroke
uniform float clock=0.;
uniform float attack=0.;
void fragment(){
 vec2 uv=SCREEN_UV;
 vec2 d=vec2(0.);
 float glare=0.;
 float white=0.;
 for(int i=0;i<4;i++){
  vec4 r=strikes[i];
  if(r.z<=0. && r.w<=0.)continue;
  vec2 p=(uv-r.xy)*vec2(1.0,0.65);
  vec2 q=p/vec2(.145,.145);
  float fall=exp(-dot(q,q)*1.7);
  vec2 heat_q=p/vec2(.112,.052);
  float heat=exp(-dot(heat_q,heat_q));
  d+=vec2(-p.x*.031,p.y*.048)*fall*r.w;
  d.x+=sin(p.y*90.-clock*38.)*.0027*fall*r.w;
  glare+=fall*r.z*.14+heat*r.w*.30;
  vec2 white_q=p/vec2(.032,.040);
  white+=exp(-dot(white_q,white_q))*r.w*.20;
 }
 vec2 s=clamp(uv+d,SCREEN_PIXEL_SIZE*.5,vec2(1.)-SCREEN_PIXEL_SIZE*.5);
 vec3 src=texture(screen_tex,s).rgb;
 vec3 c=src;
 // Local chromatic shock and a directional lens scatter across the struck
 // columns. No whole-screen white strobe, no alteration of the accepted HUD.
 if(glare>.00001){
  vec2 shift=vec2(clamp(glare*.0075,0.,.007),0.);
  c.r=mix(c.r,texture(screen_tex,clamp(s+shift,0.,1.)).r,attack*.72);
  c.b=mix(c.b,texture(screen_tex,clamp(s-shift,0.,1.)).b,attack*.72);
  vec3 scatter=vec3(0.);
  for(int j=1;j<=3;j++){
   vec3 left=texture(screen_tex,clamp(s-vec2(float(j)*.012,0.),0.,1.)).rgb;
   vec3 right=texture(screen_tex,clamp(s+vec2(float(j)*.016,0.),0.,1.)).rgb;
   scatter+=max(max(left,right)-.68,0.);
  }
  c+=scatter*glare*.45*vec3(.64,.79,1.);
 }
 c+=glare*vec3(.21,.32,.60);
 c=mix(c,vec3(.88,.94,1.),clamp(white,0.,.42));
 COLOR=vec4(clamp(c,0.,1.),1.);
}

