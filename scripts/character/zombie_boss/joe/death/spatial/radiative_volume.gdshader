shader_type spatial;
render_mode unshaded,cull_front,blend_mix,depth_draw_never,shadows_disabled,fog_disabled;
uniform sampler2D density_atlas:filter_linear,repeat_disable;
uniform float clock=0.;
uniform float age=-10.;
uniform float column=0.;
uniform float hush=0.;
uniform float scope=1.;
uniform bool rear=false;
// The atlas has twice the original horizontal pixel count. The camera retains
// its original vertical FOV, so the native projection occupies exactly half
// the NDC width. Offset it into its respective depth tile.
uniform bool packed_depth=false;
uniform int sample_count=64;
varying vec3 local_surface;
varying vec3 local_eye;
void vertex(){
 local_surface=VERTEX;
 local_eye=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
 POSITION=PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.);
 if(packed_depth)POSITION.x+=(rear?-.5:.5)*POSITION.w;
}
vec2 atlas_uv(float z,vec2 xy){
 return (vec2(mod(z,8.),floor(z/8.))*68.+vec2(2.5)+fract(xy)*64.)/544.;
}
vec3 medium_noise(vec3 p){
 float z=fract(p.z)*64.;float k=floor(z);
 return mix(texture(density_atlas,atlas_uv(k,p.xy)).rgb,
 texture(density_atlas,atlas_uv(mod(k+1.,64.),p.xy)).rgb,fract(z));
}
#include "res://scripts/character/zombie_boss/joe/death/spatial/compression_medium.gdshaderinc"
// 乔的能量由钴蓝壳、冰蓝切面与白炽核心构成。黑焰以实质消光截断后方辐射。
const vec3 SOOT=vec3(.0006,.0011,.0030);
const vec3 COBALT=vec3(.009,.045,.60);
const vec3 ARC_BLUE=vec3(.036,.40,1.65);
const vec3 ICE=vec3(.55,1.53,2.24);
const vec3 WHITE_HOT=vec3(2.55,2.91,3.0);

// 一片沿自身骨架翻卷的黑火。宽根、偏向一侧的倒钩、被撕掉的内侧和狭尖末端均为真实体积轮廓。
vec4 black_flame(vec3 pos,vec2 axis,float height,float breadth,float bow,float seed,float time){
 float axial=dot(pos.xy,axis); // 从火根到尖端的纵向距离。
 float u=axial/height; // 每舌各自的归一高度。
 if(u<0.||u>1.)return vec4(0.);
 float lateral=dot(pos.xy,vec2(-axis.y,axis.x)); // 明显在火舌支撑范围外的采样不必计算卷曲。
 if(abs(lateral)>abs(bow)*1.45+breadth*1.8||abs(pos.z)>154.)return vec4(0.);
 float advect=time*(2.0+seed*.24)-u*(5.6+seed*.53); // 一次鼓动从根部传向尖端。
 float arch=sin(3.14159*u); // 中段向外翻开，顶部向内回钩。
 float tip=1.-u; // 走向火尖时截面逐渐收窄。
 float wobble=sin(advect)+.42*sin(advect*1.79+1.1*seed); // 两个不同尺度的风压起伏。
 float centre=bow*(arch*.90-u*u*.42)+breadth*.27*arch*wobble; // 弓起的外腹和折回的钩尖。
 float c=lateral-centre; // 到火舌脊线的侧向距离。
 float width=breadth*(.39+arch)*sqrt(tip)*(.91+.14*wobble); // 近端厚实，远端具体削尖。
 if(abs(c)>width*1.82+5.)return vec4(0.);
 float forward=pos.z-(arch*(16.+8.*seed)+c*.39); // 尖端向近景翘出的厚度轴。
 float deep=1.-smoothstep(13.+width*.15,28.+width*.49,abs(forward)); // 低步数仍能命中的实体厚度。
 // Both hull and curled multiply deep. A zero cross section emits nothing.
 if(deep==0.)return vec4(0.);
 float n=c/max(1.,width); // 归一化侧向位置。
 float hull=(1.-smoothstep(.83,1.05,abs(n)))*deep*smoothstep(0.,.11,u);
 float gouge=length(vec2((u-.69)/.265,(n-.72-.23*wobble)/.68)); // 从内缘咬出的逆卷空腔。
 hull*=smoothstep(.75,1.06,gouge); // 裂口内没有黑色薄膜，后方亮壁会透出来。
 float eyelet=length(vec2((u-.39-.026*seed)/.183,(n-.16-.21*wobble)/.83)); // 另一处贯穿火腹的开口，随气流偏转。
 hull*=smoothstep(.68,1.0,eyelet);
 float fork_line=n+.20-.33*sin(advect*.73+seed)-1.34*(u-.66); // 裂纹从火腹向外跑，拆成异向双尖。
 float split=smoothstep(.54,.70,u); // 使短尖自中段起才与长尖分开。
 hull*=mix(1.,smoothstep(.11,.30,abs(fork_line)),split);
 hull*=1.-smoothstep(.79,.94,u)*smoothstep(.09,.29,fork_line); // 相邻火尖有不同长度。
 float drift_side=n+1.22+.31*sin(advect*1.21+seed); // 剥离的小卷片顺着主焰脊线飞出。
 float curled=(1.-smoothstep(.035,.19,abs(drift_side)))*smoothstep(.36,.52,u)
              *(1.-smoothstep(.77,.93,u))*deep; // 卷片与母体之间留有空气，不依赖粒子。
 hull=max(hull,curled);
 float lips=(1.-smoothstep(.018,.14,abs(n+.86)))*smoothstep(.20,.82,u); // 仅迎着核心一侧有冷白逆光。
 float tip_light=gaussian((gouge-1.05)/.105)*smoothstep(.54,.82,u); // 裂尖偶尔返蓝。
 float sigma=hull*(11.+4.*arch); // 高吸收，得到乌黑火焰的大形而非灰色线条。
 float crease=n*.67+forward/(38.+width)*.42+.21*wobble+.095*sin(u*21.-time*4.+seed); // 顺风折面横过黑焰的近侧。
 float steel=smoothstep(.28,.58,crease)*(1.-smoothstep(.88,1.23,crease)); // 只点亮朝向白核的钢蓝小平面。
 float inside_rim=gaussian((eyelet-.97)/.12)*smoothstep(.26,.59,crease+.4); // 洞口只亮能体朝向的一侧。
 vec3 light=sigma*mix(SOOT,vec3(.018,.050,.106),steel)+
            (ARC_BLUE*lips*2.8+ICE*(tip_light*.88+inside_rim*.65)+ARC_BLUE*curled*.85)*hull;
 return vec4(light,sigma);
}

