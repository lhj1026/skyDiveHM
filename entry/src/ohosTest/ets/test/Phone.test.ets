import { abilityDelegatorRegistry, Driver, ON } from '@kit.TestKit'
import { systemDateTime } from '@kit.BasicServicesKit'
import { describe, it, expect } from '@ohos/hypium'

const SETTINGS: string = 'com.huawei.hmos.settings'
const TITLE: string = '显示和亮度'

function timeMs(): number {
  return systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, true) / 1000000
}

export default function phoneTest() {
  describe('PhoneNavigation', () => {
    it('openDisplayPage', 0, async () => {
      const driver = Driver.create()
      const home = ON.text('设置').inWindow(SETTINGS)
      const proof = ON.text('自动调节').inWindow(SETTINGS)
      await abilityDelegatorRegistry.getAbilityDelegator().startAbility({
        bundleName: SETTINGS, abilityName: SETTINGS + '.MainAbility'
      })
      for (let pass = 0; pass < 3; pass++) {
        if (!(await driver.waitForComponent(home, 4000))) throw new Error('请从设置首页开始')
        if (await driver.findComponent(proof)) throw new Error('验证标记已经存在')
        let tapped = false
        for (let step = 0; step < 6; ++step) {
          const win = await driver.findWindow({ bundleName: SETTINGS, active: true })
          if (!win || !(await win.isActive())) throw new Error('设置窗口已失焦')
          const query = timeMs()
          const choices = await driver.findComponents(ON.text(TITLE).inWindow(SETTINGS))
          const ready = timeMs()
          if (choices && choices.length > 1) throw new Error('存在同名节点')
          if (choices && choices.length === 1) {
            await choices[0].click()
            const returned = timeMs()
            const brightness = await driver.waitForComponent(proof, 3500)
            const verified = timeMs()
            if (!brightness) throw new Error('没有找到自动调节')
            if (!(await win.isActive())) throw new Error('设置窗口失焦')
            const back = timeMs()
            await driver.pressBack()
            const homeAgain = await driver.waitForComponent(home, 3500)
            const end = timeMs()
            console.info('SkyPhoneTiming ' + [pass, query, ready, returned, verified, back, end].join(','))
            expect(!!homeAgain).assertTrue()
            tapped = true
            break
          }
          if (step === 5) break
          const r = await win.getBounds()
          const x = Math.round((r.left + r.right) / 2)
          const dy = r.bottom - r.top
          await driver.swipe(x, Math.round(r.top + dy * 0.76), x, Math.round(r.top + dy * 0.37), 1600)
        }
        expect(tapped).assertTrue()
      }
    })
  })
}

