// Matched, frozen forecasts only. New rows append columns to the online
// encoder. Check the old prefix against every overlapping reserved example
// before using that prefix on later, previously unseen deals.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import os from 'node:os'
// Standalone offline comparison. The single data archive contains all
// historical rows. Project its older columns AND headers back to bytes
// and check the original digest, including rows outside the holdout.
const home=process.env.STAR_LAB||path.resolve('lab')
assert(path.isAbsolute(home)&&os.endianness()==='LE')
const safe=name=>{
  assert(/^\w+$/.test(name))
  return path.join(home,'mirror',name)
}
function record(file,value){
  if(process.argv.includes('--verify')){
    assert.deepEqual(JSON.parse(fs.readFileSync(file)),value)
  }else fs.writeFileSync(file,JSON.stringify(value)+'\n')
}
import {evaluator} from './eve-field-infer.mjs'

const args=process.argv.slice(2)
const read=(tag,file)=>JSON.parse(fs.readFileSync(path.join(safe(tag),file+'.json')))
function load(name){
  const m=read(name,'model'),bank=read(m.source,'bank'),summary=read(m.source,'summary')
  const checksum=createHash('sha256').update(fs.readFileSync(path.join(safe(name),'model.json'))).digest('hex')
  assert.equal(read(name,'reserved').source,checksum)
  assert(m.refit&&m.residual&&m.input===summary.input)
  assert(m.local===bank.rowNames.length&&m.shared===bank.globalCount)
  const {rows,shared,local}=m
  const x=new Float64Array(shared+rows*local),risk=new Float64Array(2*rows)
  return {name,m,run:evaluator(m),bank,summary,x,risk,checksum}
}
const ref=load(args[0]),next=load(args[1]),b=next.bank
assert(ref.m.local<=next.m.local&&ref.m.shared<=next.m.shared)
assert.deepEqual(ref.bank.rowNames,b.rowNames.slice(0,ref.m.local))
for(const k of ['rows','scale','header','cadence','ahead','hz'])assert.equal(ref.bank[k],b[k])
const {rows:R,scale:S,stride:D,header:H,hz}=b
const seen=new Set(ref.bank.sources.flatMap(s=>s.keys))
const float=buf=>new Int16Array(buf.buffer,buf.byteOffset,buf.length/2)
const sigmoid=u=>1/(1+Math.exp(-u))
const loss=(x,y)=>Math.max(0,x)-y*x+Math.log1p(Math.exp(-Math.abs(x)))
const brier=(x,y)=>(sigmoid(x)-y)**2
const asPair=(x,y)=>x.map((n,i)=>[n,y[i]])
const mean=list=>list.reduce((v,x)=>v+x,0)/list.length
function ci(list){
  if(!list.length)return null
  const old=mean(list.map(x=>x[0])),fresh=mean(list.map(x=>x[1]))
  const delta=fresh-old,n=list.length
  const se=Math.sqrt(list.reduce((v,[a,b])=>v+(b-a-delta)**2,0)/(Math.max(1,n-1)*n))
  return {old,fresh,delta,lo:delta-1.96*se,hi:delta+1.96*se,n}
}
function forecast(head,q,check){
  const {x,risk,m,run}=head
  let i=0
  function install(index){
    if(check)assert.equal(q[index],check[H+i],'incompatible input at column '+i)
    x[i++]=q[index]/S
  }
  for(let j=0;j<m.shared;j++)install(H+j)
  for(let y=0;y<R;y++)for(let j=0;j<m.local;j++)install(H+b.globalCount+y*next.m.local+j)
  assert.equal(i,x.length)
  const actual=q[0],v=q[4]/S+run(x,risk)
  assert(Number.isFinite(v)&&risk.every(Number.isFinite))
  const out=[brier(v,actual),loss(v,actual),+((v>=0)===!!actual)]
  for(let k=0;k<2;k++){
    let n=0,s=0
    for(let y=0;y<R;y++){
      const target=q[6+k*R+y]
      if(target<0)continue
      s+=brier(risk[2*y+k],target)
      n++
    }
    out.push(n?s/n:null)
  }
  return out
}
const metrics=['brier','logloss','accuracy','targetBrier','mowerBrier']
function reduce(groups){
  const sums=metrics.map(()=>[0,0,0])
  for(const group of groups)if(group)group.forEach((pair,i)=>{
    if(!pair||pair[0]==null)return
    sums[i][0]+=pair[0];sums[i][1]+=pair[1];sums[i][2]++
  })
  return sums.map(([a,b,n])=>n?[a/n,b/n]:null)
}
const referenceKeys=ref.bank.sources.flatMap(s=>s.keys)
assert.equal(referenceKeys.length,seen.size)
const prefix=createHash('sha256')
const current=path.join(safe(next.m.source),next.m.input+'.rows')
const fd=fs.existsSync(current)?fs.openSync(current,'r'):null
const readBlock=n=>{
  const buf=Buffer.allocUnsafe(n)
  for(let i=0;i<n;){
    const k=fs.readSync(fd,buf,i,n-i,null)
    assert(k>0,'truncated numerical archive')
    i+=k
  }
  return buf
}
function frameBytes(seed){
  if(fd===null)return fs.readFileSync(path.join(safe(next.m.source),'cases',seed+'.i16'))
  const n=readBlock(4).readUInt32LE(0)
  assert(n<=D*2*10000&&n%(2*D)===0)
  return readBlock(n)
}
let installed=0
function previous(seed,buf){
  if(!seen.has(seed))return null
  assert.equal(seed,referenceKeys[installed++])
  assert.equal(buf.length%(2*D),0)
  const step=ref.bank.stride,blocks=buf.length/(2*D)
  const q=Buffer.allocUnsafe(2*blocks*step)
  for(let n=0;n<blocks;n++){
    const start=2*n*D,dest=2*n*step
    const G=H+ref.m.shared
    buf.copy(q,dest,start,start+2*G)
    for(let y=0;y<R;y++){
      const i=start+2*(H+b.globalCount+y*next.m.local)
      buf.copy(q,dest+2*(G+y*ref.m.local),i,i+2*ref.m.local)
    }
  }
  prefix.update(String(seed)+'\0').update(q)
  return float(q)
}
const aggregate={},digest=createHash('sha256')
let checked=0,rows=0,compared=0
for(const source of b.sources)for(const seed of source.keys){
  const buf=frameBytes(seed),old=previous(seed,buf)
  digest.update(String(seed)+'\0').update(buf)
  if(!buf.length||seed%5!==0)continue
  const v=float(buf)
  assert(v.length%D===0)
  if(old)assert.equal(v.length/D,old.length/ref.bank.stride)
  const legs={}
  for(let j=0;j<v.length;j+=D){
    const q=v.subarray(j,j+D),leg=q[1]
    const i=j/D*ref.bank.stride
    const check=old?.subarray(i,i+ref.bank.stride)
    if(check)assert.deepEqual(q.subarray(0,H),check.subarray(0,H))
    const metrics=asPair(forecast(ref,q,check),forecast(next,q))
    if(check)checked++
    else compared++
    rows++
    const band=q[2]<hz*60?'opening':q[2]<hz*120?'middle':'late'
    for(const id of check?['earlier']:['recent',band]){
      legs[id]??=[[],[]]
      legs[id][leg].push(metrics)
    }
  }
  for(const [k,q] of Object.entries(legs)){
    aggregate[k]??=metrics.map(()=>[])
    const pair=reduce(q.map(reduce))
    for(let i=0;i<metrics.length;i++)if(pair[i])aggregate[k][i].push(pair[i])
  }
}
if(fd!==null){
  assert.equal(fs.readSync(fd,Buffer.alloc(1),0,1,null),0)
  fs.closeSync(fd)
}
assert.equal(installed,seen.size)
assert.equal(prefix.digest('hex'),ref.m.input)
assert.equal(digest.digest('hex'),next.m.input)
assert.equal(rows,next.summary.locked)
assert(checked&&compared)
const report={old:ref.checksum,next:next.checksum,checked,compared,groups:{}}
for(const [k,items] of Object.entries(aggregate)){
  report.groups[k]=Object.fromEntries(metrics.map((name,i)=>[name,ci(items[i])]))
  console.log(k,items[0].length,items.map(v=>{const t=ci(v);return t&&[t.old,t.fresh,t.delta,t.lo,t.hi].map(x=>x.toFixed(5)).join('/')}).join(' '))
}
record(path.join(safe(next.name),'paired-'+ref.name+'.json'),report)