// 胸口顶出一整块折裂的蓝白能壁。左右外缘由不同尺度的深凹与翻片组成，断面随压力移动。
vec4 axial_medium(vec3 p,float power){
 vec3 v=p/scope; // 胸前局部坐标。
 float opening=smoothstep(0.,.44,launch_age); // 初生阶段逐渐抬起实体和黑焰。
 float top=46.+800.*reach_fraction; // 向上推进的顶冠。
 float floor_y=-36.-171.*reach_fraction; // 根部在脚下反冲消失。
 if(v.y<floor_y||v.y>top||abs(v.z)>386.)return vec4(0.);
 float t=max(0.,launch_age); // 各层随音轨发力点同步。
 float h=max(v.y,0.); // 地面以上才向左翻卷。
 float rise=h/(h+109.); // 近胸段集中，高处向两侧顶开。
 float gust=sin(t*2.41-h*.0069)+.47*sin(t*4.07-h*.014+.56); // 两道不等长的大涌浪。
 float cap=(1.-smoothstep(top*.83,top,v.y))*smoothstep(floor_y,floor_y+max(23.,-floor_y*.45),v.y);
 if(cap==0.)return vec4(0.); // Both axial wall and fire are multiplied by cap.
 float crown_width=(35.+167.*rise+34.*smoothstep(108.,397.,h))*(.84+.16*opening)*(1.+.15*stress+.16*jet);
 float centre=-h*(.27+.21*rise)-34.*rise-.14*max(0.,-v.y)+gust*rise*12.; // 顶部朝左上挑开。
 float nx=(v.x-centre)/crown_width; // 切面横坐标。
 float nz=(v.z-17.*rise)/(crown_width*.80); // 深度与高度共同决定可见断面。
 vec4 body=vec4(0.);
 if(abs(nx)<1.52&&abs(nz)<1.48){
  vec3 grain=medium_noise(vec3(v.y*.0031-t*.46,nx*.24+.13,nz*.21+.38)); // 大断面共享的材料流向。
  vec3 granular=medium_noise(vec3(v.y*.0182-t*1.32,nx*.69+.36,nz*.54+.25)); // 较细的片间电浆，限定在主能壁内采样。
  float fold=sin(v.y*.0094-t*2.55+.55)+.46*sin(v.y*.021-t*3.71); // 半幅尺度的折叠。
  float profile=max(abs(nx)*.87+abs(nz)*.43,abs(nz)*.92+abs(nx)*.20); // 两组大斜面相交，形成真正棱体。
  float edge=1.+.11*fold+.13*(grain.r-.5)-.11*nx*nz; // 凹凸轮廓相连，高处仍读成一整片蓝壁。
  float matter=(1.-smoothstep(edge-.077,edge+.045,profile))*cap;
  float bite=length(vec2((nx+.85-.13*gust)/.57,(v.y-(141.+31.*gust))/93.)); // 侧壁第一处撕开的大口。
  float upper_bite=length(vec2((nx-.95+.10*fold)/.49,(v.y-305.-39.*gust)/108.)); // 另一侧更高的翻片，与前者错开。
  matter*=smoothstep(.71,1.04,bite)*smoothstep(.68,1.04,upper_bite);
  float plane=nx+.31*nz+.135*fold+.16*(grain.g-.50); // 在偏心截面上受光。
  float pressure=smoothstep(-.4,.85,gust+.5*stress);
  float cobalt_face=smoothstep(.12,.69,plane);
  float white_face=smoothstep(-.64,-.46,plane)*(1.-smoothstep(-.08,.17,plane)); // 白热大切面，两侧以钴蓝厚面支撑。
  float shear=abs(plane-.27-.17*smoothstep(.25,.71,grain.r)); // 断裂的亮刃，而非均匀平行装饰线。
  float crack=gaussian(shear/.061)*smoothstep(.15,.64,grain.g+.27*pressure);
  float furnace=gaussian(v.y/73.)*gaussian(nx/.63); // 明确落在乔胸前的发火点。
  vec3 pigment=mix(ARC_BLUE*.68,COBALT*.61,cobalt_face);
  pigment=mix(pigment,ICE,white_face*(.77+.17*pressure));
  pigment+=WHITE_HOT*(white_face*.72+crack*.66+furnace*(.53+.45*jet));
  float offset_core=gaussian((plane+.31+.12*fold)/.23)*gaussian((v.y-158.-34.*gust)/114.); // 偏心致密的钴蓝内核镶在宽白断面上。
  float cut_line=plane+.26+.14*fold-.20*smoothstep(.31,.64,grain.r)+.071*(granular.g-.5); // 受剪后错开的一道不规则内裂。
  float cut_mask=smoothstep(.23,.60,grain.g+.34*granular.r)*smoothstep(18.,68.,v.y); // 裂纹仅在局部硬面露出。
  float broken=(1.-smoothstep(.031,.096,abs(cut_line)))*cut_mask; // 粗细错开的高对比内切口。
  float scurf=smoothstep(.53,.77,granular.r+.15*grain.r)*(1.-smoothstep(.12,.31,abs(plane+.59))); // 一侧大亮面边缘咬出电离纹理。
  pigment=mix(pigment,vec3(.016,.14,.80),.74*offset_core);
  pigment=mix(pigment,vec3(.005,.037,.16),broken*.94);
  pigment+=ICE*gaussian((cut_line+.092)/.033)*cut_mask*.79+ARC_BLUE*scurf*1.07;
  float sigma=matter*(3.75+1.55*cobalt_face); // 壁厚和近背面的可见深度。
  body=vec4(pigment*sigma,sigma);
 }
 // 四片黑焰从不同高度、深度与方向剥出，根部包住能壁，两侧与尖端都留有真正的空气。
 vec4 fire=black_flame(v-vec3(-75.,-55.,48.),vec2(-.847,.532),338.,35.,-62.,.3,t);
 fire+=black_flame(v-vec3(83.,-84.,70.),vec2(.368,.930),285.,48.,-88.,1.7,t);
 fire+=black_flame(v-vec3(-129.,39.,63.),vec2(-.419,.908),303.,43.,76.,3.2,t);
 fire+=black_flame(v-vec3(47.,4.,-42.),vec2(.730,.683),199.,35.,-47.,4.6,t);
 // 从右侧翻出缺口，把胸前喷点与肩颈上方分开。按脚点平面回投，使不同景深的焰片在同一开口里折走。
 vec3 ray=v-local_eye/scope; // 当前采样到相机的同一直线。
 vec2 on_actor=v.xy-ray.xy*v.z/min(-.01,ray.z); // 回投到乔胸前的原平面。
 float neckline=on_actor.y-63.-.21*(on_actor.x-21.); // 从衣领朝右上接到外部空气的开口脊线。
 float opening_side=smoothstep(-22.,21.,on_actor.x)*(1.-smoothstep(65.,138.,on_actor.x)); // 衣领至近侧手臂的保护宽度。
 float collar=smoothstep(.35,.91,t)*opening_side*(1.-smoothstep(26.,67.,abs(neckline))); // 保留首击，持续段露出肩颈。
 return (body*(1.-.96*collar)+fire*opening*cap*(1.-collar))*power;
}

