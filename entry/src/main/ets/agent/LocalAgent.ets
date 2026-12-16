import { FrameNode, UIContext } from '@kit.ArkUI'
import native from 'libskytouch.so'
import { ChangeSignal, DecisionModel, LocalPolicy, Move, Observation, delay } from './Policy'

export class Rect {
  public x: number
  public y: number
  public w: number
  public h: number
  public uid: number
  constructor(x: number, y: number, w: number, h: number, uid: number) {
    this.x = x
    this.y = y
    this.w = w
    this.h = h
    this.uid = uid
  }
  midY(): number { return this.y + this.h / 2 }
  midX(): number { return this.x + this.w / 2 }
}
class Shot {
  public view: Rect
  public target: Rect
  public saved: boolean
  public count: number
  constructor(view: Rect, target: Rect, saved: boolean, count: number) {
    this.view = view
    this.target = target
    this.saved = saved
    this.count = count
  }
}
export interface Feedback {
  update: (phase: number, message: string, count: number) => void
  scrolling: () => boolean
  inViewport: (index: number) => boolean
  beforeTouch: () => Promise<boolean>
  fallbackTap: (id: number) => void
  visual: () => Promise<string>
}
export class LocalAgent {
  private serial: number = 0
  changes: ChangeSignal = new ChangeSignal()
  private held: boolean = false
  private lastX: number = 0
  private lastY: number = 0
  private windowId: number = -1
  private model: DecisionModel = new LocalPolicy()
  private ui: UIContext
  private scroller: Scroller
  private feedback: Feedback
  constructor(ui: UIContext, scroller: Scroller, feedback: Feedback) {
    this.ui = ui
    this.scroller = scroller
    this.feedback = feedback
  }

  stop(): void {
    ++this.serial
    this.changes.close()
    if (this.held) this.touch(0, this.lastX, this.lastY)
  }

  private rect(node: FrameNode): Rect {
    const pos = node.getPositionToWindowWithTransform()
    const size = node.getMeasuredSize()
    return new Rect(this.ui.vp2px(pos.x), this.ui.vp2px(pos.y), size.width, size.height, node.getUniqueId())
  }

  private saved(goal: number): boolean {
    const marker = this.ui.getFrameNodeById('saved-' + goal)
    return !!marker && marker.isAttached() && marker.isVisible()
  }

  private sense(goal: number): Shot | undefined {
    const view = this.ui.getFrameNodeById('routes')
    const target = this.ui.getFrameNodeById('bookmark-' + goal)
    if (!view || !view.isAttached() || !view.isVisible()) return undefined
    if (!target || !target.isAttached() || !target.isVisible()) return undefined
    const box = this.rect(view)
    const button = this.rect(target)
    if (box.h < this.ui.vp2px(78)) throw new Error('请展开窗口后重试')
    if (button.w < 1 || button.h < 1) return undefined
    return new Shot(box, button, this.saved(goal), view.getChildrenCount())
  }

  private touch(phase: number, x: number, y: number): boolean {
    this.lastX = x
    this.lastY = y
    if (phase === 0) this.held = false
    try {
      const ok = this.windowId >= 0 && native.touch(this.windowId, phase, Math.round(x), Math.round(y)) === 0
      if (phase === 1) this.held = ok
      if (phase === 3 && ok) this.held = false
      return ok
    } catch (_) { return false }
  }

  private async gesture(run: number, x: number, from: number, to: number): Promise<boolean> {
    this.windowId = this.ui.getWindowId() ?? -1
    if (!this.touch(1, x, from)) return false
    if (from !== to) {
      for (let step = 1; step <= 9; ++step) {
        await delay(15)
        if (this.serial !== run) return false
        const u = step / 9
        if (!this.touch(2, x, from + (to - from) * (1 - (1 - u) * (1 - u)))) {
          this.touch(0, this.lastX, this.lastY)
          return false
        }
      }
    }
    await delay(from === to ? 24 : 42)
    if (run !== this.serial) return false
    const up = this.touch(3, x, to)
    if (!up) this.touch(0, x, to)
    return up
  }

