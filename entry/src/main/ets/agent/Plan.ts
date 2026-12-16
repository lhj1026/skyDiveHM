// A finite transition model. Search the whole route before dispatching any action.
export class Edge {
  constructor(public from: string, public action: string, public to: string) {}
}
export function plan(start: string, goal: string, graph: Edge[]): Edge[] {
  const frontier: string[] = [start]
  const paths: Edge[][] = [[]]
  for (let i = 0; i < frontier.length; i++) {
    if (frontier[i] === goal) return paths[i]
    for (const edge of graph) {
      if (edge.from !== frontier[i] || frontier.includes(edge.to)) continue
      frontier.push(edge.to)
      paths.push(paths[i].concat([edge]))
    }
  }
  throw new Error('没有可用的导航路径')
}

// Times are measured on one monotonic clock. Never infer presentation from an action ACK.
export class Sample {
  ready: number = -1
  sent: number = -1
  effect: number = -1
  proof: number = -1
  draw: number = -1
  constructor(public action: string) {}
}

export class NodeRun {
  samples: Sample[] = []
  cursor: number = 0
  stopped: boolean = false
  private locked: boolean = false
  constructor(public steps: Edge[], private clock: () => number) {
    for (const edge of steps) this.samples.push(new Sample(edge.action))
  }

  draw(action: string): void {
    if (this.stopped) return
    for (const row of this.samples) {
      if (row.action === action && row.draw < 0) row.draw = this.clock()
    }
  }

  // Commit only after the shared business handler confirms the state change.
  observe(node: string, execute: (id: string) => boolean): void {
    if (this.locked || this.stopped || this.cursor >= this.steps.length) return
    const edge = this.steps[this.cursor]
    const row = this.samples[this.cursor]
    if (row.sent >= 0) {
      if (node !== edge.to || row.effect < 0) return
      row.proof = this.clock()
      this.cursor++
      if (this.cursor >= this.steps.length) return
    }
    const step = this.steps[this.cursor]
    if (step.action !== node) return
    const current = this.samples[this.cursor]
    current.ready = this.clock()
    this.locked = true
    try {
      current.sent = this.clock()
      if (!execute(node)) { this.stopped = true; return }
      current.effect = this.clock()
    } finally { this.locked = false }
  }
}
