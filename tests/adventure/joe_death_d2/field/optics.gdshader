// Project the actual arena plane and both spatial renders through one camera.
// The final optical response never supplies the main explosion's geometry.
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_tex:hint_screen_texture,filter_linear,repeat_disable;
uniform sampler2D rear_field:filter_linear,repeat_disable;
uniform sampler2D front_field:filter_linear,repeat_disable;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
uniform sampler2D relief_mask:filter_linear,repeat_disable;
uniform bool relief_active=false;
uniform vec3 eye=vec3(0.,0.,8.);
uniform vec3 right=vec3(1.,0.,0.);
uniform vec3 up=vec3(0.,1.,0.);
uniform vec3 back=vec3(0.,0.,1.);
uniform float tan_half=.3939;
uniform vec2 plane_size=vec2(10.66,6.);
uniform float aspect=1.777778;
uniform vec2 uv_x=vec2(1500.,0.);
uniform vec2 uv_y=vec2(0.,750.);
uniform vec2 uv_origin=vec2(-200.,0.);
uniform bool field_active=false;
uniform vec2 subject=vec2(.5);
uniform float clock=0.;
uniform float age=-10.;
uniform float column=0.;
uniform float critical=0.;
uniform float hush=0.;
uniform float scope=1.;
uniform float cinema=0.;
uniform float pinch=0.;
uniform float compression=0.;
uniform float fissure=0.;
uniform float launch_age=-20.;
uniform float jet=0.;

vec2 clipuv(vec2 uv){return clamp(uv,vec2(.0005),vec2(.9995));}
vec2 plane_uv(vec2 uv){
 vec2 ndc=(uv-vec2(.5))*vec2(2.,-2.);
 vec3 ray=right*(ndc.x*tan_half*aspect)+up*(ndc.y*tan_half)-back;
 vec3 hit=eye-ray*(eye.z/min(ray.z,-.001));
 return vec2(.5)+hit.xy/plane_size*vec2(1.,-1.);
}
vec3 scene_sample(vec2 uv){
 vec2 p=clipuv(uv);
 vec3 c=texture(scene_tex,p).rgb*(1.-hush*.88);
 if(field_active){
  vec2 world=uv_origin+uv_x*p.x+uv_y*p.y;
  vec2 board=(world+vec2(200.,0.))/vec2(1500.,750.);
  float inside=float(all(greaterThanEqual(board,vec2(0.)))&&all(lessThanEqual(board,vec2(1.))));
  float gate=inside*(1.-texture(platform_tex,clipuv(board)).a*.98);
  if(relief_active)gate=1.-texture(relief_mask,p).a*.98;
  vec4 r=texture(rear_field,clipuv(uv));
  vec4 f=texture(front_field,clipuv(uv));
  // The transparent spatial renders retain their actual alpha coverage.
  c=c*(1.-r.a*gate)+r.rgb*gate;
  c=c*(1.-f.a)+f.rgb;
 }
 return c;
}
float luma(vec3 v){return dot(v,vec3(.2126,.7152,.0722));}
void fragment(){
 vec2 uv=SCREEN_UV;
 vec2 d=(uv-subject)*vec2(aspect,1.);
 float r=length(d);
 vec2 dir=normalize(d+vec2(.00001))/vec2(aspect,1.);
 float a=max(age,0.);
 float born=step(0.,age);
 float local=exp(-dot(d/vec2(.90,.61),d/vec2(.90,.61)));
 float mask=mix(local,.90+.10*local,scope);
 float front=exp(-pow((r-(.06+a*1.62))/(.052+a*.018),2.))*born*exp(-a*2.65);
 float shock=born*exp(-a*8.0);
 float overload=column*critical*(1.-hush)*(1.-born);
 // Short, radial refraction confined to the traversing front. No smear blanket.
 float focus=exp(-r*r/0.06)*compression*(1.-smoothstep(-.1,.2,launch_age));
 float gate=step(0.,launch_age)*exp(-max(0.,launch_age)*5.0);
 vec2 p=uv+dir*(focus*.019+pinch*.032*local)-dir*(front*.014+shock*.012+gate*.022)*mask;
 vec2 split=dir*(front*.005+shock*.008)*mask;
 vec3 c=scene_sample(p);
 if(front+shock>.008){
  c.r=scene_sample(p+split).r;
  c.b=scene_sample(p-split).b;
 }
 // Scatter only from pixels that are actually hot in the spatial scene.
 float scattering=overload*.24+shock*.48+front*.21;
 if(scattering>.005){
  vec3 bloom=vec3(0.);
  for(int i=1;i<=4;i++){
   float k=float(i);
   vec2 shift=dir*(.0025+.004*shock)*k;
   bloom+=max(scene_sample(p-shift)-.70,0.)*(1.-k*.16);
  }
  c+=bloom*scattering*mask;
 }
 // Background was darkened before the energy-field composite.
 float flash=born*exp(-max(0.,a-.0667)*6.0)*step(.061,a);
 float first_flash=step(0.,launch_age)*exp(-max(0.,launch_age)*6.5)*.95;
 float gain=1.+overload*.35*local+flash*(11.+6.*local)*mask+first_flash*10.*local;
 vec3 linear=pow(max(c,vec3(0.)),vec3(2.2));
 vec3 exposed=pow(max(vec3(0.),vec3(1.)-exp(-linear*gain)),vec3(.45455));
 c=mix(c,exposed,clamp(overload*.45+flash+first_flash,0.,1.));
 // Two impact frames: the silhouette and high-energy boundaries come from
 // the actual scene and 3D objects, not manually drawn shock lines.
 float impact=born*(1.-step(.067,a));
 if(impact>.0){
  vec2 stretch=uv-dir*r*.12*mask;
  float grey=luma(scene_sample(stretch));
  float edge=abs(grey-luma(scene_sample(stretch+vec2(.002,0.))))
   +abs(grey-luma(scene_sample(stretch+vec2(0.,.003))));
  float ink=smoothstep(.36,.72,grey)+smoothstep(.07,.23,edge)*.67;
  float hot=1.-smoothstep(.018,.067,r);
  vec3 bw=mix(vec3(.005,.004,.008),vec3(.96,.98,1.),max(clamp(ink,0.,1.),hot));
  c=mix(c,bw,impact*mask);
 }
 c=clamp(c,0.,1.);
 float bar=.043*cinema;
 if(uv.y<bar||uv.y>1.-bar)c=vec3(.006,.007,.011);
 COLOR=vec4(c,1.);
}
