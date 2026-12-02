# Dream Skin Wallpaper Studio

[简体中文](README.md)

Wallpaper Studio is a local Windows add-on for Codex Dream Skin. Open **壁纸** (Wallpaper) in the Codex menu bar to import images, preview styles, and save or switch wallpapers. The current version is `0.1.0`.

## Install

1. On Windows x64, install OpenAI's ChatGPT/Codex desktop app and Fei-Away's Codex Dream Skin `v1.5.21` for Windows x64. [ChatGPT desktop app](https://chatgpt.com/download/) · [Dream Skin v1.5.21](https://github.com/Fei-Away/Codex-Dream-Skin/releases/tag/v1.5.21)
2. Quit Codex completely and exit Dream Skin from its system tray menu.
3. Extract this project's source ZIP or release ZIP and double-click `Install.cmd` in the extracted folder. You can also open PowerShell in that folder and run the following command.

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Setup.ps1 -Mode Install
   ```

4. Start Dream Skin from its existing shortcut and apply a skin as usual. In the Codex menu bar, click **壁纸** (Wallpaper) beside **帮助** (Help).

If Windows reports that the setup script is unsigned, verify the download source and review the script. If the release provides a SHA-256 checksum, check the ZIP against it. Open the ZIP's **Properties**, select **Unblock** if available, then extract it again and run setup. [Microsoft's explanation](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/unblock-file)

Verification for this release covers Dream Skin `v1.5.21` on Windows x64. Setup checks the SHA-256 of existing target files, accepts exact matches for the stock files or this add-on version, and backs up stock files to `%LOCALAPPDATA%\CodexDreamSkin\wallpaper-studio-install`. Setup rejects newer upstream versions and conflicting local files. [Compatibility manifest](compatibility.json)

## Use Wallpaper Studio

- Select **导入图片** (Import image) and choose a PNG, JPEG, or WebP image up to 10 MiB. Wallpaper Studio generates the initial palette locally. Select **从图片取色** (Extract colors) to generate it again.
- Use the style preview to adjust interface colors, individual region opacities, and the horizontal and vertical crop focus.
- Select **保存到库** (Save to library), or **保存并应用** (Save and apply) to switch immediately. For a saved wallpaper, select **应用** (Apply) or **编辑副本** (Edit a copy).

Wallpaper Studio shares Dream Skin's local theme library. Imported images, saved wallpapers, and palette extraction stay on your computer.

If Dream Skin reports a verification failure during launch, bring the main Codex window to the foreground and apply the skin again from the Dream Skin tray.

During a themed session, Dream Skin uses an unauthenticated CDP debugging port that listens on loopback. Other processes on your computer may be able to access that port. Use Dream Skin's full restore command to end the debugging session. [Upstream security documentation](https://github.com/Fei-Away/Codex-Dream-Skin/security)

## Uninstall or upgrade

Quit Codex and the Dream Skin tray app, then double-click `Uninstall.cmd` in the extracted folder. Uninstall restores only files changed by the add-on installer and preserves the wallpaper library and local user profiles. Uninstall the add-on before upgrading Dream Skin.

## Publish on GitHub

Use the contents of `dream-skin-wallpaper-studio` as the repository root. Publish only this folder. The `payload/engine` and `payload/wallpaper-studio` directories contain the add-on source, which uses the installed Dream Skin runtime. Keep personal wallpapers, logs, settings, and browser and user profile data from the parent directory on your computer. You can attach the project ZIP when creating a `v0.1.0` release. [GitHub release guide](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository)

### Verify setup

Download and extract the v1.5.21 source archive from the upstream release. Run the following from the project directory. The test installs and removes the add-on in temporary fixtures and checks that personal state stays intact. On Windows PowerShell 5.1, use `-FixtureParent C:\Temp` if you need a shorter writable fixture path.

```powershell
.\tests\Test-Setup.ps1 -UpstreamSource 'C:\path\to\Codex-Dream-Skin-1.5.21'
```

This is an independent community add-on. The software source is MIT-licensed. [License](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.md)
