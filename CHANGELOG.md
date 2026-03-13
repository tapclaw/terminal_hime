# Changelog

All notable changes to Terminal Hime will be documented in this file.

---

## [0.1.0] - 2026-03-10

### Initial Release

#### Core Terminal
- Ghostty (Zig) VT 终端模拟，通过 FFI 集成为 Flutter federated plugin
- CustomPainter 渲染终端画面（支持 ANSI 颜色、粗体、斜体、下划线、删除线、反色）
- 终端滚动回看（scrollback history）
- 长按选中文字 → 弹出菜单：复制 / 在浏览器中打开 URL
- URL 自动检测（选中文字或整行扫描）

#### SSH 连接
- dartssh2 纯 Dart SSH 客户端
- 支持密码、公钥、键盘交互三种认证方式
- 连接保存 / 编辑 / 删除（Drift SQLite 持久化）
- 密码和私钥使用 flutter_secure_storage 加密存储

#### 多会话管理
- sessionId 与 connectionId 解耦，同一连接可开多个会话
- 会话列表预览（终端截图快照）
- 自动重连：指数退避策略，最大 10 次 / 30 秒间隔
- App 从后台恢复时自动检测连接健康状态

#### SSH 密钥管理
- Ed25519 密钥生成（pinenacl）
- PEM 格式导入
- 公钥复制（OpenSSH authorized_keys 格式）
- SHA256 指纹显示

#### 终端 Toolbar
- 特殊键：Ctrl (toggle)、Esc、Tab、⌫、↑↓←→、|、~、/、-
- 键盘退格支持：零宽空格 sentinel 技术，iOS 软键盘退格 → 发送 DEL (0x7F)
- 粘贴支持：长按粘贴整段文字直接发送（非单字符）
- 自定义命令按钮：在设置中添加/删除，预设 claude、opencode、ls -la、htop、vim
- 自定义按钮 primaryContainer 颜色区分
- Ctrl + 字母 → 发送控制码

#### 语音输入
- 双引擎：System Speech (Apple Speech Framework) / Whisper GGML (本地模型)
- 语音输入面板（Bottom Sheet）：自动开始录音 → 识别 → 预览编辑 → 发送
- 不满意可点 Retry 重新录音
- Whisper 自动语言检测（`lang: 'auto'`），支持中英混合
- Whisper 模型管理：下载 (hf-mirror.com 镜像) / 删除 / 切换
- 下载进度条显示
- 可选模型：tiny (75MB)、base (142MB)、small (466MB)、medium (1.5GB)

#### 导航与动画
- GoRouter 声明式路由
- App Store 风格卡片展开动画（OverflowBox + blur 过渡）
- 终端页面下拉手势返回（snap-back 弹回动画）

#### 设置
- 字体大小调节（10-24pt）
- 终端主题切换：Tokyo Night、Solarized Dark
- 语音引擎选择：System / Whisper
- Whisper 模型管理入口
- Toolbar 快捷命令管理入口

#### 项目架构
- Dart pub workspace monorepo
- Riverpod + code generation (`@riverpod` 注解)
- Freezed 不可变模型 (v3，abstract class)
- Feature-based 目录结构：`features/{name}/{models,providers,presentation}/`
- Ghostty federated plugin：ghostty → ghostty_platform_interface → ghostty_ios/android
- iOS 部署目标：16.0
- Mosh 支持：骨架已搭建（connection_manager + mosh_client FFI）
