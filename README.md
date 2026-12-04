# markdown.md

一款面向 macOS 26 的原生 Markdown 写作与工作区应用。项目使用 SwiftUI、AppKit、WebKit 和 Apple swift-markdown，兼顾轻量编辑与多文件写作。

## 功能

- 编辑、预览、双栏三种面板模式，支持分栏宽度记忆
- Markdown 语法着色、行号、当前行提示、查找栏和撤销
- 自动延续无序列表、有序列表和任务列表
- Tab / Shift-Tab 缩进、括号与引号自动配对
- 文档大纲跳转、字词/字符统计、行列与选区状态
- 标题、粗体、斜体、删除线、链接、引用、列表、任务、代码块、表格和分隔线工具
- 任务复选框可直接在预览中切换
- GFM 表格、脚注、代码高亮、KaTeX 公式和 Mermaid 图表
- HTML、PDF 导出、打印和复制渲染后的 HTML
- 图片粘贴与拖放；图片自动保存到当前文档旁的 Assets 目录
- Front Matter 表单与空白、笔记、会议、文章、README 模板
- 工作区递归文件列表、筛选、最近文档、创建、重命名和移到废纸篓
- 自动保存、崩溃恢复草稿、安全范围书签和外部文件变更检测
- 简体中文 / English 界面、深浅背景和字体设置、打字机滚动

## 安全与数据保护

- 工作区侧文件与当前 DocumentGroup 文档使用独立状态，避免编辑侧文件时误写原文档。
- 选择文件夹前会保留未命名草稿；侧文件自动保存，窗口主文档仍交由 macOS 文档系统保存。
- 默认转义原始 HTML，并过滤链接与图片的危险 URL scheme。可在设置中显式启用原始 HTML。
- App Sandbox 仅启用用户选择文件的读写权限和预览依赖所需的网络客户端权限。
- 外部文件变化会进行冲突确认，删除使用系统废纸篓。

## 环境

- macOS 26.2+
- Xcode 26.2+

本项目不针对旧版 macOS 做兼容处理。代码高亮、KaTeX 和 Mermaid 预览目前从 CDN 加载，因此首次渲染这些高级内容时需要网络；普通 Markdown 编辑与预览不受影响。

## 构建

~~~bash
git clone <your-repository-url>
cd markdown.md
open markdown.md.xcodeproj
~~~

或使用命令行：

~~~bash
xcodebuild build \
  -project markdown.md.xcodeproj \
  -scheme markdown.md \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO
~~~

## 测试

~~~bash
xcodebuild test \
  -project markdown.md.xcodeproj \
  -scheme markdown.md \
  -destination 'platform=macOS' \
  -only-testing:markdown.mdTests \
  CODE_SIGNING_ALLOWED=NO
~~~

单元测试覆盖 Markdown 渲染、公式数据、HTML/URL 安全、任务切换、大纲、Front Matter、统计和工作区草稿保护。GitHub Actions 会在 macos-26 runner 上执行构建与单元测试。

## 常用快捷键

| 操作 | 快捷键 |
| --- | --- |
| 粗体 / 斜体 / 链接 | ⌘B / ⌘I / ⌘K |
| 行内代码 / 任务列表 | ⇧⌘C / ⇧⌘T |
| 双栏 / 编辑 / 预览 | ⌥⌘1 / ⌥⌘2 / ⌥⌘3 |
| 导出 HTML / PDF | ⌥⌘E / ⌥⌘P |
| 复制渲染 HTML | ⌥⌘C |
| Front Matter | ⇧⌘, |

## 项目结构

- ContentView.swift：窗口、简单模式和编辑/预览分栏协调
- FunctionalWorkspaceView.swift：多文件工作区、恢复、自动保存与文件监控
- EditorView.swift：AppKit 文本编辑器、行号和编辑辅助
- MarkdownRenderer.swift：Markdown 到安全 HTML 的转换
- MarkdownPreviewView.swift：WebKit 预览与 KaTeX、Mermaid、代码高亮
- MarkdownExportService.swift：HTML/PDF/打印导出
- MarkdownFeatures.swift：大纲、统计、Front Matter、模板和命令模型

## 上传 GitHub 前

1. 在 Xcode 的 Signing & Capabilities 中设置自己的 Team 和 Bundle Identifier。
2. 检查 git status，只提交项目需要的源代码与资源。
3. 推送后在 Actions 页面确认 CI 通过。
