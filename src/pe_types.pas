unit pe_types;
{ PowerEyes-Lazarus core data types, network helpers and scan target parsing. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Math, DateUtils, LCLType, SyncObjs;

const
  PE_APP_NAME = 'PowerEyes';
  PE_APP_VERSION = '1.2';
  PE_BUILD_NUMBER = 30;
  PE_MAX_HOSTS = 4096;
  PE_CATEGORIES: array[0..6] of string =
    ('All', 'Computers', 'Mobile', 'Media', 'Network', 'Smart Home', 'Other');

type
  TPEServiceInfo = class
  public
    Port: Integer;
    Protocol: string;
    Name: string;
    Banner: string;
    Title: string;
    IsWeb: Boolean;
    Scheme: string;
    constructor Create;
    function Clone: TPEServiceInfo;
    function Url(const IP: string): string;
  end;

  TDeviceInfo = class
  public
    IP: string;
    MAC: string;
    Vendor: string;
    Hostname: string;
    NetBiosName: string;
    Workgroup: string;
    MdnsName: string;
    MdnsFriendlyName: string;
    MdnsModel: string;
    UpnpFriendlyName: string;
    UpnpManufacturer: string;
    UpnpModel: string;
    UpnpModelNumber: string;
    UpnpDeviceType: string;
    UpnpPresentationUrl: string;
    UpnpServer: string;
    HttpTitle: string;
    HttpServer: string;
    SnmpDescr: string;
    SnmpName: string;
    TTL: Integer;
    LatencyMs: Integer;
    IsGateway: Boolean;
    IsLocal: Boolean;
    IsOnline: Boolean;
    RandomizedMac: Boolean;
    MdnsResponder: Boolean;
    Name: string;
    DeviceType: string;
    Category: string;
    OS: string;
    Services: TList;
    MdnsServiceTypes: TStringList;
    Sources: TStringList;
    FirstSeen: TDateTime;
    LastSeen: TDateTime;
    constructor Create;
    destructor Destroy; override;
    function Clone: TDeviceInfo;
    procedure AssignFrom(src: TDeviceInfo);
    function BestHostName: string;
    function OpenTcpPortCount: Integer;
    function HasWebInterface: Boolean;
    function PrimaryWebService: TPEServiceInfo;
    function AddressText: string;
    function Subtitle: string;
    procedure AddSource(const value: string);
    procedure UpsertService(svc: TPEServiceInfo);
    procedure SortServices;
  end;

  TDeviceList = class(TList)
  public
    destructor Destroy; override;
    procedure ClearAndFree;
    procedure AddDevice(d: TDeviceInfo);
    function FindByIP(const ip: string): TDeviceInfo;
  end;

  TScanOptions = class
  public
    DeepScan: Boolean;
    ResolveNames: Boolean;
    UpnpDiscovery: Boolean;
    IncludeLocal: Boolean;
    MaxHosts: Integer;
    constructor Create;
  end;

  TAdapterInfo = class
  public
    Id: string;
    Name: string;
    Description: string;
    Ipv4: string;
    PrefixLength: Integer;
    Mask: string;
    Gateway: string;
    Mac: string;
    TypeLabel: string;
    IsWireless: Boolean;
    IsUp: Boolean;
    SpeedMbps: Int64;
    function Cidr: string;
    function LabelText: string;
  end;

  TAdapterList = class(TList)
  public
    destructor Destroy; override;
    procedure ClearAndFree;
  end;

  TScanTarget = class
  public
    Adapter: TAdapterInfo;
    StartIp: string;
    EndIp: string;
    Display: string;
    RangeText: string;
    Addresses: TStringList;
    IsCidr: Boolean;
    PrefixLength: Integer;
    constructor Create;
    destructor Destroy; override;
    function HostCount: Integer;
  end;

  TScanEventKind = (ekPhase, ekHostProgress, ekDeviceFound, ekDeviceUpdated, ekLog, ekCompleted);

  TScanEvent = class
  public
    Kind: TScanEventKind;
    IP: string;
    Device: TDeviceInfo;
    Phase: string;
    PhaseIndex: Integer;
    Completed: Integer;
    Total: Integer;
    OverallPercent: Integer;
    DevicesFound: Integer;
    ServiceCount: Integer;
    Message: string;
    Cancelled: Boolean;
    ElapsedMs: Int64;
    TargetDisplay: string;
    constructor Create;
    destructor Destroy; override;
  end;

  TScanResult = class
  public
    Devices: TDeviceList;
    DurationMs: Int64;
    Cancelled: Boolean;
    ServiceCount: Integer;
    TargetDisplay: string;
    StartedAt: TDateTime;
    FinishedAt: TDateTime;
    constructor Create;
    destructor Destroy; override;
  end;

  TPECancelToken = class
  private
    FCancelled: LongInt;
  public
    constructor Create;
    procedure Cancel;
    function IsCancelled: Boolean;
  end;

  TScanEventQueue = class
  private
    FList: TList;
    FLock: TCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Push(ev: TScanEvent);
    function Pop: TScanEvent;
    function Count: Integer;
  end;

function PEVersionText: string;
function PEVersionFull: string;
function C(r, g, b: Byte): TColorRef;
function ParseIPv4(const text: string; out value: LongWord): Boolean;
function IPToUInt(const ip: string): LongWord;
function UIntToIP(value: LongWord): string;
function MacFromBytes(const bytes: array of Byte): string;
function NormalizeMac(const mac: string): string;
function IsLocallyAdministered(const mac: string): Boolean;
function IsMulticastMac(const mac: string): Boolean;
function PrefixFromMask(mask: LongWord): Integer;
function PrefixToMask(prefix: Integer): LongWord;
function MaskToText(prefix: Integer): string;
function TryHexByte(const text: string; out value: Byte): Boolean;
function DefaultRangeForAdapter(adapter: TAdapterInfo): string;
function CategoryColorName(const category: string): string;
function ServiceProtocolText(svc: TPEServiceInfo): string;
function ShortDeviceType(const urn: string): string;
function JsonEscape(const value: string): string;
function HtmlEncode(const value: string): string;
function FindServiceByPort(device: TDeviceInfo; port: Integer): TPEServiceInfo;

type
  TRangeParser = class
  public
    class function Parse(const text: string; adapter: TAdapterInfo; out error: string): TScanTarget;
  end;

implementation

function SplitNonEmpty(const s: string; delim: Char): TStringArray;
var
  i, startPos, n: Integer;
  part: string;
begin
  Result := nil;
  n := 0;
  startPos := 1;
  SetLength(Result, 0);
  for i := 1 to Length(s) + 1 do
  begin
    if (i > Length(s)) or (s[i] = delim) then
    begin
      part := Copy(s, startPos, i - startPos);
      if part <> '' then
      begin
        SetLength(Result, n + 1);
        Result[n] := part;
        Inc(n);
      end;
      startPos := i + 1;
    end;
  end;
end;

{ ------------------------------------------------------------------ helpers }

function PEVersionText: string;
begin
  Result := PE_APP_VERSION;
end;

function PEVersionFull: string;
begin
  Result := PE_APP_VERSION + ' (build ' + IntToStr(PE_BUILD_NUMBER) + ')';
end;

function C(r, g, b: Byte): TColorRef;
begin
  Result := TColorRef(r or (g shl 8) or (b shl 16));
end;

function ParseIPv4(const text: string; out value: LongWord): Boolean;
var
  s, part: string;
  i, dots, n, v, startIdx: Integer;
  octets: array[0..3] of Byte;
  p: Integer;
begin
  Result := False;
  value := 0;
  s := Trim(text);
  if s = '' then Exit;
  dots := 0;
  for i := 1 to Length(s) do
    if s[i] = '.' then Inc(dots);
  if dots <> 3 then Exit;
  startIdx := 1;
  p := 0;
  for i := 1 to Length(s) + 1 do
  begin
    if (i > Length(s)) or (s[i] = '.') then
    begin
      part := Copy(s, startIdx, i - startIdx);
      if part = '' then Exit;
      if Length(part) > 3 then Exit;
      for n := 1 to Length(part) do
        if not (part[n] in ['0'..'9']) then Exit;
      v := StrToIntDef(part, -1);
      if (v < 0) or (v > 255) then Exit;
      if p > 3 then Exit;
      octets[p] := Byte(v);
      Inc(p);
      startIdx := i + 1;
    end;
  end;
  if p <> 4 then Exit;
  value := (LongWord(octets[0]) shl 24) or (LongWord(octets[1]) shl 16) or
           (LongWord(octets[2]) shl 8) or LongWord(octets[3]);
  Result := True;
end;

function IPToUInt(const ip: string): LongWord;
begin
  if not ParseIPv4(ip, Result) then Result := 0;
end;

function UIntToIP(value: LongWord): string;
begin
  Result := IntToStr((value shr 24) and $FF) + '.' + IntToStr((value shr 16) and $FF) + '.' +
            IntToStr((value shr 8) and $FF) + '.' + IntToStr(value and $FF);
end;

function MacFromBytes(const bytes: array of Byte): string;
begin
  if Length(bytes) < 6 then Exit('');
  Result := Format('%.2X:%.2X:%.2X:%.2X:%.2X:%.2X',
    [bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5]]);
