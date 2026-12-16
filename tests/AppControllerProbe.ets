import { hilog } from '@kit.PerformanceAnalysisKit'
import { BusinessError } from '@kit.BasicServicesKit'
interface Controller {
  supportedInterfaces(): string[]
  getFocusedWindowId(): number
  getPageContent(id: number): Promise<string>
  getVisiblePageContent(id: number): Promise<string>
  getUiContent(id: number): Promise<string>
}

export function trace(msg: string): void {
  hilog.info(0, 'SkyTreeProbe', '%{public}s', msg)
}

export function failure(name: string, err: BusinessError): void {
  trace(name + ' code=' + err?.code + ' name=' + err?.name + ' message=' + err?.message)
}

function classify(value: string): string {
  if (['-1', '-2', '{}', '[]', '""'].includes(value)) return JSON.stringify(value)
  return 'length=' + value?.length
}

export async function probe(id: number): Promise<void> {
  trace('start target=' + id)
  try {
    const mod = await import('@hms.ai.appController')
    const ac: Controller = mod.default as Controller
    trace('loaded default=' + typeof ac)
    try {
      const methods: string[] = ac.supportedInterfaces()
      trace('supportedInterfaces count=' + methods.length + ' hasUi=' + methods.includes('getUiContent'))
    } catch (e) { failure('supportedInterfaces', e as BusinessError) }
    try {
      const focused: number = ac.getFocusedWindowId()
      trace('getFocusedWindowId=' + focused)
    } catch (e) { failure('getFocusedWindowId', e as BusinessError) }
    try {
      const tree: string = await ac.getPageContent(id)
      trace('getPageContent value=' + classify(tree))
    } catch (e) { failure('getPageContent', e as BusinessError) }
    try {
      const visible: string = await ac.getVisiblePageContent(id)
      trace('getVisiblePageContent value=' + classify(visible))
    } catch (e) { failure('getVisiblePageContent', e as BusinessError) }
    try {
      const ui: string = await ac.getUiContent(id)
      trace('getUiContent length=' + ui?.length)
    } catch (e) { failure('getUiContent', e as BusinessError) }
  } catch (e) { failure('import', e as BusinessError) }
  trace('done')
}

