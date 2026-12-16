import { webview } from '@kit.ArkWeb'
import { common } from '@kit.AbilityKit'
import { CapturePanel } from '../agent/CapturePanel'

@Entry
@Component
struct SurfaceLab {
  private browser: webview.WebviewController = new webview.WebviewController()
  @State warning: string = ''
  @State ready: boolean = false
  @State nativeCard: boolean = false
  @State flipped: boolean = false

  private async launch(name: string): Promise<void> {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext
    try {
      await ctx.startAbility({bundleName: ctx.abilityInfo.bundleName, abilityName: name})
    } catch (err) {
      this.warning = '请安装含原生运行库的实验版 · ' + (err as Error).message
    }
  }

  build() {
    Column({space: 10}) {
      Row({space: 8}) {
        Button('返回').onClick(() => this.getUIContext().getRouter().back())
        Text('截屏实验').fontSize(21).fontWeight(FontWeight.Bold)
        Blank()
        Button(this.nativeCard ? 'WebView' : 'ArkUI 对照').id('lab-toggle').onClick(() => {
          this.nativeCard = !this.nativeCard
          this.ready = false
        })
      }.width('100%')
      Row({space: 8}) {
        Button('Flutter').id('open-flutter').layoutWeight(1).backgroundColor('#31574C')
          .onClick(() => this.launch('FlutterLabAbility'))
        Button('React Native').id('open-rn').layoutWeight(1).backgroundColor('#31574C')
          .onClick(() => this.launch('RnLabAbility'))
      }
      if (this.warning) { Text(this.warning).fontSize(12) }
      Stack() {
        if (this.nativeCard) {
          Column({space: 12}) {
            Text('ArkUI').fontColor('#C4F589').fontSize(18)
            Text(this.flipped ? '2638' : '7514').fontSize(52).fontWeight(FontWeight.Bold).fontColor(Color.White)
              .id('sky-inner').onClick(() => { this.flipped = !this.flipped })
            Text('Tap code to change').fontColor(Color.White).fontSize(14)
          }
        } else {
          Web({src: $rawfile('sky-card.html'), controller: this.browser})
            .javaScriptAccess(true).onPageEnd(() => { this.ready = true }).width('100%').height('100%')
        }
      }.id('lab-card').backgroundColor('#143E35').width('100%').layoutWeight(1).clip(true).borderRadius(16)
      if (this.nativeCard) {
        CapturePanel({kind: 'ArkUI'})
      } else if (this.ready) {
        CapturePanel({kind: 'WebView'})
      }
    }.width('100%').height('100%').padding(16).backgroundColor('#F3F6F0')
  }
}
