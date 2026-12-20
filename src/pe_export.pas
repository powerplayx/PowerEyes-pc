unit pe_export;
{ CSV, JSON, HTML and plain-text exporters for PowerEyes-Lazarus. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, pe_types;

function BuildPlainText(d: TDeviceInfo): string;
function BuildPlainTextSummary(devices: TDeviceList): string;
function BuildCsv(devices: TDeviceList): string;
function BuildJson(devices: TDeviceList; const targetDisplay: string; generatedAt: TDateTime): string;
function BuildHtml(devices: TDeviceList; const targetDisplay: string; generatedAt: TDateTime; durationMs: Int64): string;
procedure SaveExport(const path: string; devices: TDeviceList; const targetDisplay: string;
  generatedAt: TDateTime; durationMs: Int64);

implementation

uses
  Math, Graphics, pe_theme, pe_ports;

function Stamp(time: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', time);
end;

function IsoTime(time: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', time);
end;

function SecondsText(ms: Int64): string;
begin
  Result := IntToStr(ms div 1000) + '.' + IntToStr((ms mod 1000) div 100);
end;

function BoolLower(value: Boolean): string;
begin
  if value then Result := 'true' else Result := 'false';
end;

function IfStr(cond: Boolean; const a, b: string): string;
begin
  if cond then Result := a else Result := b;
end;

function ServicesSummary(d: TDeviceInfo): string;
var
  i: Integer;
  s: TPEServiceInfo;
  extra: string;
  part: string;
begin
  Result := '';
  for i := 0 to d.Services.Count - 1 do
  begin
    s := TPEServiceInfo(d.Services[i]);
    extra := '';
    if s.Title <> '' then extra := ' — ' + s.Title
    else if s.Banner <> '' then extra := ' — ' + s.Banner;
    part := IntToStr(s.Port) + '/' + s.Protocol + ' ' + s.Name + extra;
    if Result <> '' then Result := Result + '; ';
    Result := Result + part;
  end;
end;

function CsvField(const value: string): string;
begin
  Result := '"' + StringReplace(value, '"', '""', [rfReplaceAll]) + '"';
end;

function PlainName(const d: TDeviceInfo): string;
begin
  if d.Name <> '' then Result := d.Name else Result := d.IP;
end;

function BuildPlainText(d: TDeviceInfo): string;
var
  sb: TStringList;
  i: Integer;
  s: TPEServiceInfo;
  extra, vendor, names: string;
  procedure Add(const line: string);
  begin
    sb.Add(line);
  end;
begin
  sb := TStringList.Create;
  try
    Add(PlainName(d));
    Add(StringOfChar('-', Min(48, Max(8, Length(PlainName(d))))));
    Add('IP address:   ' + d.IP);
    Add('Device type:  ' + d.DeviceType + ' (' + d.Category + ')');
    if d.MAC = '' then Add('MAC address:  Unknown') else Add('MAC address:  ' + d.MAC);
    if d.Vendor <> '' then vendor := d.Vendor
    else if d.RandomizedMac then vendor := 'Private / locally administered MAC'
    else vendor := 'Unknown';
    Add('Vendor:       ' + vendor);
    if d.BestHostName = '' then Add('Hostname:     Unknown') else Add('Hostname:     ' + d.BestHostName);
    if d.NetBiosName <> '' then
    begin
      if d.Workgroup = '' then Add('NetBIOS name: ' + d.NetBiosName)
      else Add('NetBIOS name: ' + d.NetBiosName + ' (workgroup ' + d.Workgroup + ')');
    end;
    if d.MdnsName <> '' then Add('mDNS name:    ' + d.MdnsName);
    if d.OS = '' then Add('Operating sys: Not identified') else Add('Operating sys: ' + d.OS);
    if d.LatencyMs >= 0 then names := IntToStr(d.LatencyMs) + ' ms'
    else names := 'ARP only (no ICMP reply)';
    if d.TTL > 0 then names := names + ', TTL ' + IntToStr(d.TTL);
    Add('Response:     ' + names);
    Add('First seen:   ' + Stamp(d.FirstSeen));
    Add('Last seen:    ' + Stamp(d.LastSeen));
    Add('Sources:      ' + StringReplace(d.Sources.CommaText, ',', ', ', [rfReplaceAll]));

    if (d.UpnpFriendlyName <> '') or (d.UpnpModel <> '') or (d.UpnpManufacturer <> '') then
    begin
      Add('');
      Add('UPnP / device description');
      if d.UpnpFriendlyName <> '' then Add('  Name:         ' + d.UpnpFriendlyName);
      if d.UpnpManufacturer <> '' then Add('  Manufacturer: ' + d.UpnpManufacturer);
      if d.UpnpModel <> '' then
      begin
        if d.UpnpModelNumber = '' then Add('  Model:        ' + d.UpnpModel)
        else Add('  Model:        ' + d.UpnpModel + ' (' + d.UpnpModelNumber + ')');
      end;
      if d.UpnpDeviceType <> '' then Add('  Type:         ' + d.UpnpDeviceType);
      if d.UpnpServer <> '' then Add('  Server:       ' + d.UpnpServer);
    end;

    if (d.MdnsFriendlyName <> '') or (d.MdnsModel <> '') or (d.MdnsServiceTypes.Count > 0) then
    begin
      Add('');
      Add('mDNS / Bonjour');
      if d.MdnsFriendlyName <> '' then Add('  Name:     ' + d.MdnsFriendlyName);
      if d.MdnsModel <> '' then Add('  Model:    ' + d.MdnsModel);
      if d.MdnsServiceTypes.Count > 0 then
        Add('  Services: ' + StringReplace(d.MdnsServiceTypes.CommaText, ',', ', ', [rfReplaceAll]));
    end;

    if (d.HttpTitle <> '') or (d.HttpServer <> '') then
    begin
      Add('');
      Add('Web interface');
      if d.HttpTitle <> '' then Add('  Title:  ' + d.HttpTitle);
      if d.HttpServer <> '' then Add('  Server: ' + d.HttpServer);
    end;

    Add('');
    Add('Open services (' + IntToStr(d.Services.Count) + ')');
    if d.Services.Count = 0 then Add('  None detected');
    for i := 0 to d.Services.Count - 1 do
    begin
      s := TPEServiceInfo(d.Services[i]);
      extra := '';
      if s.Title <> '' then extra := ' — ' + s.Title
      else if s.Banner <> '' then extra := ' — ' + s.Banner;
      Add('  ' + IntToStr(s.Port) + '/' + s.Protocol + '  ' + s.Name + extra);
    end;
    Result := TrimRight(sb.Text);
  finally
    sb.Free;
  end;
end;

function BuildPlainTextSummary(devices: TDeviceList): string;
var
  sb: TStringList;
  i, j: Integer;
  d: TDeviceInfo;
  ports: string;
  used: TStringList;
begin
  sb := TStringList.Create;
  used := TStringList.Create;
  try
    sb.Add('IP              TYPE                NAME                          SERVICES');
    for i := 0 to devices.Count - 1 do
    begin
      d := TDeviceInfo(devices[i]);
      used.Clear;
      ports := '';
      for j := 0 to d.Services.Count - 1 do
      begin
        if used.IndexOf(IntToStr(TPEServiceInfo(d.Services[j]).Port)) < 0 then
        begin
          used.Add(IntToStr(TPEServiceInfo(d.Services[j]).Port));
          if ports <> '' then ports := ports + ',';
          ports := ports + IntToStr(TPEServiceInfo(d.Services[j]).Port);
        end;
      end;
      sb.Add(Format('%-16s%-20s%-30s%s', [d.IP, d.DeviceType, d.Name, ports]));
    end;
    if devices.Count = 0 then sb.Add('No devices were discovered.');
    Result := TrimRight(sb.Text);
  finally
    used.Free;
    sb.Free;
  end;
end;

function BuildCsv(devices: TDeviceList): string;
var
  sb: TStringList;
  i, j: Integer;
  d: TDeviceInfo;
  row: string;
  ports: string;
  used: TStringList;
  svc: TPEServiceInfo;
  latency, ttl: string;
  procedure AddField(const value: string);
  begin
    if row <> '' then row := row + ',';
    row := row + CsvField(value);
  end;
begin
  sb := TStringList.Create;
  used := TStringList.Create;
  try
    sb.Add('IP Address,Name,Device Type,Category,Status,Hostname,NetBIOS Name,Workgroup,mDNS Name,MAC Address,Vendor,Private MAC,Operating System,Latency (ms),TTL,Open TCP Ports,Open Services,UPnP Name,UPnP Manufacturer,UPnP Model,UPnP Device Type,HTTP Title,HTTP Server,This PC,Gateway,First Seen,Last Seen,Sources');
    for i := 0 to devices.Count - 1 do
    begin
      d := TDeviceInfo(devices[i]);
      used.Clear;
      ports := '';
      for j := 0 to d.Services.Count - 1 do
      begin
        svc := TPEServiceInfo(d.Services[j]);
        if svc.Protocol <> 'tcp' then Continue;
        if used.IndexOf(IntToStr(svc.Port)) >= 0 then Continue;
        used.Add(IntToStr(svc.Port));
        if ports <> '' then ports := ports + ' ';
        ports := ports + IntToStr(svc.Port);
      end;
      if d.LatencyMs >= 0 then latency := IntToStr(d.LatencyMs) else latency := '';
      if d.TTL > 0 then ttl := IntToStr(d.TTL) else ttl := '';
      row := '';
      AddField(d.IP);
      AddField(d.Name);
      AddField(d.DeviceType);
      AddField(d.Category);
      if d.IsOnline then AddField('Online') else AddField('Offline');
      AddField(d.BestHostName);
      AddField(d.NetBiosName);
      AddField(d.Workgroup);
      AddField(d.MdnsName);
      AddField(d.MAC);
      AddField(d.Vendor);
      if d.RandomizedMac then AddField('Yes') else AddField('No');
      AddField(d.OS);
      AddField(latency);
      AddField(ttl);
      AddField(ports);
      AddField(ServicesSummary(d));
      AddField(d.UpnpFriendlyName);
      AddField(d.UpnpManufacturer);
      AddField(d.UpnpModel);
      AddField(d.UpnpDeviceType);
      AddField(d.HttpTitle);
      AddField(d.HttpServer);
      if d.IsLocal then AddField('Yes') else AddField('No');
      if d.IsGateway then AddField('Yes') else AddField('No');
      AddField(Stamp(d.FirstSeen));
      AddField(Stamp(d.LastSeen));
      AddField(StringReplace(d.Sources.CommaText, ',', ' + ', [rfReplaceAll]));
      sb.Add(row);
    end;
    Result := sb.Text;
  finally
    used.Free;
    sb.Free;
  end;
end;

function JsonStringArray(list: TStrings): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to list.Count - 1 do
  begin
    if i > 0 then Result := Result + ', ';
    Result := Result + JsonEscape(list[i]);
  end;
end;

function BuildJson(devices: TDeviceList; const targetDisplay: string; generatedAt: TDateTime): string;
var
  sb: TStringList;
  i, j, totalServices: Integer;
  d: TDeviceInfo;
  s: TPEServiceInfo;
  idx: string;
  latency, ttl: string;
  procedure Add(const line: string);
  begin
    sb.Add(line);
  end;
begin
  sb := TStringList.Create;
  try
    totalServices := 0;
    for i := 0 to devices.Count - 1 do Inc(totalServices, TDeviceInfo(devices[i]).Services.Count);
    Add('{');
    Add('  "application": "PowerEyes",');
    Add('  "version": "' + PE_APP_VERSION + '",');
    Add('  "build": ' + IntToStr(PE_BUILD_NUMBER) + ',');
    Add('  "generatedAt": "' + IsoTime(generatedAt) + '",');
    Add('  "scanRange": ' + JsonEscape(targetDisplay) + ',');
    Add('  "deviceCount": ' + IntToStr(devices.Count) + ',');
    Add('  "serviceCount": ' + IntToStr(totalServices) + ',');
    Add('  "devices": [');
    for i := 0 to devices.Count - 1 do
    begin
      d := TDeviceInfo(devices[i]);
      if d.LatencyMs >= 0 then latency := IntToStr(d.LatencyMs) else latency := 'null';
      if d.TTL > 0 then ttl := IntToStr(d.TTL) else ttl := 'null';
      Add('    {');
      Add('      "ip": ' + JsonEscape(d.IP) + ',');
      Add('      "name": ' + JsonEscape(d.Name) + ',');
      Add('      "deviceType": ' + JsonEscape(d.DeviceType) + ',');
      Add('      "category": ' + JsonEscape(d.Category) + ',');
      Add('      "online": ' + BoolLower(d.IsOnline) + ',');
      Add('      "hostname": ' + JsonEscape(d.BestHostName) + ',');
      Add('      "netbiosName": ' + JsonEscape(d.NetBiosName) + ',');
      Add('      "workgroup": ' + JsonEscape(d.Workgroup) + ',');
      Add('      "mdnsName": ' + JsonEscape(d.MdnsName) + ',');
      Add('      "mac": ' + JsonEscape(d.MAC) + ',');
      Add('      "vendor": ' + JsonEscape(d.Vendor) + ',');
      Add('      "privateMac": ' + BoolLower(d.RandomizedMac) + ',');
      Add('      "operatingSystem": ' + JsonEscape(d.OS) + ',');
      Add('      "latencyMs": ' + latency + ',');
      Add('      "ttl": ' + ttl + ',');
      Add('      "isThisPc": ' + BoolLower(d.IsLocal) + ',');
      Add('      "isGateway": ' + BoolLower(d.IsGateway) + ',');
      Add('      "firstSeen": "' + IsoTime(d.FirstSeen) + '",');
      Add('      "lastSeen": "' + IsoTime(d.LastSeen) + '",');
      Add('      "sources": [' + JsonStringArray(d.Sources) + '],');
      Add('      "mdnsServiceTypes": [' + JsonStringArray(d.MdnsServiceTypes) + '],');
      Add('      "upnp": {');
      Add('        "friendlyName": ' + JsonEscape(d.UpnpFriendlyName) + ',');
      Add('        "manufacturer": ' + JsonEscape(d.UpnpManufacturer) + ',');
      Add('        "modelName": ' + JsonEscape(d.UpnpModel) + ',');
      Add('        "modelNumber": ' + JsonEscape(d.UpnpModelNumber) + ',');
      Add('        "deviceType": ' + JsonEscape(d.UpnpDeviceType) + ',');
      Add('        "server": ' + JsonEscape(d.UpnpServer));
      Add('      },');
      Add('      "http": {');
      Add('        "title": ' + JsonEscape(d.HttpTitle) + ',');
      Add('        "server": ' + JsonEscape(d.HttpServer));
      Add('      },');
      Add('      "services": [');
      for j := 0 to d.Services.Count - 1 do
      begin
        s := TPEServiceInfo(d.Services[j]);
        if j < d.Services.Count - 1 then idx := ',' else idx := '';
        Add('        { "port": ' + IntToStr(s.Port) + ', "protocol": ' + JsonEscape(s.Protocol) +
          ', "name": ' + JsonEscape(s.Name) + ', "banner": ' + JsonEscape(s.Banner) +
          ', "title": ' + JsonEscape(s.Title) + ', "web": ' + BoolLower(s.IsWeb) + ' }' + idx);
      end;
      Add('      ]');
      if i < devices.Count - 1 then Add('    },') else Add('    }');
    end;
    Add('  ]');
    Add('}');
    Result := sb.Text;
  finally
    sb.Free;
  end;
end;

function ColorHex(c: TColor): string;
begin
  Result := '#' + IntToHex(Byte(c and $FF), 2) + IntToHex(Byte((c shr 8) and $FF), 2) +
            IntToHex(Byte((c shr 16) and $FF), 2);
end;

function BuildHtml(devices: TDeviceList; const targetDisplay: string; generatedAt: TDateTime; durationMs: Int64): string;
var
  sb: TStringList;
  i, j, serviceCount, webCount, manufacturerCount: Integer;
  d: TDeviceInfo;
  s: TPEServiceInfo;
  catColor: TColor;
  hex: string;
  vendor, model, svcHtml: string;
  ordered: TList;
  procedure Add(const line: string);
  begin
    sb.Add(line);
  end;
  function Enc(const value: string): string;
  begin
    Result := HtmlEncode(value);
  end;
begin
  sb := TStringList.Create;
  ordered := TList.Create;
  try
    serviceCount := 0;
    webCount := 0;
    manufacturerCount := 0;
    for i := 0 to devices.Count - 1 do
    begin
      d := TDeviceInfo(devices[i]);
      Inc(serviceCount, d.Services.Count);
      if d.HasWebInterface then Inc(webCount);
      if (d.Vendor <> '') or (d.UpnpManufacturer <> '') then Inc(manufacturerCount);
    end;

    // Sort by numeric IP for the report.
    for i := 0 to devices.Count - 1 do ordered.Add(devices[i]);
    for i := 0 to ordered.Count - 2 do
      for j := i + 1 to ordered.Count - 1 do
        if IPToUInt(TDeviceInfo(ordered[j]).IP) < IPToUInt(TDeviceInfo(ordered[i]).IP) then
          ordered.Exchange(i, j);

    Add('<!DOCTYPE html>');
    Add('<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">');
    Add('<title>PowerEyes Network Inventory</title>');
    Add('<style>');
    Add(':root{--bg:#080d15;--panel:#0e1725;--panel2:#111d2f;--line:#1d2c41;--text:#e8f1fb;--dim:#8fa3bd;--accent:#30e3c5;--blue:#3aa8ff;}');
    Add('*{box-sizing:border-box}body{margin:0;background:radial-gradient(1200px 600px at 15% -10%,#10243a 0%,transparent 60%),var(--bg);color:var(--text);font-family:''Segoe UI'',system-ui,-apple-system,sans-serif;line-height:1.5}');
    Add('.wrap{max-width:1400px;margin:0 auto;padding:38px 28px 60px}');
    Add('.top{display:flex;align-items:center;gap:18px;margin-bottom:26px}.logo{width:58px;height:58px;border-radius:16px;background:linear-gradient(135deg,#0d1a2d,#122a44);border:1px solid #2d5775;display:flex;align-items:center;justify-content:center}');
    Add('.logo svg{width:38px;height:38px}h1{font-size:30px;margin:0;letter-spacing:-.5px;font-weight:650}h1 span{color:var(--accent)}.sub{color:var(--dim);font-size:13px;margin-top:3px}');
    Add('.meta{margin-left:auto;text-align:right;color:var(--dim);font-size:12.5px}.meta b{color:var(--text);font-weight:600}');
    Add('.cards{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:14px;margin-bottom:22px}.card{background:linear-gradient(180deg,var(--panel2),var(--panel));border:1px solid var(--line);border-radius:15px;padding:17px 19px}');
    Add('.card .k{font-size:11px;text-transform:uppercase;letter-spacing:1.2px;color:var(--dim);font-weight:600}.card .v{font-size:27px;font-weight:650;margin-top:5px;letter-spacing:-.5px}.card .v small{font-size:13px;color:var(--dim);font-weight:500;letter-spacing:0}');
    Add('.tablewrap{background:var(--panel);border:1px solid var(--line);border-radius:17px;overflow:hidden}table{width:100%;border-collapse:collapse;font-size:13px}th{text-align:left;padding:13px 15px;color:#93a9c4;font-size:10.5px;letter-spacing:1.1px;text-transform:uppercase;background:#0c1523;border-bottom:1px solid var(--line);white-space:nowrap}');
    Add('td{padding:14px 15px;border-bottom:1px solid #16233a;vertical-align:top}tr:last-child td{border-bottom:none}tr:hover td{background:#101c2e}.dev{font-weight:650;font-size:13.5px}.small{color:var(--dim);font-size:11.5px;margin-top:2px}.mono{font-family:Consolas,''SFMono-Regular'',monospace;font-size:12px}');
    Add('.pill{display:inline-block;padding:3px 9px;border-radius:20px;font-size:11px;font-weight:600;border:1px solid rgba(255,255,255,.13);white-space:nowrap}.svc{display:inline-block;background:#0b1626;border:1px solid #1e3350;border-radius:7px;padding:2px 7px;margin:1px 3px 1px 0;font-size:11px;color:#c4d5e9;white-space:nowrap}.svc b{color:var(--accent);font-family:Consolas,monospace;font-weight:600}.tag{display:inline-block;padding:1px 7px;border-radius:5px;background:rgba(48,227,197,.1);color:var(--accent);font-size:10.5px;font-weight:600;margin-right:4px}');
    Add('.foot{margin-top:22px;color:#667b95;font-size:11.5px;display:flex;justify-content:space-between;gap:20px;flex-wrap:wrap}.banner{padding:15px 19px;border-radius:14px;background:rgba(48,227,197,.06);border:1px solid rgba(48,227,197,.2);color:#b9e9e0;font-size:12.5px;margin-bottom:20px}');
    Add('@media(max-width:900px){.cards{grid-template-columns:repeat(2,1fr)}.tablewrap{overflow-x:auto}.meta{display:none}}@media print{body{background:#fff;color:#111}.wrap{padding:10px}.tablewrap,.card{background:#fff;border-color:#ddd}th{background:#f2f2f2;color:#333}td{border-color:#eee}}');
    Add('</style></head><body><div class="wrap">');
    Add('<div class="top"><div class="logo"><svg viewBox="0 0 48 48" fill="none"><path d="M5 24C11 15.5 17.5 11.5 24 11.5S37 15.5 43 24C37 32.5 30.5 36.5 24 36.5S11 32.5 5 24Z" fill="#eaf7ff"/><circle cx="24" cy="24" r="8.6" fill="url(#g)"/><circle cx="24" cy="24" r="4.2" fill="#061321"/><circle cx="21.2" cy="21.2" r="1.7" fill="#fff"/><defs><linearGradient id="g" x1="15" y1="15" x2="33" y2="33"><stop stop-color="#31ebcd"/><stop offset="1" stop-color="#2b8eff"/></linearGradient></defs></svg></div><div><h1>Power<span>Eyes</span> Network Inventory</h1><div class="sub">LAN discovery report · ' + Enc(targetDisplay) + '</div></div>');
    Add('<div class="meta">Generated <b>' + Stamp(generatedAt) + '</b><br>Scan time <b>' + SecondsText(durationMs) + ' s</b> · PowerEyes ' + PE_APP_VERSION + '</div></div>');
    Add('<div class="cards">');
    Add('<div class="card"><div class="k">Devices found</div><div class="v">' + IntToStr(devices.Count) + '</div></div>');
    Add('<div class="card"><div class="k">Open services</div><div class="v">' + IntToStr(serviceCount) + '</div></div>');
    Add('<div class="card"><div class="k">Web interfaces</div><div class="v">' + IntToStr(webCount) + '</div></div>');
    Add('<div class="card"><div class="k">Manufacturers identified</div><div class="v">' + IntToStr(manufacturerCount) + '</div></div>');
    Add('</div>');
    Add('<div class="banner">This snapshot lists devices that responded on the local network during the scan. Services were identified from open TCP ports, UPnP descriptions, mDNS records, DNS and NetBIOS names. Only scan networks you own or are authorized to assess.</div>');
    Add('<div class="tablewrap"><table><thead><tr><th>Device</th><th>Address</th><th>Type</th><th>Vendor / Model</th><th>Operating system</th><th>Open services</th></tr></thead><tbody>');
    for i := 0 to ordered.Count - 1 do
    begin
      d := TDeviceInfo(ordered[i]);
      catColor := ReportCategoryColor(d.Category);
      hex := ColorHex(catColor);
      vendor := d.Name;
      Add('<tr><td><div class="dev">' + Enc(vendor) + '</div><div class="small">' +
        IfStr(d.IsLocal, '<span class="tag">This PC</span>', '') +
        IfStr(d.IsGateway, '<span class="tag">Gateway</span>', '') +
        Enc(IfStr(d.BestHostName = '', '', d.BestHostName)) + '</div></td>');
      Add('<td><div class="mono">' + d.IP + '</div><div class="mono small">' +
        Enc(IfStr(d.MAC = '', '—', d.MAC)) + '</div></td>');
      Add('<td><span class="pill" style="color:' + hex + ';border-color:' + hex + '55;background:' + hex +
        '14">' + Enc(d.DeviceType) + '</span><div class="small">' + Enc(d.Category) + '</div></td>');
      if d.Vendor <> '' then vendor := d.Vendor
      else if d.UpnpManufacturer <> '' then vendor := d.UpnpManufacturer + ' (UPnP)'
      else if d.RandomizedMac then vendor := 'Private / randomized MAC'
      else vendor := 'Unknown';
      model := Trim(d.UpnpModel + ' ' + d.UpnpModelNumber);
      Add('<td>' + Enc(vendor) + IfStr(model <> '', '<div class="small">' + Enc(model) + '</div>', '') + '</td>');
      Add('<td>' + Enc(IfStr(d.OS = '', 'Not identified', d.OS)) +
        IfStr(d.HttpTitle <> '', '<div class="small">' + Enc(d.HttpTitle) + '</div>', '') + '</td>');
      Add('<td>');
      if d.Services.Count = 0 then Add('<span class="small">None detected</span>');
      svcHtml := '';
      for j := 0 to d.Services.Count - 1 do
      begin
        s := TPEServiceInfo(d.Services[j]);
        svcHtml := svcHtml + '<span class="svc"><b>' + IntToStr(s.Port) + '</b> ' + Enc(s.Name) + '</span>';
      end;
      Add(svcHtml + '</td></tr>');
    end;
    Add('</tbody></table></div>');
    Add('<div class="foot"><div>Generated by <b>PowerEyes ' + PE_APP_VERSION + '</b> · LAN discovery for Windows and Linux</div><div>Vendor data: IEEE Registration Authority public OUI registry</div></div>');
    Add('</div></body></html>');
    Result := sb.Text;
  finally
    ordered.Free;
    sb.Free;
  end;
end;

procedure SaveExport(const path: string; devices: TDeviceList; const targetDisplay: string;
  generatedAt: TDateTime; durationMs: Int64);
var
  ext, content: string;
  fs: TFileStream;
  bom: array[0..2] of Byte;
  dir: string;
begin
  ext := LowerCase(ExtractFileExt(path));
  if ext = '.json' then content := BuildJson(devices, targetDisplay, generatedAt)
  else if (ext = '.html') or (ext = '.htm') then content := BuildHtml(devices, targetDisplay, generatedAt, durationMs)
  else content := BuildCsv(devices);
  dir := ExtractFileDir(path);
  if dir <> '' then ForceDirectories(dir);
  fs := TFileStream.Create(path, fmCreate);
  try
    if ext = '.csv' then
    begin
      bom[0] := $EF; bom[1] := $BB; bom[2] := $BF;
      fs.WriteBuffer(bom[0], 3);
    end;
    if Length(content) > 0 then fs.WriteBuffer(content[1], Length(content));
  finally
    fs.Free;
  end;
end;

end.
