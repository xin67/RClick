# RClick (iMenuX Parity Fork) 软件开发交接文档

> **文档更新日期**：2026-12-08  
> **工作区路径**：`/Users/lijiaxin/Downloads/qidong`  
> **当前分支**：`imenux-parity`（最新提交 `0da87f5`，基于上游 `wflixu/RClick` `v2.3.4` / `efacf21`）  
> **已安装产物**：`/Applications/RClick.app`（扩展 `cn.starxin.RClick.FinderSyncExt` 已注册并启用）  
> **开源协议**：GPL-3.0（仅个人自用不分发时无源码公开义务；保留根目录 `LICENSE` 与原作者署名）

---

## 1. 项目目标与当前进度

本项目基于开源 macOS 访达右键增强工具 **RClick**（`https://github.com/wflixu/RClick`）进行个人自用改造，目标为：
1. 对齐原商业软件 **iMenuX 2.7** 的核心功能、侧边栏设置界面、27 款开发者工具与五类文件模板；
2. 解决原软件在 macOS 27.3 深色模式下**访达右键菜单图标不跟随系统反色（始终显示黑色）**的问题。

### 提交历史（相对 `upstream/main`）

| Commit | 类型 | 摘要 |
|---|---|---|
| `4301212` | `chore` | 配置个人开发团队签名、App Group（`UQHXR6SLCM.cn.starxin.RClick`）、主程序去沙盒与模板图标初版 |
| `b1ff61b` | `feat` | 补齐 iMenuX 全部右键动作、统一 16 项菜单排序、侧边栏设置 UI、27 款开发者工具、五类文件模板与 9 份自制空白办公文档 |
| `0da87f5` | `fix` | 切换至**方案 B**（2x Retina RGBA 显式光栅化 + App Group 实时外观同步）彻底修复 macOS 27.3 右键图标深浅色反色 |

当前工作区干净（无未提交代码），全部单元测试通过，Release 版本已编译、签名并安装至 `/Applications/RClick.app`。

---

## 2. 环境配置、签名与架构约定

### 2.1 本机编译环境
- **OS**：macOS 27.3 (`26C5056a`, arm64)
- **Xcode / Swift**：Xcode 27.2 (`27B52`) / Swift 6.4.2（项目开启 `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` 与 `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`）
- **文件管理方式**：`RClick.xcodeproj` 使用 Xcode `PBXFileSystemSynchronizedRootGroup`，向 `RClick/`、`FinderSyncExt/`、`Shared/`、`RClickTests/` 中新增 `.swift` 文件或 `RClick/Resources/` 下新增资源会自动加入对应 target，无需手改 `project.pbxproj`。

### 2.2 标识与签名设计（个人免费/开发证书关键点）

| 配置项 | 值 | 说明 |
|---|---|---|
| `DEVELOPMENT_TEAM` | `UQHXR6SLCM` | 本地钥匙串中的个人 Apple Development 证书 |
| 主程序 Bundle ID | `cn.starxin.RClick` | **非沙盒**（`ENABLE_APP_SANDBOX = NO`），允许执行 `/usr/bin/ditto`、设置壁纸、打开终端与任意文件操作 |
| 扩展 Bundle ID | `cn.starxin.RClick.FinderSyncExt` | **沙盒**（`ENABLE_APP_SANDBOX = YES`，macOS 强制要求 FinderSync 扩展沙盒） |
| 测试 Bundle ID | `cn.starxin.RClickTests` | 单元测试目标 |
| App Group ID | `UQHXR6SLCM.cn.starxin.RClick` | Entitlements 中写 `$(TeamIdentifierPrefix)cn.starxin.RClick`。**关键**：macOS 上 `<TeamID>.<name>` 格式的原生 App Group 无需付费开发者账号的 Provisioning Profile 即可被沙盒自动放行；切勿改回 `group.*`，否则沙盒会触发 `SQLITE_AUTH=23` |

### 2.3 双进程通信与数据流

