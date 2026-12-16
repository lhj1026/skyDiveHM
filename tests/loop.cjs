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
  const tap = () => { taps++; if (mode !== 'ignored') saved = true }
  const scroll = dy => { y = Math.max(0, Math.min(912 - height, y + dy)); swipes++ }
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
    getUniqueId: () => 2, isAttached: () => true, getChildrenCount: () => 12
  })
  const ui = { getWindowId: () => 10, vp2px: n => n * 3, px2vp: n => n / 3, getFrameNodeById(id) {
    if (id === 'routes' || id === 'route-content') return node(0,0,310,height)
    if (id === 'bookmark-' + goal) return node(222,goal*76 + 19 - y,76,38)
    if (id === 'saved-' + goal && saved) return node(230,0,30,12)
    return null
  }}
  const {LocalAgent} = load('LocalAgent.ets', {
    './Policy': {...policy,delay: async () => {}}, 'libskytouch.so': {default:{touch}}
  })
  agent = new LocalAgent(ui, {scrollBy: (_, dy) => scroll(dy)}, {
    motion: () => 0, update: p => { phase=p }, fallbackTap: tap
  })
  if (mode === 'ignored') {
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
}
;(async () => {
  for(const h of [130, 255, 440, 620]) for(const id of [3,6,11]) for(const initial of [0,912-h]) {
    await simulate(id, initial, 'native', h)
    await simulate(id, initial, 'fallback', h)
  }
  await simulate(11,0,'cancel')
  await simulate(6,0,'ignored')
  console.log('PASS: policy boundaries, voice, 48 viewport/route/transport cases, cancel, no duplicate tap')
})().catch(err => {console.error(err); process.exitCode=1})

