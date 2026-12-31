# mute

<p align="center">
    <em>A tool to mute and deafen recording and playback devices on Windows and Linux.</em>
</p>

<p align="center">
    <a href="build.zig.zon"><img alt="zig" src="https://img.shields.io/badge/zig-0.17.1%2B-blue.svg?style=flat-square"></a>
    <a href="build.zig"><img alt="platform" src="https://img.shields.io/badge/platform-windows%20%7C%20linux-blue.svg?style=flat-square"></a>
    <a href="LICENSE"><img alt="license" src="https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square"></a>
</p>

<br>

mute controls the default recording device, and deafen controls the default playback device. Both applications run in the system tray and have a global shortcut, which is Page Up for mute and Page Down for deafen. The tray icon opens a panel for selecting a device and setting its volume. If a peripheral such as a PS5 controller overrides the default device, the preferred device is restored.