```mermaid
flowchart LR
  subgraph Finder["Finder 进程（加载沙盒扩展）"]
    EXT["FinderSyncExt.appex<br/>菜单构建 · 本地快链路 · 外观读取"]
  end
  subgraph App["主程序 RClick.app（非沙盒 · 菜单栏常驻）"]
    UI["SwiftUI 侧边栏设置页"]
    STATE["AppState / MenuService"]
    EXEC["ActionService<br/>文件操作 · ditto · ImageIO · 终端 · IDE"]
    OBS["NSApp.effectiveAppearance KVO"]
  end
  GRP[("App Group 共享容器<br/>~/Library/Group Containers/<br/>UQHXR6SLCM.cn.starxin.RClick/")]

  STATE -- "DistributedNotificationCenter<br/>(HMAC-SHA256 签名 MenuConfigPayload)" --> EXT
  EXT -- "ClickEventPayload (含 extraParam)" --> EXEC
  OBS -- "实时写入 system_appearance.txt" --> GRP
  EXT -- "读写 cut_clipboard.json / 读 system_appearance.txt" --> GRP
  UI --> STATE
```

- **快链路（零 IPC，主程序离线仍可用）**：复制路径（`copy-path`）、拷贝文件名称（`copy-file-name`）、剪切（`cut`，写 `cut_clipboard.json`）。
- **慢链路（经 `Messager` 发往主程序执行，并有 3 秒 `actionAck` 超时保护）**：其余所有文件操作、新建文件、终端打开、开发者工具打开、粘贴、图片转换、压缩/解压等。
- **扩展菜单项分发**：FinderSync 跨 XPC 复制 `NSMenuItem` 时不保证保留 `representedObject`，扩展内使用每次 `buildMenu` 重建的 `dispatchMap: [Int: MenuDispatchTarget]` 配合 `item.tag` 分发。

---

## 3. 核心问题攻克：右键菜单图标深浅色反色

### 3.1 排查结论（macOS 27.3 实测）
- **原软件 iMenuX 的原因**：在扩展二进制中通过 `lockFocus` + `drawInRect:` + `labelColor` 绘制图标，失去模板属性且在无界面的扩展进程中被固化为浅色（黑色）。
- **方案 A 实测失败（已淘汰）**：实测证明即使设置纯 SF Symbol 且 `isTemplate = true`（不带 `paletteColors` / `hierarchicalColor`），macOS 27.3 的 `FinderSync` XPC 通道在跨进程传输 `NSSymbolImageRep` 时仍会丢弃模板属性并在浅色上下文中光栅化，导致深色模式下依旧显示黑图标。

### 3.2 当前采用的方案 B（`0da87f5`，已生效）
核心代码位于 [Shared/FileTypeIconProvider.swift](Shared/FileTypeIconProvider.swift) 与 [RClick/RClickApp.swift](RClick/RClickApp.swift)：

1. **实时外观双通道同步 (`SharedAppearanceState`)**：
   - 非沙盒主程序 `AppDelegate` 在启动时注册 `NSApp.observe(\.effectiveAppearance)` KVO 与 `AppleInterfaceThemeChangedNotification`，实时将 `"dark"` 或 `"light"` 原子写入 App Group 下的 `system_appearance.txt`；退出时清理该文件。
   - 沙盒扩展在构建菜单时优先读取 `system_appearance.txt`（零 `cfprefsd` 缓存延迟，天然兼容浅色 / 深色 / 自动模式）；若主程序离线，则调用 `CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)` 后读取 `AppleInterfaceStyle` 兜底。
2. **显式 2x Retina RGBA 位图光栅化 (`MenuSymbolIcon`)**：
   - 放弃把 `NSSymbolImageRep` 直接交给 FinderSync XPC，改为在扩展内直接创建 `NSBitmapImageRep`（2x 分辨率、8-bit RGBA、`isTemplate = false`），绘制 SF Symbol 后用 `.sourceAtop` 填充真实像素颜色：
     - 深色模式：`rgba(1, 1, 1, 0.92)`（高对比度 `1.0`）
     - 浅色模式：`rgba(0, 0, 0, 0.85)`（高对比度 `1.0`）
   - 缓存键为 `(name, pointSize, isDark, highContrast)`，并在扩展收到 `AppleInterfaceThemeChangedNotification` 时清空 `MenuSymbolIcon` 与 `FileTypeIconProvider` 缓存。
   - **例外**：开发者工具 / 打开应用子菜单中的 App 图标继续使用 `NSWorkspace.shared.icon(forFile:)` 保留彩色原图标。

