const fs = require('node:fs')
const path = require('node:path')
const dir=path.join(__dirname,'../build')
const read=file=>fs.readFileSync(path.join(dir,file),'utf8').replace(/^\uFEFF/,'')
const events=read('settings-frames.log').split(/\r?\n/).flatMap(line=>{
  const m=line.match(/(\d+\.\d+): tracing_mark_write: B\|\d+\|H:(.*)/)
  return m?[{ms:Number(m[1])*1000,name:m[2]}]:[]
})
const round=n=>Math.round(n*1000)/1000
const rows=JSON.parse(read('phone-timing.json')).map(r=>{
  const [pass,query,ready,returned,proof,back,end]=r.times
  function find(pattern,after,until){
    const match=events.find(e=>e.ms>=after&&e.ms<until&&pattern.test(e.name))
    if(!match)throw Error('No matched event: '+pattern)
    return match.ms
  }
  const up=find(/^DispatchTouchEvent .*type=1\|/,ready,proof)
  const nav=find(/^NavDestination Page from  to .*display_settings/,up,proof)
  const layout=find(/^FlushLayoutTask/,nav,proof)
  const exit=find(/^NavDestination Page from .*display_settings to /,back,end)
  const fences=events.filter(e=>e.name.startsWith('PresentFence_0 ')&&e.ms>=layout&&e.ms<back)
  return {pass,query:round(ready-query),click:round(returned-ready),clickToVerified:round(proof-ready),
    releaseToNav:round(nav-up),releaseToLayout:round(layout-up),layoutToProof:round(proof-layout),
    layoutToBackRequest:round(back-layout),layoutToReturnNav:round(exit-layout),displayFenceCountBeforeBack:fences.length,
    backToHomeVerified:round(end-back)}
})
const samples=[...JSON.parse(read('node-device.json')),...JSON.parse(read('phone-node-uitest.json'))]
const local=samples.map(row=>{
  const s=row.samples[1]
  if(s.action!=='save'||s.draw<0||s.effect<0||s.proof<0)throw Error('Incomplete sample')
  return {readyToEffect:round(s.effect-s.ready),effectToWillDraw:round(s.draw-s.effect),startToProof:round(s.proof-row.start)}
})
function medians(arr){
  return Object.fromEntries(Object.keys(arr[0]).filter(k=>k!=='pass').map(k=>{
    const xs=arr.map(r=>r[k]).sort((a,b)=>a-b)
    return [k,round((xs[Math.floor((xs.length-1)/2)]+xs[Math.floor(xs.length/2)])/2)]
  }))
}
const summary={units:'ms except counts and pass index',device:'GRL-AL20',mode:'normal debug, UITest',note:'Display fences are global. No physical presentation timestamps.',localMedian:medians(local),crossAppMedian:medians(rows),local,settings:rows}
console.table(rows)
console.log(summary.localMedian,summary.crossAppMedian)
fs.writeFileSync(path.join(dir,'device-timing-summary.json'),JSON.stringify(summary,null,2))
