import { window, FrameCallback, UIContext } from '@kit.ArkUI'
import { common } from '@kit.AbilityKit'
import { systemDateTime } from '@kit.BasicServicesKit'
import { recognize } from './Ocr'
import { image } from '@kit.ImageKit'
import { Label } from './Visual'
import native from 'libskytouch.so'

function ms(): number {
  return systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, true) / 1000000
}

function median(times: number[]): string {
  if (!times.length) return '—'
  const sorted = times.slice().sort((a: number, b: number) => a - b)
  const m = Math.floor(sorted.length / 2)
  return ((sorted[m] + sorted[sorted.length - 1 - m]) / 2).toFixed(1)
}

async function codeIn(map: image.PixelMap): Promise<Label> {
  const scale = Math.min(1, 540 / map.getImageInfoSync().size.width)
  await map.scale(scale, scale)
  const hits = (await recognize(map)).filter(l => l.text === '7514' || l.text === '2638')
  if (hits.length !== 1) return new Label('miss', 0, 0, 0)
  const l = hits[0]
  return new Label(l.text, Math.round(l.x / scale), Math.round(l.y / scale), l.h / scale)
}

class Shot {
  notice: number
  returned: number
  code: string
  verified: number
  constructor(notice: number, returned: number, code: string, verified: number) {
    this.notice = notice
    this.returned = returned
    this.code = code
    this.verified = verified
  }
}

class OnceAfterFrame extends FrameCallback {
  private action: () => void
  constructor(action: () => void) { super(); this.action = action }
  onIdle(timeLeftInNano: number): void { this.action() }
}

// Only real redraw notifications can schedule captures. Serialize OCR, not snapshots.
async function transition(win: window.Window, before: Label, valid: () => boolean,
  kind: string, index: number, ui: UIContext, delay: number): Promise<Shot | undefined> {
  const id = win.getWindowProperties().id
  const target = before.text === '7514' ? '2638' : '7514'
  const shots: Shot[] = []
  let origin = 0
  let closed = false
  let count = 0
  let trigger = -1
  let winner: Shot | undefined = undefined
  let work: Promise<void> = Promise.resolve()
  let finish: () => void = () => {}
  const done = new Promise<void>(resolve => { finish = () => { closed = true; resolve() } })
  const capture = async (notice: number, previous: Promise<void>): Promise<void> => {
    let map: image.PixelMap | undefined = undefined
    let returned = -1
    try {
      map = await win.snapshot()
      returned = ms() - origin
      await previous
      if (!valid() || (winner && returned >= winner.returned)) return
      const result = await codeIn(map)
      const shot = new Shot(notice, returned, result.text, ms() - origin)
      shots.push(shot)
      if (result.text === target && valid()) {
        winner = shot
        finish()
      }
    } catch (_) {
      await previous
      shots.push(new Shot(notice, returned, 'error', ms() - origin))
    } finally {
      if (map) await map.release()
    }
  }
  const redraw = (frame: window.FrameMetrics): void => {
    const now = ms()
    if (closed || !origin || count >= 6 || !valid() || (delay >= 0 && count > 0)) return
    count++
    if (trigger < 0) trigger = now - origin
    if (delay < 0) {
      work = capture(now - origin, work)
      return
    }
    // One frame callback per click, never chain another callback on a miss.
    const once = new OnceAfterFrame(() => {
      if (!closed && valid()) work = capture(ms() - origin, work)
    })
    if (delay === 0) ui.postFrameCallback(once)
    else ui.postDelayedFrameCallback(once, delay)
  }
  win.on('frameMetricsMeasured', redraw)
  const limit = setTimeout(finish, 1200)
  try {
    origin = ms()
    if (native.touch(id, 1, before.x, before.y) !== 0) throw new Error('按下失败')
    if (native.touch(id, 3, before.x, before.y) !== 0) {
      native.touch(id, 0, before.x, before.y)
      throw new Error('抬起失败')
    }
    await done
  } finally {
    closed = true
    clearTimeout(limit)
    win.off('frameMetricsMeasured', redraw)
    await work
  }
  if (!valid()) throw new Error('窗口已变化')
  const details = shots.map(s => [s.notice.toFixed(3),s.returned.toFixed(3),s.code,s.verified.toFixed(3)].join('/'))
  console.info('SkyTransition ' + [kind,index,before.text,count,details.join('|') || 'none',delay,trigger.toFixed(3)].join(','))
  return winner
}

@Component
export struct CapturePanel {
  @Prop kind: string
  @State running: boolean = false
  @State message: string = '确认上方数字可见后开始。可点击数字切换。'
  private version: number = 0
  aboutToDisappear(): void { ++this.version }

