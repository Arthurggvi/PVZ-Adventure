// 为离线环境展开已审核的合成训练样本。禁止覆盖用户已经修改的样本。
import fs from 'node:fs'
import path from 'node:path'
import {gunzipSync} from 'node:zlib'
import {createHash} from 'node:crypto'
import {strict as assert} from 'node:assert'
const sha=x=>createHash('sha256').update(x).digest('hex')
const meta=JSON.parse(fs.readFileSync('manifest.json','utf8'))
const entries=Object.entries(meta.sha256)
for(const [k,v] of entries){
  assert(!k.includes('..')&&!path.isAbsolute(k))
  const data=fs.readFileSync(k)
  const hash=k.endsWith('.gz')?sha(data):sha(data.toString().replaceAll('\r\n','\n'))
  assert.equal(hash,v,k)
}
const files=new Map()
for(const [filename] of entries.filter(([k])=>k.startsWith('samples/'))){
  assert(/^samples\/part-[0-9]+\.json\.gz$/.test(filename))
  for(const [key,text] of JSON.parse(gunzipSync(fs.readFileSync(filename)))){
    assert(/^lab\/mirror\/[\w-]+\/(?:blocks\/)?[\w-]+\.json$/.test(key))
    assert(!files.has(key))
    files.set(key,text)
  }
}
assert.equal(files.size,meta.samples.count)
const digest=createHash('sha256')
for(const [k,v] of files){
  digest.update(k+'\0').update(v)
  if(fs.existsSync(k))assert.equal(sha(fs.readFileSync(k)),sha(v),'已有文件不同，保留原文件 '+k)
}
assert.equal(digest.digest('hex'),meta.samples.sha256)
let made=0
for(const [k,v] of files){
  if(fs.existsSync(k))continue
  fs.mkdirSync(path.dirname(k),{recursive:true})
  fs.writeFileSync(k,v,{flag:'wx'})
  made++
}
console.log('合成资料校验通过，共',files.size,'份，本次新增',made,'份')
