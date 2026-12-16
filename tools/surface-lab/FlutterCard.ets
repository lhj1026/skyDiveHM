import { FlutterPage } from '@ohos/flutter_ohos'
import { CapturePanel } from '../agent/CapturePanel'

let storage = LocalStorage.getShared()
@Entry(storage)
@Component
struct FlutterCard {
  @LocalStorageLink('viewId') viewId: string = ''
  build() {
    Column({space: 12}) {
      Stack() {
        FlutterPage({viewId:this.viewId})
      }.id('lab-card').width('100%').layoutWeight(1)
      CapturePanel({kind:'Flutter'})
    }.width('100%').height('100%').padding({top:48,bottom:36,left:16,right:16}).backgroundColor('#F3F6F0')
  }
}
