// Run the actual policy and controller with synthetic FrameNodes and a deterministic gesture transport.
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const root = path.join(__dirname, '../entry/src/main/ets/agent')
const ts = require(path.join(process.env.DEVECO_SDK_HOME, 'default/openharmony/ets/build-tools/ets-loader/node_modules/typescript'))
function load(file, bindings) {
  const text = fs.readFileSync(path.join(root, file), 'utf8')
  const js = ts.transpileModule(text, { compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }}).outputText
  const output = {}
  new Function('exports', 'require', js)(output, key => bindings[key])
  return output
}
const policy = load('Policy.ts', {})
const {Label,routeButton} = load('Visual.ts', {})
const anchors = [new Label('重置列表',400,100,20), new Label('验证',410,700,22)]
const route = new Label('雪山环线',120,240,25)
const button = new Label('+收藏',420,255,22)
const success = new Label('已收藏',420,255,22)
const locate = (lines, saved=false) => routeButton(lines,'雪山环线',saved)
assert.equal(locate([...anchors,route,button]),button)
assert.equal(locate([...anchors,route,success],true),success)
for (const lines of [[], [route,button], [...anchors,button], [...anchors,route,success],
  [...anchors,route,route,button], [...anchors,route,button,success],
  [...anchors,route,new Label('+收藏',420,400,22)],
  [...anchors,new Label('雪山环线',120,40,22),button]]) assert.equal(locate(lines),undefined)