> **已知权衡**：因采用显式着色位图（`isTemplate = false`），浅色模式下鼠标悬停高亮菜单项（蓝底）时，图标不会自动反白，仍保持深色；这是绕开 macOS 27.3 FinderSync XPC 丢弃 `isTemplate` 缺陷后的必然取舍。

---

## 4. 代码结构与改动文件索引

### 4.1 共享层 (`Shared/`)
| 文件 | 状态 | 职责 |
|---|---|---|
| `Shared/MenuLayoutModel.swift` | 新增 | 定义 16 项顶级菜单枚举 `TopLevelMenuItemID`、`TopLevelMenuEntry`、生效范围 `MenuScopeMode`、7 种终端 `TerminalOption`、6 种图片格式 `ImageConvertFormat`、共享剪切板 `CutClipboard`、5 类模板枚举 `FileTemplateCategory`、双语工具 `AppLanguageHelper` |
| `Shared/DevToolsCatalog.swift` | 新增 | 27 款开发者工具目录（Bundle ID + `/Applications` 路径兜底检测）、启用/排序偏好 `DevToolPreference`、Obsidian Vault 合法性校验（解析 `~/Library/Application Support/obsidian/obsidian.json`） |
| `Shared/BuiltInTemplateContent.swift` | 新增 | 文本/代码/配置类文件的最小合法初始内容（`.rtf`、`.json`、`.html`、`.xml`、`.sh`、`.py`、`.swift`、`.vue`） |
| `Shared/FileTypeIconProvider.swift` | 修改 | 实现 `SharedAppearanceState` 与方案 B 的 2x RGBA `MenuSymbolIcon`，更新主 Bundle ID 为 `cn.starxin.RClick` |
| `Shared/Messager.swift` | 修改 | 向后兼容扩展 `MenuConfigPayload`（`topLevelMenu`、`devTools`、`preferredTerminal`、`scopeMode`、`customScopePath`）、`ClickEventPayload.extraParam` 与 `MenuItemType.devTool` |
| `Shared/RCBase.swift` | 修改 | 扩充 `NewFile.all` 至 34 种内置文件模板（覆盖五类，默认勾选状态对齐 iMenuX 截图） |
| `Shared/HintClickLaunch.swift` | 修改 | `SharedAppGroup.identifier = "UQHXR6SLCM.cn.starxin.RClick"` |

### 4.2 访达扩展 (`FinderSyncExt/`)
| 文件 | 状态 | 职责 |
|---|---|---|
| `FinderSyncExt/FinderSyncExt.swift` | 修改 | 统一 16 项顶级菜单渲染 `buildUnifiedMenu`（按上下文动态显示/隐藏：仅单图显示设为壁纸、含图显示图片转换、全 `.zip` 显示解压、有剪切项显示粘贴等）、支持 3 种监听范围 `applyObservingScope`（通过 `getpwuid` 获取沙盒外真实主目录）、监听外观通知清缓存 |
| `FinderSyncExt/FinderSyncExt.entitlements` | 修改 | App Group 指向 `$(TeamIdentifierPrefix)cn.starxin.RClick` |

