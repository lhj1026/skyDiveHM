// Independent host control. Runs the actual ArkTS-compatible planner in Chromium.
// A frame callback precedes paint and is NOT a display presentation timestamp.
const fs = require('node:fs')
const path = require('node:path')
const http = require('node:http')
const {spawn} = require('node:child_process')
const ts = require(path.join(process.env.DEVECO_SDK_HOME, 'default/openharmony/ets/build-tools/ets-loader/node_modules/typescript'))
const code = ts.transpileModule(fs.readFileSync(path.join(__dirname,'../entry/src/main/ets/agent/Plan.ts'),'utf8'),
  {compilerOptions:{target:ts.ScriptTarget.ES2020,module:ts.ModuleKind.CommonJS}}).outputText

async function experiment() {
  const {Edge,plan,NodeRun}=exports
  const graph=[new Edge('save','save','saved'),new Edge('route','route','save')]
  const box=document.querySelector('main')
  const rows=[]
  const frame=()=>new Promise(resolve=>requestAnimationFrame(()=>resolve(performance.now())))
  for(let k=0;k<60;k++){
    box.replaceChildren()
    await frame()
    const run=new NodeRun(plan('route','saved',graph),()=>performance.now())
    function show(id) {
      const n=document.createElement(id==='saved'?'span':'button')
      n.id=id
      n.textContent=id
      if(id!=='saved') n.onclick=()=>show(id==='route'?'save':'saved')
      box.replaceChildren(n)
    }
    const observer=new MutationObserver(()=>{
      const n=box.firstElementChild
      if(!n || n.disabled)return
      run.observe(n.id, id=>{
        n.click()
        return !n.isConnected && box.firstElementChild.id===(id==='route'?'save':'saved')
      })
    })
    observer.observe(box,{childList:true})
    const start=performance.now()
    show('route')
    const boundary=await frame()
    observer.disconnect()
    const final=run.samples[1]
    if(run.cursor!==2 || final.proof<0 || box.firstElementChild.id!=='saved')throw Error('no proof')
    rows.push({effect:final.effect-start,proof:final.proof-start,lead:boundary-final.proof})
  }
  await fetch('/results',{method:'POST',body:JSON.stringify(rows)})
}
const tmp=fs.mkdtempSync(path.join(require('node:os').tmpdir(),'sky-frames-'))
let child,timeout
const server=http.createServer((req,res)=>{
  if(req.url==='/' && req.method==='GET'){
    res.setHeader('Content-Type','text/html')
    res.setHeader('Cross-Origin-Opener-Policy','same-origin')
    res.setHeader('Cross-Origin-Embedder-Policy','require-corp')
    return res.end('<main></main><script>const exports={};'+code+';('+experiment.toString()+')()</script>')
  }
  if(req.url!=='/results'||req.method!=='POST'||req.headers.origin!==origin){res.writeHead(404);return res.end()}
  let body=''
  req.on('data',chunk=>{body+=chunk})
  req.on('end',()=>{
    const rows=JSON.parse(body)
    const stats={platform:'Windows Chrome headless DOM, not HarmonyOS',count:rows.length,beforeNextRAF:rows.filter(r=>r.lead>0).length}
    for(const key of ['effect','proof','lead']){
      const x=rows.map(r=>r[key]).sort((a,b)=>a-b)
      stats[key+'Ms']={p50:+x[29].toFixed(3),p95:+x[56].toFixed(3)}
    }
    console.log(stats)
    fs.writeFileSync(path.join(__dirname,'../build/host-frame.json'),JSON.stringify({stats,rows},null,2))
    res.end('OK')
    clearTimeout(timeout)
    child.kill()
    server.close()
  })
})
let origin
server.listen(0,'127.0.0.1',()=>{
  origin='http://127.0.0.1:'+server.address().port
  child=spawn(process.env.CHROME_PATH||'C:/Program Files/Google/Chrome/Application/chrome.exe',
    ['--headless','--no-first-run','--disable-background-networking','--user-data-dir='+tmp,origin],{windowsHide:true,stdio:'ignore'})
  timeout=setTimeout(()=>{child.kill();server.close();process.exitCode=1;console.error('Host frame test timed out')},15000)
})
