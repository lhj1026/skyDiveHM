import { RNAbility } from '@rnoh/react-native-openharmony'
import { window } from '@kit.ArkUI'
export default class RnLabAbility extends RNAbility {
  protected getPagePath(): string { return 'lab/RnCard' }
  protected async onWindowSetup(main: window.Window): Promise<void> {
    await main.setWindowLayoutFullScreen(false)
  }
}
