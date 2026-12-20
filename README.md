# PowerEyes — Lazarus edition

**See every device on your LAN.** PowerEyes is a native Windows desktop app that discovers live hosts on your local network and tells you what they are: IP and MAC address, manufacturer, host names, operating system, device type, open services and web interfaces.

This repository is a **Free Pascal / Lazarus port** of [PowerEyes-win](https://github.com/powerplayx/PowerEyes-win). The original is a .NET Framework WinForms application written in C#. This port keeps the same visual language, workflow, dark/light themes, exports and command-line interface, but is implemented in Object Pascal with the Lazarus Component Library and custom GDI+ drawing. It produces a single native executable and needs no .NET runtime. The Lazarus edition also adds built-in **Wi-Fi Analyzer** and **Bluetooth Analyzer** tabs for surveying nearby wireless access points and Bluetooth devices.

**Public repository:** [github.com/powerplayx/PowerEyes-lazarus](https://github.com/powerplayx/PowerEyes-lazarus)

**Current public version:** PowerEyes **1.2** (build 30) — version rule `0.9 + build / 100`. The upstream PowerEyes-win 1.22 feature baseline remains the reference for the LAN scanner.

![PowerEyes — dark theme](docs/screenshot.png)

![PowerEyes — light theme](docs/screenshot-light.png)

![PowerEyes — Wi-Fi Analyzer, dark theme](docs/screenshot-wifi.png)

![PowerEyes — Wi-Fi Analyzer, light theme](docs/screenshot-wifi-light.png)

> The screenshots were taken on a live 192.168.1.0/24 network with several neighboring access points. Device counts, network counts and discoveries vary with the network and with the devices that happen to answer at scan time.

---

## Quick start

1. Run [`dist/PowerEyes.exe`](dist/PowerEyes.exe). It is a self-contained portable executable.
2. PowerEyes selects the active IPv4 adapter, fills in the adapter's subnet and starts scanning automatically.
3. Watch hosts appear in the inventory. Select a device to inspect its addresses, services and discovery records.
4. Use **Export** to save CSV, JSON or an HTML report.
5. Switch to **Wi-Fi Analyzer** or **Bluetooth Analyzer** in the top bar (or press `F6` to cycle through Inventory, Wi-Fi Analyzer and Bluetooth Analyzer). Use **Refresh** or `F5` in either analyzer to scan immediately.
6. Click the sun/moon button in the top bar (or press `Ctrl+T`) to switch between dark and light themes.

No administrator rights are needed. Settings are stored in `%APPDATA%\PowerEyes\settings.ini`. The app is English-only, has no telemetry or cloud dependency and works offline apart from probes sent to your own LAN.

> Only scan networks you own or are authorized to assess.

---

## What it does

| Area | Details |
|---|---|
| **Host discovery** | ARP (`SendARP`) plus ICMP echo for each address, with a pool of up to 128 discovery workers so devices that ignore ping still show up. |
| **MAC vendors** | Offline lookup against the bundled IEEE registry extract: **54,795** MA-L, MA-M and MA-S prefixes. Locally administered/randomized MACs are labelled. |
| **Names** | Reverse DNS, NetBIOS node status (NBSTAT), mDNS name/friendly-name/TXT data, and UPnP friendly names. |
| **UPnP / SSDP** | M-SEARCH discovery, description XML download and parsing for friendly name, manufacturer, model, device class and server. |
| **mDNS / Bonjour** | Browsing for 27 common service types (Google Cast, AirPlay, IPP, SMB, SSH, HomeKit, Matter, Android TV Remote, ESPHome, KDE Connect, etc.), plus reverse-name queries. |
| **Open services** | Deep scan probes 40 common TCP ports; quick scan probes 15. Plain-HTTP web servers are asked for `<title>` and `Server`; line banners are read from SSH/FTP/SMTP-style services. |
| **Fingerprinting** | Device type and OS guesses from ports, TTL, vendor, host names, UPnP descriptions, HTTP metadata, mDNS service types and discovery sources. |
| **Wi-Fi Analyzer** | Nearby access points with SSID/BSSID, signal percentage and RSSI, channel and band (2.4/5/6 GHz), security and cipher, radio/PHY type, connected marker, per-band channel overview, band filters, sortable network list and auto-refresh. Uses the Windows Native WLAN API. |
| **Bluetooth Analyzer** | Classic Bluetooth inquiry plus Bluetooth LE advertisements: names, address, device type, transport, signal and RSSI, manufacturer data, service UUIDs, address type, pairing state, filters, signal overview, sortable device list, details card and auto-refresh. Uses the Windows Bluetooth API and WinRT Bluetooth LE watcher. |
| **Results** | Search, category chips, sortable columns, radar visual, fixed-header details inspector with scrolling records and clickable web services, right-click menu, clipboard copy and CSV/JSON/HTML export. |
| **Themes** | Dark and light palettes, a theme button, `Ctrl+T`, and DWM dark title bar on Windows 10/11 where supported. The choice is saved. |
| **CLI** | The same executable can run scans headlessly and write `.json`, `.csv` or `.html` output. |

Device types include **Router / Gateway**, **Windows PC**, **Linux PC**, **Mac**, **Android Phone**, **iPhone / iPad**, **Smart TV**, **Streaming Device**, **Game Console**, **Smart Speaker**, **Printer**, **NAS**, **IP Camera**, **Smart Home Device**, **This PC** and **Unknown Device**, grouped into **Computers, Mobile, Media, Network, Smart Home, Other**.

### Using the app

- **Scan target** — choose an active IPv4 adapter and enter a CIDR subnet (`192.168.1.0/24`), a range (`192.168.1.1-254` or `192.168.1.10-192.168.1.80`) or a single address. Input must lie inside the selected adapter's subnet and is capped at **4,096 addresses**. The hint line validates input live.
- **Scan options** — **Deep scan**, **Resolve names**, **UPnP / SSDP** and **Include this PC**. Options are remembered between launches.
- **Inventory** — click a column header to sort (click again to reverse). Press `Ctrl+F` to focus search; `Esc` clears it when not scanning. Double-click a row or press `Enter` to open its primary web interface.
- **Details inspector** — the header stays fixed while the records scroll with the mouse wheel, scrollbar, arrow keys or Page Up/Page Down. Web services are clickable.
- **Context menu** — right-click a row to open the web interface, copy the IP, MAC or full device record, or export.

### Wi-Fi Analyzer

Click **Wi-Fi Analyzer** in the top bar, or press `F6` until it is active, to switch away from the LAN inventory. The Wi-Fi view uses the whole window and has its own header, filters and auto-refresh toggle.

- **Channel overview** — every access point is drawn as a signal bar at its channel in the 2.4 GHz, 5 GHz or 6 GHz row. All three band rows are always shown. Bar colours identify the band. Click any bar to select that access point.
- **Band filters** — **All**, **2.4 GHz**, **5 GHz** and **6 GHz** chips show totals and restrict both the graph and the network list. Totals in the chips and header always reflect all currently visible networks.
- **Network list** — one row per BSSID. Click **NETWORK**, **SIGNAL**, **CHANNEL**, **SECURITY** or **RADIO** column headers to sort; click again to reverse. The list scrolls with the mouse wheel or its scrollbar. The connected SSID is marked with a green dot and **Connected**.
- **Details card** — shows the selected network's signal meter, RSSI, band, channel, centre frequency, radio/PHY type, security, cipher and a **Connected** tag when applicable. The first selection defaults to the network Windows reports as connected; otherwise the strongest network is selected.
- **Auto refresh** — when enabled (the default) the analyzer refreshes roughly every five seconds while the view is active. Turning it off freezes the current data; press **Refresh** or `F5` to scan on demand. Scanning state is shown in the header, the button and the list title.
- **Hidden networks** — access points that do not advertise an SSID appear as **Hidden network** with their BSSID, channel and signal. Their security cannot be determined from the Windows list and is shown as **Hidden**.
- **Requirements** — the Windows Wireless AutoConfig service (`WlanSvc`) must be running and a wireless adapter must exist. On recent Windows 11 builds, desktop apps may need Location access (`Settings > Privacy & security > Location`) to read nearby-network data. If access is denied, the analyzer reports the error instead of showing empty results.

### Bluetooth Analyzer

Click **Bluetooth Analyzer** in the top bar, or press `F6` until it is active. Like the Wi-Fi view, it fills the window and has its own header, filters, signal overview, device list, details card and auto-refresh toggle.

- **Discovery** — the analyzer runs a classic Bluetooth inquiry and listens for Bluetooth LE advertisements at the same time. Classic discovery returns paired, remembered, connected and in-range devices that answer the inquiry. Bluetooth LE advertisements supply local names, manufacturer data, service UUIDs, appearance, TX power and RSSI. A device seen through both paths is merged into one row labelled **LE + Classic**.
- **Signal overview** — up to five of the strongest visible Bluetooth LE devices are plotted on a horizontal RSSI bar chart. Click a row in the chart to select that device.
- **Filters** — **All**, **Bluetooth LE**, **Classic** and **Connected** chips restrict both the chart and the device list. Dual-mode devices count in both the Bluetooth LE and Classic totals; **All** counts unique addresses.
- **Device list** — click **DEVICE**, **SIGNAL**, **TYPE** or **STATUS** column headers to sort; click again to reverse. Rows show the device name (or a descriptive fallback), address, type and category, transport and status. Classic inquiry does not report signal strength, so those rows show **No RSSI** and sort after devices with a known signal. The list scrolls with the mouse wheel or its scrollbar.
- **Details card** — shows the selected device's signal meter and RSSI when available, address, address type, transport, vendor (from the IEEE OUI table or the Bluetooth LE company ID), advertisement type, manufacturer data, service UUIDs, TX power, class of device, pairing/remembered state and timestamps when reported.
- **Auto refresh** — when enabled (the default) scans run back-to-back while the view is active, with a short pause after each scan. Turning it off freezes the current data; press **Refresh** or `F5` to scan on demand. Scanning state is shown in the header, the button and the list title.
- **Requirements** — Bluetooth must be switched on. On recent Windows 11 builds, desktop apps may need Location access (`Settings > Privacy & security > Location`) to receive nearby Bluetooth LE advertisements. If both discovery methods fail, the analyzer reports the error; if only one path is unavailable, the other path still supplies results.
- **Read-only** — the analyzer never pairs, bonds, connects to or sends data to a device. It only asks the local radio for discovery information. Bluetooth LE addresses can be randomized by the advertiser, so a physical device may reappear under a new address on a later refresh.

### Keyboard shortcuts

| Key | Action |
|---|---|
| `F5` | Inventory: start a LAN scan, or stop the current one. Analyzers: refresh now. |
| `F6` | Cycle views: Inventory → Wi-Fi Analyzer → Bluetooth Analyzer |
| `Esc` | Stop a running LAN scan (Inventory) |
| `Ctrl+F` | Focus search (Inventory) |
| `Ctrl+E` | Export inventory (Inventory) |
| `Ctrl+T` | Switch between dark and light themes |

---

## Export formats

- **CSV** — one row per device with IP, name, type, category, host names, MAC, vendor, OS, latency, TTL, open TCP ports, service details, UPnP fields, HTTP fields, flags, timestamps and sources. Written as UTF-8 with BOM for Excel.
- **JSON** — metadata (`application`, `version`, `build`, `generatedAt`, `scanRange`, counts) plus a `devices` array with nested `upnp`, `http` and `services` objects.
- **HTML** — a self-contained dark report with summary cards, service badges and no external assets.

Exports contain host names, MAC addresses and service details from your network; handle them accordingly.

---

## Command line

```bat
PowerEyes.exe --scan 192.168.1.0/24 --out inventory.json
PowerEyes.exe --scan 192.168.1.1-120 --out report.html
PowerEyes.exe --scan --adapter Wi-Fi --out lan.csv --quick
PowerEyes.exe --list-adapters
```

`PowerEyes.exe` is a Windows GUI-subsystem executable. CLI output is written to the attached console; if the prompt returns before the scan ends, use `start /wait PowerEyes.exe ...` in `cmd.exe`, or `Start-Process .\PowerEyes.exe -ArgumentList '--scan 192.168.1.0/24 --out report.html' -Wait` in PowerShell.

| Option | Meaning |
|---|---|
| `--scan [range]` | Scan the given CIDR, range or single IP. Omit the range (or use `auto`) for the adapter's whole subnet. |
| `--adapter <name\|n>` | Pick an adapter by name substring or 1-based number. |
| `--list-adapters` | Print active IPv4 adapters and exit. |
| `--out <file>` | Write `.json`, `.csv` or `.html` to a file. |
| `--quick` | Use the 15-port quick scan (no extended ports or line banners). |
| `--no-names`, `--no-upnp`, `--no-local` | Disable name resolution, UPnP/SSDP or inclusion of this PC. |
| `--help`, `--version` | Print help or the version. |

**Exit codes:** `0` success, `1` scan was stopped, `2` invalid arguments/range or no adapter.

The Wi-Fi and Bluetooth Analyzers are currently available in the graphical app only; the CLI continues to scan the LAN inventory with `--scan`. A LAN scan keeps running in the background if you switch to an analyzer.

---

## Build from source

Tested with **Lazarus 4.8 / FPC 3.2.2 (x86_64-win64)** on Windows 11. The project should also build with newer Lazarus/FPC releases.

From `cmd.exe`:

```bat
build.cmd
```

or from PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
```

If `lazbuild.exe` is not on `PATH` and Lazarus is installed in a non-standard location:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1 -LazarusDir C:\Lazarus
```

or set the `LAZARUS_DIR` environment variable to the folder containing `lazbuild.exe`.

The script:

1. finds `lazbuild.exe` and the matching FPC bin folder (needed for `windres.exe` and `strip.exe`);
2. recompiles `resources\PowerEyes.rc` into `resources\PowerEyes.res` (icon, manifest, vendor table, version info);
3. builds `PowerEyes.lpi` in the `Release` configuration (GDI+ LCL target, `-FcUTF8`, optimization level 1);
4. strips debug information from the executable;
5. writes `dist\PowerEyes.exe` and packages `dist\PowerEyes-1.2-win64.zip`.

Build options: `-SkipResources` reuses the checked-in `.res`, `-NoZip` skips the portable zip, and `-LazarusDir <path>` overrides auto-detection.

The project can also be opened directly in Lazarus (`PowerEyes.lpi`). There are no external packages beyond the standard LCL and no dependency on the .NET SDK.

### Project layout

```
PowerEyes-lazarus/
├─ PowerEyes.lpi / PowerEyes.lpr   Lazarus project and program entry point
├─ src/
│  ├─ pe_types.pas       core models, IP/MAC helpers, range parser, event queue
│  ├─ pe_theme.pas       palettes, fonts, GDI+ and GDI drawing helpers
│  ├─ pe_gdiplus.pas     minimal GDI+ flat-API bindings
│  ├─ pe_net.pas         adapter discovery, ARP, ICMP, reverse DNS, NetBIOS
│  ├─ pe_vendor.pas      embedded IEEE vendor table lookup
│  ├─ pe_ports.pas       port catalog and names
│  ├─ pe_probe.pas       non-blocking TCP scan, HTTP metadata, banners
│  ├─ pe_ssdp.pas        SSDP / UPnP description fetching
│  ├─ pe_mdns.pas        mDNS packet parser and service browser
│  ├─ pe_classifier.pas  heuristic device/OS fingerprinting
│  ├─ pe_scanner.pas     discovery/enrichment orchestration and workers
│  ├─ pe_export.pas      CSV / JSON / HTML / plain-text exporters
│  ├─ pe_settings.pas    settings.ini persistence
│  ├─ pe_cli.pas         command-line mode
│  ├─ pe_controls.pas    custom-drawn buttons, toggles, inputs, popup, radar, top bar, sidebar
│  ├─ pe_views.pas       device list, details inspector, About dialog
│  ├─ pe_wlan.pas        Windows Native WLAN API bindings and per-BSSID scan worker
│  ├─ pe_wifi.pas        Wi-Fi Analyzer view: channel graph, network list and details
│  ├─ pe_bt.pas          Classic Bluetooth inquiry and WinRT Bluetooth LE advertisement watcher
│  ├─ pe_bluetooth.pas   Bluetooth Analyzer view: signal chart, device list and details
│  └─ pe_main.pas        main window, scan lifecycle, interactions, export/save dialogs
├─ resources/             icon, manifest, RC script, prebuilt .res, vendor.tsv
├─ docs/                  screenshots and icon preview
├─ tools/make_icon_bmp.py converts the PNG icon artwork into an LCL-compatible BMP-based ICO
├─ dist/                  built executable and portable zip
├─ build.ps1 / build.cmd  build scripts
├─ LICENSE / NOTICE.md    MIT license and attribution
└─ version.json           build number (version = 0.9 + build / 100)
```

### Regenerating the bundled vendor table

The vendor table is the compressed-extract source from the upstream project, converted to a plain TSV so it can be embedded as an `RCDATA` resource. The data comes from the public IEEE Registration Authority registries (MA-L, MA-M, MA-S). To refresh it, download the registries and produce a tab-separated file with lowercase hex prefixes in the first column and the organization name in the second, then replace `resources\vendor.tsv` and rebuild.

---

## How it works

1. **Discovery** — every address in the range is probed with ARP and ICMP. ICMP supplies latency and TTL; `SendARP` runs on dedicated workers because it can block for a few seconds on absent hosts.
2. **Concurrent enrichment** — live hosts are fingerprinted in parallel: TCP port scan, HTTP title/server fetch, line banners, NetBIOS, reverse DNS, SSDP/UPnP and mDNS run alongside each other. Name lookups for a host run concurrently with its port scan.
3. **Merging and classification** — UPnP and mDNS records are merged by IP, services are de-duplicated and the classifier applies name, vendor, port, TTL and service heuristics.
4. **Presentation** — a thread-safe event queue feeds the UI; events carry cloned device snapshots. Stale generations cannot overwrite a newer scan, and stopping a scan keeps the findings collected so far.

### Wi-Fi Analyzer internals

- The analyzer runs its scan on a worker thread so the UI stays responsive. It opens a client handle to the Windows WLAN service, asks each wireless interface to scan, waits briefly for the driver, then reads the available-network list and the per-BSSID list.
- Available-network entries contribute security, cipher and the **connected** flag by SSID. Per-BSSID entries contribute signal quality, RSSI, centre frequency and PHY type. Duplicate BSSIDs seen through multiple adapters are merged by keeping the stronger sample.
- The channel is derived from the centre frequency (2.4 GHz channel 14 and the 5 GHz / 6 GHz channel grids are handled explicitly). Security and radio values are shown as Windows reports them.
- The UI filters and sorts the result locally. Band chips, column sorting, keyboard navigation, graph-click selection, auto-refresh and the detail card do not rescan the network themselves.
- Auto-refresh starts an asynchronous scan and schedules the next one after the current scan finishes, so it never overlaps its own worker.

### Bluetooth Analyzer internals

- A worker thread performs both discovery paths in one scan. Classic discovery uses the Windows Bluetooth API (`BluetoothFindFirstRadio` / `BluetoothFindFirstDevice` with an active inquiry, a 2.56-second inquiry timeout, and the paired, remembered, connected and unknown-device flags). It returns addresses, names, class of device, connection/auth flags and timestamps.
- Bluetooth LE discovery uses the Windows Runtime `BluetoothLEAdvertisementWatcher` with active scanning and extended-advertisement support where available. The worker thread initializes the Windows Runtime in multithreaded mode, registers a small agile COM delegate for `Received`, and collects advertisements while the classic inquiry runs. The two paths are merged by address, so a dual-mode device appears once as **LE + Classic**.
- Advertisement parsing reads the local name, service UUIDs, manufacturer data (company ID plus payload), appearance, TX power and RSSI. Standard GATT service UUIDs and the Bluetooth class-of-device/appearance fields provide a best-effort device type. Known Bluetooth SIG company IDs get a friendly name; classic and public addresses also use the bundled IEEE OUI table.
- Signal percentage is derived from RSSI as `2 × (RSSI + 100)`, clamped to 0–100; it is a rough proximity indicator, not a calibrated measurement. Classic inquiry does not expose RSSI.
- The UI filters and sorts locally. Auto-refresh starts a new worker only after the previous one has been detached, so scans never overlap.

### Scope and accuracy

- ARP only resolves hosts on the local layer-2 segment. Hosts behind a router, VPN or client-isolated Wi-Fi may be invisible.
- Some devices are silent: power-saving, firewalled or cloud-only devices may be missed or appear with little detail.
- The port list is a curated LAN set, not a full 65,535-port scan; UDP scanning is limited to the discovery protocols used here.
- OS and device-type labels are best-effort heuristics, not authenticated fingerprints.
- Deep scans of large ranges (up to 4,096 addresses) take longer, especially when many hosts ignore ICMP. Start with a `/24` or a smaller range.
- The Wi-Fi Analyzer shows what the local adapter and Windows can see. Signal percentages are driver estimates, not calibrated measurements; scanning multiple bands can take several seconds, and neighboring access points may appear or disappear between refreshes. The analyzer does not join networks, perform deauthentication, capture packets, or report channel width or negotiated data rate.
- Only SSIDs advertised by an access point can be shown; hidden SSIDs appear as **Hidden network** with unknown security.
- The Bluetooth Analyzer shows what the local radio, Windows device database and nearby advertisers expose. Classic inquiry reports presence and device metadata but no signal strength; Bluetooth LE advertisements may omit names or use rotating random addresses. Some devices are silent or only advertise while in pairing mode. The analyzer does not pair, connect, capture packets or transmit to devices.

### Differences from the upstream .NET application

- Written in Object Pascal with LCL and GDI+ instead of C# / WinForms; the result is a native executable with no .NET dependency.
- **HTTPS ports are detected and can be opened in your browser**, but TLS page title and `Server` header fingerprinting is not performed by this port. HTTP metadata and line banners are fetched for plaintext services.
- mDNS queries request unicast replies on an ephemeral UDP socket (the QU bit), which works on networks where binding port 5353 or multicast delivery is restricted. Devices that only answer via multicast without honoring QU may be missed.
- The **Wi-Fi Analyzer** is an addition in this Lazarus edition; upstream 1.22 is a LAN scanner only. It uses the Windows Native WLAN API, not a third-party Wi-Fi library. Its data is not part of the LAN CLI/export formats.
- The **Bluetooth Analyzer** is another addition in this Lazarus edition. It combines the Windows classic Bluetooth inquiry API with the Windows Runtime Bluetooth LE advertisement watcher. Its data is not part of the LAN CLI/export formats, and it does not pair or connect to devices.
- No MSI installer is included; the portable executable and zip are the deliverables.
- Unhandled exceptions are left to the LCL runtime rather than written to the dedicated `%APPDATA%\PowerEyes\power-eyes.log` file used by the upstream app.
- Build configuration, tooling and documentation are adapted for Lazarus/FPC.

---

## Privacy, permissions and safety

- Vendor lookup is local and bundled; there is no telemetry, cloud service or auto-update.
- Scans send ARP, ICMP echo, DNS, NetBIOS, mDNS, SSDP, TCP connection attempts and, where relevant, HTTP requests to addresses in the target range. Network monitoring or endpoint security tools may log or block these probes. This is normal LAN discovery behavior.
- The Wi-Fi Analyzer asks Windows for nearby wireless network information through the local WLAN service. Nothing from this scan is sent to a server; it is displayed locally and is not included in the LAN export formats.
- The Bluetooth Analyzer asks the local Bluetooth radio for discovery information and Bluetooth LE advertisements. Nothing is sent to a server, no device is paired or connected, and results are not included in exports.
- No administrator privileges are requested; the app runs as the signed-in user.
- Closing the app during a LAN, Wi-Fi or Bluetooth scan cancels the pending work and saves settings.

---

## Credits and license

- **Original project:** [PowerEyes-win](https://github.com/powerplayx/PowerEyes-win) by powerplayx — design, feature set, icon artwork and bundled IEEE vendor data. MIT licensed; see [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).
- **Port:** Free Pascal / Lazarus, custom GDI+ drawing and LCL UI. No .NET code is used at runtime.
- **MAC vendor data:** IEEE Registration Authority public MAC address registries (MA-L, MA-M and MA-S).
- **Fonts/icons:** Segoe UI, Segoe MDL2 Assets and Consolas are supplied with Windows and are not redistributed here.

PowerEyes-Lazarus is an independent port and is not affiliated with or endorsed by the upstream author, IEEE or Microsoft.
