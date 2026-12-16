// Read locally filtered HiLog lines via stdin. No source pixels, bundle names or raw OCR.
const fs = require('node:fs')
const input = fs.readFileSync(0,'utf8')
const runs = new Map()
for (const line of input.split(/\r?\n/)) {
  const m = line.match(/SkyCaptureLab (ArkUI|WebView|Flutter|RNOH),(\d+),(true|false),(found|absent|unknown),(\d+),(\d+),([\d.]+),([\d.]+),([\d.]+),([\d.]+),(7514|2638|miss)\s*$/)
  if (!m) continue
  const [, kind, seq, attached, inspector, width, height, ...values] = m
  const key = kind === 'RNOH' ? kind + (attached === 'true' ? '-Text' : '-Image') : kind
  if (+seq === 0) runs.set(key,{kind:key,attached:attached==='true',inspector,width:+width,height:+height,rows:[]})
  const run=runs.get(key)
  if (!run || run.rows.length !== +seq || run.inspector !== inspector ||
      run.width !== +width || run.height !== +height || run.attached !== (attached==='true')) continue
  run.rows.push(values.map(v=>v==='miss'?null:Number(v)))
}
function median(a) {
  const s=a.slice().sort((x,y)=>x-y),i=Math.floor(s.length/2)
  return +((s[i]+s[s.length-1-i])/2).toFixed(3)
}
const report=[]
for(const r of runs.values()){
  const {rows,...info}=r
  if(rows.length!==6){ console.error('Incomplete',r.kind,rows.length);process.exitCode=1;continue }
  const [snapshot,scale,ocr,total]=[0,1,2,3].map(i=>median(rows.map(row=>row[i])))
  report.push({...info,hits:rows.filter(a=>a[4]===7514 || a[4]===2638).length,
    medianMs:{snapshot,scale,ocr,total},samples:rows})
}
if(!report.length) throw Error('No complete SkyCaptureLab run')
console.log(JSON.stringify(report,null,2))
