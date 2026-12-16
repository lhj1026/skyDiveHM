import { abilityDelegatorRegistry, Driver, ON } from '@kit.TestKit'
import { describe, it, expect } from '@ohos/hypium'

export default function nodeTimingTest() {
  describe('NodeTiming', () => {
    it('measureFreshNodes', 0, async () => {
      const app = 'com.example.skydivehm'
      const driver = Driver.create()
      await abilityDelegatorRegistry.getAbilityDelegator().startAbility({
        bundleName: app, abilityName: 'EntryAbility'
      })
      for (let i = 0; i < 5; i++) {
        const reset = await driver.waitForComponent(ON.text('重置列表').inWindow(app), 4000)
        await reset.click()
        await driver.waitForComponent(ON.text('从列表中找到路线并收藏').inWindow(app), 2000)
        const run = await driver.waitForComponent(ON.id('quick-run').inWindow(app), 2000)
        await run.click()
        const result = await driver.waitForComponent(ON.text('已验证 · 雪山环线').inWindow(app), 4000)
        expect(!!result).assertTrue()
        const metrics = await driver.findComponent(ON.id('node-metrics').inWindow(app))
        const text = await metrics.getText()
        expect(text.includes('就绪')).assertTrue()
        console.info('SkyNodeTiming ' + i + ' ' + text)
      }
    })
  })
}