end;

function NormalizeMac(const mac: string): string;
var
  hex: string;
  i: Integer;
  ch: Char;
begin
  if mac = '' then Exit('');
  hex := '';
  for i := 1 to Length(mac) do
  begin
    ch := UpCase(mac[i]);
    if ch in ['0'..'9', 'A'..'F'] then hex := hex + ch;
  end;
  if Length(hex) <> 12 then Exit(UpperCase(mac));
  Result := Copy(hex, 1, 2) + ':' + Copy(hex, 3, 2) + ':' + Copy(hex, 5, 2) + ':' +
            Copy(hex, 7, 2) + ':' + Copy(hex, 9, 2) + ':' + Copy(hex, 11, 2);
end;

function TryHexByte(const text: string; out value: Byte): Boolean;
var
  v: Integer;
begin
  Result := TryStrToInt('$' + Trim(text), v) and (v >= 0) and (v <= 255);
  if Result then value := Byte(v) else value := 0;
end;

function IsLocallyAdministered(const mac: string): Boolean;
var
  v: Byte;
begin
  Result := (Length(mac) >= 2) and TryHexByte(Copy(mac, 1, 2), v) and ((v and $02) <> 0);
end;

function IsMulticastMac(const mac: string): Boolean;
var
  v: Byte;
begin
  Result := (Length(mac) >= 2) and TryHexByte(Copy(mac, 1, 2), v) and ((v and $01) <> 0);
