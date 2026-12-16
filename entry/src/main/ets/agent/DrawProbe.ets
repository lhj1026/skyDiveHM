import { UIContext } from '@kit.ArkUI'
import { systemDateTime } from '@kit.BasicServicesKit'
import { Edge, NodeRun, plan } from './Plan'

function now(): number {
  return systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, true) / 1000000
}

export class DrawProbe {
  private ui: UIContext
  private run: NodeRun
  private started: number = now()
  private timer: number = -1
  private listening: boolean = false
  private execute: (action: string) => boolean
  private finish: (success: boolean, report: string) => void
  public prefix: string
  constructor(ui: UIContext, prefix: string, execute: (action: string) => boolean,
    finish: (success: boolean, report: string) => void) {
    this.prefix = prefix
    this.ui = ui
    this.execute = execute
    this.finish = finish
    const graph: Edge[] = [new Edge('save', 'save', 'saved'), new Edge('route', 'route', 'save')]
    this.run = new NodeRun(plan('route', 'saved', graph), now)
  }

  private attached(id: string): boolean {
    const n = this.ui.getFrameNodeById(this.prefix + id)
    return !!n && n.isAttached() && n.isVisible()
  }

  private drawing = (): void => {
    for (const row of this.run.samples) {
      if (this.attached(row.action)) this.run.draw(row.action)
    }
  }

  changed = (): void => {
    if (!this.listening) return
    try {
      const i = this.run.cursor
      const edge = this.run.steps[i]
      const id = this.run.samples[i].sent < 0 ? edge.action : edge.to
      if (!this.attached(id)) return
      this.run.observe(id, this.execute)
      if (this.run.stopped) { this.end(false, '状态不符，已停止'); return }
      if (this.run.cursor === this.run.steps.length) {
        const s = this.run.samples[1]
        const diff = s.draw < 0 ? '无绘制样本' : (s.effect < s.draw ? '早于绘制 ' +
          (s.draw - s.effect).toFixed(2) + ' ms' : '未早于绘制')
        this.end(true, '就绪→生效 ' + (s.effect - s.ready).toFixed(2) + ' ms · ' + diff +
          ' · 验证 ' + (s.proof - this.started).toFixed(1) + ' ms')
      }
    } catch (_) { this.end(false, '节点读取或执行失败') }
  }

  start(): void {
    const observer = this.ui.getUIObserver()
    this.listening = true
    observer.on('willDraw', this.drawing)
    observer.on('didLayout', this.changed)
    this.timer = setTimeout(() => this.end(false, '未观察到结果节点'), 3000)
  }

  private end(ok: boolean, message: string): void {
    if (!this.listening) return
    this.stop()
    console.info('SkyNodeTrace ' + this.prefix + ' start=' + this.started + ' ' + JSON.stringify(this.run.samples))
    this.finish(ok, message)
  }

  stop(): void {
    if (!this.listening) return
    this.listening = false
    this.run.stopped = true
    clearTimeout(this.timer)
    const observer = this.ui.getUIObserver()
    observer.off('willDraw', this.drawing)
    observer.off('didLayout', this.changed)
  }
}

