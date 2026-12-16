import { AccessibilityAction, AccessibilityElement, AccessibilityEventInfo,
  AccessibilityExtensionAbility } from '@kit.AccessibilityKit'
import { SETTINGS, LABELS, readFile, writeFile } from './SystemMode'
import { Edge, plan } from './Plan'

const PROOFS: string[][] = [['已配对的设备', '可用设备', '设备名称'], ['自动调节', '亮度', '护眼模式'],
  ['响铃模式', '静音模式', '来电铃声']]

export default class SkyExtension extends AccessibilityExtensionAbility {
  private bundle: string = SETTINGS
  private connected: boolean = false
  private busy: boolean = false
  private last: string = ''
  private revision: number = 0
  private wake?: (changed: boolean) => void
  private signal(): void {
    this.revision++
    this.wake?.(true)
  }
  private waitForChange(seen: number, deadline: number): Promise<boolean> {
    return new Promise<boolean>((resolve) => {
      const left = deadline - Date.now()
      if (left <= 0) { resolve(false); return }
      if (seen !== this.revision) { resolve(true); return }
      const timer = setTimeout(() => this.wake?.(false), left)
      this.wake = (changed: boolean) => { clearTimeout(timer); this.wake = undefined; resolve(changed) }
    })
  }
  onAccessibilityConnect(): void { this.connected = true }
  onAccessibilityDisconnect(): void { this.connected = false; this.signal() }

  onAccessibilityEventInfo(event: AccessibilityEventInfo): void {
    if (!this.connected) return
    if (this.busy) {
      if (!event.target?.bundleName || event.target.bundleName === this.bundle) this.signal()
      return
    }
    const path = this.context.filesDir + '/sky-task'
    const token = readFile(path)
    if (!token || token === this.last || !this.valid(token)) return
    this.bundle = token.split(':')[2] ?? SETTINGS
    if (event.target?.bundleName !== this.bundle) return
    this.busy = true
    this.last = token
    this.navigate(token).then((message: string) => {
      this.finish(token, message)
    }).catch(() => { this.finish(token, '未完成，检查前台窗口及扩展授权') })
  }

  private valid(token: string): boolean {
    const age = Date.now() - Number(token.split(':')[0])
    return this.connected && age >= 0 && age < 15000 && /^\d+:([012]|3:[\w.]+:[^:]+:[^:]+(:[^:]+)?)$/.test(token) &&
      readFile(this.context.filesDir + '/sky-task') === token
  }
  private finish(token: string, result: string): void {
    try {
      const dir = this.context.filesDir
      if (readFile(dir + '/sky-task') === token) {
        writeFile(dir + '/sky-task', '')
        writeFile(dir + '/sky-result', result)
      }
    } finally { this.busy = false }
  }

  private async nodes(token: string): Promise<AccessibilityElement[]> {
    const root: AccessibilityElement = await this.context.getRootInActiveWindow()
    if (!this.valid(token) || root.bundleName !== this.bundle || root.windowId === undefined) {
      throw new Error('非目标窗口')
    }
    const all: AccessibilityElement[] = await this.context.getElements(root.windowId)
    if (all.some((n: AccessibilityElement) => n.isPassword === true)) throw new Error('私密页')
    return all.filter((n: AccessibilityElement) => n.isVisible === true &&
      n.bundleName === this.bundle && n.windowId === root.windowId)
  }

  private async invoke(token: string, node: AccessibilityElement, action: AccessibilityAction): Promise<number> {
    const root: AccessibilityElement = await this.context.getRootInActiveWindow()
    if (!this.valid(token) || root.bundleName !== this.bundle || root.windowId !== node.windowId ||
      node.bundleName !== this.bundle || !node.isVisible || node.isEnable === false || node.checkable ||
      /Switch|Toggle|CheckBox/.test(node.componentType ?? '')) throw new Error('目标已变化')
    const dispatched = this.revision
    await node.executeAction(action)
    return dispatched
  }

  private async navigate(token: string): Promise<string> {
    const fields = token.split(':')
    const id = Number(fields[1])
    const label = id === 3 ? fields[3] : LABELS[id]
    const proofs = id === 3 ? [fields[4]] : PROOFS[id]
    const graph: Edge[] = [new Edge('detail', label, 'done')]
    if (fields[5]) graph.push(new Edge('home', fields[5], 'detail'))
    const route = plan(fields[5] ? 'home' : 'detail', 'done', graph)
    let index = 0
    let scrolls = 0
    let lastScroll = ''
    let sent = -1
    let started = Date.now()
    let timings = ''
    const expiry = Number(fields[0]) + 15000
    while (this.valid(token)) {
      const seen = this.revision
      const nodes = await this.nodes(token)
      if (!this.valid(token)) return '已取消'
      const edge = route[index]
      const final = edge.to === 'done'
      const hasProof = nodes.some((n: AccessibilityElement) => proofs.includes(n.text ?? ''))
      const next = final ? '' : route[index + 1].action
      const advanced = final ? hasProof && (id === 3 || nodes.some((n: AccessibilityElement) =>
        n.text === label)) : nodes.some((n: AccessibilityElement) => n.text === next || n.accessibilityText === next)
      if (sent >= 0) {
        if (advanced) {
          timings += ' · 结果 ' + (Date.now() - sent) + ' ms'
          if (final) return '已验证 · ' + label + timings
          index++
          sent = -1
          lastScroll = ''
          started = Date.now()
          continue
        }
        if (Date.now() - sent >= 1800) return '点击已发送，未识别到详情页标记'
      } else {
        if (hasProof || advanced) return '验证文字已存在，未点击'
        const matches = nodes.filter((n: AccessibilityElement) => n.text === edge.action ||
          n.accessibilityText === edge.action)
        if (matches.length > 1) return '找到多个目标，已停止'
        const home = id === 3 || nodes.some((n: AccessibilityElement) => n.text === '设置')
        if (home && matches.length === 1) {
          let target = matches[0]
          if (target.isEnable !== false) {
            for (let i = 0; i < 3 && !target.clickable; ++i) target = await target.getParent()
            if (target.clickable && target.isEnable !== false && target.isVisible) {
              const ready = Date.now()
              sent = ready
              const dispatched = await this.invoke(token, target, AccessibilityAction.CLICK)
              timings += ' · 就绪至返回 ' + (Date.now() - ready) + ' ms'
              if (!await this.waitForChange(dispatched, Math.min(expiry, sent + 1800))) return '点击已发送，未识别到详情页标记'
              continue
            }
          }
        } else if (home && scrolls < 5) {
          const scroll = nodes.find((n: AccessibilityElement) => n.scrollable === true && n.isEnable !== false)
          const signature = nodes.map((n: AccessibilityElement) => n.text ?? n.accessibilityText ?? '').join('|')
          if (scroll && signature && signature !== lastScroll) {
            lastScroll = signature
            scrolls++
            const dispatched = await this.invoke(token, scroll, AccessibilityAction.SCROLL_FORWARD)
            if (!await this.waitForChange(dispatched, Math.min(expiry, started + 2400))) return '没有找到可操作的目标'
            continue
          }
        }
        if (Date.now() - started > 2400) return '没有找到可操作的目标'
      }
      const deadline = Math.min(expiry, sent >= 0 ? sent + 1800 : started + 2400)
      if (!await this.waitForChange(seen, deadline)) {
        return sent >= 0 ? '点击已发送，未识别到详情页标记' : '没有找到可操作的目标'
      }
    }
    return '任务已取消或过期'
  }
}
