# PowerEyes-Lazarus — notices

PowerEyes-Lazarus is an independent Free Pascal / Lazarus port of
[PowerEyes-win](https://github.com/powerplayx/PowerEyes-win) by powerplayx.

- The original PowerEyes-win application, its visual design, its icon, and its
  bundled IEEE vendor extract are MIT licensed. The original license is
  reproduced in [LICENSE](LICENSE).
- The MAC vendor table in `resources/vendor.tsv` is derived from the public IEEE
  Registration Authority MAC address registries (MA-L, MA-M and MA-S).
- This port is written in Object Pascal and uses the Lazarus Component Library;
  it is not affiliated with or endorsed by the upstream author, IEEE, or
  Microsoft.
- The Wi-Fi Analyzer uses the Windows Native WLAN API (`wlanapi.dll`) on
  Windows and NetworkManager's `nmcli` client on Linux. The Bluetooth Analyzer
  uses the Windows Bluetooth/WinRT APIs on Windows and BlueZ's `bluetoothctl`
  on Linux. No third-party Wi-Fi library is bundled, and NetworkManager and
  BlueZ are host services rather than parts of this project.
- "Segoe UI", "Segoe MDL2 Assets" and "Consolas" are fonts supplied with
  Windows. They are not redistributed with this project.
- The Linux AppImage bundles fallback copies of Noto Sans, Noto Sans Symbols 2
  and DejaVu Sans Mono so that the custom-drawn interface looks consistent on
  minimal installations. Noto Sans and Noto Sans Symbols 2 are distributed
  under the SIL Open Font License 1.1; DejaVu Sans Mono is distributed under
  the Bitstream Vera / DejaVu font licence. The licence texts are installed
  alongside the fonts inside the AppImage.
- The AppImage build uses the AppImageKit runtime, `appimagetool`, `linuxdeploy`
  and the `linuxdeploy-plugin-gtk` build-time tools. Those tools are not part of
  the application source.

Upstream project: https://github.com/powerplayx/PowerEyes-win
