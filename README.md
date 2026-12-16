# SkyDive HM

HarmonyOS 26.0.1 手机实验工程，提供普通应用、独立设备测试和系统扩展源码。

首页的「截屏实验」可比较 ArkUI 和 WebView。[ARM64 实验版与真机数据](tools/surface-lab/README.md) 还包含 Flutter 和 React Native 的图片与文本对照。

**接手开发请先读 [中文交接文档](HANDOVER.md)**，其中包括真机时序、[FrameNode 就绪判定](HANDOVER.md#node-ready)、复现步骤和下一轮验收清单。

## 协作开发

从 [GitHub](https://github.com/lhj1026/skyDiveHM) 下载 ZIP，或运行 `git clone https://github.com/lhj1026/skyDiveHM.git`。需要提交修改时，先 Fork 到自己的账号，在功能分支开发，再向上游 main 发起 Pull Request。请使用自己的调试签名，提交前检查暂存区，避免上传签名配置、密钥、设备日志和采集内容。

- 从 `entry/src/main/ets/agent/Plan.ts` 了解多步规划，从 `LocalAgent.ets` 跟踪节点定位、执行和验证。
- [手机接口与授权调查](system/SDK-26-UI.md) 记录了普通签名实测结果和待华为确认的问题。普通版演示无需 Full SDK。
- [Windows 实时音视频实验](tools/realtime-bench/README.md) 独立于手机工程。联网测试使用自己的 API 密钥，可能产生费用。

## 首次运行

用 DevEco Studio 26.0.1 打开工程，选择已连接的开发设备。在 Project Structure → Signing Configs 配置调试签名，运行 entry。当前未签名 HAP 不能直接安装到普通真机。

1. 竖屏选择「雪山环线」，点「运行任务」。目标尚未创建时按已知索引定位并等待挂载；已挂载但不在可操作区域时按位置滑动。点击后验证「已收藏」。点「停止」取消任务。
   - 要单独测视觉兜底，先取消收藏并让目标完整出现在列表内，点「看图」。它只读取本应用窗口画面，本机 OCR 找到唯一同排按钮后复核像素，触摸一次，再用新图验证。画面不清或目标在屏外时停止。
2. 点「语音」授权麦克风，试说「海湾」「松林」「雪山」「开始」或「停止」。依赖 Core Speech Kit 离线中文识别。离开页面关闭麦克风，单次监听最长 60 秒。
3. 点「屏幕流」，通过系统弹窗选择分享范围。整机模式下可切换到其他应用，使用系统录屏提示或本页停止。视频最长采集 60 秒，遵循系统隐私保护。

本地 1-NN 模型使用七个手工标注的位置样本，输入来自 FrameNode 的按钮中心及列表范围，输出滑动方向或点击。窗口注入失败时可回退到 Scroller 和收藏按钮共用的处理函数，并显示「组件回退」。通过新的已收藏标记验证，点击被接收但无结果时不会重复投递。

OH_AVScreenCapture 请求 360 × 720 RGBA 视频，目标上限 30 FPS。原生回调比较 32 × 48 亮度样本，繁忙时丢帧。整机模式显示本地采样与候选帧数。手机端不外发图像。候选计数与应用内窗口 OCR 分开，整机模式还不能根据图像控制其他应用。详见[新增实验](HANDOVER.md#visual)。

## 事件触发

节点挂载、区域变化、滚动停止和结果标记出现才唤醒任务。看图模式按任务或界面事件安排一次绘制后回调，页面静止时不重复截图。采屏统计由原生回调推送。详情见[触发条件、超时与复测结果](HANDOVER.md#events)。

## 提前规划与绘制时序

应用内选择尚未收藏的路线，点「节点快跑」。普通「运行任务」保留原有手势对照。快跑采用本地有限状态转移模型，运行前用广度优先搜索规划已知路径，未接入云端大模型。路线卡片与收藏按钮均为本轮新建，监听目标的 onAppear 和 onAreaChange，节点挂载并可见时调用同一个业务处理函数。独立结果节点出现才通过。重复测试请先重置列表。

选择设备测试 NodeTiming.measureFreshNodes 单独运行五次。每轮在 HiLog 中查看 SkyNodeTrace，时间为开机活动时钟毫秒。ready 表示首次检测为可操作，sent 为调用前，effect 为业务状态回读成功，proof 为下一节点就绪，draw 为首次在 willDraw 观察到该控件。只有 draw 有值且 effect < draw 时才标为早于绘制回调。-1 表示缺少样本。缺少回调不能证明没有渲染。此测试不包含物理显示延迟，无法用它推断其他应用的渲染。

系统扩展在无障碍事件到达后读取节点。动作发出后等待新通知，超时直接停止。只有出现全新的中间标记才能继续第二次点击。系统版时间为节点就绪到动作接口返回，以及就绪到目标页标记出现的耗时。它们不是目标进程的绘制时间。

Windows 对照用 node tests/frames.cjs 在独立的无头 Chrome 中运行 60 轮，报告位于 build/host-frame.json。该测试复用 Plan.ts 和 NodeRun，以 MutationObserver 驱动 DOM 控件，记录从插入首节点至两次操作生效、验证以及距下一帧回调的毫秒数。只反映主机 DOM，未运行鸿蒙 ArkUI。

## 跨应用

**独立 UITest**。在 DevEco Studio 运行 entry/src/ohosTest/ets/test/Phone.test.ets 的 PhoneNavigation。测试运行器启动后会打开中文华为系统设置，必要时上滑，点击「显示和亮度」，等待「自动调节」出现后返回。不会切换设置项。设备型号和系统版本可能影响包名和文案。普通应用不能直接调用 UITest。

**系统扩展**。PowerShell 7 下运行以下脚本，输出独立工程到 build/system-随机编号。第一条只组装源码，第二条检查指定 SDK 并构建。替换示例路径，确保包含 default/sdk-pkg.json、default/openharmony 和配套 hms。

```powershell
./system/Stage-System.ps1 -SourcesOnly
./system/Stage-System.ps1 -SdkHome 'D:\Huawei\FullSDK\26.0.1'
```

需要对应系统 SDK、系统应用身份、系统授权签名、ACCESSIBILITY_EXTENSION_ABILITY 和用户启用扩展。批量读取 getElements 所需额外授权以目标系统为准。声明 retrieve 能力，执行 CLICK 和 SCROLL_FORWARD，不使用全局坐标注入。

在整机模式选择设置任务，或输入目标包名、唯一入口文字与目标页独有的验证文字。自定义导航须在 15 秒内切到目标应用。点击前复查包名和窗口，最多向前滚动五次。可选填上级入口，按计划点击一或两次。密码页、重名目标、验证文字已存在、任务过期或窗口不符时停止。回到本应用取消任务并查看结果。仅任务和状态写入沙箱。只用于非敏感测试页面，文本过滤无法识别所有风险。语音从本应用前台发起，暂不支持后台持续语音打断。

## 构建及主机测试

```powershell
ohpm.bat install
hvigorw.bat --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon
hvigorw.bat --mode module -p module=entry@ohosTest -p product=default -p buildMode=debug assembleHap --no-daemon
node tests/loop.cjs
node tests/system.cjs
```

主机测试使用 DEVECO_SDK_HOME 中的 TypeScript 转译器和模拟设备，验证决策、手势序列、取消与结果判定，不能替代真机测试。产物在 entry/build/default/outputs。


## 2026-12-16 Mate XTs 实测

设备 GRL-AL20，系统 7.0.0.125，API 26。使用 normal 调试签名。DevEco Studio 打开工程时请保持目录名大小写与磁盘一致。运行 entry 安装主包，再运行 Phone.test.ets 中的 openDisplayPage 部署 entry_test。执行设备测试会重装调试应用，测试数据可能重置。

应用内两批各五轮，分别由外部测试脚本和设备测试触发。合计 10 次业务状态回读都早于对应 willDraw 回调，中位提前 0.266 ms，从计划启动到结果节点验证中位 32.652 ms。测试直接执行自有组件的业务函数，不代表事件注入耗时或物理屏幕呈现时刻。

跨应用使用 UITest 驱动系统设置。在设置首页保持“显示和亮度”入口可见。三轮均点击进入后查到“自动调节”，再返回首页，未修改开关。查找入口中位 69.906 ms，调用点击至验证结果中位 245.919 ms。使用 mono 时钟对齐 HiTrace 和设备 ACTIVE 时间，导航后的首个 FlushLayoutTask 到查到目标标记的中位差为 59.401 ms。三轮下一步返回请求都在布局后，期间各观察到四个全屏 PresentFence 标记。无法证明某个标记对应新页的特定像素。未测系统权限的 AccessibilityExtensionAbility。

在工程根目录用 PowerShell 7 执行。须确保只有一台已授权的测试机，已安装本工程主包和测试模块。先用应用内演示选择雪山环线，再执行以下命令。系统设置应预先停留在首页，脚本只测导航。测试脚本会重置应用内的演示收藏。

```powershell
./tests/Measure-Node.ps1
$h='D:\Huawei\DevEcoStudio\sdk\default\openharmony\toolchains\hdc.exe'
& $h shell 'aa test -b com.example.skydivehm -m entry_test -s unittest OpenHarmonyTestRunner -s class NodeTiming#measureFreshNodes -s timeout 30000'
./tests/Collect-NodeTrace.ps1
& $h shell 'aa start -b com.huawei.hmos.settings -a com.huawei.hmos.settings.MainAbility'
./tests/Measure-Settings.ps1
node tests/Analyze-Timing.cjs
```

输出 build/device-timing-summary.json。若 HiTrace 记录不完整或设备版本导致事件名称改变，需先核对原始记录。