### 4.3 主程序 (`RClick/`)
| 文件 | 状态 | 职责 |
|---|---|---|
| `RClick/Runtime/ActionService+ExtendedActions.swift` | 新增 | 实现所有新增动作：移动到/拷贝到（含 `NSOpenPanel` 与重名自动编号）、ZIP 压缩/解压（`/usr/bin/ditto`，区分单文件与目录是否带 `--keepParent`）、发送 Finder Alias 到桌面、设为桌面壁纸、在终端中打开、剪切/粘贴、ImageIO 图片格式转换、27 款开发者工具启动（含 Obsidian `obsidian://open?path=` 与库外弹窗提示）、操作成功提示音（`Pop`） |
| `RClick/Runtime/ActionService.swift` | 修改 | 路由扩展动作 ID、新建文件支持模板资源与 `BuiltInTemplateContent` 回落、支持成功音效与「创建后自动打开文件」 |
| `RClick/AppState.swift` | 修改 | 持久化 `topLevelMenu`、`devToolPreferences`、`menuScopeMode`、`customScopePath`、`preferredTerminal`、`playSuccessSound`、`autoOpenCreatedFile`、`appLanguage` 至 `UserDefaults.group` |
| `RClick/Runtime/MenuService.swift` | 修改 | 组装并推送带顶级菜单、开发者工具与范围配置的 `MenuConfigPayload` |
| `RClick/RClickApp.swift` | 修改 | 派发 `extraParam` 与 `.devTool`；监听 `NSApp.effectiveAppearance` KVO 与外观通知并写入 `system_appearance.txt` |
| `RClick/Model/NewFileTypeEntity.swift` & `ModelContainer.swift` | 修改 | 以 `NewFile.all` 为单一数据源，并在启动时自动按 `id` 补齐缺失的内置模板（不覆盖用户自定义项） |
| `RClick/Settings/SettingsView.swift` & `SettingsWindow.swift` | 修改 | 改为 iMenuX 风格分组侧边栏（偏好设置 / 文件模板五类 / 工具五项 / 帮助与支持），默认窗口 `860×640` |
| `RClick/Settings/PreferencesDashboardView.swift` | 新增 | 权限与生效范围、扩展授权状态灯+重新授权+刷新、3 列右键菜单快捷开关网格、通用偏好设置 |
| `RClick/Settings/MenuOrderSettingsView.swift` | 新增 | 16 项顶级右键菜单拖动排序与开关控制 |
| `RClick/Settings/DevToolsSettingsView.swift` | 新增 | 27 款开发工具管理页（区分「已安装」可勾选拖动排序与「支持但暂未安装」灰显，含重新扫描/全部启用/全部禁用） |
| `RClick/Settings/CategorizedTemplatesView.swift` | 新增 | 五类文件模板管理页（勾选、编辑、删除自定义、添加自定义模板、全部启用/禁用、按类恢复默认） |
| `RClick/Settings/HelpAndMaintenanceView.swift` | 新增 | 快速上手说明与快捷维护入口 |
| `RClick/Resources/template.*` | 新增 | 9 份自制空白模板：`docx`/`pptx`/`wps`/`et`/`dps`（由 `officecli` + `template.xlsx` 生成），`pages`/`numbers`/`key`（由本机 iWork Creator Studio 生成） |

### 4.4 单元测试 (`RClickTests/`)
| 文件 | 状态 | 覆盖内容 |
|---|---|---|
| `RClickTests/ParityFeaturesTests.swift` | 新增 | 全部 16 项符号在深浅色下的真实像素亮度校验、顶级菜单规范化与 IPC 编解码、27 款开发工具唯一性、五类模板映射、移动/拷贝重名处理、ZIP 压缩解压往返、剪切/粘贴、PNG→JPEG/TIFF 转换 |
| `RClickTests/AppPresetsTests.swift` | 修改 | 更新符号测试适配方案 B 的按外观光栅化缓存 |

---

## 5. 常用开发、测试与部署命令

### 5.1 运行全部单元测试
```bash
cd /Users/lijiaxin/Downloads/qidong
xcodebuild test -project RClick.xcodeproj -scheme RClick \
  -destination 'platform=macOS' \
  -derivedDataPath /tmp/RClickDerivedData
```

### 5.2 构建 Release 并热替换安装到 `/Applications/RClick.app`
> **注意**：修改扩展后必须移除 `/tmp/RClickDerivedData` 中残留的扩展注册并重新 `pluginkit -e ignore` / `use`，否则系统可能继续加载旧副本。

```bash
cd /Users/lijiaxin/Downloads/qidong
xcodebuild build -project RClick.xcodeproj -scheme RClick \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath /tmp/RClickDerivedData

killall RClick FinderSyncExt 2>/dev/null || true
rm -rf /Applications/RClick.app
/usr/bin/ditto /tmp/RClickDerivedData/Build/Products/Release/RClick.app /Applications/RClick.app
codesign --verify --deep --strict --verbose=2 /Applications/RClick.app

pluginkit -r /tmp/RClickDerivedData/Build/Products/Debug/RClick.app/Contents/PlugIns/FinderSyncExt.appex 2>/dev/null || true
pluginkit -r /tmp/RClickDerivedData/Build/Products/Release/RClick.app/Contents/PlugIns/FinderSyncExt.appex 2>/dev/null || true
pluginkit -a /Applications/RClick.app/Contents/PlugIns/FinderSyncExt.appex
pluginkit -e ignore -i cn.starxin.RClick.FinderSyncExt
pluginkit -e use -i cn.starxin.RClick.FinderSyncExt
open /Applications/RClick.app
```

