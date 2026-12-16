import { window } from '@kit.ArkUI'
import { common } from '@kit.AbilityKit'
import { systemDateTime } from '@kit.BasicServicesKit'
import { recognize } from './Ocr'

function ms(): number {
  return systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, true) / 1000000
}

function median(times: number[]): string {
  if (!times.length) return '—'
  const sorted = times.slice().sort((a: number, b: number) => a - b)
  const m = Math.floor(sorted.length / 2)
  return ((sorted[m] + sorted[sorted.length - 1 - m]) / 2).toFixed(1)
}

@Component
export struct CapturePanel {
  @Prop kind: string
  @State running: boolean = false
  @State message: string = '确认上方数字可见后开始。可点击数字切换。'
  private version: number = 0
  aboutToDisappear(): void { ++this.version }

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
      Button(this.running ? '测量中…' : '测量截屏和 OCR').id('lab-start').enabled(!this.running)
        .width('100%').height(44).backgroundColor('#143E35').onClick(() => this.measure())
    }.width('100%')
  }
}