// 开闸冲击从核心向左推出翻裂的大型斜锋，前面冷白、背面浓黑。随前缘经过，不在场中留下圆环。
vec4 launch_wave(vec3 p){
 if(launch_age<0.||launch_age>1.20)return vec4(0.);
 vec3 v=p/scope; // 从胸口量出的爆风路径。
 float a=launch_age;
 float head=37.+706.*(1.-exp(-a*4.64)); // 向左领先的一面。
 float side=v.y-.16*v.x+.27*v.z; // 斜锋沿桥面倾起。
 float span=36.+222.*(1.-exp(-a*3.71)); // 展宽而非化成线束。
 if(abs(side)>span||abs(v.z)>192.)return vec4(0.);
 float u=side/span; // 斜面上的位置。
 float front=-v.x-head+span*(.53*abs(u)+.37*u*u)+.21*v.z; // 两组曲率构成偏斜前锋。
 float tear=abs(u-.19-.13*v.z/192.); // 断口隔开前后两瓣。
 float slab=(1.-smoothstep(9.,48.,abs(front)))*smoothstep(.06,.24,tear);
 float edge=gaussian((front-18.)/10.); // 高压迎面一线逆光。
 float depth=1.-smoothstep(44.,150.,abs(v.z+side*.31-33.)); // 蓝白面与黑影在深度上分开。
 float rise=(1.-smoothstep(.57,1.2,a))*(1.-smoothstep(.63,1.,abs(u)))*depth;
 float shade=smoothstep(-14.,6.,front);
 float sigma=slab*rise*(4.+5.*(1.-shade));
 return vec4(sigma*mix(SOOT,ARC_BLUE,shade*.81)+WHITE_HOT*edge*rise*5.,sigma);
}