---

## 6. 运行时数据路径与排障指南

### 6.1 持久化数据位置
- **App Group 容器目录**：`~/Library/Group Containers/UQHXR6SLCM.cn.starxin.RClick/`
  - `RClickDatabase.sqlite`（SwiftData：应用、动作、文件模板、常用目录、Bookmarks）
  - `system_appearance.txt`（主程序写入的当前外观：`dark` 或 `light`）
  - `cut_clipboard.json`（当前剪切待粘贴的路径列表）
  - `hintClickLaunchAt`（扩展点击离线提示启动主程序的静默时间戳）
- **Shared UserDefaults**：`~/Library/Group Containers/UQHXR6SLCM.cn.starxin.RClick/Library/Preferences/UQHXR6SLCM.cn.starxin.RClick.plist`

### 6.2 常见问题排查
1. **右键菜单不显示 / 显示旧版本**：
   - 检查 `pluginkit -m -v -p com.apple.FinderSync`，确认只有 `/Applications/RClick.app/Contents/PlugIns/FinderSyncExt.appex` 一条且前缀为 `+`，同时旧 `longxiaofang.iMenu.iMenuExtension` 为 `-`。
   - 检查所右键的路径是否在「权限与生效范围」内（默认 `homeOnly` 仅对 `/Users/<用户名>` 下生效；如需在 `/Applications` 或外置盘使用，在偏好设置切到「全盘及外置磁盘」）。
2. **外观切换后图标未更新**：
   - 确认主程序 `RClick` 正在运行且 `cat ~/Library/Group\ Containers/UQHXR6SLCM.cn.starxin.RClick/system_appearance.txt` 与系统当前外观一致。
3. **重置全部配置**：
   - 退出 `RClick` 后删除 `~/Library/Group Containers/UQHXR6SLCM.cn.starxin.RClick/RClickDatabase.sqlite*` 及 plist，再重新启动即可按最新默认值重建。

---

## 7. 待人工回归清单与后续建议

### 7.1 建议人工在访达实测确认项
- [ ] **图标深浅色动态切换**：系统在深色 ↔ 浅色 ↔ 自动之间切换（**不重启 Finder**），确认桌面空白处与访达窗口内右键图标均即时正确反色。
- [ ] **全部 9 种办公模板打开测试**：右键新建 `.docx/.xlsx/.pptx/.pages/.numbers/.key/.wps/.et/.dps`，确认对应软件（尤其 WPS 对 `.wps/.et/.dps`）能无报错正常打开。
- [ ] **开发者工具实测**：在文件夹和文件上测试 VSCode、PyCharm、Obsidian（测试 Vault 内路径与 Vault 外路径提示）。
- [ ] **右键动作端到端验证**：移动到/拷贝到（常用目录 + 选择其他位置）、设为壁纸、发送替身到桌面、在所选终端打开、剪切/粘贴、图片转 PNG/JPEG/HEIC/WebP。

### 7.2 后续可继续迭代的方向
1. **浅色模式「新建文件」子菜单文件图标**：当前 `FileTypeIconProvider` 优先取系统彩色文件图标，回落时走 `MenuSymbolIcon`；若希望新建文件子菜单也统一为单色图标，可加一个开关控制。
2. **国际化（`en` / `zh-Hans`）**：新增页面通过 `AppLanguageHelper` 支持中英文切换，旧有 `CommonDirsSettingTabView` / `AppsSettingsTabView` / `AboutSettingsTabView` 仍使用原 `Localizable.xcstrings`，后续可统一语言切换逻辑（并把「前往」与「常用目录」拆分为独立可配置的跳转列表或保留共享）。
3. **备份导入导出**：原 RClick 的 `SettingsBackup` 尚未纳入新增的 `topLevelMenu` 和 `devToolPreferences` 字段，如需完整配置迁移可在 `RClick/Runtime/SettingsBackup.swift` 中补齐。
4. **上游合并策略**：当前所有扩展能力集中在新增文件（`Shared/MenuLayoutModel.swift`、`DevToolsCatalog.swift`、`ActionService+ExtendedActions.swift` 及新 Settings Views），同步上游时可执行 `git fetch upstream && git merge upstream/main`，冲突主要集中在 `FinderSyncExt.swift` 与 `SettingsView.swift`。

