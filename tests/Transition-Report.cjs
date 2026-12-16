// Pipe filtered SkyTransition lines from one application process.
const batches = new Map()
for (const line of require('node:fs').readFileSync(0,'utf8').split(/\r?\n/)) {
  const match = line.match(/SkyTransition (ArkUI|Flutter|RNImage|RNText|WebView),(\d),(7514|2638),(\d),([^,\s]+)(?:,(-1|0|32),(-?[\d.]+))?\s*$/)
  if (!match) continue
  const [,page,index,before,count,data,delay='-1',trigger] = match
  const kind = page + ({'-1':'','0':'-next','32':'-32ms'})[delay]
  if (+index === 0) batches.set(kind,[])
  const batch = batches.get(kind)
  if (!batch || batch.length !== +index) throw Error('Missing sample for '+kind)
  const target = before === '7514' ? '2638' : '7514'
  const shots = data === 'none' ? [] : data.split('|').map(value=>{
    const [notice,returned,code,verified] = value.split('/')
    if (!['7514','2638','miss','error'].includes(code) ||
        ![notice,returned,verified].every(x=>Number.isFinite(+x))) throw Error('Invalid sample')
    return {notice:+notice,returned:+returned,code,verified:+verified}
  })
  const first = shots.filter(s=>s.code===target).sort((a,b)=>a.returned-b.returned)[0]
  batch.push({before,notifications:+count,trigger:trigger===undefined?shots[0]?.notice??-1:+trigger,shots,firstValidMs:first?.returned??null})
}
function median(values) {
  if (!values.length) return null
  values.sort((a,b)=>a-b)
  return +((values[Math.floor((values.length-1)/2)] + values[Math.floor(values.length/2)])/2).toFixed(3)
}
if (!batches.size) throw Error('No SkyTransition data')
const report=[]
for (const [kind,rows] of batches) {
  if (rows.length!==6) throw Error('Incomplete batch for '+kind)
  const winners=rows.filter(r=>r.firstValidMs!==null).map(r=>r.shots.find(s=>s.returned===r.firstValidMs && s.code!==r.before))
  const initial=rows.filter(r=>r.trigger>=0)
  report.push({kind,received:initial.length,valid:winners.length,
    firstShotValid:rows.filter(r=>r.shots.length && r.shots[0].returned===r.firstValidMs).length,
    medianMs:{firstNotice:median(initial.map(s=>s.trigger)),validNotice:median(winners.map(s=>s.notice)),
      snapshot:median(winners.map(s=>s.returned-s.notice)),clickToImage:median(winners.map(s=>s.returned)),
      clickToProof:median(winners.map(s=>s.verified))},rows})
}
console.log(JSON.stringify(report,null,2))
