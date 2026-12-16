// Local 1-nearest-neighbour policy. Examples are labelled by hand, not fitted to a specific screen size.
export enum Move { Previous, Tap, Next, Done, Wait }
export class Observation {
  constructor(public top: number, public bottom: number, public center: number, public saved: boolean,
    public moving: boolean) {}
}
export interface DecisionModel {
  predict(input: Observation): Move
}

export class LocalPolicy implements DecisionModel {
  // Relative target position, with 0 and 1 at the safe edges of the viewport.
  private positions: number[] = [-1, -0.1, 0.1, 0.5, 0.9, 1.1, 2]
  private labels: Move[] = [Move.Previous, Move.Previous, Move.Tap, Move.Tap, Move.Tap, Move.Next, Move.Next]
  predict(input: Observation): Move {
    if (input.saved) return Move.Done
    if (input.moving || input.bottom <= input.top) return Move.Wait
    const relative = (input.center - input.top) / (input.bottom - input.top)
    let best = 0
    for (let i = 1; i < this.positions.length; ++i) {
      if (Math.abs(this.positions[i] - relative) < Math.abs(this.positions[best] - relative)) best = i
    }
    return this.labels[best]
  }
}

export function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve) => { setTimeout(resolve, ms) })
}

// One consumer per task. Remember signals delivered during asynchronous dispatch.
export class ChangeSignal {
  version: number = 0
  private closed: boolean = false
  private wake?: (changed: boolean) => void

  notify(): void {
    if (this.closed) return
    ++this.version
    this.wake?.(true)
  }

  close(): void {
    this.closed = true
    this.wake?.(false)
  }

  after(seen: number, deadline: number): Promise<boolean> {
    return new Promise<boolean>((resolve) => {
      const left = deadline - Date.now()
      if (this.closed || left <= 0) { resolve(false); return }
      if (seen !== this.version) { resolve(true); return }
      const timer = setTimeout(() => this.wake?.(false), left)
      this.wake = (changed: boolean): void => {
        this.wake = undefined
        clearTimeout(timer)
        resolve(changed)
      }
    })
  }
}

export function command(text: string): number {
  if (/停|取消|打住|不要|别动/.test(text)) return -2
  if (/海湾|海岸|第一条/.test(text)) return 0
  if (/松林|森林|第二条/.test(text)) return 1
  if (/雪山|雪峰|第三条/.test(text)) return 2
  if (/开始|执行/.test(text)) return 3
  return -1
}