end;

function PrefixFromMask(mask: LongWord): Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to 31 do
    if (mask and (LongWord(1) shl i)) <> 0 then Inc(Result);
end;

function PrefixToMask(prefix: Integer): LongWord;
begin
  if prefix <= 0 then Exit(0);
  if prefix >= 32 then Exit($FFFFFFFF);
  Result := $FFFFFFFF shl (32 - prefix);
end;

function MaskToText(prefix: Integer): string;
begin
  Result := UIntToIP(PrefixToMask(prefix));
end;

function DefaultRangeForAdapter(adapter: TAdapterInfo): string;
var
  ip, mask, network: LongWord;
begin
  Result := '';
  if adapter = nil then Exit;
  ip := IPToUInt(adapter.Ipv4);
  mask := PrefixToMask(adapter.PrefixLength);
  network := ip and mask;
  if adapter.PrefixLength >= 20 then
    Result := UIntToIP(network) + '/' + IntToStr(adapter.PrefixLength)
  else
    Result := UIntToIP(network + 1) + '-' + UIntToIP(network + 1 + 1023);
end;

function JsonEscape(const value: string): string;
var
  i: Integer;
  ch: Char;
begin
  Result := '"';
  for i := 1 to Length(value) do
  begin
    ch := value[i];
    if ch = '"' then Result := Result + '\"'
    else if ch = '\' then Result := Result + '\\'
    else if ch = #8 then Result := Result + '\b'
    else if ch = #12 then Result := Result + '\f'
    else if ch = #10 then Result := Result + '\n'
    else if ch = #13 then Result := Result + '\r'
    else if ch = #9 then Result := Result + '\t'
    else if Ord(ch) < 32 then Result := Result + '\u' + LowerCase(IntToHex(Ord(ch), 4))
    else Result := Result + ch;
  end;
  Result := Result + '"';
end;

