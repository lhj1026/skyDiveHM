import { window } from '@kit.ArkUI'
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

class BufferEvents {
  listener?: () => void
  emit(): void { this.listener?.() }

  private started: boolean = false
  private cancel?: () => void
  private stopped: boolean = false
  stop(): void {
    this.stopped = true
    this.cancel?.()
    this.emit()
    if (this.started) native.stopVideo()
    this.started = false
  }
  get ended(): boolean { return this.stopped }

  async open(win: window.Window): Promise<void> {
    let received = 0
    let opened = false
    let ready: () => void = () => {}
    const access = new Promise<void>((resolve, reject) => {
      ready = () => {
        if (received && win.isFocused()) { opened = true; resolve() }
      }
      this.cancel = () => reject(new Error('录屏未授权或已结束'))
    })
    const focus = (event: window.WindowEventType): void => {
      if (event === window.WindowEventType.WINDOW_ACTIVE) ready()
      if (opened && event === window.WindowEventType.WINDOW_INACTIVE) this.stop()
    }
    win.on('windowEvent', focus)
    const deadline = setTimeout(() => this.stop(), 45000)
    try {
      const rc = native.startVideo((state: number[]) => {
        if (this.stopped) return
        if (state[0] !== 0) { this.stop(); return }
        if (received === state[2]) return
        received = state[2]
        if (!opened) ready()
        else this.emit()
      }, true)
      this.started = rc === 0
      if (rc !== 0) throw new Error('启动录屏失败 ' + rc)
      await access
    } finally {
      clearTimeout(deadline)
      win.off('windowEvent', focus)
      this.cancel = undefined
    }
  }
}

class Candidate {
  map: image.PixelMap
  notice: number
  returned: number
  constructor(map: image.PixelMap, notice: number, returned: number) {
    this.map = map
    this.notice = notice
    this.returned = returned
  }
}

// A notification can launch a snapshot while OCR is busy. Never build an OCR backlog.
async function transition(win: window.Window, before: Label, valid: () => boolean,
  kind: string, index: number, source: BufferEvents): Promise<Shot | undefined> {
  const id = win.getWindowProperties().id
  const target = before.text === '7514' ? '2638' : '7514'
  let origin = 0
  let closed = false
  let busy = false
  let pending = -1
  let first = -1
  let changes = 0
  let inspected = 0
  let winner: Shot | undefined = undefined
  let finish: () => void = () => {}
  const done = new Promise<void>(resolve => { finish = () => { closed = true; resolve() } })
  let waiting: Candidate | undefined = undefined
  let checking = false
  const verify = async (item: Candidate): Promise<void> => {
    checking = true
    try {
      const result = await codeIn(item.map)
      inspected++
      if (!closed && valid() && result.text === target) {
        winner = new Shot(item.notice, item.returned, result.text, ms() - origin)
        finish()
      }
    } catch (_) { finish() }
    finally {
      await item.map.release()
      checking = false
      if (waiting && !closed && valid()) {
        const latest = waiting
        waiting = undefined
        verify(latest)
      }
    }
  }
  const capture = async (notice: number): Promise<void> => {
    busy = true
    try {
      const map = await win.snapshot()
      const item = new Candidate(map, notice, ms() - origin)
      if (closed || !valid()) {
        await map.release()
      } else if (checking) {
        const old = waiting
        waiting = item
        if (old) await old.map.release()
      } else {
        verify(item)
      }
    } catch (_) { finish() }
    finally {
      busy = false
      if (!closed && pending >= 0 && valid()) {
        const next = pending
        pending = -1
        capture(next)
      }
    }
  }
  source.listener = () => {
    if (closed || !origin) return
    if (!valid()) { finish(); return }
    const at = ms() - origin
    if (first < 0) first = at
    ++changes
    if (busy) pending = at
    else capture(at)
  }
  const deadline = setTimeout(finish, 8000)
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
    clearTimeout(deadline)
    source.listener = undefined
    const unused = waiting as Candidate | undefined
    waiting = undefined
    if (unused) await unused.map.release()
  }
  if (!valid()) throw new Error('窗口已变化')
  const shot = winner as Shot | undefined
  console.info('SkySignal ' + [kind,index,before.text,changes,inspected,first.toFixed(3),
    shot?.notice.toFixed(3),shot?.returned.toFixed(3),shot?.verified.toFixed(3),shot?.code || 'miss'].join(','))
  return winner
}

@Component
export struct CapturePanel {
  @Prop kind: string
  @State running: boolean = false
  @State message: string = '确认上方数字可见后开始。可点击数字切换。'
  private version: number = 0
  private stream?: BufferEvents
  aboutToDisappear(): void { ++this.version; this.stream?.stop() }

  private async events(): Promise<void> {
    if (this.running) return
    const run = ++this.version
    const ui = this.getUIContext()
    const kind = this.kind
    this.running = true
    this.message = '请授权屏幕采集 · 仅本机检测变化'
    const stream = new BufferEvents()
    this.stream = stream
    const lost = (event: window.WindowEventType): void => {
      if (event === window.WindowEventType.WINDOW_INACTIVE) stream.stop()
    }
    let watched: window.Window | undefined = undefined
    try {
      const win = await window.getLastWindow(ui.getHostContext() as common.UIAbilityContext)
      if (run !== this.version || !win.isFocused()) throw new Error('窗口已变化')
      await stream.open(win)
      win.on('windowEvent', lost)
      watched = win
      this.message = '自动点击数字 6 次 · 请勿触屏'
      const rect = win.getWindowProperties().windowRect
      const active = (): boolean => {
        if (stream.ended || run !== this.version || this.kind !== kind || !win.isFocused()) return false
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
        const result = await transition(win, before, active, name + '-buffer', i, stream)
        if (!result) throw new Error('未确认新画面 · 已停止，不重试')
        notices.push(result.notice)
        times.push(result.returned)
      }
      this.message = '新图 ' + times.length + '/6 · 中位数 ms\n有效通知 ' + median(notices) + ' · 点击到截图 ' + median(times)
    } catch (err) {
      this.message = '中止 · ' + (err as Error).message
    } finally {
      stream.stop()
      watched?.off('windowEvent', lost)
      this.stream = undefined
      this.running = false
    }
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
        Button('画面通知').id('lab-events').enabled(!this.running).fontSize(13)
          .layoutWeight(1).height(44).backgroundColor('#143E35').onClick(() => this.events())
        Button('静态').id('lab-start').enabled(!this.running).fontSize(13)
          .layoutWeight(1).height(44).backgroundColor('#31574C').onClick(() => this.measure())
      }.width('100%')
    }.width('100%')
  }
}
