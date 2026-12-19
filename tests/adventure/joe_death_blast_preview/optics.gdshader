shader_type canvas_item;
render_mode unshaded,blend_disabled;
uniform sampler2D screen_tex:hint_screen_texture,filter_linear;
uniform vec2 origin_uv=vec2(.8,.5);
uniform float shock_age=-1.;
uniform float strength=0.;
uniform float flash=0.;
uniform float quiet=0.;
uniform float viewport_aspect=1.777;
uniform bool blue=false;
void fragment(){
 vec2 uv=SCREEN_UV;
 vec2 p=(uv-origin_uv)*vec2(viewport_aspect,1.);
 float r=length(p);
 float age=max(shock_age,0.);
 float ring=age*3.15;
 float w=.050+age*.065;
 float wave=exp(-pow((r-ring)/max(.015,w),2.))*exp(-age*5.2)*strength*float(shock_age>=0.);
 vec2 axis=normalize(p+vec2(.00001));
 vec2 displacement=axis*vec2(1./viewport_aspect,1.)*wave*.040;
 vec2 s=clamp(uv-displacement,SCREEN_PIXEL_SIZE*.5,vec2(1.)-SCREEN_PIXEL_SIZE*.5);
 vec3 c=texture(screen_tex,s).rgb;
 vec3 scatter=vec3(0.);
 for(int j=1;j<=4;j++){
  float a=float(j)*(.0025+wave*.008)*flash;
  scatter+=max(texture(screen_tex,clamp(s+vec2(a,0.),0.,1.)).rgb-.74,0.);
  scatter+=max(texture(screen_tex,clamp(s-vec2(a,0.),0.,1.)).rgb-.74,0.);
 }
 float near=exp(-r*r*4.8);
 vec3 tint=blue?vec3(.45,.69,1.):vec3(1.,.68,.28);
 c+=scatter*flash*near*.25*tint;
 c+=tint*min(flash,1.)*(.07+.21*near);
 // Cut the visual noise only in the brief pressure-lock before the main burst.
 c*=1.-quiet*.14;
 COLOR=vec4(clamp(c,0.,1.),1.);
}
