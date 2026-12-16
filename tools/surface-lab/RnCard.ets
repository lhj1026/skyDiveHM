import { RNApp, RNPackage, ResourceJSBundleProvider } from '@rnoh/react-native-openharmony'
import { CapturePanel } from '../agent/CapturePanel'

@Entry
@Component
struct RnCard {
  build() {
    Column({space: 12}) {
      Stack() {
        RNApp({
          appKey: 'SkyCard',
          rnInstanceConfig: {
            createRNPackages: (): RNPackage[] => [],
            enableDebugger: false,
            enableCAPIArchitecture: true
          },
          jsBundleProvider: new ResourceJSBundleProvider(this.getUIContext().getHostContext()!.resourceManager)
        })
      }.id('lab-card').width('100%').layoutWeight(1)
      CapturePanel({kind:'RNOH'})
    }.width('100%').height('100%').padding(16).backgroundColor('#F3F6F0')
  }
}
