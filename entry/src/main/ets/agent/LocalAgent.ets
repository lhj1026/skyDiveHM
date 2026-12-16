import { FrameNode, UIContext } from '@kit.ArkUI'
import native from 'libskytouch.so'
import { DecisionModel, LocalPolicy, Move, Observation, delay } from './Policy'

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
  motion: () => number
  fallbackTap: (id: number) => void
}
export class LocalAgent {
  private serial: number = 0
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
    if (this.held) this.touch(0, this.lastX, this.lastY)
  }

  private rect(node: FrameNode): Rect {
    const pos = node.getPositionToWindowWithTransform()
    const size = node.getMeasuredSize()
    return new Rect(this.ui.vp2px(pos.x), this.ui.vp2px(pos.y), size.width, size.height, node.getUniqueId())
  }

  private sense(goal: number): Shot {
    const view = this.ui.getFrameNodeById('routes')
    const target = this.ui.getFrameNodeById('bookmark-' + goal)
    if (!view || !target) throw new Error('路线节点未就绪，请重试')
    const box = this.rect(view)
    const button = this.rect(target)
    if (box.h < this.ui.vp2px(78) || button.w < 1) throw new Error('请展开窗口后重试')
    let count = 0
    const content = this.ui.getFrameNodeById('route-content')
    if (content) count = content.getChildrenCount()
    // Success is a separate rendered status node, never inferred from a successful dispatch.
    const marker = this.ui.getFrameNodeById('saved-' + goal)
    return new Shot(box, button, marker !== null && marker.isAttached(), count)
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

  async run(goal: number): Promise<string> {
    this.stop()
    const run = this.serial
    let fallback = false
    let steps = 0
    let previous: number | undefined = undefined
    let change = this.feedback.motion()
    let unstable = 0
    const start = Date.now()
    while (this.serial === run && steps < 24 && Date.now() - start < 10000) {
      const s = this.sense(goal)
      const v = s.view
      const t = s.target
      const cy = t.midY()
      const motion = this.feedback.motion()
      const moving = previous === undefined || Math.abs(previous - cy) > 1 || (motion !== change && unstable < 5)
      previous = cy
      change = motion
      const guard = Math.min(t.h / 2, v.h * 0.23)
      const action = this.model.predict(new Observation(v.y + guard, v.y + v.h - guard, cy, s.saved, moving))
      if (action === Move.Done) {
        this.feedback.update(3, '已读取「已收藏」节点', s.count)
        return steps + ' 步 · ' + (Date.now() - start) + ' ms · ' + (fallback ? '组件回退' : '窗口触摸')
      }
      if (action === Move.Wait) {
        ++unstable
        await delay(26)
        continue
      }
      unstable = 0
      ++steps
      if (action === Move.Tap) {
        this.feedback.update(2, '点击收藏 · 节点 ' + t.uid, s.count)
        const now = this.sense(goal)
        if (now.saved || now.target.uid !== t.uid || Math.abs(now.target.midY() - cy) > 1 ||
          cy <= v.y || cy >= v.y + v.h || t.midX() < v.x || t.midX() >= v.x + v.w) continue
        const sent = await this.gesture(run, t.midX(), cy, cy)
        if (run !== this.serial) return ''
        if (!sent && !this.sense(goal).saved) {
          fallback = true
          this.feedback.fallbackTap(goal)
        }
        for (let k = 0; k < 16; ++k) {
          await delay(24)
          if (run !== this.serial) return ''
          if (this.sense(goal).saved) break
        }
        if (!this.sense(goal).saved) throw new Error('未检测到收藏标记，已停止，避免重复点击')
      } else {
        this.feedback.update(1, (action === Move.Next ? '向上滑动' : '向下滑动') + ' · 第 ' + steps + ' 步', s.count)
        const dist = Math.min(v.h * 0.65, Math.abs(cy - v.midY())) * (action === Move.Next ? 1 : -1)
        const x = v.x + v.w * 0.48
        const sent = await this.gesture(run, x, v.midY() + dist / 2, v.midY() - dist / 2)
        await delay(48)
        if (run !== this.serial) return ''
        if (!sent || Math.abs(this.sense(goal).target.midY() - cy) < 2) {
          fallback = true
          this.scroller.scrollBy(0, this.ui.px2vp(dist))
          await delay(50)
          if (run !== this.serial) return ''
          if (Math.abs(this.sense(goal).target.midY() - cy) < 2) throw new Error('列表位置未变化，请重试')
        }
      }
    }
    if (run === this.serial) throw new Error('已达到操作上限，未重复点击')
    return ''
  }
}

