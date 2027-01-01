// Shared per-file weights. Average pooling sees broad pressure and max
// pooling keeps a single exposed file visible. Scalar output is plant log odds.
// Hold the scratch arrays inside the worker, never inside a game snapshot.
function layer(weights){
  const stride=weights[0].length,w=Float64Array.from(weights.flat(),n=>n/1e6)
  if(stride<2||weights.some(r=>r.length!==stride))throw Error('field shape')
  return (x,offset,y,at,rectify=true)=>{
    let k=0
    const end=offset+stride-1
    while(k<w.length){
      let v=w[k++]
      for(let j=offset;j<end;j++)v+=x[j]*w[k++]
      y[at++]=rectify?Math.max(0,v):v
    }
  }
}
export function evaluator(model){
  const {rows,local,shared,scale,layers}=model
  const n=layers.row.length,h=layers.base.length
  const row=layer(layers.row),base=layer(layers.base),out=layer(layers.out)
  const risk=layers.risk&&layer(layers.risk)
  if(layers.row[0].length!==local+1||layers.base[0].length!==shared+2*n+1||
    layers.out.length!==1||layers.out[0].length!==h+1||
    risk&&(layers.risk.length!==2||layers.risk[0].length!==h+n+1))throw Error('incompatible field weights')
  const a=new Float64Array(shared+local*rows),pool=new Float64Array(shared+2*n)
  const files=new Float64Array(rows*n),code=new Float64Array(h),raw=new Float64Array(1)
  const key=new Float64Array(n+h)
  return (x,aux=null)=>{
    if(x.length!==a.length)throw Error('field features')
    for(let k=0;k<a.length;k++)a[k]=Math.round(Math.max(-31,Math.min(31,x[k]))*scale)/scale
    pool.set(a.subarray(0,shared))
    pool.fill(0,shared)
    for(let y=0;y<rows;y++){
      const start=n*y
      row(a,shared+local*y,files,start)
      for(let j=0;j<n;j++){
        const v=files[start+j]
        pool[shared+j]+=v
        pool[shared+n+j]=Math.max(pool[shared+n+j],v)
      }
    }
    for(let j=0;j<n;j++)pool[shared+j]/=rows
    base(pool,0,code,0)
    out(code,0,raw,0,false)
    if(aux&&risk){
      key.set(code,n)
      for(let y=0;y<rows;y++){
        key.set(files.subarray(n*y,n*(y+1)))
        risk(key,0,aux,2*y,false)
      }
    }
    return raw[0]
  }
}