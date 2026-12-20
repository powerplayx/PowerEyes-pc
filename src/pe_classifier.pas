unit pe_classifier;
{ Heuristic fingerprinting of a device from names, vendor, open ports and discovery records. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  pe_types;

type
  TDeviceClassifier = class
  public
    class procedure Apply(d: TDeviceInfo);
    class function LocalOsName: string;
  end;

implementation

uses
  SysUtils, Classes, RegExpr, Windows, LCLType, pe_vendor, pe_ports;

const
  RxTv = '\b(smart[\s\-]?tv|google[\s\-]?tv|android[\s\-]?tv|apple[\s\-]?tv|fire[\s\-]?tv|roku|bravia|webos|tizen|smartcast|television|tv)\b';
  RxPhone = '\b(iphone|ipad|ipod|android|galaxy|pixel|oneplus|xiaomi|redmi|oppo|vivo|huawei|honor|motorola|moto[\s\-]?g|realme|mobile|phone|tablet|smartphone)\b';
  RxPrinter = '\b(printer|print[\s\-]?server|scanner|laserjet|officejet|deskjet|envy|pixma|ecotank|workcentre|imageclass|brother|epson|kyocera|xerox|lexmark|ricoh)\b';
  RxCamera = '\b(ipcam|ip[\s\-]?camera|camera|cam|hikvision|dahua|reolink|axis|tapo|wyze[\s\-]?cam|arlo|eufy)\b';
  RxSpeaker = '\b(sonos|homepod|echo|alexa|smart[\s\-]?speaker|speaker|soundbar|raop|airplay[\s\-]?audio)\b';
  RxConsole = '\b(xbox|playstation|ps4|ps5|nintendo)\b';
  RxNas = '\b(synology|diskstation|qnap|terramaster|readynas|unraid|truenas|my[\s\-]?cloud|nas|openmediavault|omv)\b';
  RxRouter = '\b(router|gateway|access[\s\-]?point|wi[\s\-]?fi[\s\-]?extender|mesh|repeater|wireless[\s\-]?ap|openwrt|dd[\s\-]?wrt|pfsense|opnsense|unifi|edgerouter|airport[\s\-]?extreme)\b';
  RxIot = '\b(esp8266|esp32|esphome|tasmota|shelly|sonoff|tuya|smart[\s\-]?plug|smart[\s\-]?bulb|smart[\s\-]?light|smart[\s\-]?home|homekit|matter|aqara|zigbee|z[\s\-]?wave|philips[\s\-]?hue|signify|hue[\s\-]?bridge|ring|nest|ecobee|thermostat|doorbell|smart[\s\-]?lock)\b';
  RxLinuxHost = '\b(linux|ubuntu|debian|fedora|arch|cachyos|manjaro|mint|raspbian|raspberry|centos|rhel|rocky|alma|opensuse|gentoo|freebsd|pve|proxmox|unraid|truenas)\b';
  RxWindowsHost = '\b(windows|win10|win11|winxp|win7|win8|desktop|latitude|thinkpad|optiplex|surface)\b';
  RxMac = '\b(macbook|imac|mac[\s\-]?mini|mac[\s\-]?pro|mac[\s\-]?studio)\b';
  RxAndroid = '\b(android|galaxy|pixel|oneplus|xiaomi|redmi|oppo|vivo|huawei|honor|motorola|moto|realme|adb)\b';
  RxMobileVendor = '\b(honor device|huawei device|vivo mobile|oppo|oneplus|xiaomi communications|realme|meizu|motorola mobility|tcl communication|transsion|tecno|infinix|itel)\b';
  RxIos = '\b(iphone|ipad|ipod|ios)\b';
  RxSamsung = '\b(samsung|tizen)\b';
  RxLg = '\b(lg|webos)\b';
  RxSony = '\b(sony|bravia|playstation)\b';
  RxTcl = '\b(tcl)\b';
  RxApple = '\b(apple|macbook|imac|iphone|ipad|ipod|homepod|airplay|airport|apple[\s\-]?tv)\b';
  RxGoogle = '\b(google|chromecast|nest|pixel|android[\s\-]?tv|google[\s\-]?tv)\b';
  RxRoku = '\b(roku)\b';
  RxVizio = '\b(vizio|smartcast)\b';
  RxStreaming = '\b(chromecast|google[\s\-]?tv[\s\-]?streamer|streamer|fire[\s\-]?stick|roku[\s\-]?stick|apple[\s\-]?tv|onn[\s\-]?box|mi[\s\-]?box|android[\s\-]?tv)\b';
  RxLinuxServer = '\b(linux|ubuntu|debian|apache|nginx|lighttpd|synology|dsm)\b';
  RxLinuxHints = '\b(cachyos|kde[\s\-]?connect|synology|diskstation|qnap|openwrt|dd[\s\-]?wrt)\b';
  RxTvModel = '\b(tv|smart[\s\-]?tv|television|bravia|webos|tizen|smartcast)\b';
  RxApache = '\b(apache|nginx|lighttpd)\b';

  NetworkVendors: array[0..26] of string = (
    'tp-link', 'netgear', 'd-link', 'ubiquiti', 'mikrotik', 'cisco', 'aruba', 'ruckus', 'zyxel',
    'juniper', 'fortinet', 'netcomm', 'tenda', 'mercusys', 'keenetic', 'fritz', 'avm', 'actiontec',
    'calix', 'adtran', 'raisecom', 'fiberhome', 'zte', 'nokia', 'cambium', 'extreme networks', 'netonix');

function HasRx(const text, pattern: string): Boolean;
var
  re: TRegExpr;
begin
  if text = '' then Exit(False);
  re := TRegExpr.Create(pattern);
  try
    re.ModifierI := True;
    Result := re.Exec(text);
  finally
    re.Free;
  end;
end;

function HasOpenPort(d: TDeviceInfo; port: Integer): Boolean;
var
  i: Integer;
  s: TPEServiceInfo;
begin
  for i := 0 to d.Services.Count - 1 do
  begin
    s := TPEServiceInfo(d.Services[i]);
    if (s.Port = port) and ((s.Protocol = 'tcp') or (s.Protocol = 'upnp')) then Exit(True);
  end;
  Result := False;
end;

function HasMdns(d: TDeviceInfo; const serviceType: string): Boolean;
begin
  Result := d.MdnsServiceTypes.IndexOf(serviceType) >= 0;
end;

function HintContains(const hints, vendor, word: string): Boolean;
begin
  Result := (vendor <> '') and (Pos(LowerCase(word), LowerCase(vendor)) > 0);
  if not Result then Result := (hints <> '') and (Pos(LowerCase(word), hints) > 0);
end;

function MachineName: string;
var
  buf: array[0..MAX_COMPUTERNAME_LENGTH] of WideChar;
  size: DWORD;
begin
  size := Length(buf);
  if GetComputerNameW(@buf[0], size) then
    Result := UTF8Encode(WideString(PWideChar(@buf[0])))
  else
    Result := '';
end;

function RegReadString(root: HKEY; const subkey, valueName: string): string;
var
  key: HKEY;
  kind, size: DWORD;
  buf: array of WideChar;
  uSub, uVal: UnicodeString;
begin
  Result := '';
  uSub := UTF8Decode(subkey);
  uVal := UTF8Decode(valueName);
  if RegOpenKeyExW(root, PWideChar(uSub), 0, KEY_READ, key) <> ERROR_SUCCESS then Exit;
  try
    size := 0;
    if RegQueryValueExW(key, PWideChar(uVal), nil, @kind, nil, @size) <> ERROR_SUCCESS then Exit;
    if (size = 0) or (size > 65536) then Exit;
    SetLength(buf, size div 2 + 1);
    if RegQueryValueExW(key, PWideChar(uVal), nil, @kind, @buf[0], @size) = ERROR_SUCCESS then
      Result := UTF8Encode(WideString(PWideChar(@buf[0])));
  finally
    RegCloseKey(key);
  end;
end;

function TitleCaseWords(const value: string): string;
var
  i: Integer;
  ch: Char;
  atStart: Boolean;
begin
  Result := LowerCase(value);
  atStart := True;
  for i := 1 to Length(Result) do
  begin
    ch := Result[i];
    if ch in ['a'..'z'] then
    begin
      if atStart then Result[i] := UpCase(ch);
      atStart := False;
    end
    else if ch in ['A'..'Z', '0'..'9'] then
      atStart := False
    else
      atStart := True;
  end;
end;

function FriendlyVendor(const vendor: string): string;
var
  i: Integer;
  hasLower: Boolean;
begin
  if vendor = '' then Exit('');
  hasLower := False;
  for i := 1 to Length(vendor) do
    if vendor[i] in ['a'..'z'] then
    begin
      hasLower := True;
      Break;
    end;
  if hasLower then Exit(vendor);
  Result := TitleCaseWords(vendor);
end;

function BuildHints(d: TDeviceInfo): string;
begin
  Result := LowerCase(d.Name + ' ' + d.Hostname + ' ' + d.NetBiosName + ' ' + d.MdnsName + ' ' +
    d.MdnsFriendlyName + ' ' + d.MdnsModel + ' ' + d.UpnpFriendlyName + ' ' + d.UpnpModel + ' ' +
    d.UpnpModelNumber + ' ' + d.UpnpManufacturer + ' ' + d.UpnpDeviceType + ' ' + d.UpnpServer + ' ' +
    d.HttpTitle + ' ' + d.HttpServer + ' ' + d.Vendor + ' ' + d.SnmpDescr + ' ' + d.SnmpName);
end;

procedure CleanIdentity(d: TDeviceInfo);
var
  h: string;
begin
  if d.Hostname <> '' then
  begin
    h := Trim(d.Hostname);
    while (h <> '') and (h[Length(h)] = '.') do SetLength(h, Length(h) - 1);
    if (Length(h) > 6) and SameText(Copy(h, Length(h) - 5, 6), '.local') then
      h := Copy(h, 1, Length(h) - 6);
    if (h <> '') and (h <> d.IP) and (not SameText(h, 'localhost')) then d.Hostname := h
    else d.Hostname := '';
  end;
  if d.NetBiosName <> '' then d.NetBiosName := Trim(d.NetBiosName);
  if d.MdnsName <> '' then
  begin
    h := Trim(d.MdnsName);
    while (h <> '') and (h[Length(h)] = '.') do SetLength(h, Length(h) - 1);
    d.MdnsName := h;
  end;
  if d.UpnpFriendlyName <> '' then d.UpnpFriendlyName := Trim(d.UpnpFriendlyName);
  if d.MdnsFriendlyName <> '' then d.MdnsFriendlyName := Trim(d.MdnsFriendlyName);
  if d.HttpTitle <> '' then d.HttpTitle := Trim(d.HttpTitle);
  if d.HttpServer <> '' then d.HttpServer := Trim(d.HttpServer);
end;

function ChooseName(d: TDeviceInfo): string;
begin
  if d.IsLocal then Exit(MachineName);
  if (d.Hostname <> '') and (d.Hostname <> d.IP) then Exit(d.Hostname);
  if d.NetBiosName <> '' then Exit(d.NetBiosName);
  if d.UpnpFriendlyName <> '' then Exit(d.UpnpFriendlyName);
  if d.MdnsFriendlyName <> '' then Exit(d.MdnsFriendlyName);
  if d.MdnsName <> '' then Exit(d.MdnsName);
  Result := 'Unknown device';
end;

function HighlightsTvModel(d: TDeviceInfo): Boolean;
var
  model: string;
begin
  model := LowerCase(d.UpnpModel + ' ' + d.UpnpModelNumber + ' ' + d.MdnsModel);
  if model = '' then Exit(False);
  Result := HasRx(model, RxTvModel);
end;

function TvOs(const hints, server: string; samsung, lg, sony, google, tcl, roku, vizio: Boolean): string;
begin
  if samsung then
  begin
    if Pos('tizen', hints) > 0 then Exit('Tizen (Samsung Smart TV)');
    Exit('Samsung Smart TV OS');
  end;
  if lg then Exit('webOS (LG Smart TV)');
  if roku then Exit('Roku OS');
  if vizio then Exit('Vizio SmartCast');
  if google or tcl or (Pos('chromecast', server) > 0) or (Pos('android', server) > 0) then
    Exit('Google TV / Android TV');
  if sony then Exit('Android TV / Google TV');
  Result := 'Smart TV OS';
end;

function ConsoleOs(const hints: string): string;
begin
  if Pos('xbox', hints) > 0 then Exit('Xbox system software');
  if (Pos('playstation', hints) > 0) or (Pos('ps4', hints) > 0) or (Pos('ps5', hints) > 0) then
    Exit('PlayStation system software');
  if (Pos('nintendo', hints) > 0) or (Pos('switch', hints) > 0) then Exit('Nintendo Switch OS');
  Result := 'Console firmware';
end;

function LinuxOs(const hints, server: string; freebsd, hasSsh: Boolean; const fullHints: string): string;
var
  s: string;
begin
  if freebsd then Exit('FreeBSD');
  s := hints + ' ' + server;
  if Pos('ubuntu', s) > 0 then Exit('Ubuntu Linux');
  if (Pos('raspbian', s) > 0) or (Pos('raspberry', s) > 0) then Exit('Raspberry Pi OS');
  if Pos('debian', s) > 0 then Exit('Debian Linux');
  if Pos('cachyos', s) > 0 then Exit('Arch Linux (CachyOS)');
  if Pos('manjaro', s) > 0 then Exit('Manjaro Linux');
  if Pos('arch', s) > 0 then Exit('Arch Linux');
  if Pos('fedora', s) > 0 then Exit('Fedora Linux');
  if (Pos('linux mint', s) > 0) or (Pos('linuxmint', s) > 0) then Exit('Linux Mint');
  if Pos('centos', s) > 0 then Exit('CentOS Linux');
  if Pos('rocky', s) > 0 then Exit('Rocky Linux');
  if Pos('alma', s) > 0 then Exit('AlmaLinux');
  if (Pos('opensuse', s) > 0) or (Pos('suse', s) > 0) then Exit('openSUSE');
  if Pos('cachyos', fullHints) > 0 then Exit('Arch Linux (CachyOS)');
  Result := 'Linux / Unix';
end;

function IsNetworkDevice(d: TDeviceInfo; const hints, server: string; computerSignals: Boolean): Boolean;
var
  vendor: string;
  i: Integer;
begin
  vendor := LowerCase(d.Vendor);
  for i := Low(NetworkVendors) to High(NetworkVendors) do
    if Pos(NetworkVendors[i], vendor) > 0 then Exit(not computerSignals);
  if HasRx(hints, RxRouter) then Exit(not computerSignals);
  if Pos('wandevice', LowerCase(d.UpnpDeviceType)) > 0 then Exit(True);
  Result := False;
end;

class procedure TDeviceClassifier.Apply(d: TDeviceInfo);
var
  localAdmin, has445, hasRdp, hasSsh, hasSmbMdns, hasKde, hasAdb, hasGoogleCast,
    hasAirPlay, hasCompanion, hasGatewayUpnp, ttlWindows, ttlUnix, apple, samsung, lg,
    sony, google, tcl, roku, vizio, tvHint, tvModel, isTv, isConsole, iosName,
    isPhoneByType, isIphone, computerSignals, isPhoneGuess, mobileVendor, isPhone,
    isStreaming, isGameConsole, isSpeaker, isPrinter, isNas, isCamera, isIot, isMac,
    isPhoneFinal, linuxHints, apacheOrNginx, kde, freebsd, has2_139: Boolean;
  hints, server, osHint, os, typ, category, snmpName: string;
  winScore: Integer;
begin
  localAdmin := IsLocallyAdministered(d.MAC);
  d.RandomizedMac := localAdmin;
  if localAdmin then d.Vendor := ''
  else d.Vendor := FriendlyVendor(VendorLookup(d.MAC));
  if d.FirstSeen = 0 then d.FirstSeen := Now;
  d.LastSeen := Now;
  d.SortServices;

  CleanIdentity(d);
  d.Name := ChooseName(d);

  has445 := HasOpenPort(d, 445);
  hasRdp := HasOpenPort(d, 3389);
  hasSsh := HasOpenPort(d, 22) or HasMdns(d, '_ssh._tcp.local') or HasMdns(d, '_sftp-ssh._tcp.local');
  hasSmbMdns := HasMdns(d, '_smb._tcp.local') or HasMdns(d, '_workstation._tcp.local');
  hasKde := HasMdns(d, '_kdeconnect._udp.local');
  hasAdb := HasMdns(d, '_adb-tls-connect._tcp.local');
  hasGoogleCast := HasMdns(d, '_googlecast._tcp.local');
  hasAirPlay := HasMdns(d, '_airplay._tcp.local') or HasMdns(d, '_raop._tcp.local');
  hasCompanion := HasMdns(d, '_companion-link._tcp.local');
  hasGatewayUpnp := Pos('internetgatewaydevice', LowerCase(d.UpnpDeviceType)) > 0;
  ttlWindows := (d.TTL >= 65) and (d.TTL <= 128);
  ttlUnix := (d.TTL > 0) and (d.TTL <= 64);

  hints := BuildHints(d);
  server := LowerCase(d.HttpServer + ' ' + d.UpnpServer + ' ' + d.UpnpModel + ' ' + d.UpnpManufacturer);

  apple := (Pos('apple', LowerCase(d.Vendor)) > 0) or HasRx(hints, RxApple);
  samsung := HintContains(hints, d.Vendor, 'Samsung') or HasRx(hints, RxSamsung);
  lg := (Pos('lg ', LowerCase(d.Vendor)) > 0) or (Pos('lg electronics', LowerCase(d.Vendor)) = 1) or
    HasRx(hints, RxLg);
  sony := (Pos('sony', LowerCase(d.Vendor)) > 0) or HasRx(hints, RxSony);
  google := HasRx(hints, RxGoogle) or hasGoogleCast;
  tcl := HasRx(hints, RxTcl);
  roku := HasRx(hints, RxRoku);
  vizio := HasRx(hints, RxVizio);
  tvHint := HasRx(hints, RxTv) or (Pos('dial', LowerCase(d.UpnpDeviceType)) > 0);
  tvModel := HighlightsTvModel(d) and
    ((Pos('mediarenderer', LowerCase(d.UpnpDeviceType)) > 0) or
     (Pos('dial', LowerCase(d.UpnpDeviceType)) > 0) or HasRx(hints, RxTv) or
     hasGoogleCast or hasAirPlay);
  isTv := (not d.IsLocal) and (not d.IsGateway) and
    (tvHint or tvModel or
     ((samsung or lg or sony or tcl or roku or vizio or google) and
      (HasOpenPort(d, 8008) or HasOpenPort(d, 8009) or hasGoogleCast or hasAirPlay)));
  isConsole := HasRx(hints, RxConsole);
  iosName := HasRx(hints, RxIos);
  isPhoneByType := hasAdb or HasRx(d.Name + ' ' + d.Hostname, RxPhone);
  isIphone := iosName or (apple and (HasOpenPort(d, 62078) or
    (d.RandomizedMac and hasCompanion and (not has445) and (not hasSsh))));
  computerSignals := has445 or hasRdp or hasSsh or hasKde or hasSmbMdns or HasRx(hints, RxWindowsHost);
  isPhoneGuess := d.RandomizedMac and (not computerSignals) and (not isConsole) and (not isTv) and
    (not HasOpenPort(d, 9100)) and (not HasOpenPort(d, 631)) and
    (Pos('printer', LowerCase(d.UpnpDeviceType)) = 0);
  mobileVendor := HasRx(d.Vendor, RxMobileVendor);
  isPhone := (not d.IsLocal) and (not d.IsGateway) and
    (isPhoneByType or isPhoneGuess or isIphone or (mobileVendor and (not computerSignals) and
     (not isConsole) and (not isTv)));
  isStreaming := (not isTv) and (hasGoogleCast or HasRx(hints, RxStreaming));
  isGameConsole := isConsole;
  isSpeaker := (not isTv) and (not isPhone) and
    (HasRx(hints, RxSpeaker) or (HasMdns(d, '_raop._tcp.local') and (apple or sony) and (not computerSignals)));
  isPrinter := HasOpenPort(d, 9100) or HasOpenPort(d, 515) or
    (HasOpenPort(d, 631) and HasRx(hints, RxPrinter)) or HasRx(hints, RxPrinter) or
    (Pos('printer', LowerCase(d.UpnpDeviceType)) > 0);
  isNas := HasRx(hints, RxNas) or (HasOpenPort(d, 5000) and HasOpenPort(d, 5001)) or
    (HasOpenPort(d, 5000) and has445 and (not hasKde) and (not hasSsh));
  isCamera := HasRx(hints, RxCamera) or HasMdns(d, '_axis-video._tcp.local');
  isIot := HasRx(hints, RxIot) or HasOpenPort(d, 1883) or HasOpenPort(d, 8883) or
    HasMdns(d, '_esphomelib._tcp.local') or HasMdns(d, '_hap._tcp.local') or
    HasMdns(d, '_homekit._tcp.local') or HasMdns(d, '_matter._tcp.local');
  isMac := (not d.IsLocal) and (not isPhone) and (not isTv) and apple and (not isPrinter) and
    (HasRx(d.Name + ' ' + d.Hostname, RxMac) or hasSmbMdns or hasSsh or hasCompanion or
     HasMdns(d, '_rfb._tcp.local') or (HasOpenPort(d, 548) and (not isNas)));
  isPhoneFinal := isPhone and (not isPrinter) and (not isNas);

  osHint := LowerCase(d.Hostname + ' ' + d.Name + ' ' + d.UpnpFriendlyName + ' ' + d.HttpTitle + ' ' +
    d.HttpServer + ' ' + d.SnmpDescr);
  linuxHints := HasRx(osHint, RxLinuxHost) or HasRx(server, RxLinuxServer) or
    HasRx(hints, RxLinuxHints) or hasKde or hasSmbMdns;
  apacheOrNginx := HasRx(server, RxApache);
  kde := hasKde;
  freebsd := Pos('freebsd', osHint) > 0;

  os := '';
  typ := 'Unknown Device';
  category := 'Other';

  if d.IsLocal then
  begin
    category := 'Computers';
{$IFDEF MSWINDOWS}
    typ := 'Windows PC';
{$ELSE}
    typ := 'Linux PC';
{$ENDIF}
    os := LocalOsName;
  end
  else if d.IsGateway or (hasGatewayUpnp and (not computerSignals) and (not isPhone) and (not isTv)) then
  begin
    category := 'Network';
    typ := 'Router / Gateway';
    if (d.UpnpServer <> '') and (Pos('linux', LowerCase(d.UpnpServer)) > 0) then os := 'Embedded Linux'
    else os := 'Network appliance firmware';
  end
  else if isGameConsole then
  begin
    category := 'Media';
    typ := 'Game Console';
    os := ConsoleOs(osHint);
  end
  else if isTv then
  begin
    category := 'Media';
    typ := 'Smart TV';
    os := TvOs(hints, server, samsung, lg, sony, google, tcl, roku, vizio);
  end
  else if isStreaming then
  begin
    category := 'Media';
    typ := 'Streaming Device';
    if hasGoogleCast or google then os := 'Google Cast / Android TV'
    else if roku then os := 'Roku OS'
    else if apple then os := 'tvOS'
    else os := 'Streaming OS';
  end
  else if isPhoneFinal then
  begin
    category := 'Mobile';
    if isIphone or (apple and not (HasRx(hints, RxAndroid) or hasAdb or HasOpenPort(d, 5555) or mobileVendor)) then
    begin
      typ := 'iPhone / iPad';
      os := 'iOS / iPadOS';
    end
    else if HasRx(hints, RxAndroid) or hasAdb or HasOpenPort(d, 5555) or mobileVendor then
    begin
      typ := 'Android Phone';
      if Pos('harmony', osHint) > 0 then os := 'HarmonyOS' else os := 'Android';
    end
    else
    begin
      typ := 'Mobile Device';
      os := 'Mobile OS';
    end;
  end
  else if isPrinter then
  begin
    category := 'Other';
    typ := 'Printer';
    os := 'Embedded printer firmware';
  end
  else if isNas then
  begin
    category := 'Computers';
    typ := 'NAS';
    if (Pos('synology', hints) > 0) or (Pos('diskstation', hints) > 0) then os := 'Synology DSM (Linux)'
    else if Pos('qnap', hints) > 0 then os := 'QTS (Linux)'
    else os := 'Linux / NAS firmware';
  end
  else if isSpeaker then
  begin
    category := 'Media';
    typ := 'Smart Speaker';
    if apple then os := 'audioOS'
    else if Pos('sonos', hints) > 0 then os := 'Sonos OS'
    else os := 'Embedded OS';
  end
  else if isCamera then
  begin
    category := 'Smart Home';
    typ := 'IP Camera';
    os := 'Embedded camera firmware';
  end
  else if isIot then
  begin
    category := 'Smart Home';
    typ := 'Smart Home Device';
    os := 'Embedded IoT firmware';
  end
  else
  begin
    winScore := 0;
    if hasRdp then Inc(winScore, 3);
    if HasOpenPort(d, 135) then Inc(winScore, 2);
    if HasOpenPort(d, 5357) or HasOpenPort(d, 5985) then Inc(winScore);
    has2_139 := HasOpenPort(d, 139);
    if has445 and has2_139 then Inc(winScore);
    if has445 and ttlWindows then Inc(winScore);
    if has445 and (d.NetBiosName <> '') then Inc(winScore);
    if apacheOrNginx then Dec(winScore, 2);
    if hasSsh then Dec(winScore);
    if kde then Dec(winScore, 3);
    if freebsd then Dec(winScore, 2);
    if HasRx(osHint, RxLinuxHost) then Dec(winScore, 2);
    if hasSmbMdns and hasSsh then Dec(winScore, 2);

    if (winScore >= 2) and (not isMac) and (not linuxHints) then
    begin
      category := 'Computers';
      typ := 'Windows PC';
      os := 'Windows 10 / 11';
    end
    else if isMac then
    begin
      category := 'Computers';
      typ := 'Mac';
      os := 'macOS';
    end
    else if hasSsh or kde or hasSmbMdns or linuxHints or ttlUnix or apacheOrNginx then
    begin
      category := 'Computers';
      typ := 'Linux PC';
      os := LinuxOs(osHint, server, freebsd, hasSsh, hints);
    end
    else if apple then
    begin
      category := 'Computers';
      typ := 'Apple Device';
      os := 'Apple OS';
    end
    else if has445 then
    begin
      category := 'Computers';
      typ := 'File Server';
      if ttlWindows then os := 'Windows' else os := 'File sharing appliance';
    end
    else if IsNetworkDevice(d, hints, server, computerSignals) then
    begin
      category := 'Network';
      typ := 'Network Device';
      os := 'Network appliance firmware';
    end
    else if HasOpenPort(d, 80) or HasOpenPort(d, 443) or HasOpenPort(d, 8080) or HasOpenPort(d, 8443) then
    begin
      category := 'Network';
      typ := 'Network Device';
      os := 'Embedded web interface';
    end
    else
    begin
      category := 'Other';
      typ := 'Unknown Device';
      if d.TTL > 128 then os := 'Network device' else os := '';
    end;
  end;

  d.Category := category;
  d.DeviceType := typ;
  d.OS := os;
  snmpName := '';
  if snmpName <> '' then d.SnmpName := snmpName;
end;

class function TDeviceClassifier.LocalOsName: string;
{$IFDEF MSWINDOWS}
var
  product, buildStr, display, u: string;
  build: Integer;
begin
  product := RegReadString(HKEY_LOCAL_MACHINE, 'SOFTWARE\Microsoft\Windows NT\CurrentVersion', 'ProductName');
  buildStr := RegReadString(HKEY_LOCAL_MACHINE, 'SOFTWARE\Microsoft\Windows NT\CurrentVersion', 'CurrentBuildNumber');
  display := RegReadString(HKEY_LOCAL_MACHINE, 'SOFTWARE\Microsoft\Windows NT\CurrentVersion', 'DisplayVersion');
  if product = '' then product := 'Windows';
  build := StrToIntDef(buildStr, 0);
  if build >= 22000 then
  begin
    u := StringReplace(product, 'Windows 10', 'Windows 11', [rfReplaceAll]);
    product := u;
  end;
  Result := product;
  if display <> '' then Result := Result + ' ' + display;
  if build > 0 then Result := Result + ' · build ' + IntToStr(build);
  Result := Trim(Result);
end;
{$ELSE}
var
  sl: TStringList;
  i, eq: Integer;
  line, key, value: string;
begin
  Result := 'Linux';
  if not FileExists('/etc/os-release') then Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile('/etc/os-release');
      for i := 0 to sl.Count - 1 do
      begin
        line := sl[i];
        eq := Pos('=', line);
        if eq <= 1 then Continue;
        key := Copy(line, 1, eq - 1);
        if key <> 'PRETTY_NAME' then Continue;
        value := Trim(Copy(line, eq + 1, MaxInt));
        if (Length(value) >= 2) and (value[1] = '"') and (value[Length(value)] = '"') then
          value := Copy(value, 2, Length(value) - 2);
        if value <> '' then Result := value;
        Break;
      end;
    except
      Result := 'Linux';
    end;
  finally
    sl.Free;
  end;
end;
{$ENDIF}

end.