const {command, Move, LocalPolicy, Observation} = policy
const model = new LocalPolicy()
for (let i = -300; i < 500; ++i) {
  if (i === 0 || i === 200) continue
  assert.equal(model.predict(new Observation(0, 200, i, false, false)), i < 0 ? Move.Previous : i > 200 ? Move.Next : Move.Tap)
}
assert.equal(command('帮我收藏雪山'), 2)
assert.equal(command('雪山，先停一下'), -2)
assert.equal(command('松林'), 1)
assert.equal(command('海湾'), 0)
assert.equal(model.predict(new Observation(0, 200, 100, false, true)), Move.Wait)
async function simulate(goal, offset, mode, height = 255) {
  let y = offset, saved = false, taps = 0, down = 0, moves = 0, cancelled = 0, swipes = 0, phase = -1
  let agent
  const tap = () => { taps++; if (mode !== 'ignored') { saved = true; agent.changes.notify(); agent.changes.notify() } }
  const scroll = dy => { y = Math.max(0, Math.min(912 - height, y + dy)); swipes++; if (!mode.startsWith("lazy")) agent.changes.notify() }
  const touch = (win, action, x, pos) => {
    if (mode === 'fallback') return 801
    if (action === 1) { down = pos; moves = 0 }
    if (action === 2) {
      ++moves
      if (mode === 'cancel') queueMicrotask(() => agent.stop())
    }
    if (action === 0) cancelled++
    if (action === 3) {
      if (moves) scroll((down - pos) / 3)
      else if (Math.abs((goal * 76 + 38 - y) * 3 - pos) <= 1) tap()
    }
    return 0
  }
  const node = (x, y, w, h) => ({
    getPositionToWindowWithTransform: () => ({x, y}), getMeasuredSize: () => ({width:w * 3,height:h * 3}),
    getUniqueId: () => 2, isAttached: () => true, isVisible: () => true, getChildrenCount: () => 12
  })
  let seeks = 0, ticks = 0, visual = 0, reads = 0
  const ui = { getWindowId: () => 10, vp2px: n => n * 3, px2vp: n => n / 3, getFrameNodeById(id) {
    ++reads
    if (mode === 'no-tree') return null
    if (id === 'routes' || id === 'route-content') return node(0,0,310,height)
    if (mode === 'no-control' || mode === 'missing' || (mode.startsWith('lazy') && !ticks)) return null
    if (mode === 'lazy' && ticks === 1) return {...node(0,0,1,1), isAttached: () => false}
    if (mode === 'lazy' && ticks === 2) return node(0,0,0,0)
    if (id === 'bookmark-' + goal) return node(222,goal*76 + 19 - y,76,38)
    if (id === 'saved-' + goal && saved) return node(230,0,30,12)
    return null
  }}
  const {LocalAgent} = load('LocalAgent.ets', {
    './Policy': {...policy,delay: async () => {}}, 'libskytouch.so': {default:{touch}}
  })
  agent = new LocalAgent(ui, {scrollBy: (_, dy) => scroll(dy), scrollToIndex(index) {
    assert.equal(index,goal);seeks++;scroll(goal*76+38-height/2-y)
    if (mode === 'lazy-cancel') queueMicrotask(() => agent.stop())
    if (mode === 'lazy') {
      const fire = () => { ticks++; agent.changes.notify(); if (ticks < 3) setImmediate(fire) }
      setImmediate(fire)
    }
    if (mode === 'missing') setTimeout(() => agent.stop(),250)
  }}, {
    visual: async () => {visual++;return 'visual'},
    beforeTouch: async () => true,
    inViewport: () => mode === 'no-control',
    scrolling: () => false, update: p => { phase=p }, fallbackTap: tap
  })
  if (['no-tree','no-control','missing','lazy-cancel'].includes(mode)) {
    await agent.run(goal)
    assert.equal(taps,0)
    assert.equal(visual,['no-tree','no-control'].includes(mode) ? 1 : 0)
    assert.equal(seeks, ['no-tree','no-control'].includes(mode) ? 0 : 1)
  } else if (mode === 'ignored') {
    await assert.rejects(agent.run(goal), /避免重复点击/)
    assert.equal(taps, 1)
  } else if (mode === 'cancel') {
    await agent.run(goal)
    assert.equal(cancelled, 1)
    assert.equal(taps, 0)
  } else {
    await agent.run(goal)
    assert.equal(phase, 3)
    assert.equal(taps, 1)
    if (goal === 11 && offset === 0) assert.ok(swipes > 0)
  }
  if (mode === 'missing') assert.equal(reads,6,'only initial and explicit scroll notification may read the tree')
  if (mode === 'lazy') assert.equal(seeks,1)
}
async function staticWindow() {
  let reads = 0, frames = 0
  const signal = new policy.ChangeSignal()
  const win = {
    getWindowProperties: () => ({id: 1, windowRect: {width: 540,height: 900}}),
    isFocused: () => true, isWindowShowing: () => true,
    snapshot: async () => {
      reads++
      return {getImageInfoSync: () => ({size: {width:540,height:900}}),scale: async()=>{},release: async()=>{}}
    }
  }
  const {visualRoute} = load('Ocr.ets', {
    '@kit.ArkUI': {FrameCallback:class {},window:{getLastWindow:async()=>win}},
    '@kit.CoreVisionKit': {textRecognition:{recognizeText:async()=>({blocks:[]})}},
    './Visual':load('Visual.ts',{}),'./Policy':policy
  })
  const ui = {getHostContext:()=>({}),getWindowId:()=>1,
    postFrameCallback(cb){frames++; queueMicrotask(()=>cb.onIdle(1))}}
  const result = assert.rejects(visualRoute(ui,'雪山环线',()=>true,signal),/未确认唯一目标/)
  await new Promise(resolve=>setTimeout(resolve,250))
  assert.deepEqual([reads,frames],[1,1])
  signal.notify(); signal.notify()
  await new Promise(resolve=>setImmediate(resolve))
  assert.deepEqual([reads,frames],[2,2])
  signal.close()
  await result
}
;(async () => {
  await staticWindow()
  const sig = new policy.ChangeSignal()
  sig.notify()
  assert.equal(await sig.after(0,Date.now()+100), true)
  assert.equal(await sig.after(1,Date.now()+10), false)
  assert.equal(sig.version,1)
  const stop = sig.after(1,Date.now()+100)
  sig.close()
  assert.equal(await stop,false)
  global.ScrollAlign = {CENTER: 1}
  for (const mode of ['lazy', 'lazy-cancel', 'missing', 'no-tree', 'no-control']) await simulate(11,0,mode)
  await simulate(3,657,'lazy')
  for(const h of [130, 255, 440, 620]) for(const id of [3,6,11]) for(const initial of [0,912-h]) {
    await simulate(id, initial, 'native', h)
    await simulate(id, initial, 'fallback', h)
  }
  await simulate(11,0,'cancel')
  await simulate(6,0,'ignored')
  console.log('PASS: policy, voice, 48 combinations, cancel, no duplicate tap, 6 lazy/missing paths, 10 OCR matches')
})().catch(err => {console.error(err); process.exitCode=1})

