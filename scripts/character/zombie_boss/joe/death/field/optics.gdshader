// Project the actual arena plane and both spatial renders through one camera.
// The final optical response never supplies the main explosion's geometry.
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_tex:hint_screen_texture,filter_linear,repeat_disable;
uniform sampler2D volume_field:filter_linear,repeat_disable;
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
// 与乔的原生身体同步的黑白接触帧强度。
uniform float strike_ink=0.;

// 裂口主轴以画面高度为单位，指向胸口左上方；向右下方只保留短反冲。
const vec2 FAULT_AXIS=vec2(-.889,-.458);
// 裂缘法线，同时用于两侧图像滑移与色散。
const vec2 FAULT_NORMAL=vec2(.458,-.889);

vec2 clipuv(vec2 uv){return clamp(uv,vec2(.0005),vec2(.9995));}
vec2 plane_uv(vec2 uv){
 vec2 ndc=(uv-vec2(.5))*vec2(2.,-2.);
 vec3 ray=right*(ndc.x*tan_half*aspect)+up*(ndc.y*tan_half)-back;
 vec3 hit=eye-ray*(eye.z/min(ray.z,-.001));
 return vec2(.5)+hit.xy/plane_size*vec2(1.,-1.);
}
// Clamp at each tile's texel centres, exactly as the original separate
// clamp-to-edge textures. Prevent bilinear sampling across the depth seam.
vec4 volume_sample(vec2 uv,bool rear){
 vec2 size=vec2(textureSize(volume_field,0))*vec2(.5,1.);
 vec2 p=clamp(clipuv(uv),vec2(.5)/size,vec2(1.)-vec2(.5)/size);
 return texture(volume_field,vec2(p.x*.5+(rear?0.:.5),p.y));
}
// 画面曝光只求一次；后面的折射和色散采样沿用同一像素的光圈。
float scene_exposure(vec2 dist){
 float black=mix(exp(-dot(dist/vec2(.48,.42),dist/vec2(.48,.42))),1.,step(.9,scope));
 // 收光时保住爆心周围脸部和胸甲的中间调，使停顿里仍能辨认角色。
 float portrait=exp(-dot(dist-vec2(0.,-.06),dist-vec2(0.,-.06))/.041);
 // 拉低远处炉壁的环境曝光，与随后合成的电弧及电环形成景深层次。
 float surround=smoothstep(.16,.82,length(dist)); // 从人物近旁向场外过渡。
 float adaptation=scope*(1.-smoothstep(-.1,.45,age))*(compression*.17+column*.15);
 return (1.-hush*(.89-.47*portrait)*black)*(1.-surround*adaptation);
}
vec3 scene_sample(vec2 uv,float exposure,float incident){
 vec2 p=clipuv(uv);
 vec3 c=texture(scene_tex,p).rgb*exposure;
 if(field_active){
  float copper=smoothstep(.009,.22,c.r-c.b*.85); // 仅改变炉壁和金属暖反光，乔的蓝白衣甲保留原色。
  c=mix(c,c*vec3(.63,.77,.96)+vec3(.034,.073,.16)*max(c.r,c.g),incident*copper);
  vec2 world=uv_origin+uv_x*p.x+uv_y*p.y;
  vec2 board=(world+vec2(200.,0.))/vec2(1500.,750.);
  float inside=float(all(greaterThanEqual(board,vec2(0.)))&&all(lessThanEqual(board,vec2(1.))));
  float gate=inside*(1.-texture(platform_tex,clipuv(board)).a*.98);
  if(relief_active)gate=1.-texture(relief_mask,p).a*.98;
  vec4 r=volume_sample(uv,true);
  vec4 f=volume_sample(uv,false);
  // The transparent spatial renders retain their actual alpha coverage.
  c=c*(1.-r.a*gate)+r.rgb*gate;
  c=c*(1.-f.a)+f.rgb;
 }
 return c;
}
float luma(vec3 v){return dot(v,vec3(.2126,.7152,.0722));}

