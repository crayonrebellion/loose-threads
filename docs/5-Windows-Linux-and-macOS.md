# 5. Windows, Linux, and macOS

## What a computer needs

| System | Needs |
| --- | --- |
| macOS | Version 14 or later, Apple silicon |
| Windows | Version 10 or later, 64-bit Intel, AMD, or ARM processor, DirectX 12 or Vulkan |
| Linux | 64-bit Intel, AMD, or ARM processor, glibc 2.35 or later, X11 or Wayland, ALSA, Vulkan or OpenGL |

## Install

| System | File | Steps |
| --- | --- | --- |
| macOS | `LooseThreads.dmg` | Open the file. Drag **Loose Threads** to the **Applications** folder. Then open the game from that folder. |
| Windows | `LooseThreads-Setup.exe` | Open the file, and click **Install**. The game is then in the Start menu. |
| Linux | `LooseThreads-Intel.AppImage` | Permit the file to run, and then open it. |

- **Windows** can show the message **Windows protected your PC**, because the installer has no signature. Click **More info**, and then click **Run anyway**. The installer does not need the password of an administrator. To remove the game, open **Settings**, **Apps**, **Installed apps**.
- **Linux:** to permit the file to run, open its properties and select **Executable as Program**. The command `chmod +x LooseThreads-Intel.AppImage` does the same. The Intel file is also for AMD processors, so it is correct for most computers. If the command `uname -m` shows `aarch64`, take the file with `ARM` in its name.
- **macOS** blocks the file with the name `LooseThreads-test.dmg`, because Apple did not check it. Try to open the app one time. Then open **System Settings**, **Privacy & Security**, and click **Open Anyway**.

If a library is missing on Ubuntu or Debian, use this command. Ubuntu 24.04 and Debian 13 use the name `libasound2t64` in place of `libasound2`.

```bash
sudo apt install libasound2 libvulkan1 mesa-vulkan-drivers libxkbcommon-x11-0
```

## Updates

The game looks for a new version on GitHub when it starts. It sends no data about you. Without internet, the game starts as usual.

If there is a new version, the first screen shows a message with three buttons:

- **Update** downloads and installs the new version. The game then starts again. Your settings stay.
- **Skip this version** hides the message until the next version comes out.
- **Later** hides the message until you start the game again.

The message can show **Open the page** in place of **Update**. The game then cannot replace itself, for example because you started it from the disk image. Download the new version from the page.

The version 0.1.0 does not look for updates. Download the new version one time by hand. On a Mac, you can then delete the old app **Loose Threads 0.1**.

## The saved settings

The game saves the names, the keys, and the choices of the menu in the file `settings.json`.

| System | Folder |
| --- | --- |
| macOS | `~/Library/Application Support/Loose Threads` |
| Windows | `%APPDATA%\Loose Threads` |
| Linux | `~/.config/Loose Threads` |

To move the settings to a different computer, quit the game on both computers, and then copy this file.

If the game cannot read the file, it starts with the usual settings.

## Help

- **The game does not start, or it stops:** the file `last-problem.txt` in the same folder contains the reason. Install the newest driver for your graphics card.
- **A key does not work:** read the last part of page [2. Controls](2-Controls.md).
- **There is no sound:** look at the buttons for the music and the sound on the menu.
