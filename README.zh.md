<div align="center">

<img src="Resources/ctdo_logo.png" width="96" height="96" alt="CTDO 图标" />

# CTDO

**一个纯 Swift / AppKit 原生菜单栏工具，替代 macOS 上 6 款常驻后台软件。**  
由 **CTDOTEAM** 打造 · 开发者 **[dothanh1110](https://github.com/thanhdo1110)**

<p>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-0f172a?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Apple_Silicon-原生_arm64-0d9488?style=flat-square" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/静默_CPU-0.0%25-059669?style=flat-square" alt="静默 CPU 0.0%" />
  <img src="https://img.shields.io/badge/内存占用-~17_MB-0284c7?style=flat-square" alt="内存 ~17 MB" />
  <img src="https://img.shields.io/badge/界面语言-EN_%7C_VI_%7C_简体中文-1e293b?style=flat-square" alt="EN VI 中文" />
</p>

<p>
  <a href="README.md">English</a> &nbsp;·&nbsp;
  <a href="README.vi.md">Tiếng Việt</a> &nbsp;·&nbsp;
  <strong>简体中文</strong>
</p>

<br />

<img src="Resources/cover.jpg" width="100%" alt="CTDO 封面" />

</div>

---

在 macOS 上分别安装外接屏亮度调节、充电限制、Alt+Tab 窗口切换、剪贴板历史、窗口分屏和系统清理工具，往往轻松吃掉 600 MB–1.2 GB 内存并持续唤醒 CPU。

**CTDO** 将这些高频系统能力整合进一个轻量的 Swift / AppKit 菜单栏进程中。弹出面板与浮窗关闭后会立即释放 SwiftUI 视图树与图片缓存，静默常驻实测仅占 **~17 MB `phys_footprint`**、**0.0% CPU**（Apple Silicon 实测）。

<p align="center">
  <img src="docs/screenshots/hero-overview.png" width="100%" alt="CTDO 主界面：显示器、电池与硬件 SMC、快捷键" />
</p>

---

## 核心功能

### 剪贴板管理器 + macOS 原生快速查看（Quick Look）
面向高频操作设计：通过剪贴板 `changeCount` 轻量监测与 `⌘C`/`⌘X` 快速触发实现即时同步，最新复制的内容永远排在第 `#1` 位（已固定的条目集中在顶部一键固定栏，绝不会遮挡刚复制的内容）。

- **跟随鼠标光标弹出**：默认在鼠标当前位置附近弹出（自动贴边防溢出，完整适配多显示器），也可一键切换为**屏幕居中**或**记住拖动位置**。
- **浮窗内独立设置（`⌘,` 或 `⚙️`）**：随时切换**双栏预览**（`680×470`）或**单栏紧凑**（`410×470`），自定义单击直接粘贴或仅复制、粘贴后置顶（MRU）、默认纯文本粘贴、音效反馈、保留上限、自动清理以及密码管理器过滤（自动跳过 1Password、Bitwarden、钥匙串的 `Concealed` / `Transient` 敏感数据）。
- **原生 macOS 快速查看（`Space` 或 `⌘Y`）**：列表缩略图与右侧预览均接入 macOS 原生 `QuickLookThumbnailing` 与 `QLPreviewView`，支持 **macOS 全部原生预览格式** — JPEG、PNG、HEIC、WEBP、GIF、SVG、RAW、PSD、PDF（显示页数）、MP4/MOV 视频、MP3/M4A 音频、Office / iWork 文档、源代码（支持直接阅读选中）、3D USDZ、ZIP 压缩包与文件夹。按下 `Space` 或 `⌘Y` 即可呼出交互式原生快速查看窗口，并像访达一样用 `↑`/`↓` 连续切换预览。

<p align="center">
  <img src="docs/screenshots/clipboard-quicklook.png" width="100%" alt="CTDO 剪贴板面板与原生 Quick Look 及独立设置" />
</p>

---

### 多行网格 AltTab 窗口切换器
直接读取 WindowServer Z-Order 实现真正的单窗口 MRU 排序，取代 macOS 仅按应用分组的原生切换器。

- **自适应防裁切网格**：1–5 个窗口保持单行水平排列；最多 24 个窗口可在 6×4 网格中一次完整呈现且零滚动。超过 24 个窗口时按整行锁定滚动，顶部窗口行绝不会提前跳出视野。
- **并发加速枚举**：通过 `DispatchQueue.concurrentPerform` 并发查询应用，并使用 `AXUIElementCopyMultipleAttributeValues` 批量读取窗口属性，相比串行 IPC 提速约 6 倍。
- **完整键盘与鼠标操作**：`⌘Tab` / `⌥Tab` 切换，`↑↓←→` 网格移动，`1–9` 瞬时直达，`W` 关闭窗口，`M` 最小化，`H` 隐藏应用，`Q` 退出应用，`Esc` 或点击外部取消；快速点按并松开时直接切换，无 1 帧浮窗闪烁。

<p align="center">
  <img src="docs/screenshots/alttab-switcher.png" width="100%" alt="CTDO 多行网格 AltTab 切换器" />
</p>

---

### 显示器、电池 SMC 与硬件控制
- **显示器管理**：内建屏与外接 DDC/CI 亮度调节（`F1`/`F2` 自动跟随鼠标所在屏幕），独立调节每块屏幕的分辨率、HiDPI 与刷新率（`60 Hz`、`120 Hz` ProMotion、`144 Hz`），支持创建**虚拟显示器**（含 `21:9` 带鱼屏配置）。误关全部物理屏幕时可通过 `⌃⌥⌘1` 一键恢复内建显示器。
- **电池与电源 SMC**：通过 Apple SMC / PowerUI 将充电上限锁定在 **70% / 80% / 90%**（外接电源直通保护电芯），支持临时充满 100%、3 步电池校准、**Sleep Guard**（休眠自动断开蓝牙并统计耗电）与高温提醒。
- **温控、风扇与系统工具**：Apple Silicon 片上 CPU/GPU/NAND 温度传感器、手动风扇控制、进程冻结（`SIGSTOP` 暂停后台高耗电进程并在退出时自动恢复）、实时文件传输测速、访达剪切移动（`⌘X` → `⌘V`）、区域截图标注与马赛克打码、菜单栏抽屉以及系统垃圾/残留清理。

---

### 原生三语界面 — English · Tiếng Việt · 简体中文
点击顶部语言按钮即可在 **English**、**Tiếng Việt** 与 **简体中文** 之间实时切换，无需重启应用。

<p align="center">
  <img src="docs/screenshots/trilingual-showcase.png" width="100%" alt="CTDO 三语界面展示：英文、越南语、简体中文" />
</p>

---

## 默认快捷键

所有全局快捷键均可在 **快捷键 → 自定义...** 中修改、禁用或恢复默认。

| 功能 | 默认快捷键 |
| :--- | :--- |
| 窗口切换器 (AltTab) | `⌘Tab` / `⌥Tab`（加 `⇧` 反向） |
| AltTab 网格 / 直达 / 管理 | `↑↓←→` · `1–9` · `W` 关闭 · `M` 最小化 · `H` 隐藏 · `Q` 退出 |
| 打开剪贴板面板 | `⌘⇧V` |
| 剪贴板快速查看 / 设置 | `Space` / `⌘Y`（快速查看） · `⌘,`（设置） · `1–9`（快贴） |
| 纯文本粘贴 / 固定 / 删除 | `⇧↵` · `⌥P` · `⌥⌫` · `Tab`（切换分类） |
| 窗口分屏与最大化 | `⌃⌥←` `⌃⌥→` `⌃⌥↑` `⌃⌥↓` · `⌃⌥↵` · `⌃⌥⌫`（还原） |
| 跨屏幕移动窗口 | `⌥⌘←` / `⌥⌘→` |
| 区域截图与标注 | `⌘⇧1` / `F4` |
| 菜单栏抽屉 | `⌥⌘B` |
| 访达剪切并移动文件 | `⌘X` → `⌘V` |
| 紧急恢复主显示器 | `⌃⌥⌘1` |

---

## 实测资源占用

基于 Apple Silicon（Release 版本 `/Applications/CTDO.app`）实测数据：

| 指标 | 实测结果 |
| :--- | :--- |
| 静默 CPU（`top -l 5 -s 1`） | **`0.0%`**（`0` 次空闲唤醒） |
| 静默内存（`footprint` / 活动监视器） | **`17 MB`** `phys_footprint` |
| 自动化测试（`swift test`） | **57/57 项全部通过**（6 个测试套件），0 编译警告 |
| 第三方依赖 | 0 外部依赖 — 纯 Swift、AppKit、SwiftUI、IOKit、CoreGraphics、Quartz、QuickLookThumbnailing |

---

## 从源码构建与安装

**环境要求：** macOS 14.0+ 及 Xcode Command Line Tools（`xcode-select --install`）。

```bash
git clone https://github.com/thanhdo1110/CTDO-Mac.git
cd CTDO-Mac

# 可选（推荐执行一次）：创建本地自签名证书，避免每次重编译后
# 需要重新授予辅助功能与录屏权限
./scripts/setup-signing-identity.sh

# 编译 Release、签名、打包 (.zip / .dmg)、安装到 /Applications/CTDO.app 并启动
./build.sh
```

运行单元测试：

```bash
swift test
```

> **系统权限：** 请在 **系统设置 → 隐私与安全性** 中启用 **辅助功能**（全局快捷键、AltTab、窗口分屏、访达 `⌘X→⌘V`）以及 **录屏与系统录音**（AltTab 实时窗口缩略图与截图功能）。

---

<p align="center">
  <img src="docs/screenshots/about-ctdo.png" width="88%" alt="CTDO 深色与浅色模式品牌展示" />
</p>

## 开发者与许可协议

由 **CTDOTEAM** — **[dothanh1110](https://github.com/thanhdo1110)** 开发维护。  
基于 [GNU General Public License v3.0](LICENSE) 开源许可发布。
