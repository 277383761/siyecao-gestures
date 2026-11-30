# 四叶草手势

macOS 触摸板自定义手势工具，常驻菜单栏。四指下滑关闭窗口、四指轻点鼠标中键，并支持在图形面板里**直接录入手势**。

![macOS](https://img.shields.io/badge/macOS-13%2B-blue) ![arch](https://img.shields.io/badge/arch-arm64%20%7C%20x86__64-lightgrey)

## 功能

- **四指下滑** → 关闭当前窗口（⌘W）
- **四指轻点** → 鼠标中键点击
- 菜单栏图标常驻，点开「修改手势」即可管理
- **录入手势**：在触控板上做一遍手势，自动识别手指数与方向，再选动作即可
- 支持 2–5 指、上下左右四个方向、轻点；动作支持按键组合 / 鼠标按键 / Shell 命令
- 配置即数据：`~/Library/Application Support/TrackpadGestures/config.json`
- 开机自启动（LaunchAgent，可在菜单里开关）
- 使用固定证书签名，重新构建后系统权限不会失效

## 安装

1. 从 [Releases](../../releases) 下载 `siyecao-gestures.zip`，解压得到 `四叶草手势.app`
2. 拖进「应用程序」文件夹（或任意固定位置），双击打开
3. 系统设置 → 隐私与安全性 中授权：
   - **辅助功能**（发送按键/鼠标事件）
   - **输入监控**（读取触摸板触点）
4. 授权后菜单栏会出现手掌图标

> 若提示「无法验证开发者」：右键 app → 打开。

## 使用

- 菜单栏手掌图标 → **修改手势**：管理手势（开关/删除/录制）
- 菜单栏图标被菜单栏挤掉时：直接双击 app，会弹出一个窗口版面板
- 菜单项：启用手势 / 重新加载配置 / 开机自启动 / 在程序坞显示图标 / 打开日志 / 退出

### 录入手势

1. 「＋ 录入手势」
2. 在触控板上做一次手势（如四指上滑）
3. 选择动作（关闭窗口、退出应用、新建标签页、全屏、鼠标中键/右键、打开访达）
4. 保存 —— 立即生效

### 手动配置

配置文件：`~/Library/Application Support/TrackpadGestures/config.json`

```json
{
  "invertY": false,
  "logDetections": true,
  "gestures": [
    {
      "name": "四指下滑 → 关闭窗口 (⌘W)",
      "enabled": true,
      "type": "swipe",
      "fingers": 4,
      "direction": "down",
      "minDistance": 0.07,
      "maxCross": 0.3,
      "maxCrossRatio": 0.75,
      "maxDuration": 1.2,
      "action": { "kind": "key", "key": "w", "modifiers": ["cmd"] }
    },
    {
      "name": "四指轻点 → 鼠标中键",
      "enabled": true,
      "type": "tap",
      "fingers": 4,
      "maxDuration": 0.35,
      "maxMovement": 0.035,
      "action": { "kind": "mouse", "button": "middle" }
    }
  ]
}
```

字段说明：

| 字段 | 说明 |
| --- | --- |
| `type` | `swipe`（滑动）或 `tap`（轻点） |
| `fingers` | 触发手指数，2–5 |
| `direction` | `down` / `up` / `left` / `right`（仅 swipe） |
| `minDistance` | 主轴最小位移（归一化，约 0.07 = 触控板高度的 7%） |
| `maxCross` / `maxCrossRatio` | 副轴位移上限，用于排除斜向滑动 |
| `maxDuration` | 手势最大时长（秒） |
| `maxMovement` | 轻点允许的最大位移 |
| `action.kind` | `key` / `mouse` / `shell` |

`invertY`：若上下方向相反，改为 `true`。

修改后点菜单「重新加载配置」。

## 从源码构建

```bash
./build.sh
```

会依次：编译 → 单元测试（10 项）→ 签名 → 安装到 `~/Applications/四叶草手势.app`。

依赖：Xcode Command Line Tools。架构：arm64 / x86_64（按当前机器编译）。

## 目录结构

```
Sources/
  main.m                 菜单栏程序、权限、LaunchAgent、面板入口
  TGGestureRecognizer.*  手势识别（滑动/轻点/录制）
  TGRule.*               规则模型与 JSON 序列化
  TGConfig.*             配置读写
  TGActions.*            按键/鼠标/Shell 动作
  TGPanelController.*    手势面板 UI（开关、删除、录制）
  MultitouchSupport.h    MultitouchSupport 私有 API 声明
Tests/recognizer_test.m  识别逻辑单元测试
assets/AppIcon.icns      应用图标
build.sh                 构建 + 测试 + 安装
```

## 实现说明

macOS 13+ 上使用 `MultitouchSupport` 私有框架读取触点：

- 必须用 `MTDeviceCreateDefault()` 获取默认设备；用 `MTDeviceCreateList()` 得到的设备 `MTDeviceStart` 会超时
- 滑动判定：质心位移在主轴上超过阈值、副轴受限、时长受限
- 轻点判定：手指数达到峰值、时长 ≤ 350ms、**逐指位移** ≤ 0.035（避免手指先后落下导致质心抖动误判）
- 需要「辅助功能」+「输入监控」两项权限

## 许可

仅供个人学习与自用。
