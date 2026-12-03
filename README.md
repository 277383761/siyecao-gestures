# 四叶草手势

macOS 触摸板自定义手势工具，常驻菜单栏。支持**按应用区分动作**、**手势 + 组合键**、录制手势和可视化编辑。

![macOS](https://img.shields.io/badge/macOS-13%2B-blue) ![arch](https://img.shields.io/badge/arch-arm64%20%7C%20x86__64-lightgrey)

## 功能

- **按应用生效**：同一条「四指轻点」在 Safari 新建标签页、在访达打开所选、在其他应用仍是鼠标中键
  - 应用专属规则优先于全局规则
  - 支持「仅以下应用」与「除以下应用」两种范围
  - 可填 Bundle ID、应用名，支持 `com.apple.*` 通配
- **手势类型**：
  - 滑动（2–5 指，上下左右）
  - 轻点（单击 / 双击）
  - 长按（按住 0.55 秒等，不抬指就触发）
  - 边缘滑动（从触控板左/右/上/下边缘起手）
  - 角落轻点（左上/右上/左下/右下）
- **组合键**：⌃ / ⌥ / ⇧ / ⌘ + 任意手势，与普通手势并存；可开启「仅完全匹配」
- **动作**：
  - 常用快捷键（关闭窗口、新建标签页、后退、任务控制、显示桌面等）
  - 自定义快捷键（直接按键录制）
  - 鼠标左/中/右键
  - 打开应用、打开网址
  - 运行 Shell 命令
- **录入手势**：在触控板上做一遍，自动识别手指数、类型、方向、边缘，再进入详细设置
- **预设**：内置浏览器、访达、终端、编辑器等一键预设，添加后仍可修改
- **配置导出/导入**：菜单栏 →「导出配置…」生成 JSON 副本，「导入配置…」选择副本一键恢复（导入前会确认并提示备份）
- **iCloud 同步**：菜单栏 →「iCloud 同步」→ 开启自动同步后，每次保存配置自动上传 iCloud Drive 副本（`四叶草手势/config.json`），启动时自动采用较新的一份，多台 Mac 无缝共享；也可手动上传/从 iCloud 恢复
- 菜单栏常驻、开机自启动、配置即数据（JSON）
- 数据只在本机处理，不上传、不下载（开启 iCloud 同步后，配置副本会经你自己的 iCloud Drive 在你的设备间同步）

## 安装

1. 从 [Releases](../../releases) 下载 `siyecao-gestures.zip`，解压得到 `四叶草手势.app`
2. 拖进「应用程序」文件夹（或任意固定位置），双击打开
3. 系统设置 → 隐私与安全性 中授权：
   - **辅助功能**（发送按键/鼠标事件）
   - **输入监控**（读取触摸板触点）
4. 授权后菜单栏会出现手掌图标

> 若提示「无法验证开发者」：右键 app → 打开。
>
> 覆盖/替换 `.app` 不会结束已经运行的旧进程；请先从菜单栏退出「四叶草手势」，再重新打开。

## 使用

菜单栏手掌图标 → **修改手势**：

- 顶部显示**当前应用**，点「＋ 为它添加手势」可直接创建只对该应用生效的规则
- 每条规则可开关、编辑、删除
- **＋ 新建**：手动选择手指数、手势类型、应用范围、组合键和动作
- **录入手势**：在触控板上做一次手势，识别后进入详细设置
- **预设**：一键添加常用组合，例如「浏览器四指轻点 → 新建标签页」
- **配置**：打开 `~/Library/Application Support/TrackpadGestures/config.json`

### 典型场景

| 场景 | 手势 | 动作 |
| --- | --- | --- |
| 浏览器 | 四指轻点 | 新建标签页 ⌘T |
| 浏览器 | 四指双击 | 关闭标签页 ⌘W |
| 浏览器 | 右边缘起手左滑 | 后退 ⌘[ |
| 访达 | 四指轻点 | 打开所选 ⌘O |
| 访达 | 四指双击 | 新建窗口 ⌘N |
| 终端 | 四指轻点 | 新建标签页 ⌘T |
| VS Code | 四指轻点 | 显示/隐藏终端 ⌃` |
| 所有应用 | 四指长按 | 任务控制 ⌃↑ |
| 所有应用 | 四指双击 | 显示桌面 F11 |
| 所有应用 | 左下角四指轻点 | 显示桌面 |
| 所有应用 | ⌥ + 四指长按 | 退出当前应用 ⌘Q |

### 按应用配置

在规则编辑器的「生效应用」中：

1. 范围选「仅以下应用」或「除以下应用」
2. 填应用标识：
   - Bundle ID：`com.apple.Safari`、`com.google.Chrome`
   - 应用名：`Safari`、`Google Chrome`
   - 通配：`com.apple.*`
3. 点「＋ 当前应用」自动填入，或点「选择…」从磁盘选 `.app`

查询 Bundle ID：

```bash
osascript -e 'id of app "Safari"'
```

优先级（从高到低）：

1. 应用专属规则（`include`）
2. 排除规则（`exclude`）
3. 全局规则
4. 同级别时：组合键更多 > 更少；边缘/角落 > 普通；双击 > 单击；最后按列表顺序

> 三级范围是"硬层级"：只要在当前应用里存在匹配的「指定应用」规则，全局与排除规则完全不参与——例如全局四指轻点=鼠标中键、又为 Edge 配了四指轻点=⌘T，那么 Edge 里只触发 ⌘T，其他应用仍是鼠标中键，不会叠加或混乱。

> 只要同一手指数下存在匹配的「双击」规则，单击会等待双击窗口（默认 300ms）结束后再触发，避免单击和双击冲突。可在规则里调小 `tapWindow`。

### 组合键

勾选 ⌃ / ⌥ / ⇧ / ⌘ 后，必须按住这些键再做手势。

- 普通规则默认**允许**额外的修饰键（避免误按 Shift 导致手势失效）
- 组合键规则会优先于普通规则
- 勾选「仅完全匹配」后，必须严格只按勾选的修饰键

例如：

- 四指轻点 → 鼠标中键
- ⌥ + 四指轻点 → ⌘W

两者可以同时存在，互不覆盖。

### 录入手势

1. 点「录入手势」
2. 在触控板上做一次手势（如四指上滑、四指长按、右边缘起手左滑）
3. 识别后进入设置：确认手势、指定应用范围、加组合键、换动作
4. 保存 —— 立即生效

## 手动配置

配置文件：`~/Library/Application Support/TrackpadGestures/config.json`。面板里的所有操作最终都写入这个文件。

```json
{
  "invertY": false,
  "logDetections": true,
  "gestures": [
    {
      "name": "四指轻点 → 鼠标中键",
      "enabled": true,
      "type": "tap",
      "fingers": 4,
      "maxDuration": 0.35,
      "maxMovement": 0.035,
      "action": { "kind": "mouse", "button": "middle" }
    },
    {
      "name": "浏览器四指轻点 → 新建标签页",
      "enabled": true,
      "type": "tap",
      "fingers": 4,
      "taps": 1,
      "scope": "include",
      "apps": ["com.apple.Safari", "com.google.Chrome"],
      "action": { "kind": "key", "key": "t", "modifiers": ["cmd"] }
    },
    {
      "name": "⌥ + 四指长按 → 退出应用",
      "enabled": true,
      "type": "hold",
      "fingers": 4,
      "holdDuration": 0.55,
      "maxMovement": 0.04,
      "modifiers": ["alt"],
      "action": { "kind": "key", "key": "q", "modifiers": ["cmd"] }
    },
    {
      "name": "右边缘起手左滑 → 后退",
      "enabled": true,
      "type": "edgeSwipe",
      "fingers": 4,
      "edge": "right",
      "edgeSize": 0.1,
      "direction": "left",
      "minDistance": 0.07,
      "maxCross": 0.3,
      "maxDuration": 1.2,
      "action": { "kind": "key", "key": "[", "modifiers": ["cmd"] }
    }
  ]
}
```

### 字段说明

| 字段 | 说明 |
| --- | --- |
| `type` | `swipe` / `tap` / `hold` / `edgeSwipe` |
| `fingers` | 触发手指数，2–5 |
| `direction` | `down` / `up` / `left` / `right`（swipe、edgeSwipe） |
| `minDistance` | 主轴最小位移（归一化，0.07 ≈ 触控板高度的 7%） |
| `maxCross` / `maxCrossRatio` | 副轴位移上限，用于排除斜向滑动 |
| `maxDuration` | 手势最大时长（秒） |
| `maxMovement` | 轻点/长按允许的最大逐指位移 |
| `taps` | 轻点次数：1 = 单击，2 = 双击 |
| `tapWindow` | 双击两次轻点的最大间隔（秒），默认 0.30 |
| `corner` | 轻点位置：`tl` / `tr` / `bl` / `br`，留空为任意位置 |
| `cornerSize` | 角落区域占比，默认 0.16 |
| `edge` | 边缘起手位置：`left` / `right` / `top` / `bottom` |
| `edgeSize` | 边缘起手区域占比，默认 0.10 |
| `holdDuration` | 长按触发时长（秒），默认 0.55 |
| `scope` | `global`（默认）/ `include` / `exclude` |
| `apps` | 应用列表：Bundle ID、应用名、通配符 |
| `modifiers` | 需按住的修饰键：`ctrl` / `alt` / `shift` / `cmd` |
| `modifiersExact` | `true` = 只允许这些修饰键，不允许多按 |
| `action.kind` | `key` / `mouse` / `shell` / `app` / `url` |

动作字段：

| kind | 字段 | 例子 |
| --- | --- | --- |
| `key` | `key`、`modifiers` | `{"kind":"key","key":"t","modifiers":["cmd"]}` |
| `mouse` | `button`：`left` / `middle` / `right` | `{"kind":"mouse","button":"middle"}` |
| `shell` | `command` | `{"kind":"shell","command":"open -a Finder"}` |
| `app` | `bundleID`、可选 `appName` | `{"kind":"app","bundleID":"com.apple.finder"}` |
| `url` | `url` | `{"kind":"url","url":"https://example.com"}` |

修改后点菜单「重新加载配置」，或在面板里保存（会自动重建识别器）。

`invertY`：若上下方向（含上/下边缘、上/下角落）相反，改为 `true`。

## 从源码构建

```bash
./build.sh
```

会依次：编译 → 单元测试（41 项）→ 签名 → 安装到 `/Applications/四叶草手势.app`（无写权限时回退 `~/Applications/四叶草手势.app`）。

只想构建、不覆盖已安装版本：`TG_SKIP_INSTALL=1 ./build.sh`，产物在 `build/四叶草手势.app`。

- 依赖：Xcode Command Line Tools
- 架构：arm64 / x86_64（按当前机器编译）
- 若旧版本正在运行，脚本会跳过安装，避免打断当前手势；退出菜单栏程序后再运行一次即可

## 目录结构

```
Sources/
  main.m                    菜单栏程序、权限、前台应用跟踪、LaunchAgent、面板入口
  TGGestureRecognizer.*     手势识别（滑动/轻点/双击/长按/边缘/角落/录制）
  TGRule.*                  规则模型、应用范围/组合键匹配、JSON 序列化
  TGAppContext.*            前台应用身份与通配匹配
  TGConfig.*                配置读写
  TGActions.*               按键/鼠标/打开应用/网址/Shell 动作
  TGPanelController.*       手势列表、录制、预设、当前应用快捷添加
  TGRuleEditorController.*  规则编辑窗口（手势/应用/组合键/动作）
  TGKeyRecorderView.*       快捷键录制控件
  TGPresets.*               动作预设与整体手势预设
  MultitouchSupport.h       MultitouchSupport 私有 API 声明
Tests/recognizer_test.m     识别逻辑单元测试（41 项）
assets/AppIcon.icns         应用图标
config.json                 示例配置（含新字段）
build.sh                    构建 + 测试 + 安装
```

## 实现说明

macOS 13+ 上使用 `MultitouchSupport` 私有框架读取触点：

- 必须用 `MTDeviceCreateDefault()` 获取默认设备；`MTDeviceCreateList()` 在部分系统上启动会超时
- 滑动判定：峰值手指数、质心位移、主轴阈值、副轴限制、时长限制
- 轻点判定：手指数峰值、逐指位移 ≤ 阈值、时长 ≤ 阈值
- 双击判定：两次轻点间隔 ≤ `tapWindow`；没有新触摸帧时由 50ms 心跳结算待定单击
- 长按判定：手指数达到峰值后按住 ≥ `holdDuration` 且逐指位移 ≤ 阈值，抬指前即触发
- 边缘/角落判定：以峰值手指数时的质心位置判断；`invertY` 会同时翻转上下方向与上下位置
- 前台应用：监听 `NSWorkspaceDidActivateApplicationNotification`；打开面板/编辑器时使用「最后一个非本程序的前台应用」，保证手势仍作用于目标应用
- 规则优先级在识别器内按「应用范围硬层级 → 同层级内再按组合键/边缘/角落/双击打分」，指定应用规则存在时全局规则完全不参与
- 需要「辅助功能」+「输入监控」两项权限

### 已知限制

- `MultitouchSupport` 是私有 API，macOS 大版本升级后可能需要适配
- 本工具不拦截系统原生手势：四指上滑/左右滑动可能与「调度中心」等系统设置冲突，建议优先使用系统未占用的轻点、长按、边缘、角落手势
- 本工具不与其他手势软件互斥：若 BetterTouchTool 等也绑定了相同手势，会各触发一次，需要在其中一方关闭重复绑定
- 只允许一个实例监听触摸板：重复启动「四叶草手势」时，会打开已有实例的面板并退出，不会出现两份监听
- 蓝牙触控板在显示器休眠/唤醒或自身省电断连后会重新枚举设备；程序会在屏幕唤醒、系统唤醒和长时间收不到触摸数据时自动重新注册监听，菜单里也有「重新连接触摸板」可手动恢复
- 边缘/角落的上下方向取决于设备方向；如相反，打开 `invertY` 或换用对侧位置
- 双击规则会让同指纹的单击延迟一个 `tapWindow`（默认 300ms）
- 轻点带去抖：同一条轻点规则 350ms 内只执行一次，且只有 1 帧的接触按杂讯忽略，避免手指瞬断把一次轻点识别成两次（例如一次四指轻点连关两个标签）
- F11 / F4 等按键是否触发系统功能取决于「将 F1、F2 等键用作标准功能键」设置
- Shell 动作以当前用户权限执行，请只使用可信命令
- 应用未签名分发时需右键打开；固定证书签名后权限不会因重新编译失效

## 许可

仅供个人学习与自用。

> AI生成