function HtmlEncode(const value: string): string;
begin
  Result := StringReplace(value, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

function CategoryColorName(const category: string): string;
begin
  if category = 'Computers' then Result := 'blue'
  else if category = 'Mobile' then Result := 'violet'
  else if category = 'Media' then Result := 'pink'
  else if category = 'Network' then Result := 'accent'
  else if category = 'Smart Home' then Result := 'amber'
  else Result := 'muted';
end;

function ServiceProtocolText(svc: TPEServiceInfo): string;
begin
  if svc = nil then Exit('tcp');
  if svc.Protocol = 'mdns' then Result := 'mdns'
  else if svc.Protocol = 'upnp' then Result := 'upnp'
  else Result := 'tcp';
end;

function ShortDeviceType(const urn: string): string;
var
  parts: TStringArray;
begin
  Result := '';
  if urn = '' then Exit;
  parts := SplitNonEmpty(urn, ':');
  if Length(parts) >= 2 then
    Result := parts[High(parts) - 1] + '  ·  v' + parts[High(parts)]
  else if Length(parts) = 1 then
    Result := parts[0];
end;

function FindServiceByPort(device: TDeviceInfo; port: Integer): TPEServiceInfo;
var
  i: Integer;
begin
  Result := nil;
  if device = nil then Exit;
  for i := 0 to device.Services.Count - 1 do
    if TPEServiceInfo(device.Services[i]).Port = port then Exit(TPEServiceInfo(device.Services[i]));
end;

{ ------------------------------------------------------------- TPEServiceInfo }

constructor TPEServiceInfo.Create;
begin
  inherited Create;
  Protocol := 'tcp';
  Scheme := 'http';
end;

function TPEServiceInfo.Clone: TPEServiceInfo;
begin
  Result := TPEServiceInfo.Create;
  Result.Port := Port;
  Result.Protocol := Protocol;
  Result.Name := Name;
  Result.Banner := Banner;
  Result.Title := Title;
  Result.IsWeb := IsWeb;
  Result.Scheme := Scheme;
end;

function TPEServiceInfo.Url(const IP: string): string;
var
  defaultPort: Boolean;
begin
  defaultPort := ((Scheme = 'https') and (Port = 443)) or ((Scheme = 'http') and (Port = 80));
  Result := Scheme + '://' + IP;
  if not defaultPort then Result := Result + ':' + IntToStr(Port);
  Result := Result + '/';
end;

{ -------------------------------------------------------------- TDeviceInfo }

constructor TDeviceInfo.Create;
begin
  inherited Create;
  IP := '';
  MAC := '';
  Vendor := '';
  Hostname := '';
  NetBiosName := '';
  Workgroup := '';
  MdnsName := '';
  MdnsFriendlyName := '';
  MdnsModel := '';
  UpnpFriendlyName := '';
  UpnpManufacturer := '';
  UpnpModel := '';
  UpnpModelNumber := '';
  UpnpDeviceType := '';
  UpnpPresentationUrl := '';
  UpnpServer := '';
  HttpTitle := '';
  HttpServer := '';
  SnmpDescr := '';
  SnmpName := '';
  TTL := -1;
  LatencyMs := -1;
  IsGateway := False;
  IsLocal := False;
  IsOnline := True;
  RandomizedMac := False;
  MdnsResponder := False;
  Name := '';
  DeviceType := 'Unknown Device';
  Category := 'Other';
  OS := '';
  Services := TList.Create;
  MdnsServiceTypes := TStringList.Create;
  MdnsServiceTypes.CaseSensitive := False;
  MdnsServiceTypes.Sorted := False;
  MdnsServiceTypes.Duplicates := dupIgnore;
  Sources := TStringList.Create;
  Sources.CaseSensitive := False;
  FirstSeen := 0;
  LastSeen := 0;
end;

destructor TDeviceInfo.Destroy;
var
  i: Integer;
begin
  if Services <> nil then
  begin
    for i := 0 to Services.Count - 1 do TObject(Services[i]).Free;
    Services.Free;
  end;
  MdnsServiceTypes.Free;
  Sources.Free;
  inherited Destroy;
end;

function TDeviceInfo.Clone: TDeviceInfo;
var
  i: Integer;
  s: TPEServiceInfo;
begin
  Result := TDeviceInfo.Create;
  Result.IP := IP;
  Result.MAC := MAC;
  Result.Vendor := Vendor;
  Result.Hostname := Hostname;
  Result.NetBiosName := NetBiosName;
  Result.Workgroup := Workgroup;
  Result.MdnsName := MdnsName;
  Result.MdnsFriendlyName := MdnsFriendlyName;
  Result.MdnsModel := MdnsModel;
  Result.UpnpFriendlyName := UpnpFriendlyName;
  Result.UpnpManufacturer := UpnpManufacturer;
  Result.UpnpModel := UpnpModel;
  Result.UpnpModelNumber := UpnpModelNumber;
  Result.UpnpDeviceType := UpnpDeviceType;
  Result.UpnpPresentationUrl := UpnpPresentationUrl;
  Result.UpnpServer := UpnpServer;
  Result.HttpTitle := HttpTitle;
  Result.HttpServer := HttpServer;
  Result.SnmpDescr := SnmpDescr;
  Result.SnmpName := SnmpName;
  Result.TTL := TTL;
  Result.LatencyMs := LatencyMs;
  Result.IsGateway := IsGateway;
  Result.IsLocal := IsLocal;
  Result.IsOnline := IsOnline;
  Result.RandomizedMac := RandomizedMac;
  Result.MdnsResponder := MdnsResponder;
  Result.Name := Name;
  Result.DeviceType := DeviceType;
  Result.Category := Category;
  Result.OS := OS;
  for i := 0 to Services.Count - 1 do
  begin
    s := TPEServiceInfo(Services[i]);
    Result.Services.Add(s.Clone);
  end;
  Result.MdnsServiceTypes.Assign(MdnsServiceTypes);
  Result.Sources.Assign(Sources);
  Result.FirstSeen := FirstSeen;
  Result.LastSeen := LastSeen;
end;

procedure TDeviceInfo.AssignFrom(src: TDeviceInfo);
var
  i: Integer;
begin
  if (src = nil) or (src = Self) then Exit;
  IP := src.IP;
  MAC := src.MAC;
  Vendor := src.Vendor;
  Hostname := src.Hostname;
  NetBiosName := src.NetBiosName;
  Workgroup := src.Workgroup;
  MdnsName := src.MdnsName;
  MdnsFriendlyName := src.MdnsFriendlyName;
  MdnsModel := src.MdnsModel;
  UpnpFriendlyName := src.UpnpFriendlyName;
  UpnpManufacturer := src.UpnpManufacturer;
  UpnpModel := src.UpnpModel;
  UpnpModelNumber := src.UpnpModelNumber;
  UpnpDeviceType := src.UpnpDeviceType;
  UpnpPresentationUrl := src.UpnpPresentationUrl;
  UpnpServer := src.UpnpServer;
  HttpTitle := src.HttpTitle;
  HttpServer := src.HttpServer;
  SnmpDescr := src.SnmpDescr;
  SnmpName := src.SnmpName;
  TTL := src.TTL;
  LatencyMs := src.LatencyMs;
  IsGateway := src.IsGateway;
  IsLocal := src.IsLocal;
  IsOnline := src.IsOnline;
  RandomizedMac := src.RandomizedMac;
  MdnsResponder := src.MdnsResponder;
  Name := src.Name;
  DeviceType := src.DeviceType;
  Category := src.Category;
  OS := src.OS;
  for i := 0 to Services.Count - 1 do TObject(Services[i]).Free;
  Services.Clear;
  for i := 0 to src.Services.Count - 1 do
    Services.Add(TPEServiceInfo(src.Services[i]).Clone);
  MdnsServiceTypes.Assign(src.MdnsServiceTypes);
  Sources.Assign(src.Sources);
  FirstSeen := src.FirstSeen;
  LastSeen := src.LastSeen;
end;

function TDeviceInfo.BestHostName: string;
begin
  if Hostname <> '' then Exit(Hostname);
  if NetBiosName <> '' then Exit(NetBiosName);
  if MdnsName <> '' then Exit(MdnsName);
  if UpnpFriendlyName <> '' then Exit(UpnpFriendlyName);
  Result := '';
end;

function TDeviceInfo.OpenTcpPortCount: Integer;
var
  i: Integer;
  s: TPEServiceInfo;
begin
  Result := 0;
  for i := 0 to Services.Count - 1 do
  begin
    s := TPEServiceInfo(Services[i]);
    if (s.Protocol = 'tcp') or (s.Protocol = 'upnp') then Inc(Result);
  end;
end;

function TDeviceInfo.HasWebInterface: Boolean;
begin
  Result := PrimaryWebService <> nil;
end;

function TDeviceInfo.PrimaryWebService: TPEServiceInfo;
var
  i, score, bestScore: Integer;
  s: TPEServiceInfo;
begin
  Result := nil;
  bestScore := MaxInt;
  for i := 0 to Services.Count - 1 do
  begin
    s := TPEServiceInfo(Services[i]);
    if not s.IsWeb then Continue;
    if (s.Port = 80) or (s.Port = 443) or (s.Port = 5000) or (s.Port = 8080) then score := 0
    else score := 1;
    if (score < bestScore) or ((score = bestScore) and ((Result = nil) or (s.Port < Result.Port))) then
    begin
      bestScore := score;
      Result := s;
    end;
  end;
end;

function TDeviceInfo.AddressText: string;
begin
  if IsGateway then Result := 'Gateway'
  else if IsLocal then Result := 'This PC'
  else Result := '';
end;

function TDeviceInfo.Subtitle: string;
var
  parts: string;
begin
  parts := '';
  if IsLocal then parts := 'This PC'
  else if IsGateway then parts := 'Gateway';
  if Vendor <> '' then
  begin
    if parts <> '' then parts := parts + '  ·  ';
    parts := parts + Vendor;
  end
  else if RandomizedMac then
  begin
    if parts <> '' then parts := parts + '  ·  ';
    parts := parts + 'Randomized MAC';
  end;
  if parts = '' then parts := 'Unknown vendor';
  Result := parts;
end;

procedure TDeviceInfo.AddSource(const value: string);
begin
  if (value <> '') and (Sources.IndexOf(value) < 0) then Sources.Add(value);
end;

procedure TDeviceInfo.UpsertService(svc: TPEServiceInfo);
var
  i: Integer;
  existing: TPEServiceInfo;
begin
  if (svc = nil) or (svc.Port <= 0) then Exit;
  existing := nil;
  for i := 0 to Services.Count - 1 do
  begin
    existing := TPEServiceInfo(Services[i]);
    if (existing.Port = svc.Port) and (existing.Protocol = svc.Protocol) then Break;
    existing := nil;
  end;
  if existing = nil then
  begin
    Services.Add(svc);
    SortServices;
    Exit;
  end;
  if (existing.Name = '') and (svc.Name <> '') then existing.Name := svc.Name;
  if (existing.Banner = '') and (svc.Banner <> '') then existing.Banner := svc.Banner;
  if (existing.Title = '') and (svc.Title <> '') then existing.Title := svc.Title;
  if (not existing.IsWeb) and svc.IsWeb then
  begin
    existing.IsWeb := True;
    existing.Scheme := svc.Scheme;
  end;
end;

function CompareServiceItems(Item1, Item2: Pointer): Integer;
var
  a, b: TPEServiceInfo;
begin
  a := TPEServiceInfo(Item1);
  b := TPEServiceInfo(Item2);
  if a.Port < b.Port then Result := -1
  else if a.Port > b.Port then Result := 1
  else if a.Protocol < b.Protocol then Result := -1
  else if a.Protocol > b.Protocol then Result := 1
  else Result := 0;
end;

procedure TDeviceInfo.SortServices;
begin
  Services.Sort(@CompareServiceItems);
end;

{ -------------------------------------------------------------- TDeviceList }

destructor TDeviceList.Destroy;
begin
  ClearAndFree;
  inherited Destroy;
end;

procedure TDeviceList.ClearAndFree;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do TObject(Items[i]).Free;
  Clear;
end;

procedure TDeviceList.AddDevice(d: TDeviceInfo);
begin
  if d <> nil then Add(d);
end;

function TDeviceList.FindByIP(const ip: string): TDeviceInfo;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to Count - 1 do
    if SameText(TDeviceInfo(Items[i]).IP, ip) then Exit(TDeviceInfo(Items[i]));
end;

{ --------------------------------------------------------------- TScanOptions }

constructor TScanOptions.Create;
begin
  inherited Create;
  DeepScan := True;
  ResolveNames := True;
  UpnpDiscovery := True;
  IncludeLocal := True;
  MaxHosts := PE_MAX_HOSTS;
end;

{ --------------------------------------------------------------- TAdapterInfo }

function TAdapterInfo.Cidr: string;
var
  ip, m: LongWord;
begin
  ip := IPToUInt(Ipv4);
  m := PrefixToMask(PrefixLength);
  Result := UIntToIP(ip and m) + '/' + IntToStr(PrefixLength);
end;

function TAdapterInfo.LabelText: string;
begin
  Result := Name + '  ·  ' + Ipv4 + '/' + IntToStr(PrefixLength);
end;

destructor TAdapterList.Destroy;
begin
  ClearAndFree;
  inherited Destroy;
end;

procedure TAdapterList.ClearAndFree;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do TObject(Items[i]).Free;
  Clear;
end;

{ ---------------------------------------------------------------- TScanTarget }

constructor TScanTarget.Create;
begin
  inherited Create;
  Addresses := TStringList.Create;
end;

destructor TScanTarget.Destroy;
begin
  Addresses.Free;
  inherited Destroy;
end;

function TScanTarget.HostCount: Integer;
begin
  Result := Addresses.Count;
end;

{ ---------------------------------------------------------------- TScanEvent }

constructor TScanEvent.Create;
begin
  inherited Create;
  Kind := ekLog;
end;

destructor TScanEvent.Destroy;
begin
  Device.Free;
  inherited Destroy;
end;

{ --------------------------------------------------------------- TScanResult }

constructor TScanResult.Create;
begin
  inherited Create;
  Devices := TDeviceList.Create;
end;

destructor TScanResult.Destroy;
begin
  Devices.Free;
  inherited Destroy;
end;

{ ---------------------------------------------------------------- cancel token }

constructor TPECancelToken.Create;
begin
  inherited Create;
  FCancelled := 0;
end;

procedure TPECancelToken.Cancel;
begin
  FCancelled := 1;
end;

function TPECancelToken.IsCancelled: Boolean;
begin
  Result := FCancelled <> 0;
end;

{ ------------------------------------------------------------- event queue }

constructor TScanEventQueue.Create;
begin
  inherited Create;
  FList := TList.Create;
  FLock := TCriticalSection.Create;
end;

destructor TScanEventQueue.Destroy;
var
  i: Integer;
begin
  for i := 0 to FList.Count - 1 do TObject(FList[i]).Free;
  FList.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TScanEventQueue.Push(ev: TScanEvent);
begin
  if ev = nil then Exit;
  FLock.Enter;
  try
    FList.Add(ev);
  finally
    FLock.Leave;
  end;
end;

function TScanEventQueue.Pop: TScanEvent;
begin
  Result := nil;
  FLock.Enter;
  try
    if FList.Count > 0 then
    begin
      Result := TScanEvent(FList[0]);
      FList.Delete(0);
    end;
  finally
    FLock.Leave;
  end;
end;

function TScanEventQueue.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FList.Count;
  finally
    FLock.Leave;
  end;
end;

{ ---------------------------------------------------------------- TRangeParser }

class function TRangeParser.Parse(const text: string; adapter: TAdapterInfo; out error: string): TScanTarget;
var
  input: string;
  adapterIp, mask, network, broadcast: LongWord;
  startIp, endIp, v, cidrMask, cidrBase, prefixMask: LongWord;
  prefix, p, slashCount, count, i: Integer;
  parts: TStringArray;
  right: string;
  isCidr: Boolean;
  lastOctet, idx: Integer;
  firstByte: Byte;
  ipVal: LongWord;
  target: TScanTarget;
  sb: LongWord;

  function Fail(const msg: string): TScanTarget;
  begin
    error := msg;
    Result := nil;
  end;

begin
  error := '';
  Result := nil;
  if adapter = nil then
  begin
    error := 'No active network adapter.';
    Exit;
  end;
  input := Trim(text);
  input := StringReplace(input, #$E2#$80#$93, '-', [rfReplaceAll]);
  input := StringReplace(input, #$E2#$80#$94, '-', [rfReplaceAll]);
  if input = '' then input := adapter.Cidr;
  if not ParseIPv4(adapter.Ipv4, adapterIp) then
  begin
    error := 'No active network adapter.';
    Exit;
  end;
  mask := PrefixToMask(adapter.PrefixLength);
  network := adapterIp and mask;
  broadcast := network or (not mask);
  prefixMask := mask;
  isCidr := False;
  prefix := adapter.PrefixLength;
  startIp := 0;
  endIp := 0;

  if Pos('/', input) > 0 then
  begin
    slashCount := 0;
    for i := 1 to Length(input) do if input[i] = '/' then Inc(slashCount);
    parts := SplitNonEmpty(input, '/');
    if (slashCount <> 1) or (Length(parts) <> 2) then
    begin
      Exit(Fail('Use CIDR, e.g. 192.168.1.0/24.'));
    end;
    if not ParseIPv4(Trim(parts[0]), ipVal) then Exit(Fail('That IP address is not valid.'));
    if not TryStrToInt(Trim(parts[1]), prefix) or (prefix < 0) or (prefix > 32) then
      Exit(Fail('CIDR prefix must be 0–32.'));
    if prefix < adapter.PrefixLength then
      Exit(Fail('Stay inside ' + adapter.Cidr + '.'));
    if prefix = 0 then cidrMask := 0
    else if prefix >= 32 then cidrMask := $FFFFFFFF
    else cidrMask := $FFFFFFFF shl (32 - prefix);
    cidrBase := ipVal and cidrMask;
    if prefix < 31 then
    begin
      startIp := cidrBase + 1;
      endIp := (cidrBase or (not cidrMask)) - 1;
    end
    else if prefix = 31 then
    begin
      startIp := cidrBase;
      endIp := cidrBase + 1;
    end
    else
    begin
      startIp := cidrBase;
      endIp := cidrBase;
    end;
    isCidr := True;
    if ((startIp and mask) <> network) or ((endIp and mask) <> network) or (startIp > endIp) then
    begin
      if prefix < 31 then Exit(Fail('Subnet does not align with adapter.'));
    end;
  end
  else if Pos('-', input) > 0 then
  begin
    // Replace hyphen separators with a sentinel; split manually at the first '-'.
    p := Pos('-', input);
    parts := SplitNonEmpty(input, '-');
    if (Length(parts) <> 2) or (Pos('-', Copy(input, p + 1, MaxInt)) > 0) then
      Exit(Fail('Example range: 192.168.1.1-254.'));
    if not ParseIPv4(Trim(parts[0]), startIp) then Exit(Fail('Enter a valid IPv4 address.'));
    right := Trim(parts[1]);
    if Pos('.', right) = 0 then
    begin
      if right = '' then Exit(Fail('Range end is missing.'));
      if not TryStrToInt(right, lastOctet) or (lastOctet < 0) or (lastOctet > 255) then
        Exit(Fail('End must be an IP or 0–255.'));
      sb := startIp;
      firstByte := Byte(lastOctet);
      endIp := (sb and $FFFFFF00) or LongWord(firstByte);
    end
    else
    begin
      if not ParseIPv4(right, endIp) then Exit(Fail('Enter a valid IPv4 address.'));
    end;
    if startIp > endIp then Exit(Fail('Start must not be after end.'));
  end
  else
  begin
    if not ParseIPv4(input, startIp) then Exit(Fail('Enter a valid IPv4 address.'));
    endIp := startIp;
  end;

  if (startIp < network) or (endIp > broadcast) then
    Exit(Fail('Enter addresses inside ' + adapter.Cidr + '.'));

  if Int64(endIp) - Int64(startIp) + 1 > PE_MAX_HOSTS then
    Exit(Fail('Too large — maximum 4,096 addresses.'));

  target := TScanTarget.Create;
  try
    target.Adapter := adapter;
    target.IsCidr := isCidr;
    if isCidr then target.PrefixLength := prefix else target.PrefixLength := adapter.PrefixLength;
    v := startIp;
    while True do
    begin
      if ((v = network) and (adapter.PrefixLength < 31)) or
         ((v = broadcast) and (adapter.PrefixLength < 31)) or
         (v = 0) or (v = $FFFFFFFF) then
      begin
        if v = endIp then Break;
        Inc(v);
        Continue;
      end;
      target.Addresses.Add(UIntToIP(v));
      if v = endIp then Break;
      Inc(v);
    end;
    if target.Addresses.Count = 0 then
    begin
      target.Free;
      Exit(Fail('No usable hosts in that range.'));
    end;
    target.StartIp := target.Addresses[0];
    target.EndIp := target.Addresses[target.Addresses.Count - 1];
    if isCidr then
    begin
      if prefix < 31 then cidrBase := startIp - 1 else cidrBase := startIp;
      if prefix = 0 then cidrMask := 0
      else if prefix >= 32 then cidrMask := $FFFFFFFF
      else cidrMask := $FFFFFFFF shl (32 - prefix);
      target.Display := UIntToIP(cidrBase and cidrMask) + '/' + IntToStr(prefix);
      target.RangeText := target.Display;
    end
    else if startIp = endIp then
    begin
      target.Display := UIntToIP(startIp);
      target.RangeText := target.Display;
    end
    else
    begin
      target.Display := UIntToIP(startIp) + ' – ' + UIntToIP(endIp);
      target.RangeText := UIntToIP(startIp) + '-' + UIntToIP(endIp);
    end;
    Result := target;
  except
    target.Free;
    raise;
  end;
end;

end.
