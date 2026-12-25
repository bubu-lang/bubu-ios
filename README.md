# 卜卜 iOS（原生 Swift + SwiftUI，iOS 17+）

占卜 + 静心产品：首页（每日一卜、攒好运摸锦鲤、今日人设卡、连卜打卡）、
占卜（21 派分组、农历默认输入、合盘、擂台、解梦、择日）、
练功（中国功法/瑜伽/呼吸冥想跟练计时）、读书（三层书库 14 本）、我的。

## 架构（MVVM 分层）

```
Bubu/
  App/            入口 BubuApp + RootView（TabView 五页，毛玻璃底部导航）
  Features/       按功能分：Home / Divination / Practice / Reading / Profile
                  每页 View + ViewModel（@MainActor ObservableObject）
  Core/
    Models/       School / Book / Chapter / Course / PersonaCard / BirthProfile
    Data/         SeedData 种子数据（21派/14本书/12门课/人设卡）
    Services/     Calc 本地确定性计算（八字四柱、塔罗种子抽牌、每日一卜）
                  Store 本地状态（UserDefaults：好运/打卡/收藏/生日档案/昵称）
                  APIClient 网络层（async/await、15s 超时、重试2次、错误映射）
  DesignSystem/   Tokens（颜色/字体/间距/圆角/阴影，深色模式语义色）+ Components
                  （SectionHeader / EmptyStateView / LoadingView / Chip / dsCard）
  Resources/zh-Hans.lproj/Localizable.strings   简体中文本地化字符串表
  Assets.xcassets App 图标（黑底白圈「卜」占位图，上架前换正式图标）
  Info.plist      显示名「卜卜」、启动屏、权限说明注释（当前不申请系统权限）
  PrivacyInfo.xcprivacy  隐私清单（不追踪、不收集数据；UserDefaults 原因 CA92.1）
BubuTests/        单元测试：排盘锚点、抽牌种子确定性、好运/打卡/收藏逻辑
Bubu.xcodeproj    可直接用 Xcode 打开的工程（含 App + 单元测试两个 target）
```

规范要点：

- 设计系统 token 统一管理，语义色适配深色模式；字体用系统字体支持 Dynamic Type。
- 无障碍：关键控件带 VoiceOver label/hint，标题带 `.isHeader`，装饰图隐藏，
  组合元素合并朗读；对比度靠语义色与细边框保证。
- 空状态 / 加载状态 / 错误文案统一组件与 `APIError` 映射，文案说人话。
- 数据持久化分工：偏好与轻状态用 UserDefaults（Store）；正式版记录类数据
  （解读记录、计划进度）迁 SwiftData 并与后端账号同步，接口形状见 APIClient。
- 后端：排盘与 AI 解读走自有后端（计划 Cloudflare），`APIClient.baseURL`
  上线前改正式域名；本地 Calc 保证离线可玩、同输入同结果。
- 代码风格：类型 PascalCase、属性 camelCase、文件与主类型同名、中文注释说明意图。

## 用 Xcode 打开与运行

1. 需要一台 Mac，安装 Xcode 16 或更新版本（App Store 免费下载）。
2. 双击 `Bubu.xcodeproj` 打开工程。
3. 左侧选中工程 → TARGETS 选 `Bubu` → Signing & Capabilities：
   - 勾选 Automatically manage signing；
   - Team 选你的 Apple ID（免费账号可真机调试，有效期 7 天）；
   - Bundle Identifier 默认 `com.lang.bubu`，如冲突改成你自己的反域名。
4. 顶部选模拟器（如 iPhone 16）或连上你的 iPhone，点 ▶ 运行。
5. 跑测试：Product → Test（⌘U），应通过 CalcTests 与 StoreTests。

## 上架 TestFlight / App Store 清单

1. 注册 Apple Developer Program：developer.apple.com，个人账号 99 美元/年，
   需实名与付款方式，审核通常 1–2 天。
2. App Store Connect 新建 App：名称「卜卜」（如被占用加后缀）、
   Bundle ID 与工程一致、主要语言简体中文。
3. Xcode 里选 Any iOS Device → Product → Archive → Distribute App →
   App Store Connect 上传构建。
4. TestFlight：上传后在 App Store Connect 的 TestFlight 页添加内部测试员，
   先自己和朋友内测；外部测试需过 Beta 审核。
5. 正式上架准备：
   - 图标换正式设计（1024×1024，无透明通道）；
   - 截图：6.7 英寸与 6.5 英寸各一组，五页各一张；
   - 隐私政策 URL（必填，哪怕不收集数据也要有页面）；
   - App 隐私问卷：与 PrivacyInfo.xcprivacy 一致（不收集、不追踪）；
   - 年龄分级问卷如实填；占卜内容定位「娱乐与自我探索」，
     文案不承诺算命准确、不吓唬收费，避免审核以迷信/欺诈为由拒绝；
   - 出口合规：仅用系统 HTTPS 时选标准豁免。
6. 国内区上架另需 ICP 备案与版号相关评估，建议先上非国内区或 TestFlight 验证。

## 说明

- 本工程在 Linux 环境编写，未经 Xcode 编译验证；首次打开如有个别报错，
  按 Xcode 提示修正即可（多为签名 Team 与 Bundle ID）。
- 书目原文为公版古籍节选，白话为自写；功法动作为通用动作描述，
  正式跟练视频需自拍或取得授权，不要直接搬运协会/博主视频。
