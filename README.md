# TeleFlow — 智能提词器

一款专注「提词」核心体验的 iOS App，暗色优先、手势驱动、AI 增强。

---

## 产品定位

市面上提词器产品普遍存在两种极端：要么功能臃肿（如 BIGVU 集录制剪辑为一体，但启动慢、体积大），要么过于简陋（如小程序类产品，只有基础文字滚动）。

**TeleFlow 的策略是取长补短：**

| 我们学习的 | 我们改进的 |
|---|---|
| Beast 的 AI 语音跟读 → 集成 iOS 原生 Speech 框架 | 竞品语音识别对中文口音适配差 → 优化中文分词匹配 |
| Floating Notes 的悬浮窗思路 → 提供全屏沉浸体验 | 竞品 UI 老旧 → 现代 SwiftUI 暗色设计 |
| PromptSmart 的焦点阅读区 → 焦点区域 + 渐变淡出 | 竞品功能复杂难上手 → 手势驱动，开箱即用 |
| 提词匠的轻量无门槛 → 秒速创建、即刻开始 | 轻量产品缺乏进阶能力 → 渐进式功能发现 |

---

## 核心功能

### P0 — 基础体验（已完成）

#### 1. 脚本管理
- 创建 / 编辑 / 删除脚本
- 文件夹分组 + 搜索 + 排序（最近修改 / 创建时间 / 名称）
- 收藏标记
- 自动统计字数 & 预估阅读时长（按 300 字/分钟）
- 从剪贴板导入

#### 2. 提词播放
- **平滑滚动**：基于 CADisplayLink 的 60fps 逐帧滚动，丝滑无卡顿
- **速度控制**：10–200 pt/s 无级调速 + 5 档预设（极慢 / 慢 / 正常 / 快 / 极快）
- **播放时加减速**：播放中随时点击 +/- 调整速度
- **倒计时**：0–10 秒可配，弹性动画数字
- **进度条**：实时显示阅读进度，暂停时可手动拖拽定位
- **自动隐藏控件**：播放 4 秒后控件自动隐藏，点击屏幕呼出

#### 3. 外观定制
- **字体大小**：16–72pt 可调
- **行间距**：0–40pt
- **文字边距**：8–80pt
- **文字对齐**：左 / 中 / 右
- **文字颜色**：6 种预设（白 / 柔白 / 浅灰 / 浅蓝 / 浅绿 / 浅黄）
- **背景颜色**：6 种预设（纯黑 / 深灰 / 深蓝 / 深绿 / 深紫 / 深红）
- 实时预览

#### 4. 镜像模式
- 水平翻转显示，适配硬件提词器反射镜
- 控件文字自动反转保持可读

#### 5. 焦点区域
- 高亮当前阅读行，上下文渐变淡出
- 可调焦点位置（10%–80% 屏幕高度）
- 可调淡出强度

### P1 — AI 增强（已完成）

#### 6. AI 语音跟读
- 基于 iOS Speech 框架的实时语音识别
- 自动匹配当前朗读位置，同步滚动进度
- 支持暂停 / 恢复
- 默认中文识别（zh-Hans-CN）
- 状态指示器（就绪 / 正在跟读 / 已暂停 / 错误）

### P2 — 规划中（未实现）

- [ ] 悬浮窗 / 画中画模式（覆盖其他 App）
- [ ] 蓝牙遥控器支持
- [ ] 分段标记 & 快速跳转
- [ ] 脚本模板
- [ ] 文件导入（.txt / .docx）
- [ ] iCloud 同步
- [ ] iPad 适配
- [ ] 深色/浅色主题切换

---

## 技术架构

