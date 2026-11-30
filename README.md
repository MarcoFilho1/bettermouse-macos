<p align="center">
  <img src="Resources/AppIcon-1024.png" width="128" alt="BetterMouse icon">
</p>

<h1 align="center">BetterMouse</h1>

<p align="center">
  Windows-style scrolling on your Mac: smooth, predictable, and the same distance in every app.<br>
  Light, free and open source.
</p>

<p align="center">
  <a href="../../releases/latest"><b>Download for macOS</b></a> ·
  <a href="https://marcofilho1.github.io/bettermouse-macos/?lang=en">Website</a> ·
  <a href="#install">Install</a> ·
  <a href="#build-from-source">Build</a> ·
  <a href="README.pt-BR.md">Português</a>
</p>

<p align="center">
  <img src="docs/images/rolagem.png" width="720" alt="BetterMouse settings window, Scrolling page, with the styles and the preview">
</p>

> The app interface is in Brazilian Portuguese. This page gives the Portuguese labels where you need them.

---

## Why it exists

macOS was made for the trackpad. With a regular mouse, the wheel jumps, each app scrolls a different distance, and the cursor accelerates in a way that is hard to control. Apps that fix this can bring other problems: in some of them, a click right after scrolling makes a chat jump back and the click is lost.

BetterMouse fixes this, and only this, without draining your battery.

## What it does

- **Smooth scrolling**: each wheel step glides, with the same motion in every app. Choose from 4 styles: Smooth, Extra smooth, Windows and No animation.
- **Same distance everywhere**: one wheel step moves the same number of lines in Chrome, in Finder, and in Terminal, which scrolls by whole lines.
- **No lost clicks**: each click closes the scroll before it reaches the app. The page does not jump back and the click counts right away.
- **Windows direction**: turning the wheel down moves down the page, without changing natural scrolling on the trackpad.
- **Fixed cursor speed**: a chosen speed for each device, with or without macOS acceleration.
- **Back and forward in every app**: the side buttons also work in Safari, Finder and other Apple apps.
- **Settings per device**: a mouse and a keyboard with scroll keys have separate settings. Changes apply right away, with a live preview.

<p align="center">
  <img src="docs/images/ajuste-fino.png" width="360" alt="Scrolling fine tuning">
  <img src="docs/images/terminais.png" width="360" alt="List of apps that scroll by line">
</p>

## Requirements

- macOS 14 (Sonoma) or newer.
- A Mac with Apple Silicon or Intel.
- A mouse with a wheel. The trackpad and Magic Mouse stay as they are.

## Install

1. Download `BetterMouse.zip` from [Releases](../../releases/latest).
2. Open the zip and drag **BetterMouse** to the **Applications** folder.
3. Open BetterMouse.

> **The first time, macOS blocks the app.** BetterMouse does not have Apple's paid signature (notarization), so macOS says it could not verify the app. To allow it:
>
> 1. Close the warning.
> 2. Open **System Settings › Privacy & Security**.
> 3. Find the message about BetterMouse and click **Open Anyway**.
> 4. Confirm with your password.
>
> All the code is here. If you prefer, [build it yourself](#build-from-source).

### Give Accessibility permission

BetterMouse needs the **Accessibility** permission to receive wheel and button events. The first time, the settings window opens on the **Geral** (General) page, with a button for this.

1. Click **Abrir Ajustes do Sistema…** (Open System Settings).
2. Turn on **BetterMouse** in the Accessibility list.

The app starts working by itself, with no restart. The arrows icon appears in the menu bar.

## Use

Click the arrows icon in the menu bar:

- **Abrir ajustes…** (Open settings): choose the device at the top of the sidebar and adjust each page.
  - **Rolagem** (Scrolling): style, distance of each step, direction and fine tuning.
  - **Terminais** (Terminals): apps that scroll by whole lines, such as Terminal. The distance matches the other apps.
  - **Cursor**: fixed speed and acceleration.
  - **Botões** (Buttons): back and forward in Apple apps.
  - **Geral** (General): permission, pause and open at login.
- **Pausar** (Pause): returns everything to the macOS default until you resume.

## Privacy and performance

- **No network**: the app makes no connections and collects no data.
- **Mouse only**: the app only receives wheel and mouse button events. It does not ask macOS for the keys you type, even on keyboards that also act as a mouse.
- **Light**: about 20 MB of memory and 0% CPU when idle. The animation only runs while the page moves.
- **Reversible**: when you quit, pause or `kill` the app, it restores the original cursor speed. If the app stops suddenly, it keeps the original speed and restores it the next time you quit or pause. Disconnecting the mouse or restarting the Mac also restores the macOS default.

## Uninstall

1. If you turned on **Abrir ao ligar o Mac** (Open at login), turn it off in **Abrir ajustes… › Geral**.
2. Click the arrows icon and choose **Sair** (Quit). The cursor returns to its original speed.
3. Delete **BetterMouse** from the Applications folder.
4. In **System Settings › Privacy & Security › Accessibility**, select BetterMouse and click **–**.
5. Optional: to delete the settings, run in Terminal:

   ```sh
   defaults delete dev.marcofilho.bettermouse
   ```

## Build from source

You do not need Xcode. The Command Line Tools are enough (Swift 6).

```sh
xcode-select --install          # if you do not have the Command Line Tools yet
git clone https://github.com/MarcoFilho1/bettermouse-macos.git
cd bettermouse-macos
scripts/test.sh                 # tests
scripts/build-app.sh            # creates build/BetterMouse.app
open build/BetterMouse.app
```

- `scripts/build-app.sh --universal` builds for Apple Silicon and Intel. `scripts/release.sh` creates the zip for the Releases page.
- Without a certificate, the script uses the ad hoc signature (`-`). Choose another one with `SIGN_IDENTITY="Your certificate" scripts/build-app.sh`.

> **CAUTION:** with the ad hoc signature, macOS sees each new build as a different app. The Accessibility switch stays on but no longer works. After each new build, remove BetterMouse from the Accessibility list with **–** and add it again.

### How it works

- A session *event tap* receives wheel and mouse button events.
- Each wheel step becomes a target. An animator with two filters in series (the Smooth styles) or the Chromium for Windows scroll curve (the Windows style) takes the page there frame by frame, with a `CADisplayLink` that only exists during the animation.
- Events go out with gesture phases (`began`, `changed`, `ended`), like those of a trackpad. Every click sends `ended` first. This is what prevents the jump back and the lost click.
- In the apps on the terminal list, the app only sends whole-line events, so the distance matches.
- Cursor speed uses the device's HID properties (`HIDPointerResolution` and acceleration), with the same values as LinearMouse.

## Limitations

- The app is not notarized by Apple. See [Install](#install).
- The interface is in Brazilian Portuguese only.
- Games, virtual machines and remote desktops that read the wheel by lines may scroll too far. Use **Pausar** (Pause) in those cases.
- The trackpad and Magic Mouse do not change. Their scrolling is already smooth.

## Credits and license

BetterMouse uses the [MIT](LICENSE) license.

- Parts of the event posting and cursor code come from [LinearMouse](https://github.com/linearmouse/linearmouse) (MIT).
- The Windows style reproduces the scroll curve of [Chromium](https://chromium.googlesource.com/chromium/src) (BSD-3).
- The IOKit declarations come from WebKit (BSD-2).

The full texts are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

The name BetterMouse is not related to other products with a similar name.
