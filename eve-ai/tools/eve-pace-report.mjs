// Paired full games. This report deliberately exports no seeds, moves or player records.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {loadSeries} from './eve-rule-effects.mjs'
import {load} from './eve-lab.mjs'
const [before,after,where=process.env.STAR_OUT||'.']=process.argv.slice(2)
const paired=loadSeries(before,after,'all')
const sources=await Promise.all([before,after].map(k=>load(k,'shared/cards.js')))
function one(game,j){
 const {CARDS:C,TICK_RATE:H}=sources[j]
 const early=game.profile.filter(e=>e[0]-game.start<60*H)
 const star=game.tp==='star'?game.tz==='star'?'both':'p':game.tz==='star'?'z':''
 const side=s=>{
    const paid=game.profile.filter(e=>e[1]===s)
    const high=paid.map(e=>[C[e[2]].cost,e[3]]).filter(([cost])=>cost>=150)
    return {high,early:early.filter(e=>e[1]===s).length}
 }
 return {p:side('p'),z:side('z'),w:game.w,time:game.time,star}
}
const data=paired.rows.map(d=>[one(d.x,0),one(d.y,1)])
const n=data.length
assert(n>0&&data.every(r=>r.every(v=>v.time>0&&['p','z'].includes(v.w))))
const html=`<!doctype html>
<html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>星棋对决 · 长局实测</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#111b27;color:#edf4f3;font:15px/1.68 "Segoe UI","Microsoft YaHei UI","PingFang SC",system-ui,sans-serif;font-variant-numeric:tabular-nums}main{max-width:1040px;margin:auto;padding:40px 28px 48px}header{padding-bottom:20px;display:flex;align-items:center;gap:20px;border-bottom:1px solid #806e50}
.k{letter-spacing:.23em;font:600 13px Georgia,serif;color:#ebc788}.crest{width:68px;color:#f5d294}h1,h2,p,figure{margin:0}h1{font:700 clamp(28px,4vw,39px)/1.5 "Songti SC",SimSun,serif;letter-spacing:.07em}h2{font:600 21px/1.5 SimSun,serif;letter-spacing:.04em}p,figcaption,footer{color:#b8c4d0}p{margin-top:.45em}strong{color:#f6d699}nav{display:flex;flex-wrap:wrap;gap:5px}button{font:inherit;font-size:14px;background:#1b293a;border:1px solid #3c4b5a;color:#e8ecf0;padding:5px 14px;cursor:pointer;border-radius:3px}
button:focus-visible,button:hover{outline:2px solid #ffdaa1}button[aria-pressed=true]{background:#f1d195;color:#192439;border-color:#f1d195}
.line{display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:12px}
section{padding:23px 0;border-bottom:1px solid #354456}.lead{display:grid;grid-template-columns:repeat(3,1fr);gap:20px;margin:17px 0 12px}.lead label{color:#c1cfdb}.lead b{display:block;color:#f5d69c;font:600 clamp(25px,4vw,43px)/1.28 Georgia,serif}.lead small{font-size:14px;color:#a8b8c9}
#plot{width:100%;display:block;margin:8px 0 2px;font:14px "Segoe UI",sans-serif}
.scatter{display:grid;gap:12px;margin-top:16px}.barrow{display:grid;grid-template-columns:7em 1fr;align-items:center;gap:8px}.barrow>div{display:grid;gap:4px}.track{display:grid;grid-template-columns:1fr 85px;align-items:center;gap:12px}.track>i{background:#223245;height:8px}.track>i::before{content:'';background:var(--tone);display:block;width:var(--pc);height:100%}.track>span{font-size:13px;text-align:right;color:var(--tone)}
figcaption,footer{font-size:13px}.key{font-size:13px;color:#c9d6da}.key i{display:inline-block;width:12px;height:8px;margin:auto 6px auto 12px}footer{padding-top:19px;overflow-wrap:anywhere}
@media(max-width:640px){main{padding:25px 16px 32px}.crest{width:44px}header{gap:11px}.lead{grid-template-columns:1fr 1fr;gap:12px}.lead>div:first-child{grid-column:1/-1}.lead>div:first-child b{font-size:39px}.lead small{font-size:13px}.barrow{grid-template-columns:5.6em 1fr;font-size:13px}.track{gap:4px;grid-template-columns:1fr 66px}.line{gap:8px}button{font-size:13px;padding:4px 9px}.key i:first-child{margin-left:0}}
</style>
<main>
<header><svg class="crest" viewBox="0 0 60 72" aria-hidden="true"><g stroke="currentColor" fill="none" stroke-width="1.5"><path d="M30 2 58 17V53L30 70 2 53V17Z"/><path d="M18 50H42L37 42V31L44 25V18H37V23H33V18H27V23H23V18H16V25L23 31V42Z M15 55H45 M23 31H37 M23 42H37"/><path d="M30 8V15 M26 11H34"/></g></svg><div><div class="k">STAR GAMBIT &nbsp; / &nbsp; EVE</div><h1>星棋对决 · 长局实测</h1></div></header>
<section><div class="line"><nav id="group" aria-label="对局范围"><button>全部开局</button><button>单边星星</button><button>双方无星星</button></nav><div class="key"><i style="background:#93a5c0"></i>旧版<i style="background:#f5cd84"></i>长局版</div></div>
<div id="kpi" class="lead" aria-live="polite"></div>
<p id="sample"></p></section>
<section><div class="line"><h2>战斗在什么时候结束</h2><div class="key">按战斗时间分组 · 单位为局</div></div>
<figure><svg id="plot" role="img" aria-label="不同战斗时长内的对局数量"></svg><figcaption>金色底纹表示 8 到 12 分钟。对局不足 8 分钟可以提前破阵，超过 12 分钟也不会判和。</figcaption></figure></section>
<section><div class="line"><h2>哪些重子打了出来</h2><nav id="price" aria-label="最低原价"><button>150+</button><button>200+</button><button>300+</button><button>500+</button></nav></div>
<div class="scatter" id="high"></div><p id="note"></p></section>
<section><h2>战斗中的三个节点</h2><p><strong>开战</strong>　双方各 100。低费常规进攻牌的使用后冷却延长 75%，从第 3 分钟起逐渐缩短，第 7 分钟恢复。升级牌、经济、墙与陷阱不吃这项惩罚。</p>
<p><strong>1 分 30 秒</strong>　重子首减 25。之后每 30 秒再减 25，至多减半，打出任一重子后本方重新积攒。</p>
<p><strong>9 分钟</strong>　剩余后备撤除，停建产能。决胜后补给和冷却每 30 秒再提速，直至破阵。</p></section>
<footer id="about"></footer>
</main>
<script>
const all=${JSON.stringify(data)},by=id=>document.getElementById(id)
const none=side=>!side.star,single=side=>['p','z'].includes(side.star)
const median=(a,f)=>{const sorted=a.map(f).sort((a,b)=>a-b),k=Math.floor(sorted.length/2);return (sorted[k]+sorted[sorted.length-1-k])/2}
const count=(a,f)=>a.filter(f).length,ratio=(a,f)=>Math.round(count(a,f)/a.length*100)+'%',time=s=>Math.floor(Math.round(s)/60)+':'+('0'+Math.round(s)%60).slice(-2)
const colors=['#93a5c0','#f5cd84']
let group=0,price=0
function toggle(id,act){
 const buttons=Array.from(by(id).querySelectorAll('button'))
 const select=k=>{buttons.forEach((el,i)=>el.setAttribute('aria-pressed',i===k?'true':'false'));act(k)}
 buttons.forEach((el,k)=>el.onclick=()=>{select(k);render()})
 select(0)
}
toggle('group',x=>group=x)
toggle('price',x=>price=x)
function chart(sets){
 const mobile=innerWidth<570,w=mobile?340:840,h=mobile?192:218,l=mobile?4:15,r=mobile?4:15,b=32,t=28
 const labels=['<3','3–6','6–8','8–10','10–12','12–15','15+']
 const bin=v=>[3,6,8,10,12,15,Infinity].findIndex(x=>v.time<x*60)
 const rows=sets.map(set=>labels.map((_,i)=>count(set,v=>bin(v)===i)))
 const max=Math.max(1,...rows.flat()),pitch=(w-l-r)/labels.length,base=h-b
 const put=(x,y,text,color,size)=>'<text text-anchor="middle" x="'+x+'" y="'+y+'" fill="'+color+'" font-size="'+size+'">'+text+'</text>'
 let svg='<rect x="'+(l+3*pitch)+'" y="4" width="'+pitch*2+'" height="'+base+'" rx="4" fill="#f6d185" opacity=".075"/>'
 for(let i=0;i<=3;i++)svg+='<path d="M'+l+' '+(t+(base-t)*i/3)+' H'+(w-r)+'" stroke="#344555" stroke-dasharray="'+(i<3?'3 4':'0')+'"/>'
 labels.forEach((key,i)=>{
  const x=l+pitch*(i+.5)
  svg+=put(x,h-11,key,'#ced7dd',mobile?11:15)
  rows.forEach((row,j)=>{
    const v=row[i],bar=pitch*.28,mid=x+(j-.5)*(bar+4),height=(base-t)*v/max
    if(v)svg+='<rect x="'+(mid-bar/2)+'" y="'+(base-height)+'" width="'+bar+'" height="'+height+'" rx="2" fill="'+colors[j]+'"/>'
    svg+=put(mid,base-height-6,v,colors[j],mobile?11:15)
  })
 })
 const el=by('plot');el.setAttribute('viewBox','0 0 '+w+' '+h);el.innerHTML=svg
 el.setAttribute('aria-label','各时间段的旧版和新版局数，单位为分钟。'+labels.map((l,i)=>l+' 分钟 '+rows[0][i]+' 和 '+rows[1][i]+' 局').join('，'))
}
function render(){
 const keys=[()=>true,single,none]
 const data=all.filter(([a,b])=>keys[group](a)&&keys[group](b)&&(group!==1||a.star===b.star)),sets=[0,1].map(j=>data.map(a=>a[j]))
 const n=data.length
 if(!n){by('kpi').textContent='这组没有配对样本';by('sample').textContent='';by('high').innerHTML='';by('plot').innerHTML='';by('note').textContent='';return}
 const metric=(title,calc)=>'<div><label>'+title+'</label><b>'+calc(sets[1])+'</b><small>旧版 '+calc(sets[0])+'</small></div>'
 by('kpi').innerHTML=metric('战斗中位时长',d=>time(median(d,x=>x.time)))+metric('3 分钟内结束',d=>ratio(d,x=>x.time<180))+metric('8 到 12 分钟结束',d=>ratio(d,x=>x.time>=480&&x.time<720))
 by('sample').textContent='每版 '+n+' 局。首分钟双方出牌中位数 '+sets.map(d=>median(d,x=>x.p.early+x.z.early)).join(' → ')+' 张。植物胜场 '+sets.map(d=>count(d,x=>x.w==='p')).join(' → ')+'。'+(group===1?'持有星星的一方胜场 '+sets.map(d=>count(d,x=>x.star===x.w)).join(' → ')+'。':'')
 chart(sets)
 const threshold=[150,200,300,500][price]
 const rows=[]
 for(const [side,which] of [['p','植物'],['z','僵尸']]){
  for(const [j,label] of [[0,'原价'],[1,'实付']]){
   const ns=sets.map(d=>count(d,x=>x[side].high.some(a=>a[j]>=threshold)))
   rows.push('<div class="barrow"><span>'+which+' · '+label+'</span><div>'+ns.map((c,k)=>'<div class="track" style="--tone:'+colors[k]+';--pc:'+(100*c/n)+'%"><i></i><span>'+c+' / '+n+'</span></div>').join('')+'</div></div>')
  }
 }
 by('high').innerHTML=rows.join('')
 by('note').textContent='每方每局至多计一次。原价看是否打出过标价 ≥ '+threshold+' 的牌。实付看这些牌里是否有一次扣款也达到 '+threshold+'。召唤物不计入出牌。'
}
by('about').textContent='旧版 ${paired.prior} · 长局版 ${paired.following}。两版各 ${n} 局，按开局种子换边，双方独立选牌。统计通过逐局复演的完整对局，排除 ${paired.skipped} 对。计时从进入战斗到破阵，不含禁选、载入与暂停。规则和决策同时更新，无法分离单项改动的影响。全部为伊芙自战，不能推算真人胜率。'
render()
window.addEventListener('resize',render)
</script></html>`
fs.mkdirSync(where,{recursive:true})
const dest=path.join(where,'星棋对决-长局实测.html')
fs.writeFileSync(dest,html)
console.log(n,paired.prior,paired.following,Buffer.byteLength(html))
