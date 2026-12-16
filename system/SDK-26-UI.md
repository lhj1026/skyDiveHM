# HarmonyOS 26.0.1 跨应用界面接口核查

## AppController 服务授权核查（2026-12-16）

普通调试应用在 Mate XTs 上用 [只读探针](../tests/AppControllerProbe.ets) 测试。通过 HDC 独立核对系统设置窗口 ID，分别让设置和调用方位于前台。读树请求由手机普通应用发出。探针未编入默认应用。

| 核查项 | 结果 |
| --- | --- |
| supportedInterfaces() | 返回 37 项，只反映接口枚举 |
| getFocusedWindowId() | 返回 -2 |
| getPageContent、getVisiblePageContent | 两次前后台对照均返回字符串 `"{}"`。服务端 OnRemoteRequest 记录 `Bundlename doesn't have permission`，客户端报告无效文件描述符 |
| getUiContent | 当前设备未导出，调用报 TypeError |

Full SDK 对读树接口标注 @systemapi 和 202，没有注明对应的 @permission。测试中未捕获 202。系统应用身份是接口声明的使用条件。单个普通应用被拒不能证明服务逐项核验了签名证书、包名白名单或特定 APL，也不能证明取得系统签名就足够。未获得华为服务端判定规则或授权样本。

在华为[受限开放权限](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/restricted-permissions/)和[管理 ACL 权限](https://developer.huawei.com/consumer/cn/doc/app/agc-help-apply-acl-0000002394212138/)中未找到 AppController 专项申请入口。公开资料无法排除定向合作。可通过[华为技术支持](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/support/)在线提单，以下为咨询草稿，尚未发送。

> 我们在 HarmonyOS 7 手机 API 26 研发用户主动启动的界面自动化实验。普通调试应用调用 AppControllerSystemKit 读树时收到包名无权限的服务端日志。请确认该能力是否对独立开发者或企业伙伴开放，是否要求系统应用身份、指定签名或 Profile、独立的包名或 App ID 授权？如可申请，请提供准确权限名、测试设备要求、申请入口及发布限制。若不开放，能否推荐可经用户授权的手机端跨应用读取接口？

本机 Full SDK 26.0.1.130，根目录 D:\Huawei\FullSDK\26.0.1\default。当前 Mate XTs 型号 GRL-AL20，设备类型 phone。已装 com.example.skydivehm 的 appPrivilegeLevel 为 normal，isSystemApp 为 false。

## 结论

没有找到普通签名应用在手机上直接获取任意其他进程 FrameNode 或 ArkUI_NodeHandle 的受支持入口。针对系统应用，最接近的机制是由系统服务按窗口返回 ViewTree 字符串。声明中没有要求传入无障碍上下文，服务底层实现、第三方应用覆盖率、页面树完整性与运行授权仍需验证。

## 证据索引

下列路径相对 Full SDK 根目录。行号基于 26.0.1.130。

| 文件 | 行号 | 用途与边界 |
|---|---|---|
| hms/ets/api/@hms.ai.appController.d.ts | 20–107 | 前台窗口查询、窗口和页面变化通知。非系统应用调用系统 API 会遇到 202 校验 |
| 同上 | 170–217 | getPageContent、getVisiblePageContent、getUiContent 皆返回 Promise<string>。没有反序列化成远端 FrameNode 的声明 |
| 同上 | 219–255、1058 起 | processKeyEvent、processComboKeyEvent、processPointEvent。PointEvent 使用显示坐标，没有按节点句柄执行的参数 |
| 同上 | 356–367 | supportedInterfaces 查询当前 ROM 小艺系统服务支持的接口。此查询本身也是系统 API |
| hms/ets/api/device-define/api-version/AppControllerSystemKit.json | 1831、2059、2088、2370 附近 | 分别核对方法的 isSystemApi 与 deviceTypes。手机支持页面和窗口监听，组件级监听没有 phone 项 |
| openharmony/ets/api/@ohos.arkui.UIContext.d.ts | 5040、5077、5534–5566 | 当前 UI 实例的 Inspector 和节点查询 |
| openharmony/native/sysroot/usr/include/arkui/native_node_napi.h | 67、84 | 将已有 ArkTS 对象映射为本地句柄 |
| openharmony/native/sysroot/usr/include/arkui/native_node.h | 18114、18395、18839、19278、19746 | 父子遍历、页面根与 uniqueId 查询。没有按其他进程窗口 ID 获取根句柄的函数 |
| openharmony/native/sysroot/usr/include/window_manager/oh_window.h | 299–320 | OH_WindowManager_InjectTouchEvent 只支持本进程窗口 |
| openharmony/ets/api/@ohos.multimodalInput.inputEventClient.d.ts | 234–248 | injectTouchEvent 需要 ohos.permission.INJECT_INPUT_EVENT 和系统 API 资格 |
| openharmony/ets/api/@ohos.multimodalAwareness.onScreen.d.ts | 60、160–228、273–314 | GET_SCREEN_CONTENT 获取文章、段落等页面信息。SIMULATE_USER_INPUT 对应滚动到文章锚点，不是通用节点点击 |

权限名均以 ohos.permission. 为前缀。SDK 的 openharmony/previewer/common/resources/module.json 中，INJECT_INPUT_EVENT、GET_SCREEN_CONTENT、SIMULATE_USER_INPUT 均列为 system_core、system_grant。AppController 方法自身未单列 @permission，不能据此推断没有额外服务准入，也不能将其他模块的权限照搬过来。CONTROL_DEVICE 是 PC/2in1 的受限权限，不能据此推断 Phone 可用。

## 编译与运行区分

build/inspect-sdk-26-probe 是一次性隔离工程。entry/src/main/ets/pages/Index.ets 引用 @hms.ai.appController，entry/src/main/cpp/touch.cpp 尾部通过 static_assert 检查 Native 声明。full-probe.log 记录了 CompileArkTS、BuildNativeWithNinja 和 assembleHap 成功。未部署此工程，未调用系统服务或注入事件。原应用和测试包未修改。此前 UITest 的延迟不能作为此接口实测值。

## 获得授权后的验证顺序

1. 向设备系统集成方确认 AppControllerSystemKit 的系统应用资格、服务准入、测试 Profile 和允许的窗口范围。先用 supportedInterfaces 核对当前 ROM。
2. 用两个自有应用验证，目标页同时包含标准组件、无描述图标、隐藏无障碍子树和 Canvas。比对自有应用导出的本地 Inspector 与远端 ViewTree，记录缺失字段、坐标空间和时间差，不保存用户页面内容。
3. 使用窗口及页面变化通知触发重新读取。校验焦点、窗口和页面版本，目标不唯一就停止。仅在测试页验证可逆操作。
4. 以目标进程的 didLayout、willDraw、动作处理函数和结果状态作为时间证据。物理上屏另需帧关联，不能把跨窗口查询返回时间当作上屏时间。

## 公开资料

- [ArkUI Inspector](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/arkts-inspector-overview/)
- [Native Node](https://developer.huawei.com/consumer/en/doc/harmonyos-references/capi-native-node-h)
- [窗口注入](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/capi-oh-window-h/)
- [多模输入设备差异](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/capi-oh-input-manager-h/)
- [受限权限列表](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/restricted-permissions/)
- [系统 Agent GUI 操作](https://developer.huawei.com/consumer/cn/doc/service/agent-gui-0000002680521240/)