// 读取真正的栈桥与人物轮廓，以开闸的白底剪影、终爆的黑底底片分别定格两次重拍。
vec3 impact_print(vec2 p,vec2 texel,float seam,float along,float terminal){
 float density=luma(texture(scene_tex,clipuv(p)).rgb); // 实景明暗；身体着色器在同一时刻压出实黑。
 float rim=abs(density-luma(texture(scene_tex,clipuv(p+texel*vec2(2.,-1.))).rgb)); // 对角刻线与透视方向相交。
 float paper=smoothstep(.019,.145,density)*(1.-smoothstep(.055,.26,rim)*.81); // 金属有亮面、蚀刻纹和真正的暗部。
 float fracture=(1.-smoothstep(.003,.012,abs(seam)))*smoothstep(-.15,.04,along); // 从爆心直达外框的一条主裂边。
 float positive=max(fracture,paper); // 开闸时让黑色手臂在亮底上撑开。
 float negative=max(fracture,max(1.-paper,smoothstep(.07,.27,rim))); // 终爆时人物与断面反白。
 return mix(vec3(.005,.010,.019),vec3(.962,.989,1.),mix(positive,negative,terminal));
}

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
 float along=dot(d,FAULT_AXIS); // 距胸腔的轴向距离，以屏幕高度为单位。
 float seam=dot(d,FAULT_NORMAL); // 原始裂缝两侧的有符号距离。
 float fracture=max(gate,shock); // 仅在两个破裂瞬间扭开实际绘图。
 if(fracture>.009){
  float fault_jag=(abs(fract(along*5.9+.31)-.5)-.25)*.046+(abs(fract(along*18.3)-.5)-.25)*.016; // 空间固定的两级折线。
  seam+=fault_jag*smoothstep(.0,.16,abs(along));
  float bank=floor(seam*46.); // 将裂口附近的实景剖成大小不一的片层。
  float grain=fract(sin(bank*73.7+19.)*17365.43); // 同一片层在整个释放期间保持同一身份。
  float corridor=exp(-abs(seam)*4.7)*mix(.32,1.,smoothstep(-.22,.08,along)); // 主裂痕向左上延伸，反向断口较短。
  float shear=(sign(seam)*.038+step(.64,grain)*(.026+.09*grain))*corridor*fracture*mask;
  p+=(FAULT_AXIS*shear+FAULT_NORMAL*sign(seam)*.012*fracture*corridor)/vec2(aspect,1.);
  split+=FAULT_AXIS*fracture*(.004+.013*corridor)*mask/vec2(aspect,1.);
 }
 float exposure=scene_exposure(d); // 炉膛原画曝光，独立于自发光体积。
 float incident=clamp(column*(1.-hush)*.90+born*exp(-a*1.7),0.,1.); // 巨壁照亮时降低暖色炉光，波过后恢复。
 vec3 c=scene_sample(p,exposure,incident);
 if(front+fracture>.008){
  c.r=scene_sample(p+split,exposure,incident).r;
  c.b=scene_sample(p-split,exposure,incident).b;
 }
 // Scatter only from pixels that are actually hot in the spatial scene.
 float scattering=overload*.24+shock*.48+front*.21;
 if(scattering>.005){
  vec3 bloom=vec3(0.);
  for(int i=1;i<=4;i++){
   float k=float(i);
   vec2 shift=dir*(.0025+.004*shock)*k;
   bloom+=max(scene_sample(p-shift,exposure,incident)-.70,0.)*(1.-k*.16);
  }
  c+=bloom*scattering*mask;
 }
 // Background was darkened before the energy-field composite.
 float flash=born*exp(-max(0.,a-.087)*7.4);
 float first_flash=step(0.,launch_age)*exp(-max(0.,launch_age-.075)*6.8);
 // 黑白接触帧之后，先显出冰白高光，随后退回蓝黑能体和被照亮的钢桥。
 float throat=exp(-r*r/.031); // 以实际胸口投影为中心的窄曝光区。
 float corona=exp(-abs(seam)*5.)*(.28+.72*smoothstep(-.20,.10,along)); // 主要曝光沿倾斜裂缘跑出画面。
 float gain=1.+overload*.19*local+flash*(5.0+2.8*front+2.2*throat)*mask+first_flash*(2.8*local+6.*corona)*mask;
 vec3 linear=pow(max(c,vec3(0.)),vec3(2.2));
 vec3 exposed=pow(max(vec3(0.),vec3(1.)-exp(-linear*gain)),vec3(.45455));
 c=mix(c,exposed,clamp(overload*.45+flash+first_flash,0.,1.));
 float impact_age=born>.5?age:launch_age; // 最近一次冲击的光学时钟。
 float arrival=impact_age-min(r,.95)*mix(.095,.065,born); // 光幕从真实胸口扩散，外缘晚两至三帧过曝。
 float whiteout=smoothstep(.052,.115,arrival)*(1.-smoothstep(.142,.255+.035*born,arrival))*mask;
 if(whiteout>.001){
  float value=luma(c); // 钢板、铆钉和身形留下不同程度的底片。
  float highlight=smoothstep(.13,.87,value+throat*.25); // 亮面跨过白点，暗部最后才被直射光淹没。
  float transmit=mix(.73,1.,highlight); // 最深的桥底保有形状，中央爆心达到显示白。
  vec3 flare_color=mix(vec3(.30,.66,1.),vec3(.974,.995,1.),highlight);
  c=mix(c,flare_color,whiteout*transmit*mix(.88,.99,born));
 }
 // 胸口在柱体开闸、装甲开裂时留下短促的横向镜内散射，主爆后立即退掉。
 float glint=(jet*.71+pinch*.28)*(1.-born)+flash*.35;
 float streak=exp(-abs(d.y)*410.)*exp(-abs(d.x)*13.);
 c+=(1.-c)*vec3(.67,.80,1.)*(streak*glint);
 if(strike_ink>.001){
  vec3 plate=impact_print(p,SCREEN_PIXEL_SIZE,seam,along,born); // 用当前人物姿态形成黑白冲击帧。
  c=mix(c,plate,strike_ink*mask);
 }
 c=clamp(c,0.,1.);
 float bar=.043*cinema;
 if(uv.y<bar||uv.y>1.-bar)c=vec3(.006,.007,.011);
 COLOR=vec4(c,1.);
}
