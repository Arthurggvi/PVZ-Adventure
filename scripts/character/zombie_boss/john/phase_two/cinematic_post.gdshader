shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_tex : hint_screen_texture,filter_linear_mipmap;
uniform float clock=0.;
uniform float tear=0.;
uniform float flash=0.;
uniform float cinematic=0.;
uniform float strain=0.;
uniform bool constrain_screen_uv=false;
uniform vec2 direction=vec2(1.,0.);
uniform vec2 subject=vec2(.65,.45);
float hash(float p){return fract(sin(p*127.1)*43758.5453);}
vec2 guard_uv(vec2 uv,vec2 pixel){
 return constrain_screen_uv?clamp(uv,pixel*.5,vec2(1.)-pixel*.5):uv;
}
void fragment(){
 vec2 uv=SCREEN_UV;
 float bar=cinematic*.069;
 if(uv.y<bar||uv.y>1.-bar){COLOR=vec4(.006,.004,.01,1.);}else{
 vec2 dir=normalize(direction+vec2(.00001,0.));
 vec2 normal=vec2(-dir.y,dir.x);
 vec2 d=uv-subject;
 vec2 st=uv;
 if(tear>.0005){
  float band=floor(dot(uv,normal)*55.+clock*19.);
  float impulse=hash(band+floor(clock*30.)*13.);
  float segment=step(.60,impulse)*(hash(band*7.1)-.5);
  st+=dir*segment*tear*.26;
  st+=dir*(dot(d,dir))*tear*.20;
  st+=normalize(d+vec2(.0001))*sin(length(d)*38.-clock*20.)*tear*.010;
 }
 vec2 chrom=dir*(.0014+.021*tear);
 vec3 col=textureLod(scene_tex,guard_uv(st,SCREEN_PIXEL_SIZE),0.).rgb;
 col.r=textureLod(scene_tex,guard_uv(st+chrom,SCREEN_PIXEL_SIZE),0.).r;
 col.b=textureLod(scene_tex,guard_uv(st-chrom,SCREEN_PIXEL_SIZE),0.).b;
 // No mip-chain samples for a term that is exactly negligible between impacts.
 if(tear>.0005){
  vec3 smear=vec3(0.);
  for(int i=1;i<=4;i++){
   vec3 s=textureLod(scene_tex,clamp(st-dir*float(i)*tear*.014,0.,1.),1.).rgb;
   smear+=max(s-.38,0.);
  }
  col+=smear*.23*tear;
 }
 float vign=1.-smoothstep(.28,.77,length((uv-.5)*vec2(1.,.76)));
 col*=mix(1.,.57+.43*vign,cinematic*.75+strain*.14);
 col=mix(col,col*vec3(1.08,.83,1.17)+vec3(.024,0.,.038),strain*.45);
 // 白热瞬态有方向性撕裂，不持续全屏白色。
 float slit=pow(abs(sin(dot(uv,normal)*42.+clock*15.)),18.)*tear;
 col+=vec3(.50,.17,.82)*slit*.32;
 col=mix(col,vec3(1.,.94,1.),clamp(flash,0.,1.));
 COLOR=vec4(col,1.);
 }
}

