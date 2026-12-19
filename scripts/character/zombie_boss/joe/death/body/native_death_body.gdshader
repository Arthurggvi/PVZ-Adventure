shader_type canvas_item;
render_mode unshaded,blend_premul_alpha;
#include "res://scripts/character/zombie_boss/joe/phase_two/joe_light.gdshaderinc"
#include "res://scripts/character/zombie_boss/joe/death/body/deform.gdshaderinc"
#include "res://scripts/character/zombie_boss/joe/death/body/fracture.gdshaderinc"
uniform sampler2D idle_art : filter_linear_mipmap, repeat_disable;
uniform sampler2D active_art : filter_linear_mipmap, repeat_disable;
uniform sampler2D flow_map : filter_linear, repeat_disable;
uniform sampler2D distances : filter_linear, repeat_disable;
uniform float pose_mix = 0.;
uniform float lean = 0.;
uniform float sink = 0.;
uniform float cloth = 0.;
varying vec2 world_pos;
varying vec4 instance_tint;
// 原画上的胸腔玻璃与单片镜共用机械传动。x 是累计轴角，y 是闭锁量，z 是喷流冲击。
uniform vec3 governor = vec3(0.);

// p 使用张臂原画的 400×600 坐标。把两个互相倾斜的金属环投影到玻璃下的半球上，
// 使前方环带遮挡内核；透明玻璃的反光与原画中的外壳一起保持静止。
vec3 chamber(vec3 paint, vec2 p, float engagement){
 vec2 local=(p-vec2(138.5,177.8))/vec2(17.8,19.7); // 胸腔在原画中向左侧身。
 float rr=dot(local,local); // 半球边缘的光学口径。
 if(rr<1.12){
  vec3 sphere=vec3(local,sqrt(max(.001,1.-rr))); // 可见半球，背面被核心遮住。
  float angle=governor.x; // 有限且连续的轴角，不随帧率叠加。
  vec3 axis_a=vec3(.85*cos(angle),.85*sin(angle),.527); // 外转子轴与观察面斜交。
  vec3 axis_b=normalize(vec3(-.72*sin(angle*.71),.81*cos(angle*.71),-.46)); // 内转子的不同传动比。
  float band_a=dot(sphere,axis_a); // 有符号距离区分倒角亮面及阴面。
  float band_b=dot(sphere,axis_b); // 第二个环在交叉处穿入第一个环的下方。
  float ring_a=1.-smoothstep(.065,.17,abs(band_a)); // 外环可见宽度。
  float ring_b=1.-smoothstep(.045,.14,abs(band_b)); // 内环更纤细。
  float filament=exp(-rr*mix(5.,17.,governor.y)); // 闭锁时将发光区域压成一点。
  vec3 cavity=mix(vec3(.026,.078,.11),paint*.56,.48); // 保留原画玻璃里的结构。
  cavity+=vec3(.10,.64,.70)*filament+vec3(.75,.55,.28)*pow(filament,5.);
  cavity=mix(cavity,mix(vec3(.08,.19,.24),vec3(.69,.92,.93),smoothstep(-.11,.07,band_b)),ring_b);
  cavity=mix(cavity,mix(vec3(.19,.12,.11),vec3(.97,.75,.42),smoothstep(-.12,.06,band_a)),ring_a);
  float spec=1.-smoothstep(.016,.19,abs(length((local+vec2(.32,.32))*vec2(.92,1.24))-.48)); // 上缘的固定玻璃反射。
  cavity+=vec3(.44,.86,.93)*(spec*.34*(1.-smoothstep(-.12,.25,local.y))+.30*governor.z*filament);
  paint=mix(paint,cavity,(1.-smoothstep(.76,1.09,rr))*engagement);
 }
 vec2 lens=(p-vec2(172.5,43.0))/vec2(6.5,7.2); // 单片镜的独立瞳孔。
 float aperture=length(lens); // 黄铜镜框在口径之外。
 if(aperture<1.){
  float pupil=1.-smoothstep(.12,.31,length(lens*vec2(1.+governor.y*2.8,1.))); // 蓄力时瞳孔纵向收窄。
  float rim=1.-smoothstep(.08,.24,abs(aperture-.66)); // 玻璃中心留出暗瞳。
  vec3 glass=paint*(1.-pupil*.91)+rim*vec3(.19,.49,.44);
  paint=mix(paint,glass,engagement*(1.-smoothstep(.78,1.,aperture)));
 }
 return paint;
}
void vertex(){VERTEX=deform_body(VERTEX);world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;instance_tint=COLOR;}
void fragment(){
 vec2 p=UV*vec2(400.,600.);
 float upper=1.-smoothstep(265.,550.,p.y);
 p.x-=lean*(580.-p.y)*upper;
 p.y-=sink*upper;
 float hem=smoothstep(275.,370.,p.y)*(1.-smoothstep(495.,570.,p.y));
 float side=smoothstep(35.,90.,abs(p.x-175.));
 p.x-=cloth*sin(p.y*.021-clock*3.6)*hem*side;
 p.x-=sin(clock*1.85)*.65*exp(-pow((p.y-170.)/92.,2.));
 vec2 uv=p/vec2(400.,600.);
 vec4 flow=(texture(flow_map,uv)-.5)*128.;
 vec2 ua=uv-flow.xy*pose_mix/vec2(400.,600.);
 vec2 ub=uv-flow.zw*(1.-pose_mix)/vec2(400.,600.);
 vec4 a=texture(idle_art,ua);
 vec4 b=texture(active_art,ub);
 float da=(texture(distances,ua).r-.5)*64.;
 float db=(texture(distances,ub).g-.5)*64.;
 float edge=mix(da,db,pose_mix);
 float alpha=smoothstep(-.7,.7,edge);
 float transfer=smoothstep(.38,.62,pose_mix);
 vec3 rgb=(a.rgb*a.a*(1.-transfer)+b.rgb*b.a*transfer)/max(.001,a.a*(1.-transfer)+b.a*transfer);
 if(pose_mix<.001){rgb=a.rgb;alpha=a.a;}
 if(pose_mix>.999){rgb=b.rgb;alpha=b.a;}
 rgb=chamber(rgb,ub*vec2(400.,600.),pose_mix*smoothstep(.08,.62,overload_heat));
 vec4 damaged=fracture_surface(vec4(rgb,alpha),ub);rgb=damaged.rgb;alpha=damaged.a;
 vec2 alpha_gradient=furnace_skill_gradient(alpha,world_pos);
 vec3 lit=joe_shade(rgb,world_pos,alpha_gradient); // 先接收舞台上的实际光线。
 vec2 source_p=ub*vec2(400.,600.); // 两个自发光部件与原画共用采样位置。
 vec2 to_eye=(source_p-vec2(172.5,43.))/vec2(8.2,8.0); // 镜片在断电时仍有余辉。
 vec2 to_heart=(source_p-vec2(138.5,177.8))/vec2(23.,26.); // 光从玻璃向领口衰减。
 float live=max(exp(-dot(to_eye,to_eye)),exp(-dot(to_heart,to_heart))); // 自发光范围限于两处光学零件。
 vec2 to_face=(source_p-vec2(167.,55.))/vec2(39.,42.); // 胸腔回光照到下颌与眉弓。
 float silhouette=clamp(length(alpha_gradient)*2.6,0.,1.); // 原画的头发、下颌与衣领外缘。
 float portrait=exp(-dot(to_face,to_face))*(.44+.41*silhouette); // 面部始终保留体积，轮廓略亮。
 vec2 lapel=(source_p-vec2(150.,144.))/vec2(96.,82.); // 胸口余光可沿外套向肩线衰减。
 float spill=exp(-dot(lapel,lapel))*(.12+.44*silhouette);
 float current=pose_mix*(.76+.24*smoothstep(.18,.95,overload_heat)); // 暗场中先点亮镜片与胸口，转身后逐步显形。
 rgb=max(lit,rgb*(live*vec3(.97,1.,1.)+portrait*vec3(.90,.88,.80)+spill*vec3(.49,.73,.81))*current)*instance_tint.rgb;
 rgb=mix(plume_backlight(rgb,alpha_gradient),rgb,live);
 // 强逆光下先留下整个人的实黑剪影，只有单片镜和炉心刺穿暗面。
 float pilot=max(exp(-dot(to_eye,to_eye)*3.),exp(-dot(to_heart,to_heart)*7.)); // 原画上仍透光的两处孔径。
 rgb=mix(rgb,vec3(.008,.008,.018)+vec3(.68,.83,1.)*pilot,strike_ink);
 alpha*=instance_tint.a;
 COLOR=vec4(rgb*alpha,alpha);
}
