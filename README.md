# Dream Skin 壁纸工作室

[English](README.en.md)

壁纸工作室是 Codex Dream Skin 的 Windows 本地扩展。在 Codex 顶部菜单打开 **壁纸**，就能导入图片、预览样式、保存和切换壁纸。当前版本为 `0.1.0`。

## 安装

1. 在 Windows x64 上安装 OpenAI 的 ChatGPT／Codex 桌面应用，以及 Fei-Away 发布的 Codex Dream Skin `v1.5.21` Windows x64 版。[ChatGPT 桌面应用](https://chatgpt.com/download/) · [Dream Skin v1.5.21](https://github.com/Fei-Away/Codex-Dream-Skin/releases/tag/v1.5.21)
2. 完全退出 Codex，并在系统托盘的 Dream Skin 菜单选择 **退出托盘**。
3. 解压本项目的源码 ZIP 或 Release ZIP，双击解压目录里的 `Install.cmd`。也可以在解压目录打开 PowerShell，运行以下命令。

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Setup.ps1 -Mode Install
   ```

4. 用已有的 Dream Skin 快捷方式启动，照常应用皮肤。在 Codex 顶部菜单栏点击 **帮助** 旁边的 **壁纸**。

如果 Windows 提示安装脚本未签名，请先核对下载来源并查看安装脚本。如果发布页提供 SHA-256，也请核对 ZIP 的校验值。然后在 ZIP 的 **属性** 中勾选 **解除锁定**（Unblock，如有此选项），再重新解压并运行安装程序。[Microsoft 的说明](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/unblock-file)

本版的验证范围仅涵盖 Windows x64 上的 Dream Skin `v1.5.21`。安装时会校验目标文件的 SHA-256，接受对应的上游原版或本版本扩展的精确匹配，并将原版文件备份到 `%LOCALAPPDATA%\CodexDreamSkin\wallpaper-studio-install`。安装程序会拒绝较新的上游版本和有冲突的本地文件。[兼容性清单](compatibility.json)

## 使用壁纸工作室

- 选择 **导入图片**，导入最大 10 MiB 的 PNG、JPEG 或 WebP 图片。工作室会在本机生成初始配色，也可点击 **从图片取色** 重新生成。
- 用样式预览调整界面颜色、各区域的不透明度，以及图片的水平和垂直裁切焦点。
- 用 **保存到库** 添加到壁纸库，或用 **保存并应用** 立即切换。对已有壁纸可选 **应用** 或 **编辑副本**。

工作室和 Dream Skin 共用本机主题库。导入的图片、保存的壁纸和取色处理都留在本机。

如果 Dream Skin 启动时提示验证失败，请先把 Codex 主窗口切到前台，再从 Dream Skin 托盘重新应用皮肤。

应用皮肤期间，Dream Skin 使用仅监听本机回环地址、无需身份验证的 CDP 调试端口，同一台电脑上的其他进程也可能访问该端口。使用 Dream Skin 的 **完全恢复 Codex** 可结束调试会话。[上游安全说明](https://github.com/Fei-Away/Codex-Dream-Skin/security)

## 卸载和升级

先退出 Codex 和 Dream Skin 托盘，再双击解压目录里的 `Uninstall.cmd`。卸载范围仅限此扩展安装时变更的文件，壁纸库和本地用户配置文件会保留。升级 Dream Skin 前，先卸载此扩展。

## 发布到 GitHub

将 `dream-skin-wallpaper-studio` 的内容作为仓库根目录。发布范围仅限这个目录，其中 `payload/engine` 和 `payload/wallpaper-studio` 包含扩展所需的源码，运行时由已安装的 Dream Skin 提供。父目录中的个人壁纸、日志、设置、浏览器和用户配置文件应留在本机。创建 `v0.1.0` Release 时，可把项目 ZIP 附为下载文件。[GitHub 发布指南](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository)

### 验证安装器

从上游发布页下载并解压 v1.5.21 的源码，在本项目目录运行以下命令。测试在临时目录模拟安装和卸载，并检查个人数据保留与冲突处理。Windows PowerShell 5.1 可用 `-FixtureParent C:\Temp` 指定较短且可写的临时目录。

```powershell
.\tests\Test-Setup.ps1 -UpstreamSource 'C:\path\to\Codex-Dream-Skin-1.5.21'
```

本项目是独立的社区扩展，软件源码采用 MIT 许可。[许可证](LICENSE) · [第三方声明](THIRD_PARTY_NOTICES.md)
