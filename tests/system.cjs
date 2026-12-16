// Executes the extension state machine against in-memory window and storage adapters only.
const assert = require('node:assert/strict')
const path = require('node:path')
const fs = require('node:fs')
const ts = require(path.join(process.env.DEVECO_SDK_HOME,'default/openharmony/ets/build-tools/ets-loader/node_modules/typescript'))
const files = new Map()
function load(file, deps) {
  const src = fs.readFileSync(path.join(__dirname,'../system',file==='Plan'?'../entry/src/main/ets/agent/Plan.ts':file+'.ets'),'utf8')
  const js = ts.transpileModule(src,{compilerOptions:{target:ts.ScriptTarget.ES2020,module:ts.ModuleKind.CommonJS}}).outputText
  const out = {}
  new Function('exports','require',js)(out, name=>deps[name])
  return out
}
const mode = load('SystemMode',{'@kit.CoreFileKit':{fileIo:{
  OpenMode:{}, openSync:path=>({fd:path}), writeSync:(name,v)=>files.set(name,v),closeSync:()=>{},
  readTextSync:path=>files.get(path)||''
}}})
const Extension=load('SkyExtension',{'./SystemMode':mode,'./Plan':load('Plan',{}),
  '@kit.AccessibilityKit':{AccessibilityAction:{CLICK:'tap',SCROLL_FORWARD:'scroll'},AccessibilityExtensionAbility:class {}}}).default
async function scenario(type, expected, result) {
  files.clear()
  const e = new Extension()
  const actions = []
  const bundleName = 'demo.test.notes'
  let view = 0, reads = 0
  const element = (label, clickable, scrollable) => ({
    text:label,bundleName,windowId:1,isVisible:true,isEnable:true,clickable,scrollable,isPassword:type==='password',
    async executeAction(a){ actions.push(a); if(type!=='stuck') ++view
      if(type!=='silent') e.onAccessibilityEventInfo({target:{bundleName}}) }
  })
  e.context = {filesDir:'app',async getRootInActiveWindow(){
    ++reads
    if(type==='cancel' && reads===2) mode.cancelPhoneTask('app')
    return {bundleName:type==='switch' && reads===2 ? 'another.app' : bundleName,windowId:1}
  },async getElements(){
    if(type==='delayed' && !view){
      if(reads===1) setImmediate(()=>{ view=1; e.onAccessibilityEventInfo({target:{bundleName}}) })
      return [{...element('帮助',true,false),isEnable:false}]
    }
    if(type==='multi' && !view) return [element('目录',true,false)]
    if(type==='ambiguous') return [element('帮助',true,false),element('帮助',true,false)]
    if(type==='prior') return [element('帮助',true,false),element('使用指南',false,false)]
    if(type==='missing') return [element('目录',false,true)]
    if(view===0 && type!=='stuck' && type!=='silent') return [element('目录',false,true)]
    if(view<2) return [element('帮助',true,false)]
    return [element('使用指南',false,false)]
  }}
  let finished
  const completion = new Promise(resolve => { finished = resolve })
  const finish = e.finish.bind(e)
  e.finish = (token,message) => { finish(token,message); finished() }
  e.onAccessibilityConnect()
  mode.armTask('app',bundleName,'帮助','使用指南',type==='multi'?'目录':'')
  if(type==='timeout')files.set('app/sky-task','1000:3:demo.test.notes:帮助:使用指南')
  e.onAccessibilityEventInfo({target:{bundleName:'other'}})
  e.onAccessibilityEventInfo({target:{bundleName}})
  e.onAccessibilityEventInfo({target:{bundleName}})
  if (e.busy) {
    const timer = setTimeout(()=>{throw Error(type+' did not finish')},3300)
    await completion
    clearTimeout(timer)
  }
  if (type === 'stuck' || type === 'missing') assert.equal(reads,3,'no watchdog rescan')
  if (type === 'silent') assert.equal(reads,2,'pre-dispatch signals must not trigger proof reads')
  assert.equal(e.busy,false,type)
  assert.deepEqual(actions,expected,type)
  assert.ok(mode.readPhoneStatus('app').includes(result),type)
}
;(async()=>{
  for (const t of ['password','ambiguous','prior','cancel','switch','timeout']) await scenario(t,[], '')
  await scenario('missing',['scroll'],'没有找到')
  await scenario('stuck',['tap'],'未识别')
  await scenario('silent',['tap'],'未识别')
  await scenario('normal',['scroll','tap'],'已验证')
  await scenario('multi',['tap','tap'],'已验证')
  await scenario('delayed',['tap'],'已验证')
  assert.match(mode.armTask('app','demo.test.notes','帮助','使用指南','删除'),/敏感/)
  console.log('PASS: 13 simulated cross-app scenarios')
})().catch(e=>{console.error(e);process.exitCode=1})


