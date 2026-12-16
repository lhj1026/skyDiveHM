// Pipe SkySignal log lines from one process. Retain the last batch per page.
const batches = new Map()
for (const line of require('node:fs').readFileSync(0,'utf8').split(/\r?\n/)) {
  const match = line.match(/SkySignal (WebView|Flutter|RNImage|RNText|ArkUI)-buffer,(.*)$/)
  if (!match) continue
  const [,page,data] = match
  const [index,before,events,checks,first,notice,image,proof,after] = data.trim().split(',')
  if (index === '0') batches.set(page,[])
  const rows = batches.get(page)
  if (!rows || rows.length !== Number(index)) throw Error('Missing row for '+page)
  const valid = after !== 'miss'
  if (valid && !((after==='7514' && before==='2638') || (after==='2638' && before==='7514'))) throw Error(data)
  if (valid && !(+first>=0 && +notice>=+first && +image>=+notice && +proof>=+image &&
      +events>=+checks && +checks>0)) throw Error('Invalid event order '+data)
  rows.push({before,after,events:+events,checks:+checks,firstMs:+first<0?null:+first,
    noticeMs:valid?+notice:null,imageMs:valid?+image:null,proofMs:valid?+proof:null})
}
function median(values) {
  const a=values.filter(v=>v!==null).sort((x,y)=>x-y)
  const n=a.length
  return n ? +((a[Math.floor((n-1)/2)]+a[Math.floor(n/2)])/2).toFixed(3) : null
}
if (!batches.size) throw Error('No SkySignal records')
const report = Array.from(batches,([page,rows])=>{
  const valid=rows.filter(r=>r.imageMs!==null)
  if (rows.length!==6 || valid.length!==6) process.exitCode=1
  const fields=['firstMs','noticeMs','imageMs','proofMs']
  return {page,hits:valid.length,median:Object.fromEntries(fields.map(k=>[k,median(rows.map(r=>r[k]))])),rows}
})
console.log(JSON.stringify(report,null,2))