---

## 8. 2026-12-08 迭代：工具栏图标 + 按文件类型显示

### 8.1 访达工具栏图标重设计（macOS 27 原生风格）
- **改动位置**：`RClick/Assets.xcassets/toolbar.imageset/`（`toolbar.png` 32×32、`toolbar@2x.png` 64×64、`toolbar@3x.png` 96×96、`Contents.json` 启用 `template-rendering-intent: template`），生成脚本为 `scripts/generate_toolbar_icon.swift`。
- **设计参数**：选用原生 SF Symbol `contextualmenu.and.cursorarrow`（`regular` 字重，直接按目标 `pointSize = 16.0 pt` 渲染，紧致图形高度 18 pt / @2x 36 px，纯黑 + Alpha `.sourceAtop` 模板着色），与访达原生分享/标签/删除按钮在视觉重量、线宽和深浅色自动反色上保持一致。
- **更换符号方法**：
  ```bash
  cd /Users/lijiaxin/Downloads/qidong
  swift scripts/generate_toolbar_icon.swift filemenu.and.cursorarrow   # 或 cursorarrow.click.2
  ```
  生成后按 §5.2 重新构建 Release 安装并执行 `killall Finder` 即可刷新。

### 8.2 按文件类型动态显示右键菜单 (`MenuContextKind`)
- **分类优先级（`Shared/MenuLayoutModel.swift`）**：先按扩展名分类以正确识别 macOS 包（`.app` / `.pages` / `.numbers` / `.key` / `.rtfd`），再回落至沙盒安全的目录检测：
  1. **应用 (`application`)**：`.app`
  2. **图片 (`image`)**：`ImageConvertFormat.supportedInputExtensions` ∪ `{svg, psd, dng, raw, cr2, cr3, nef, arw, avif}`
  3. **压缩包 (`archive`)**：`{zip, rar, 7z, tar, gz, tgz, bz2, tbz, xz, txz, zst, lz4, cab, dmg, iso}`
  4. **音视频 (`media`)**：`{mp3, m4a, aac, wav, aiff, aif, flac, ogg, opus, wma, mp4, m4v, mov, mkv, avi, webm, wmv, flv, 3gp, mpg, mpeg}`
  5. **文档 (`document`)**：`FileTemplateCategory.office` 扩展名 ∪ `{pdf, epub, odt, ods, odp}`
  6. **文本 (`text`)**：`FileTemplateCategory.text` 扩展名 ∪ `{rtfd}`
  7. **代码 (`code`)**：`FileTemplateCategory` 中 `.programming` / `.web` / `.dataConfig` 扩展名（`.svg` 已归入图片）
  8. **文件夹 (`folder`)**：`url.hasDirectoryPath`、或 `resourceValues([.isDirectoryKey])?.isDirectory == true`、或读取资源属性失败且无扩展名；其余归为 **其他 (`other`)**；无选中项 / 空白处右键归为 **空白处 (`blank`)**。
- **多选交集语义**：同时选中多种类型时，仅显示**所有被选类型都勾选**的菜单项；`effectiveContexts` 始终与 `applicableContexts` 取交集。
- **剪切/粘贴专项规则**：
  - 「剪切」仅在有选中项且当前选中类型满足规则时显示；
  - 「粘贴到此处」仅在剪切板非空，且右键位置为**空白处**（已勾选空白处）或**单个文件夹**（已勾选文件夹）时显示，避免在单个普通文件上误现粘贴项。

#### 默认显示规则矩阵