  private async events(delay: number): Promise<void> {
    if (this.running) return
    const run = ++this.version
    const ui = this.getUIContext()
    const kind = this.kind
    this.running = true
    this.message = '自动点击数字 6 次 · 请勿触屏'
    try {
      const win = await window.getLastWindow(ui.getHostContext() as common.UIAbilityContext)
      const rect = win.getWindowProperties().windowRect
      const active = (): boolean => {
        if (run !== this.version || this.kind !== kind || !win.isFocused()) return false
        const p = win.getWindowProperties()
        return p.id === ui.getWindowId() && p.windowRect.width === rect.width && p.windowRect.height === rect.height
      }
      const name = kind === 'RNOH' ? (ui.getFrameNodeById('sky-inner') ? 'RNText' : 'RNImage') : kind
      const notices: number[] = [], times: number[] = []
      for (let i = 0; i < 6; i++) {
        if (!active()) throw new Error('窗口已变化')
        // One pre-action reference per independent click, never a readiness check loop.
        const reference = await win.snapshot()
        let before: Label
        try { before = await codeIn(reference) } finally { await reference.release() }
        const card = ui.getFrameNodeById('lab-card')
        if (!active() || !card || before.text === 'miss') throw new Error('未定位数字')
        const pos = card.getPositionToWindowWithTransform()
        const x = before.x - ui.vp2px(pos.x), y = before.y - ui.vp2px(pos.y)
        const size = card.getMeasuredSize()
        if (x <= 0 || y <= 0 || x >= size.width || y >= size.height) throw new Error('目标超出卡片')
        const result = await transition(win, before, active, name, i, ui, delay)
        if (result) {
          notices.push(result.notice)
          times.push(result.returned)
        }
      }
      this.message = '新图 ' + times.length + '/6 · 中位数 ms\n有效通知 ' + median(notices) + ' · 点击到截图 ' + median(times)
    } catch (err) {
      this.message = '中止 · ' + (err as Error).message
    } finally { this.running = false }
  }

  private async measure(): Promise<void> {
    if (this.running) return
    const run = ++this.version
    this.running = true
    this.message = '正在测量 6 次 · 保持画面静止'
    const ui = this.getUIContext()
    const snaps: number[] = []
    const costs: number[] = []
    const total: number[] = []
    const kind = this.kind
    let hits = 0
    try {
      const win = await window.getLastWindow(ui.getHostContext() as common.UIAbilityContext)
      const active = (): boolean => run === this.version && kind === this.kind &&
        win.isFocused() && win.getWindowProperties().id === ui.getWindowId()
      if (!active()) throw new Error('窗口已变化')
      const node = ui.getFrameNodeById('sky-inner')
      const attached = !!node && node.isAttached()
      let tree = ''
      try { tree = ui.getFilteredInspectorTreeById('lab-card', 48) } catch (_) {}
      const inspect = !tree || tree === '{}' ? 'unknown' : /"(7514|2638)"/.test(tree) ? 'found' : 'absent'
      // Fixed-size benchmark. No iteration waits for readiness or retries a miss.
      for (let i = 0; i < 6; ++i) {
        if (!active()) throw new Error('窗口已变化')
        const start = ms()
        const map = await win.snapshot()
        const snapped = ms()
        try {
          const size = map.getImageInfoSync().size
          const scale = Math.min(1, 540 / size.width)
          await map.scale(scale, scale)
          const scaled = ms()
          const labels = await recognize(map)
          const end = ms()
          if (!active()) throw new Error('窗口已变化')
          const matches = labels.filter((l) => l.text === '7514' || l.text === '2638')
          const hit = matches.length === 1
          if (hit) ++hits
          snaps.push(snapped - start)
          costs.push(end - scaled)
          total.push(end - start)
          console.info('SkyCaptureLab ' + [kind, i, attached, inspect, size.width, size.height,
            (snapped-start).toFixed(3), (scaled-snapped).toFixed(3), (end-scaled).toFixed(3),
            (end-start).toFixed(3), hit ? matches[0].text : 'miss'].join(','))
        } finally {
          await map.release()
        }
      }
      this.message = '节点 ' + (attached ? '可查' : '未命中') + ' · 识别 ' + hits + '/6 · 中位数 ms\n截屏 ' +
        median(snaps) + ' · OCR ' + median(costs) + ' · 总计 ' + median(total)
    } catch (err) {
      if (run === this.version) this.message = '中止 · ' + (err as Error).message
    } finally {
      if (run === this.version) this.running = false
    }
  }

  build() {
    Column({space: 10}) {
      Text(this.message).fontSize(14).fontColor('#143E35').id('lab-report').height(56).maxLines(3)
      Row({space: 8}) {
        Button('通知').id('lab-events').enabled(!this.running).fontSize(13)
          .layoutWeight(1).height(44).backgroundColor('#143E35').onClick(() => this.events(-1))
        Button('下一帧').id('lab-next').enabled(!this.running).fontSize(13)
          .layoutWeight(1).height(44).backgroundColor('#143E35').onClick(() => this.events(0))
        Button('+32ms').id('lab-later').enabled(!this.running).fontSize(13)
          .layoutWeight(1).height(44).backgroundColor('#143E35').onClick(() => this.events(32))
        Button('静态').id('lab-start').enabled(!this.running).fontSize(13)
          .layoutWeight(1).height(44).backgroundColor('#31574C').onClick(() => this.measure())
      }.width('100%')
    }.width('100%')
  }
}