  async run(goal: number, reset: boolean = false): Promise<string> {
    this.stop()
    const run = this.serial
    const changes = new ChangeSignal()
    this.changes = changes
    let fallback = false
    let steps = 0
    let sought = false
    const start = Date.now()
    const deadline = start + 10000
    // Reset changes both list position and saved state in the same UI transaction.
    if (reset && !await this.feedback.beforeTouch()) throw new Error('重置未完成')
    while (this.serial === run && steps < 24 && Date.now() < deadline) {
      const seen = changes.version
      if (this.feedback.scrolling() || (reset && this.saved(goal))) {
        if (!await changes.after(seen, deadline)) break
        continue
      }
      reset = false
      const s = this.sense(goal)
      if (!s) {
        const list = this.ui.getFrameNodeById('routes')
        if (!list || !list.isAttached() || !list.isVisible()) return this.feedback.visual()
        if (this.feedback.inViewport(goal)) {
          // The row is on screen but its control might have no semantic node.
          if (!await this.feedback.beforeTouch() || run !== this.serial) break
          if (this.feedback.scrolling() || changes.version !== seen) continue
          if (!this.sense(goal)) return this.feedback.visual()
          continue
        }
        if (!sought) {
          sought = true
          this.feedback.update(1, '定位懒加载路线，等待挂载', 0)
          this.scroller.scrollToIndex(goal, false, ScrollAlign.CENTER)
        }
        if (!await changes.after(seen, deadline)) break
        continue
      }
      const v = s.view
      const t = s.target
      const cy = t.midY()
      const guard = Math.min(t.h / 2, v.h * 0.23)
      const action = this.model.predict(new Observation(v.y + guard, v.y + v.h - guard, cy, s.saved, false))
      if (action === Move.Done) throw new Error('已存在收藏标记，请先重置')
      if (action === Move.Wait) {
        if (!await changes.after(seen, deadline)) break
        continue
      }
      ++steps
      if (action === Move.Tap) {
        this.feedback.update(2, '点击收藏 · 节点 ' + t.uid, s.count)
        if (!await this.feedback.beforeTouch() || run !== this.serial) break
        const now = this.sense(goal)
        if (this.feedback.scrolling() || !now || now.saved || now.view.uid !== v.uid || now.target.uid !== t.uid ||
          Math.abs(now.target.midX() - t.midX()) > 1 || Math.abs(now.target.midY() - cy) > 1 ||
          cy <= now.view.y || cy >= now.view.y + now.view.h ||
          t.midX() < now.view.x || t.midX() >= now.view.x + now.view.w) {
          if (!await changes.after(seen, deadline)) break
          continue
        }
        let proof = changes.version
        const sent = await this.gesture(run, t.midX(), cy, cy)
        if (run !== this.serial) return ''
        if (!sent && !this.saved(goal)) {
          const retry = this.sense(goal)
          if (!retry || retry.target.uid !== t.uid) throw new Error('目标已更换，取消回退')
          fallback = true
          this.feedback.fallbackTap(goal)
        }
        const until = Math.min(deadline, Date.now() + 1800)
        while (await changes.after(proof, until)) {
          if (run !== this.serial) return ''
          proof = changes.version
          if (!this.saved(goal)) continue
          this.feedback.update(3, '已读取「已收藏」节点', s.count)
          return (sought ? '索引定位 · ' : '') + steps + ' 步 · ' + (Date.now() - start) + ' ms · ' +
            (fallback ? '组件回退' : '窗口触摸')
        }
        if (run !== this.serial) return ''
        throw new Error('未检测到收藏标记，已停止，避免重复点击')
      }
      this.feedback.update(1, (action === Move.Next ? '向上滑动' : '向下滑动') + ' · 第 ' + steps + ' 步', s.count)
      const dist = Math.min(v.h * 0.65, Math.abs(cy - v.midY())) * (action === Move.Next ? 1 : -1)
      const x = v.x + v.w * 0.48
      const sent = await this.gesture(run, x, v.midY() + dist / 2, v.midY() - dist / 2)
      if (run !== this.serial) return ''
      if (!sent) {
        fallback = true
        this.scroller.scrollBy(0, this.ui.px2vp(dist))
      }
      if (!await changes.after(seen, deadline)) break
    }
    if (run === this.serial) throw new Error('目标未就绪或已达操作上限，已停止')
    return ''
  }
}