| 菜单项 | 空白处 | 文件夹 | 图片 | 文档 | 文本 | 代码 | 压缩包 | 音视频 | 应用 | 其他 |
|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| 新建文件 | ✓ | ✓ | | | | | | | | |
| 移动到 | — | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 拷贝到 | — | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 复制路径 | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 拷贝文件名称 | — | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 前往 | ✓ | | | | | | | | | |
| 打开应用 | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | | ✓ | | ✓ |
| 压缩/解压 | — | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 隔空传送 | — | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | | ✓ |
| 发送快捷方式到桌面 | — | ✓ | | ✓ | | | | | ✓ | |
| 设置为桌面壁纸 | — | — | ✓ | — | — | — | — | — | — | — |
| 彻底删除 | — | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 在终端中打开 | ✓ | ✓ | | | | ✓ | | | | |
| 剪切/粘贴 | ✓(粘贴) | ✓ | ✓(剪切) | ✓(剪切) | ✓(剪切) | ✓(剪切) | ✓(剪切) | ✓(剪切) | ✓(剪切) | ✓(剪切) |
| 图片格式转换 | — | — | ✓ | — | — | — | — | — | — | — |
| 开发者工具 | ✓ | ✓ | | | ✓ | ✓ | | | | |

> 注：`—` 表示该动作在对应上下文结构上不可适用（设置页不可勾选）；已关闭总开关的菜单项在矩阵中以半透明「已关闭」标识展示。

- **新设置页**：`RClick/Settings/MenuContextRulesView.swift`，位于「设置 → 工具 → 按类型显示」，支持逐项勾选各上下文可见性及一键「恢复推荐」（保留原有菜单顺序和总开关状态）。持久化复用 `topLevelMenuOrder_v1`，旧数据缺少 `contexts` 字段时自动向后兼容回落至默认推荐值。

### 8.3 本次迭代人工回归清单
- [ ] **工具栏图标深浅色**：浅色与深色模式下查看访达窗口顶部工具栏，确认新图标居中、清晰、线条粗细与原生分享/标签/删除按钮一致，且能自动跟随系统反色。
- [ ] **图片右键**：单张 PNG/JPG 右键显示「设为桌面壁纸」「图片格式转换」「移动到」等，隐藏「新建文件」「前往」「在终端中打开」「开发者工具」。
- [ ] **文档右键**：`.pdf` / `.docx` / `.pages` 右键显示文档相关项与「发送快捷方式到桌面」，隐藏图片/终端/开发者工具项。
- [ ] **代码右键**：`.py` / `.json` / `.swift` 右键显示「在终端中打开」「开发者工具」，隐藏「新建文件」「前往」。
- [ ] **文件夹 & 空白处右键**：空白处显示「新建文件」「前往」「在终端中打开」「开发者工具」「复制路径」；剪切后仅在空白处或单个文件夹右键出现「粘贴到此处」。
- [ ] **压缩包 & `.app` 右键**：`.zip` 显示「解压到当前目录」；`.app` 归类为应用，不出现「隔空传送」，出现「发送快捷方式到桌面」。
- [ ] **多类型混选**：同时选中图片与文件夹右键，仅显示两者交集项（「设为桌面壁纸」「图片格式转换」自动隐藏）。

### 8.4 访达弹窗原生图标 + 「新建文件」子菜单 macOS 27 原生单色图标
- **访达原生弹窗图标 (`FinderAppIcon` / `NSAlert.finderAlert()`)**：
  - 在 `Shared/FileTypeIconProvider.swift` 新增 `FinderAppIcon.image`（运行时读取系统 `/System/Library/CoreServices/Finder.app` 图标，自动匹配 macOS 27 原生访达图标）与 `NSAlert.finderAlert()` 工厂方法。
  - 已全面替换 `DeleteConfirmation.swift`（彻底删除确认弹窗）、`ActionService.swift`（AirDrop / 受保护目录 / 辅助功能自动重命名提示）、`ActionService+ExtendedActions.swift`（开发工具未安装 / Obsidian Vault 外提示）与 `FinderSyncExt.swift`（主程序离线 / 超时提示）中的弹窗图标，不再显示绿色鼠标图标。
