shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 解析绘制范围是世界坐标，不采屏、不持有特效贴图。
uniform vec2 rect_origin = vec2(0.);
uniform vec2 rect_size = vec2(600.);
// 星核和四桥脚点由同一动作上下文给出；空桥槽远离画面。
uniform vec2 star = vec2(0.);
uniform vec4 bridge_y = vec4(-10000.);
// 动作原始秒数，2至22秒吞噬，22秒起爆发。
uniform float clock = 0.;
// 特效使用290高度尺度，不随270高度本体再次缩小。
uniform float world_unit = 1.;
// 同一V3快速球壳与四桥光源速度，由表现控制器统一传入。
uniform float burst_speed = 1450.;

// 固定格点散列，保留细碎热斑而不用等间距几何装饰。
float hash21(vec2 p){
 p=fract(p*vec2(123.34,456.21));
 p+=dot(p,p+45.32);
 return fract(p.x*p.y);
}
// 连续值噪声，无纹理读取。
float noise2(vec2 p){
 vec2 i=floor(p); // 当前格点。
 vec2 f=fract(p);f=f*f*(3.-2.*f); // 平滑插值系数。
 return mix(mix(hash21(i),hash21(i+vec2(1.,0.)),f.x),mix(hash21(i+vec2(0.,1.)),hash21(i+vec2(1.)),f.x),f.y);
}
// 三尺度翻卷，频段和旋转固定，成本不随技能时长增长。
float fbm(vec2 p){
 float value=.55*noise2(p); // 低频体积。
 p=mat2(vec2(.8,.6),vec2(-.6,.8))*p*2.03+vec2(17.);
 value+=.28*noise2(p);
 p=mat2(vec2(.6,-.8),vec2(.8,.6))*p*2.07+vec2(9.);
 return value+.17*noise2(p);
}
// 小白热核、浓蓝内层、卷曲银蓝外焰分别计算，避免整团直接饱和。
vec3 plasma(vec2 p,float charge,float compression){
 float r=length(p); // 到星核的世界比例距离。
 float angle=atan(p.y,p.x); // 冠流围绕星核卷曲的角度。
 float radius=(25.+19.*charge)*compression; // 能量随完整20秒积累。
 float large=fbm(p*.043+vec2(clock*.72,-clock*1.25)); // 缓慢移动的宽云团。
 float roll=fbm(vec2(angle*2.2+r*.013,r*.051-clock*2.1)); // 从外向内的卷曲火层。
 float grain=noise2(p*.21+roll*3.+vec2(-clock*3.7,clock*1.4)); // 局部高速热粒。
 float skin=radius*(1.+.16*sin(angle*5.+clock*.6)+.35*(roll-.5)); // 不规则等离子外表面。
 float core=exp(-pow(r/(radius*.40),2.))*(1.10+.40*grain); // 仅小面积达到白热饱和。
 float mantle=exp(-pow((r-skin*.65)/(radius*.55+4.),2.))*(.38+.80*large); // 可见的浓蓝能量层。
 float flame=exp(-pow((r-skin*1.03)/max(1.2,(10.+large*8.)*pow(compression,.75)),2.))*(.38+.95*roll); // 外焰与星核一起内收，末段不能仍留大光球。
 float vapor=exp(-r/((68.+charge*25.)*compression))*smoothstep(12.*compression,36.*compression,r)*(.09+.17*large); // 冷散射也随同一针核压缩。
 float streak=pow(max(0.,sin(angle*7.+roll*5.-r*.15+clock*.65)),4.)*flame*.16; // 白热破口嵌在蓝层内部。
 vec3 cool=vec3(.055,.37,.93)*(mantle*.54+flame*.86+vapor); // 饱和蓝的体积发射。
 vec3 ion=vec3(.19,.65,1.)*(flame*.32+grain*flame*.12); // 银蓝电离过渡层。
 return cool+ion+vec3(.84,.96,1.)*(core*1.65+streak);
}
// 纵芒长于横芒，白芯很细，扰动边缘和宽冷气鞘连续相接。
vec3 cross_star(vec2 p,float charge,float compression){
 float reach_x=(105.+charge*62.)*compression; // 横向火翼长度。
 float reach_y=(142.+charge*68.)*compression; // 纵向长芒长度。
 float wave_x=(2.8*sin(p.x*.072-clock*6.)+1.8*sin(p.x*.17+clock*8.))*compression; // 横翼火脉偏折，不保持激光直线。
 float wave_y=(4.3*sin(p.y*.084+clock*7.)+2.0*sin(p.y*.21-clock*4.))*compression; // 纵翼细粒与宽云团共同翻卷。
 float knot_x=noise2(vec2(p.x*.14-clock*3.,clock*.7)); // 横向细碎亮节。
 float knot_y=noise2(vec2(p.y*.17+clock*2.8,-clock*.9)); // 纵向细碎亮节。
 float taper=max(.25,sqrt(compression)); // 预爆阶段连白热宽度也收紧。
 float width_x=(1.8+2.6*knot_x)*taper; // 变宽变细的颗粒火脉。
 float width_y=(1.9+3.2*knot_y)*taper; // 纵芒保留火焰结节，不是一根细线。
 float hot_x=exp(-abs(p.x)/reach_x)*exp(-pow((p.y+wave_x)/width_x,2.))*(.25+1.2*knot_x*knot_x); // 横翼不均匀白热。
 float hot_y=exp(-abs(p.y)/reach_y)*exp(-pow((p.x+wave_y)/width_y,2.))*(.25+1.2*knot_y*knot_y); // 纵翼不均匀白热。
 float sheath_x=exp(-pow(p.x/(reach_x*.91),2.))*exp(-pow((p.y+wave_x*.7)/((15.+8.*knot_x)*taper),2.))*(.38+.85*knot_x); // 火脉外宽冷雾。
 float sheath_y=exp(-pow(p.y/(reach_y*.92),2.))*exp(-pow((p.x+wave_y*.7)/((14.+10.*knot_y)*taper),2.))*(.38+.85*knot_y); // 纵芒的卷曲蓝雾包层。
 float needle=exp(-pow(p.y/(.78*taper),2.)-pow(p.x/(reach_x*.86),2.)); // 短衍射芯只作局部热闪，不支配整条纵芒。
 needle+=exp(-pow(p.x/(.84*taper),2.)-pow(p.y/(reach_y*.86),2.));
 float edge=1.-smoothstep(.68,1.,max(abs(p.x)/308.,abs(p.y)/265.)); // 到绘制边缘之前完全衰减。
 vec3 cold=vec3(.09,.47,1.)*(sheath_x+sheath_y)*.67; // 恢复围绕白热细节的宽冷雾体积。
 return (cold+vec3(.77,.94,1.)*(hot_x+hot_y)*.83+vec3(.9,.98,1.)*needle*.12)*edge;
}
// 20.8秒后的内收压力环，保留完整压缩而不提前截断吞噬。
vec3 contraction(vec2 p,float amount){
 float r=length(p); // 当前径向距离。
 float ring=0.; // 两层压缩环积分。
 for(int index=0;index<2;index++){ // 固定两层，无增长粒子。
  float radius=mix(112.+float(index)*31.,31.+float(index)*8.,amount); // 连续内收半径。
  ring+=exp(-pow((r-radius)/2.7,2.))*.17;
 }
 return vec3(.29,.76,1.)*ring*sin(amount*3.14159265);
}
// 按原V3同阶段恢复快速厚球壳，固定噪声预算构成破口和翻卷，不堆独立同心环。
vec3 explosion(vec2 p,float age){
 float r=length(p); // 同一爆心的真实比例距离。
 float angle=atan(p.y,p.x); // 不规则前缘的角度。
 float front=24.+age*burst_speed; // 22.3秒的球壳约459世界单位，四桥反光同速。
 float cloud=fbm(p*.024+vec2(age*2.3,-age*1.7)); // 原固定三尺度噪声用于整张厚壳的密度。
 float distortion=(noise2(vec2(angle*13.,age*7.))-.5)*(18.+age*28.)+(cloud-.5)*(28.+age*55.); // 云团直接卷进球壳轮廓。
 float shell=exp(-pow((r-front+distortion)/(18.+age*50.),2.))*exp(-age*.95); // 有体积的快速主球壳，不是细描边圈。
 float folded=exp(-pow((r-front*.82+distortion*.58)/(28.+age*66.),2.))*exp(-age*1.9)*(.18+.78*cloud); // 同一球壳的内翻层。
 float core=exp(-pow(r/(23.+age*110.),2.))*exp(-age*4.9); // 小范围白热爆心。
 float glare=exp(-pow(p.y/(7.+age*35.),2.)-abs(p.x)/(145.+age*530.))*exp(-age*8.0); // 横向热闪迅速融进厚云，不能余留孤立白横杆。
 glare+=exp(-pow(p.x/(6.+age*24.),2.)-abs(p.y)/(150.+age*430.))*exp(-age*8.8);
 float fire=exp(-pow((r-front*.56)/(40.+age*180.),2.))*exp(-age*2.1)*(.12+cloud*.50); // 波面后方展开的半透明火云。
 float rays=pow(max(0.,sin(angle*11.+cloud*2.7)),18.); // 火云内部的爆裂射流。
 rays*=exp(-pow((r-front*.60)/(50.+age*80.),2.))*exp(-age*2.2)*.27;
 float after=exp(-r/(65.+age*130.))*exp(-age*2.7)*cloud*.47; // 自然消散的冷余辉。
 float flash=exp(-age*7.)*exp(-pow(r/900.,1.6))*(.26+.12*cloud); // 短远场冷散射仍有径向与云团层次。
 float reflected=0.; // 四条真实桥面承接爆闪，不猜屏幕像素。
 for(int lane=0;lane<4;lane++){ // 固定四条桥面。
  float ground=(bridge_y[lane]-star.y)/max(.25,world_unit); // 桥面相对星核的真实比例高度。
  float sweep=(p.x*p.x+ground*ground-front*front)/max(1.,2.*front); // 同一球壳与实际桥面相交的近似有向距离，无额外环几何。
  reflected+=exp(-pow((p.y-ground)/(10.+age*12.),2.)-pow(sweep/(24.+age*45.),2.))*exp(-age*1.8)*.50;
 }
 vec3 hot=vec3(.85,.97,1.)*(core*2.8+glare*.95+shell*(.28+.80*cloud)+reflected); // 白热破口分布在厚壳内，中心峰值不削弱。
 vec3 cold=vec3(.26,.66,1.)*(shell*.83+folded+fire+rays+after); // 大半场的银蓝卷云保留透明间隙。
 return (hot+cold+vec3(.58,.77,1.)*flash)*(1.-smoothstep(2.3,3.1,age));
}
void fragment(){
 vec2 p=(rect_origin+UV*rect_size-star)/max(.25,world_unit); // 局部真实世界位置。
 float age=clock-22.; // 爆轰相对时间，负值保持吞噬。
 if(age<0.&&length(p)>360.){discard;}
 float charge=clamp((clock-2.)/20.,0.,1.); // 完整20秒积累比例。
 float born=smoothstep(.85,2.35,clock); // 起手连续建立。
 float press=smoothstep(20.8,21.94,clock); // 爆前1.2秒压缩。
 float compression=1.-.93*press; // 原V3预爆最终收成针核，星体全部层次同时内收。
 vec3 color; // 最终发射能量，不把整个外焰压成白色。
 if(age<0.){
  color=(plasma(p,charge,compression)+cross_star(p,charge,compression)+contraction(p,press))*born;
  color*=1.+press*.28;
 }else{
  color=explosion(p,age);
 }
 float coverage=age<0.?clamp(max(color.r,max(color.g,color.b))*.82,0.,.96):0.; // 局部蓝层遮减高亮背景，爆发保持原生加法。
 COLOR=vec4(color,coverage);
}
