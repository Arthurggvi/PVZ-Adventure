// Recompute the frozen test metrics with the game's CPU implementation.
// This command needs only Node and synthetic position features.
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {evaluator} from './eve-field-infer.mjs'
const lab=process.env.STAR_LAB||path.resolve('lab')
const tag=process.argv[2]||'fiveLiveB'
assert(path.isAbsolute(lab)&&/^\w+$/.test(tag))
const folder=v=>path.join(lab,'mirror',v)
const read=(v,k)=>fs.readFileSync(path.join(folder(v),k+'.json'))
const doc=(v,k)=>JSON.parse(read(v,k))
const hash=()=>createHash('sha256')
const model=doc(tag,'model'),src=model.source
assert(/^\w+$/.test(src)&&model.refit)
const meta=doc(src,'bank'),summary=doc(src,'summary'),target=doc(tag,'reserved')
assert.equal(target.source,hash().update(read(tag,'model')).digest('hex'))
assert.equal(model.input,summary.input)
assert.equal(model.rules,meta.rules)
const {header:H,rows:R,stride:D,scale:S}=meta
assert.equal(H,6+R*2)
assert.equal(S,model.scale)
assert.equal(D,H+model.shared+R*model.local)
assert.equal(R,model.rows)
assert.equal(os.endianness(),'LE')
const run=evaluator(model),x=new Float64Array(D-H),z=new Float64Array(R*2)
const stats=()=>({weight:0,correct:0,yes:0,brier:0,loss:0,events:0,lead:0,mean:0})
const all=stats(),old=stats(),events=[stats(),stats()]
function account(a,actual,raw,w){
  const p=1/(1+Math.exp(-raw))
  a.weight+=w
  a.correct+=w*Number((raw>=0)===!!actual)
  a.yes+=w*actual
  a.brier+=w*(p-actual)**2
  a.loss+=w*(Math.max(0,raw)-raw*actual+Math.log1p(Math.exp(-Math.abs(raw))))
  a.mean+=w*p
}
function check(a,w){
  for(let k=0;k<x.length;k++)x[k]=a[H+k]/S
  const prior=a[4]/S,v=run(x,z)+(model.residual?prior:0)
  account(all,a[0],v,w)
  account(old,a[0],prior,w)
  for(let j=0;j<2;j++){
    let best=-Infinity,num=0,hits=0,lost=false
    for(let y=0;y<R;y++){
      const expected=a[6+j*R+y],value=z[2*y+j]
      if(expected<0)continue
      account(events[j],expected,value,w)
      if(value>best){best=value;num=0;hits=0}
      if(value===best){num++;hits+=expected}
      lost||=expected>0
    }
    if(lost){
      events[j].events+=w
      events[j].lead+=w*(hits/num)
    }
  }
}
const data=path.join(folder(src),summary.input+'.rows')
const file=fs.openSync(data,'r')
const digest=hash(),prefix=Buffer.alloc(4)
const seeds=new Set(),excluded=[]
let held=0,rows=0,total=0
try{
  for(const book of meta.sources){
    assert(['full-3v3','cross'].includes(book.mode))
    for(const n of book.keys){
      assert(Number.isSafeInteger(n)&&n>0&&!seeds.has(n))
      seeds.add(n)
      assert.equal(fs.readSync(file,prefix),4)
      const bytes=prefix.readUInt32LE()
      assert(bytes<100000*D*2&&bytes%(D*2)===0)
      const raw=Buffer.alloc(bytes)
      assert.equal(fs.readSync(file,raw),bytes)
      digest.update(String(n)+'\0').update(raw)
      if(!bytes){excluded.push(n);continue}
      total+=bytes/(D*2)
      if(n%5!==0)continue
      const view=new Int16Array(raw.buffer,raw.byteOffset,bytes/2)
      held++
      const count=[0,0]
      for(let at=0;at<view.length;at+=D)count[view[at+1]]++
      assert(count[0]>0&&count[1]>0&&count[0]+count[1]===view.length/D)
      for(let at=0;at<view.length;at+=D){
        check(view.subarray(at,at+D),1/count[view[at+1]])
        rows++
      }
    }
  }
  assert.equal(fs.readSync(file,prefix),0)
}finally{fs.closeSync(file)}
assert.deepEqual(excluded.sort((a,b)=>a-b),summary.invalid.slice().sort((a,b)=>a-b))
assert.equal(digest.digest('hex'),model.input)
assert.equal(total,summary.positions)
assert.equal(rows,summary.locked)
assert.equal(rows,target.positions)
assert.equal(held,target.groups)
function compare(v,r){
  const report={accuracy:v.correct/v.weight,brier:v.brier/v.weight,logloss:v.loss/v.weight,
    estimated:v.mean/v.weight,observed:v.yes/v.weight}
  if(v.events)report.leadHit=v.lead/v.events
  for(const [k,n] of Object.entries(report)){
    const tolerance=k==='accuracy'||k==='leadHit'?.0002:.000001
    assert(Math.abs(n-r[k])<tolerance,k+' disagrees with Python '+n+' vs '+r[k])
  }
  return Object.fromEntries(Object.entries(report).map(([k,n])=>[k,+n.toFixed(6)]))
}
console.log(JSON.stringify({rows,held,prior:compare(old,target.prior),fitted:compare(all,target),
   targetBreak:compare(events[0],target.targetBreak),cartLost:compare(events[1],target.cartLost)}))
