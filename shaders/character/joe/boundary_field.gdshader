shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 同一真实四角既驱动可见面也驱动碰撞，不依赖无纹理Polygon2D的UV。
uniform vec4 edge_top = vec4(0.,0.,104.,-9.);
uniform vec4 edge_bottom = vec4(39.,780.,161.,772.);
// 世界宽高和独立290高度比例。
uniform vec2 face_size = vec2(112.85,800.);
uniform float world_unit = 1.;
// 四条实际桥面；空槽不产生假接地点。
uniform vec4 bridge_y = vec4(-10000.);
// 同一动作时钟、身体受压和0至1建立比例。
uniform float clock = 0.;
uniform float strength = 0.;
uniform float birth = 0.;
// 面内UV、真实命中秒数、强度；正式战斗由实际子弹拦截写入。
uniform vec4 hit_0 = vec4(-10.,-10.,-100.,0.);
uniform vec4 hit_1 = vec4(-10.,-10.,-100.,0.);
uniform vec4 hit_2 = vec4(-10.,-10.,-100.,0.);
uniform vec4 hit_3 = vec4(-10.,-10.,-100.,0.);
// 重建后的面内位置和真实钢板世界高度。
varying vec2 wall_uv;
varying float wall_world_y;

void vertex(){
 vec2 across=edge_top.zw-edge_top.xy; // 真实顶边方向。
 vec2 down=edge_bottom.xy-edge_top.xy; // 真实前沿方向。
 vec2 offset=VERTEX-edge_top.xy; // 当前顶点相对左上角。
 float determinant=down.y*across.x-down.x*across.y; // 局部基的有向面积。
 float v=clamp((offset.y*across.x-offset.x*across.y)/max(1.,determinant),0.,1.); // 纵向归一位置。
 vec2 left=mix(edge_top.xy,edge_bottom.xy,v); // 当前高度的前沿。
 vec2 right=mix(edge_top.zw,edge_bottom.zw,v); // 当前高度的后沿。
 float u=dot(VERTEX-left,right-left)/max(1.,dot(right-left,right-left)); // 面内横坐标。
 wall_uv=vec2(clamp(u,0.,1.),v);
 wall_world_y=VERTEX.y;
}
// 固定格点噪声，所有翻卷均不采屏或读取纹理。
float hash21(vec2 p){
 p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);
 return fract(p.x*p.y);
}
// 多尺度噪声的连续基础。
float noise2(vec2 p){
 vec2 i=floor(p); // 当前整数格。
 vec2 f=fract(p);f=f*f*(3.-2.*f); // 平滑局部权重。
 return mix(mix(hash21(i),hash21(i+vec2(1.,0.)),f.x),mix(hash21(i+vec2(0.,1.)),hash21(i+vec2(1.)),f.x),f.y);
}
// 三层频段为持续壁提供密度和互相卷入的云纹。
float fbm(vec2 p){
 float value=.56*noise2(p); // 宽体积密度。
 p=mat2(vec2(.8,.6),vec2(-.6,.8))*p*2.01+vec2(7.1,17.);
 value+=.29*noise2(p);
 p=mat2(vec2(.6,-.8),vec2(.8,.6))*p*2.07+vec2(29.,8.);
 return value+.15*noise2(p);
}
// 真命中光波按世界尺寸扩散；空槽与过期槽无贡献。
vec2 impulse(vec2 uv,vec4 hit){
 float age=clock-hit.z; // 真命中相对秒数。
 if(age<0.||age>1.15||hit.w<=0.){return vec2(0.);}
 vec2 p=(uv-hit.xy)*face_size; // 面内真实距离。
 float r=length(p); // 径向距离。
 float front=age*193.; // 主波传播半径。
 float ring=exp(-pow((r-front)/(3.4+age*5.5),2.))*exp(-age*3.2)*hit.w; // 外冲击。
 float core=exp(-pow(r/17.,2.))*exp(-age*13.)*hit.w; // 短白热撞点。
 float after=exp(-pow((r-front*.64)/(5.+age*6.),2.))*exp(-age*4.8)*hit.w*.42; // 内回弹。
 return vec2(ring+after,core);
}
void fragment(){
 vec2 uv=wall_uv; // 真四角的面内坐标。
 float y=(wall_world_y-edge_top.y)/max(.25,world_unit); // 图案频率按世界尺度固定。
 float edge=smoothstep(0.,.055,uv.x)*(1.-smoothstep(.91,1.,uv.x)); // 前沿只羽化几像素，不产生一条隐藏碰撞线。
 float growing=smoothstep(1.-birth-.07,1.-birth+.06,uv.y)*birth; // 从桥面向上建立完整壁。
 float mask=edge*growing; // 全部发射和遮盖共用同一柔边。
 float far_cloud=fbm(vec2(uv.x*3.8,y*.018-clock*.93)); // 大尺度纵向云团；不再给六条线分配等距中心。
 float near_cloud=fbm(vec2(uv.x*8.7+far_cloud*2.1,y*.039+clock*1.4-far_cloud*1.7)); // 域扭曲让近层卷入后层，不会保持规则正弦格栅。
 float curled=noise2(vec2(uv.x*25.+near_cloud*4.1,y*.104-clock*2.1)); // 细颗粒破口，仍只有两组FBM加一次细噪声。
 float warped=near_cloud+.18*(far_cloud-.5)+.055*(curled-.5); // 同一体积中的不规则折叠密度。
 float vein=exp(-pow((warped-.50)/(.024+.018*far_cloud),2.)); // 热流是卷曲噪声的等值脊，位置与宽度均不等距。
 float sheath=exp(-pow((warped-.50)/.125,2.)); // 白热流周围完整蓝色气鞘，不只描一层细线。
 float fold=exp(-pow((far_cloud-.53)/(.035+.025*near_cloud),2.)); // 较宽的后层折面与前层热流交错。
 float cavity=exp(-pow((uv.x-.49-(far_cloud-.5)*.13)/.47,2.)); // 贯穿壁厚、随云团变化的体积。
 float mist=(.48+.55*far_cloud+.45*near_cloud)*cavity; // 持续高密度蓝雾，不能退化成电网。
 float hot_cloud=smoothstep(.44,.77,far_cloud+near_cloud*.22)*near_cloud; // 成片翻卷白雾填在流脉之间，而非固定宽度光线。
 float critical=smoothstep(15.85,16.5,clock); // 到期前的短临界增压，不缩短15秒持盾。
 vec2 hit=impulse(uv,hit_0)+impulse(uv,hit_1)+impulse(uv,hit_2)+impulse(uv,hit_3); // 四个真撞点。
 float ground=0.; // 四桥接触向壁内散射。
 float contact_core=0.; // 钢板上方的窄白热带。
 for(int lane=0;lane<4;lane++){ // 严格绑定真实四桥高度。
  float distance_y=abs(wall_world_y-bridge_y[lane])/max(.25,world_unit); // 与该桥的真实距离。
  ground+=exp(-pow(distance_y/20.,2.));
  contact_core+=exp(-pow(distance_y/2.8,2.));
 }
 float branch=vein*(.36+.92*curled)+fold*(.18+.40*near_cloud); // 热流破口与宽折面形成非均匀结节。
 float pressure=.88+strength*.24+critical*.22; // 与身体同相的有限受压增益。
 vec3 color=vec3(.065,.31,.69)*mist*.60; // 浓蓝介质保留深浅，而非一层透明薄膜。
 color+=vec3(.20,.57,1.)*(sheath*.25+fold*.24+mist*.35+ground*.27); // 厚冷散射贯穿流脉与各桥面接触。
 color+=vec3(.78,.95,1.)*(branch*.85+hot_cloud*.31+contact_core*(.57+.28*cavity)+hit.x*.88+hit.y*1.24)*pressure; // 白热体积破口与真正命中峰值。
 color+=vec3(.25,.63,1.)*near_cloud*cavity*.22; // 前层卷雾保持有色，不用白色矩形填满墙面。
 float opacity=clamp(.28+mist*.35+ground*.08+vein*.10,.26,.88); // 本地体积遮减亮背景，保留真实深度。
 COLOR=vec4(color*mask,opacity*mask);
}
