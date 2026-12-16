import { textRecognition } from '@kit.CoreVisionKit'
import { image } from '@kit.ImageKit'
import { FrameCallback, window, UIContext } from '@kit.ArkUI'
import { common } from '@kit.AbilityKit'
import { Label, routeButton } from './Visual'
import { ChangeSignal } from './Policy'
import native from 'libskytouch.so'

export async function recognize(map: image.PixelMap): Promise<Label[]> {
  const labels: Label[] = []
  const result = await textRecognition.recognizeText({ pixelMap: map })
  for (const block of result.blocks) {
    for (const line of block.lines) {
      if (line.cornerPoints.length !== 4) continue
      let left = Infinity, right = -Infinity, top = Infinity, bottom = -Infinity
      for (const p of line.cornerPoints) {
        left = Math.min(left, p.x)
        right = Math.max(right, p.x)
        top = Math.min(top, p.y)
        bottom = Math.max(bottom, p.y)
      }
      if (right > left && bottom > top) {
        labels.push(new Label(line.value.replace(/\s/g, '').replace('＋', '+'),
          (left + right) / 2, (top + bottom) / 2, bottom - top))
      }
    }
  }
  return labels
}

export class Painted extends FrameCallback {
  private signal: ChangeSignal
  constructor(signal: ChangeSignal) { super(); this.signal = signal }
  onIdle(timeLeftInNano: number): void { this.signal.notify() }
}

// Only the app's own focused route demo can receive this tap.
export async function visualRoute(ui: UIContext, name: string, live: () => boolean, changes: ChangeSignal): Promise<string> {
  const win = await window.getLastWindow(ui.getHostContext() as common.UIAbilityContext)
  const props = win.getWindowProperties()
  const id = props.id
  const rect = props.windowRect
  const deadline = Date.now() + 6500
  const valid = (): boolean => {
    const current = win.getWindowProperties().windowRect
    return live() && Date.now() < deadline && win.isFocused() && win.isWindowShowing() &&
      ui.getWindowId() === id && current.width === rect.width && current.height === rect.height &&
      current.left === rect.left && current.top === rect.top
  }
  let sent = false
  const scale = Math.min(1, 540 / rect.width)
  const pixels = async (map: image.PixelMap): Promise<ArrayBuffer> => {
    const bytes = new ArrayBuffer(map.getPixelBytesNumber())
    await map.readPixelsToBuffer(bytes)
    return bytes
  }
  const started = Date.now()
  // The start request is the first event. Only a new page signal can request another OCR pass.
  let seen = -1
  while (await changes.after(seen, deadline)) {
    if (!valid()) break
    const painted = new ChangeSignal()
    ui.postFrameCallback(new Painted(painted))
    if (!await painted.after(0, deadline) || !valid()) break
    seen = changes.version
    const map = await win.snapshot()
    let hit: Label | undefined = undefined
    const captured = Date.now()
    try {
      const size = map.getImageInfoSync().size
      if (size.width !== rect.width || size.height !== rect.height) break
      await map.scale(scale, scale)
      const lines = await recognize(map)
      hit = routeButton(lines, name, sent)
      console.info('SkyOCR hit=' + !!hit + ' ms=' + (Date.now() - captured) + ' sent=' + sent)
      if (!hit || seen !== changes.version || !valid() || Date.now() - captured > 1800) continue
      // Proof comes from a new post-action snapshot. No further touch will be sent.
      if (sent) return '本机 OCR · 新画面已确认收藏 · ' + (Date.now() - started) + ' ms'
      const before = await pixels(map)
      const fresh = await win.snapshot()
      try {
        const checked = Date.now()
        await fresh.scale(scale, scale)
        const stable = native.sameScene(before, await pixels(fresh))
        console.info('SkyOCR stable=' + stable + ' recheck=' + (Date.now() - checked))
        if (!stable || Date.now() - checked > 100) continue
      } finally {
        await fresh.release()
      }
      hit = new Label(hit.text, hit.x / scale, hit.y / scale, hit.h / scale)
    } finally {
      await map.release()
    }
    if (!valid()) break
    if (seen !== changes.version) continue
    const x = Math.round(hit.x), y = Math.round(hit.y)
    if (x <= 0 || x >= rect.width || y <= 0 || y >= rect.height) break
    if (native.touch(id, 1, x, y) !== 0) throw new Error('视觉定位成功，窗口拒绝触摸')
    if (native.touch(id, 3, x, y) !== 0) {
      native.touch(id, 0, x, y)
      throw new Error('触摸未完成，已停止')
    }
    sent = true
  }
  throw new Error(sent ? '未看到新的收藏结果，不重复点击' : '未确认唯一目标，请将路线滚动至可见区域')
}