```
TeleFlow/
├── Sources/
│   ├── TeleFlowApp.swift              # App 入口，SwiftData 容器
│   ├── Models/
│   │   ├── Script.swift               # SwiftData 脚本模型
│   │   └── PrompterSettings.swift     # @Observable 提词设置
│   ├── ViewModels/
│   │   ├── ScriptListViewModel.swift  # 列表筛选/排序逻辑
│   │   └── PrompterViewModel.swift    # 滚动引擎 + 播放状态机
│   ├── Views/
│   │   ├── ScriptListView.swift       # 脚本列表主页
│   │   ├── ScriptEditorView.swift     # 脚本编辑器
│   │   ├── PrompterView.swift         # 全屏提词播放
│   │   ├── PrompterSettingsSheet.swift# 提词设置面板
│   │   └── Components/
│   │       ├── CountdownOverlay.swift  # 倒计时动画
│   │       ├── SpeedControlBar.swift   # 速度控制条
│   │       └── FocusGradientOverlay.swift # 焦点渐变遮罩
│   ├── Services/
│   │   └── SpeechRecognitionService.swift # 语音识别服务
│   └── Extensions/
│       └── Color+Hex.swift            # 颜色工具
├── Resources/
│   └── Assets.xcassets/               # 图标 & 颜色资源
└── project.yml                        # XcodeGen 项目配置
```

### 技术选型

| 层级 | 技术 | 选择理由 |
|---|---|---|
| UI 框架 | SwiftUI | 声明式 UI，动画能力强 |
| 最低版本 | iOS 17 | 使用 @Observable / SwiftData |
| 持久化 | SwiftData | 原生 Swift 建模，无需 Core Data 样板代码 |
| 状态管理 | @Observable (MVVM) | Observation 框架，精准视图更新 |
| 滚动引擎 | CADisplayLink | 60fps 逐帧控制，比 Timer 更平滑 |
| 语音识别 | Speech Framework | 系统原生，支持离线，无需第三方服务 |
| 设置存储 | UserDefaults | 提词偏好轻量存储 |
| 项目生成 | XcodeGen | 用 YAML 描述项目，避免 .xcodeproj 冲突 |

### 架构模式：MVVM

```
View (SwiftUI)
  ↕ @Observable binding
ViewModel (业务逻辑)
  ↕ 
Model (SwiftData / Settings)
  ↕
Service (Speech Recognition)
```

---

## 快速开始

### 前置要求

- Xcode 16+
- iOS 17.0+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）

### 构建步骤

```bash
cd TeleFlow

# 生成 Xcode 项目（如尚未生成）
xcodegen generate

# 用 Xcode 打开
open TeleFlow.xcodeproj
```

在 Xcode 中：
1. 选择你的开发团队（Signing & Capabilities）
2. 选择目标设备或模拟器
3. Command + R 运行

### 权限说明

App 会请求以下权限（仅在使用 AI 语音跟读时触发）：

| 权限 | 用途 |
|---|---|
| 麦克风 | 采集语音用于实时识别 |
| 语音识别 | 将语音转为文字以匹配脚本进度 |

---

## 用户体验流程

```
首页（脚本列表）
  │
  ├─ [+] → 新建脚本 → 编辑标题/内容/文件夹 → 保存
  │
  ├─ 点击脚本卡片 → 全屏提词播放
  │   │
  │   ├─ 自动倒计时 3-2-1
  │   ├─ 文字平滑向上滚动
  │   ├─ 焦点区域高亮当前行
  │   ├─ 点击屏幕 → 显示/隐藏控件
  │   │   ├─ ▶/⏸ 播放/暂停
  │   │   ├─ +/- 调整速度
  │   │   ├─ ⏮ 重置到开头
  │   │   ├─ 🪞 镜像切换
  │   │   └─ ⚙ 设置面板
  │   └─ 滚动到底 → 自动停止
  │
  ├─ 长按脚本 → 编辑 / 收藏 / 删除
  │
  └─ 搜索 / 文件夹筛选 / 排序
```

---

## 设计语言

- **主题**：暗色优先（减少录制时光线干扰）
- **主色**：Teal 蓝 `#54B4E8`（科技感、清晰可辨）
- **卡片**：圆角 14pt，`#1C1C1E` 表面色
- **动画**：Spring 弹性动画（倒计时），线性动画（滚动）
- **交互**：tap 切换控件、swipe 手动滚动、context menu 操作