// 主爆是从爆心向外跑开的碎裂冲击壳。前后两面均敞口；几帧之后穿过中心的射线直接回到桥上。
vec4 shock_medium(vec3 p,float t,float env){
 float R=(83.+551.*(1.-exp(-t*2.8))+195.*t)*scope; // 与射线包围体同步的前缘半径。
 vec3 centre=vec3(-.25,.075,0.)*(R-83.*scope); // 主前缘朝左上撞出。
 vec3 q=(p-centre)/R; // 位于爆心附近的规范化空间。
 float depth=q.z; // 保持一张有前后厚度的开口壳，禁止前后盖板重新遮住中心。
 if(abs(depth)>.61)return vec4(0.);
 vec2 plane=vec2(q.x*.87+.13*depth,q.y*1.09+.17*q.x-.22*depth); // 掠过桥面的斜向冲击面。
 float r=length(plane); // 场地表面到前缘的径向距离。
 float hollow=smoothstep(.10,.36,t); // 约三分之一秒后中心整段透空。
 float aperture=.16+.47*hollow; // 空心下限。
 if(r<aperture-.11||r>1.49){
  if(t>=.31||r>1.)return vec4(0.);
 }
 vec2 dir=plane/max(.001,r); // 确定不同推进方向的裂瓣。
 // The envelope core is exactly zero after .31 s. Outside the widest
 // possible shell/fang (including the full noise range), the integral is zero.
 float cleft=smoothstep(.79,.975,dot(dir,vec2(-.76,.65)));
 float jut=smoothstep(.68,.97,dot(dir,vec2(-.93,-.37)));
 float outline_base=1.+.17*dir.x*dir.y+.11*abs(dir.y)-.13*dir.x+.10*jut-.155*cleft;
 if(t>=.31 && (r-outline_base<-.4151 || r-outline_base>.2251))return vec4(0.);
 vec3 grain=medium_noise(vec3(dir*.32+plane*.11,depth*.31+t*.065)); // 外锋各大切面使用同一密度纹理。
 float plate=dir.y+.42*dir.x+.22*(grain.r-.5); // 斜向撞击留下的大块剪切区。
 float outline=1.+.17*dir.x*dir.y+.11*abs(dir.y)-.13*dir.x+.13*(grain.r-.5);
 outline+=.10*jut-.155*cleft;
 float dist=r-outline; // 当前碎瓣相对活动最前缘的位置。
 float thickness=.15+.13*smoothstep(-.43,.69,-dir.x+.57*dir.y); // 各个方向宽窄错开。
 float flank=smoothstep(-thickness-.05,-thickness+.06,dist)*(1.-smoothstep(-.018,.072,dist)); // 只在移动前缘积分质量。
 float section=depth-.14*dir.x+.23*dir.y+.36*dist; // 破裂截面的真实纵深。
 float slab=1.-smoothstep(.14,.36,abs(section)); // 拒绝填满视锥的雾墙。
 float fracture=1.-smoothstep(.045,.24,abs(plate+.11+.13*depth)); // 被撕掉的一道大型空隙。
 float fracture2=1.-smoothstep(.023,.16,abs(plate-.67+.19*dir.x)); // 错位的第二道空隙。
 float sector=1.-.99*max(fracture,fracture2);
 float behind=smoothstep(aperture,aperture+.16,r); // 穿空之后桥面与角色完整回显。
 float mass=flank*slab*sector*behind;
 float ink=smoothstep(-.69,-.15,plate)+.54*smoothstep(.38,.70,plate); // 以接近黑色的大斜锋承托受光面。
 ink=clamp(ink,0.,1.);
 float face=smoothstep(-thickness*.83,-thickness*.21,dist+.11*section); // 折裂正面露出冷蓝。
 float lip=gaussian((dist+.043+.061*dir.y)/.048)*(.43+.57*smoothstep(-.31,.52,-dir.x)); // 单侧冷白前刃。
 vec3 color=mix(COBALT,SOOT,ink*(1.-face*.79)); // 黑锋的影面与钴蓝剖面。
 color+=ICE*face*(.42+.58*(1.-ink))+WHITE_HOT*lip*(.72+.28*grain.g);
 float sigma=mass*(5.6+3.2*ink);
 float fang_line=abs(dir.y-.24*dir.x+.32*(r-outline)+.12*(grain.r-.5)); // 从主前缘斜插出去的一枚乌黑断锋。
 float fang_tip=r-outline; // 断片相对原冲击锋的位置。
 float fang_width=mix(.16,.025,smoothstep(-.23,.14,fang_tip)); // 前端收成不对称尖刃。
 float fang=(1.-smoothstep(.48*fang_width,fang_width,fang_line))*smoothstep(-.35,-.20,fang_tip)
            *(1.-smoothstep(.07,.16,fang_tip))*smoothstep(.23,.76,-dir.x)*slab*behind;
 float fang_ink=fang*12.; // 深斜锋扫过后同样完全透空。
 vec3 fang_light=fang_ink*SOOT+ARC_BLUE*fang*gaussian((fang_line-.73*fang_width)/.020)*1.8;
 float core=gaussian(r/.29)*gaussian(depth/.31)*(1.-smoothstep(.09,.31,t)); // 只有开爆的前几帧保留实体白核。
 return vec4(color*sigma+fang_light+WHITE_HOT*core*13.,sigma+fang_ink+core*.94)*env;
}
void fragment(){
 // The proxy may straddle the tile boundary. Neither depth integral may
 // contaminate the adjacent tile, including during the wide blast.
 if(packed_depth && ((rear && SCREEN_UV.x>=.5)||(!rear && SCREEN_UV.x<.5)))discard;
 bool blasting=age>=0.;
 float power=column*(1.-hush);
 if(blasting)power=0.;
 float envelope=blasting?exp(-age*.63)*(1.-smoothstep(2.25,3.65,age)):0.;
 float charge=(.3*draw_amount+compression)*(1.-smoothstep(-.12,.18,launch_age))+final_charge*(1.-smoothstep(-.28,.02,age));
 bool wave_active=launch_age>=0.&&launch_age<1.2;
 if(power<.003&&envelope<.003&&charge<.003&&!wave_active)discard;
 vec3 ro=local_eye;vec3 rd=normalize(local_surface-local_eye);
 vec3 lo=vec3(1.e6),hi=vec3(-1.e6);
 if(power>.003){
  float height=46.+800.*reach_fraction; // 持续上掀的顶冠。
  float width=180.+301.*reach_fraction; // 松开的环和核心的最大横向余量。
  lo=vec3(-.55*height-width,-36.-171.*reach_fraction,-386.)*scope;
  hi=vec3(width,height,386.)*scope;
 }
 if(charge>.003){lo=min(lo,vec3(-440.,-440.,-440.)*scope);hi=max(hi,vec3(440.)*scope);}
 if(wave_active){
  float head=37.+706.*(1.-exp(-launch_age*4.64)); // 与开闸斜锋同步推进。
  float span=36.+222.*(1.-exp(-launch_age*3.71)); // 此刻锋面半宽。
  float min_x=-head-104.; // 包含尖端的厚度及深度倾角。
  float max_x=-head+.90*span+104.; // 背向翻片的最远横坐标。
  lo=min(lo,vec3(min_x,.16*min_x-span-53.,-192.)*scope);
  hi=max(hi,vec3(max_x,.16*max_x+span+53.,192.)*scope);
 }
 if(blasting){
  float radius=(83.+551.*(1.-exp(-age*2.8))+195.*age)*scope; // 与最终壳层相同的三轴尺寸和偏心。
  vec3 spread=vec3(radius*1.81,radius*1.54,radius*.62); // 无前后盖的碎裂壳只占有限纵深。
  vec3 shift=vec3(-.25,.075,0.)*(radius-83.*scope);
  lo=min(lo,shift-spread);hi=max(hi,shift+spread);
 }
 if(rear)hi.z=0.;else lo.z=0.;
 vec3 safe_rd=vec3(abs(rd.x)<.00001?.00001:rd.x,abs(rd.y)<.00001?.00001:rd.y,abs(rd.z)<.00001?.00001:rd.z);
 vec3 t0=(lo-ro)/safe_rd,t1=(hi-ro)/safe_rd;
 vec3 entry=min(t0,t1),leave=max(t0,t1);
 float start=max(0.,max(entry.x,max(entry.y,entry.z)));
 float finish=min(leave.x,min(leave.y,leave.z));
 if(finish<=start)discard;
 float delta=(finish-start)/float(sample_count);
 float scale=blasting?max(100.,(83.+551.*(1.-exp(-age*2.8))+195.*age)*scope):max(50.,scope*110.);
 float ds=delta/scale;
 // 等距步进会在掠射的黑焰切口上压出梳齿。每条像素射线在自己的步区内固定错开，
 // 近远两张图使用同一个像素格，静止画面也不会因为时间噪声而闪动。
 vec2 texel=floor(FRAGCOORD.xy)-vec2(packed_depth&&!rear?VIEWPORT_SIZE.x*.5:0.,0.);
 float stratum=.08+.84*fract(52.9829189*fract(dot(texel,vec2(.06711056,.00583715))));
 vec3 L=vec3(0.);float trans=1.;
 float empty_attenuation=exp(-.00001*ds); // Same original extinction floor for empty steps.
 for(int j=0;j<64;j++){
  if(j>=sample_count)break;
  vec3 p=ro+rd*(start+(float(j)+stratum)*delta);
  vec4 sample_value=vec4(0.);
  if(power>.003)sample_value=axial_medium(p,power);
  if(charge>.003)sample_value+=compression_medium(p);
  if(wave_active)sample_value+=launch_wave(p);
  if(blasting&&envelope>.003)sample_value+=shock_medium(p,age,envelope);
  if(all(equal(sample_value,vec4(0.)))){
   trans*=empty_attenuation;
   if(trans<.008)break;
   continue;
  }
  float k=max(.00001,sample_value.a);
  float attenuation=exp(-k*ds);
  L+=trans*sample_value.rgb*((1.-attenuation)/k);
  trans*=attenuation;
  if(trans<.008)break;
 }
 vec3 rgb=vec3(1.)-exp(-max(L,vec3(0.))*1.70);
 float opacity=max(1.-trans,max(rgb.r,max(rgb.g,rgb.b)));
 if(opacity<.004)discard;
 ALBEDO=clamp(rgb/max(opacity,.00001),vec3(0.),vec3(1.));
 ALPHA=clamp(opacity,0.,1.);
}