- **「新建文件」子菜单原生单色 SF Symbol 与深浅色动态切换**：
  - `FileTypeIconProvider` 不再优先加载彩色 `NSWorkspace` 文件图标或旧 PNG，改为统一通过 `resolvedSymbolName(for:fallbackSymbol:)` 解析 macOS 27 原生 SF Symbol，并走 `MenuSymbolIcon`（2x Retina RGBA 显式光栅化 + `SharedAppearanceState` 实时外观同步，`pointSize = 14.5` 与顶级菜单一致），支持系统浅色 ↔ 深色 ↔ 自动即时反色。
  - 优化内置办公与文本模板的 SF Symbol 区分度：`纯文本` (`doc.plaintext`)、`Markdown` (`text.document`)、`富文本` (`richtext.page`)、`Word` (`doc.richtext`)、`Pages` (`doc.text.image`)、`Excel`/`WPS 表格` (`tablecells`)、`Numbers` (`chart.bar.doc.horizontal`)、`PowerPoint`/`Keynote`/`WPS 演示` (`play.rectangle`)、`WPS 文字` (`doc.text`)；并在 `ModelContainer.initializeDefaultData` 中自动升级未自定义的旧默认值，保留用户自定义图标。
  - 移除 `FinderSyncExt.preloadIcons` 中冗余的 `NSWorkspace` 扩展名磁盘查询，加快扩展启动。

### 8.5 原生 ⌘⌥⌫ 彻底删除、原地选中新建文件与性能/内存精简优化
- **原生 `Command + Option + Delete` 彻底删除 (`RClick/Runtime/FinderBridge.swift`)**：
  - 移除自造的 `DeleteConfirmation.swift` 确认弹窗与扩展侧 `menuOptionPressed` / `(跳过确认)` 逻辑。
  - 「彻底删除」直接先在访达原地选中目标项，再激活访达并发送系统级 `⌘⌥⌫` (`CGKeyCode 51` + `[.maskCommand, .maskAlternate]`)，完全复用 macOS 27 访达原生立即删除确认弹窗与系统保护机制（若缺少辅助功能权限，弹出带访达图标的一次性引导）。
- **新建文件不弹桌面窗口、原地选中且按序命名**：
  - 文件名统一为 `未命名.<ext>`（英文环境下 `Untitled.<ext>`），重名时依次递增为 `未命名1.<ext>`、`未命名2.<ext>`……
  - 移除 `NSWorkspace.shared.activateFileViewerSelecting`（在桌面新建时会强制弹出桌面文件夹窗口）及 50ms 轮询发 `Return` 重命名逻辑；改用 `FinderBridge.selectItems(at:)` 通过进程内 `NSAppleScript`（`update desktop` / `select {item "..." of desktop}`）直接在桌面或当前访达窗口原地选中新建文件（已在 `RClick/Info.plist` 添加 `NSAppleEventsUsageDescription`）。
- **代码精简与内存/CPU 实测优化**：
  - 删除 6 个废弃/死代码文件（`DeleteConfirmation.swift`、`GeneralSettingsTabView.swift`、`ActionSettingsTabView.swift`、`NewFileSettingsTabView.swift`、`FolderPermissionsSheetView.swift`、`DataMigrationManager.swift`，净减约 1,000+ 行死代码）。
  - 消除 `RClickApp.sendObserveDirMessage()` 无限 3 秒后台轮询与启动期预加载图标；非沙盒模式下 `PermissionService` 直接放行且跳过启动期 Bookmark 恢复。
  - `FinderSyncExt` 心跳改为带 4s `leeway` 的 15 秒 `DispatchSourceTimer`（支持系统定时器合并），移除每次右键的 4 次修饰键系统调用。
  - 新增 `NSImage.downscaledBitmap(to:)` 将 1024px 多层 `.icns` 压缩为单层 2x RGBA 紧凑位图（扩展 18pt ≈ 5 KB/个，设置页 `IconCache` 32pt + `NSCache(countLimit: 48)` 且关闭设置窗时清空）；`DevToolsCatalog` 缓存已安装应用路径，避免每次改设置重扫 27 个应用。
  - **实测对比（Release 安装后）**：主程序物理内存 Footprint **55 MB → 17 MB**（-69%）；`FinderSyncExt` Footprint **16 MB → 8.1 MB**（RSS **148 MB → 46 MB**，-69%），空闲 CPU 0.0%。
