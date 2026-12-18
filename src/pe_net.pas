unit pe_net;
{ WinSock bootstrap, IPv4 adapter discovery, ARP, ICMP, reverse DNS and NetBIOS helpers. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Windows, winsock2, pe_types;

type
  TNetBiosInfo = record
    Found: Boolean;
    Name: string;
    Workgroup: string;
  end;

function WinsockReady: Boolean;
function NetworkAdaptersDiscover: TAdapterList;
function ArpLookup(const ip: string): string;
function IcmpPing(const ip: string; timeoutMs: Cardinal; out ttl: Integer): Integer;
function ReverseDnsName(const ip: string): string;
function NetBiosResolve(const ip: string): TNetBiosInfo;
function ResolveIPv4Addr(const ip: string): LongWord;
procedure CloseSocketSafe(var s: TSocket);

implementation

uses
  Math;

const
  IP_ADAPTER_INFO_TYPE_ETHERNET = 6;
  IP_ADAPTER_INFO_TYPE_IEEE80211 = 71;

type
  PIP_ADDR_STRING = ^TIP_ADDR_STRING;
  TIP_ADDR_STRING = record
    Next: PIP_ADDR_STRING;
    IpAddress: array[0..15] of AnsiChar;
    IpMask: array[0..15] of AnsiChar;
    Context: DWORD;
  end;

  PIP_ADAPTER_INFO = ^TIP_ADAPTER_INFO;
  TIP_ADAPTER_INFO = record
    Next: PIP_ADAPTER_INFO;
    ComboIndex: DWORD;
    AdapterName: array[0..259] of AnsiChar;
    Description: array[0..131] of AnsiChar;
    AddressLength: DWORD;
    Address: array[0..7] of Byte;
    Index: DWORD;
    AdapterType: DWORD;
    DhcpEnabled: DWORD;
    CurrentIpAddress: PIP_ADDR_STRING;
    IpAddressList: TIP_ADDR_STRING;
    GatewayList: TIP_ADDR_STRING;
    DhcpServer: TIP_ADDR_STRING;
    HaveWins: BOOL;
    PrimaryWinsServer: TIP_ADDR_STRING;
    SecondaryWinsServer: TIP_ADDR_STRING;
    LeaseObtained: Longint;
    LeaseExpires: Longint;
  end;

  TIP_OPTION_INFORMATION = record
    Ttl: Byte;
    Tos: Byte;
    Flags: Byte;
    OptionsSize: Byte;
    OptionsData: Pointer;
  end;

  PICMP_ECHO_REPLY = ^TICMP_ECHO_REPLY;
  TICMP_ECHO_REPLY = record
    Address: LongWord;
    Status: LongWord;
    RoundTripTime: LongWord;
    DataSize: Word;
    Reserved: Word;
    Data: Pointer;
    Options: TIP_OPTION_INFORMATION;
  end;

  TByteArray = array of Byte;

function GetAdaptersInfo(adapterInfo: PIP_ADAPTER_INFO; var outBufLen: ULONG): DWORD; stdcall; external 'iphlpapi.dll' name 'GetAdaptersInfo';
function SendARP(destIp: LongWord; srcIp: LongWord; macAddr: PByte; var phyAddrLen: ULONG): DWORD; stdcall; external 'iphlpapi.dll' name 'SendARP';
function IcmpCreateFile: THandle; stdcall; external 'iphlpapi.dll' name 'IcmpCreateFile';
function IcmpCloseHandle(icmpHandle: THandle): BOOL; stdcall; external 'iphlpapi.dll' name 'IcmpCloseHandle';
function IcmpSendEcho(icmpHandle: THandle; destinationAddress: LongWord; requestData: Pointer; requestSize: Word;
  requestOptions: Pointer; replyBuffer: Pointer; replySize: DWORD; timeout: DWORD): DWORD; stdcall; external 'iphlpapi.dll' name 'IcmpSendEcho';
function GetNameInfo(const sa: PSockAddr; salen: Integer; host: PAnsiChar; hostlen: DWORD;
  serv: PAnsiChar; servlen: DWORD; flags: Integer): Integer; stdcall; external 'ws2_32.dll' name 'getnameinfo';

var
  FWSAData: TWSAData;
  FWinsockActive: Boolean = False;

function WinsockReady: Boolean;
begin
  Result := FWinsockActive;
end;

function ResolveIPv4Addr(const ip: string): LongWord;
var
  a: AnsiString;
begin
  a := AnsiString(ip);
  Result := inet_addr(PAnsiChar(a));
end;

procedure CloseSocketSafe(var s: TSocket);
begin
  if s <> INVALID_SOCKET then
  begin
    closesocket(s);
    s := INVALID_SOCKET;
  end;
end;

function RegReadStr(root: HKEY; const subkey, valueName: string): string;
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

function FriendlyAdapterName(const adapterName, description: string): string;
begin
  Result := RegReadStr(HKEY_LOCAL_MACHINE,
    'SYSTEM\CurrentControlSet\Control\Network\{4D36E972-E325-11CE-BFC1-08002BE10318}\' + adapterName + '\Connection',
    'Name');
  if Result = '' then Result := description;
  if Result = '' then Result := 'Network adapter';
end;

function CompareAdapters(Item1, Item2: Pointer): Integer;
var
  a, b: TAdapterInfo;
  ag, bg: Boolean;
begin
  a := TAdapterInfo(Item1);
  b := TAdapterInfo(Item2);
  ag := a.Gateway <> '';
  bg := b.Gateway <> '';
  if ag <> bg then
  begin
    if ag then Exit(-1) else Exit(1);
  end;
  if a.IsWireless <> b.IsWireless then
  begin
    if a.IsWireless then Exit(-1) else Exit(1);
  end;
  Result := CompareText(a.Name, b.Name);
end;

function PrefixFromMaskText(const maskText: string): Integer;
var
  m: LongWord;
begin
  if ParseIPv4(maskText, m) then Result := PrefixFromMask(m) else Result := 0;
end;

function NetworkAdaptersDiscover: TAdapterList;
var
  size: ULONG;
  buf: Pointer;
  p, ai: PIP_ADAPTER_INFO;
  ipNode: PIP_ADDR_STRING;
  adapterName, desc, friendly, ip, mask, gateway: string;
  info: TAdapterInfo;
  addrNode, gwNode: PIP_ADDR_STRING;
  firstIpNode: PIP_ADDR_STRING;
  macBytes: array[0..5] of Byte;
  i: Integer;
  prefix: Integer;
  hasIp: Boolean;
  ret: DWORD;
begin
  Result := TAdapterList.Create;
  size := 0;
  ret := GetAdaptersInfo(nil, size);
  if (ret <> ERROR_BUFFER_OVERFLOW) and (ret <> 0) then Exit;
  if size = 0 then size := 16384;
  GetMem(buf, size);
  try
    FillChar(buf^, size, 0);
    ret := GetAdaptersInfo(PIP_ADAPTER_INFO(buf), size);
    if ret <> 0 then Exit;
    p := PIP_ADAPTER_INFO(buf);
    while p <> nil do
    begin
      adapterName := string(AnsiString(PAnsiChar(@p^.AdapterName[0])));
      desc := UTF8Encode(AnsiString(PAnsiChar(@p^.Description[0])));
      friendly := FriendlyAdapterName(adapterName, desc);
      gateway := Trim(string(AnsiString(PAnsiChar(@p^.GatewayList.IpAddress[0]))));
      if gateway = '0.0.0.0' then gateway := '';

      firstIpNode := nil;
      addrNode := @p^.IpAddressList;
      while addrNode <> nil do
      begin
        ip := Trim(string(AnsiString(PAnsiChar(@addrNode^.IpAddress[0]))));
        mask := Trim(string(AnsiString(PAnsiChar(@addrNode^.IpMask[0]))));
        if (ip <> '') and (ip <> '0.0.0.0') and (Copy(ip, 1, 4) <> '127.') and
           (Copy(ip, 1, 8) <> '169.254.') then
        begin
          prefix := PrefixFromMaskText(mask);
          if (prefix >= 8) and (prefix <= 32) then
          begin
            firstIpNode := addrNode;
            Break;
          end;
        end;
        addrNode := addrNode^.Next;
      end;
      if firstIpNode <> nil then
      begin
        ip := Trim(string(AnsiString(PAnsiChar(@firstIpNode^.IpAddress[0]))));
        mask := Trim(string(AnsiString(PAnsiChar(@firstIpNode^.IpMask[0]))));
        if p^.AdapterType = 24 then
        begin
          p := p^.Next;
          Continue;
        end;
        info := TAdapterInfo.Create;
        info.Id := adapterName;
        info.Name := friendly;
        info.Description := desc;
        info.Ipv4 := ip;
        info.PrefixLength := PrefixFromMaskText(mask);
        info.Mask := mask;
        info.Gateway := gateway;
        info.Mac := '';
        if p^.AddressLength >= 6 then
        begin
          for i := 0 to 5 do macBytes[i] := p^.Address[i];
          info.Mac := MacFromBytes(macBytes);
        end;
        info.IsUp := True;
        info.IsWireless := (p^.AdapterType = IP_ADAPTER_INFO_TYPE_IEEE80211) or
          (Pos('wireless', LowerCase(desc)) > 0) or (Pos('wi-fi', LowerCase(desc)) > 0) or
          (Pos('wlan', LowerCase(desc)) > 0) or (Pos('802.11', desc) > 0);
        if info.IsWireless then info.TypeLabel := 'Wi-Fi'
        else if (p^.AdapterType = IP_ADAPTER_INFO_TYPE_ETHERNET) or (Pos('ethernet', LowerCase(desc)) > 0) then
          info.TypeLabel := 'Ethernet'
        else info.TypeLabel := 'Other';
        info.SpeedMbps := 0;
        Result.Add(info);
      end;
      p := p^.Next;
    end;
  finally
    FreeMem(buf);
  end;
  Result.Sort(@CompareAdapters);
end;

function ArpLookup(const ip: string): string;
var
  mac: array[0..5] of Byte;
  length: ULONG;
  dest: LongWord;
  r: DWORD;
  allZero: Boolean;
  i: Integer;
begin
  Result := '';
  try
    FillChar(mac, SizeOf(mac), 0);
    length := 6;
    dest := inet_addr(PAnsiChar(AnsiString(ip)));
    if dest = INADDR_NONE then Exit;
    r := SendARP(dest, 0, @mac[0], length);
    if (r <> 0) or (length < 6) then Exit;
    allZero := True;
    for i := 0 to 5 do
      if mac[i] <> 0 then allZero := False;
    if allZero then Exit;
    Result := MacFromBytes(mac);
  except
    Result := '';
  end;
end;

function IcmpPing(const ip: string; timeoutMs: Cardinal; out ttl: Integer): Integer;
var
  h: THandle;
  dest: LongWord;
  reply: array[0..255] of Byte;
  n: DWORD;
  replyPtr: PICMP_ECHO_REPLY;
begin
  Result := -1;
  ttl := 0;
  dest := inet_addr(PAnsiChar(AnsiString(ip)));
  if dest = INADDR_NONE then Exit;
  h := IcmpCreateFile();
  if h = INVALID_HANDLE_VALUE then Exit;
  try
    FillChar(reply, SizeOf(reply), 0);
    n := IcmpSendEcho(h, dest, nil, 0, nil, @reply[0], SizeOf(reply), timeoutMs);
    if n > 0 then
    begin
      replyPtr := PICMP_ECHO_REPLY(@reply[0]);
      if replyPtr^.Status = 0 then
      begin
        Result := Integer(replyPtr^.RoundTripTime);
        ttl := replyPtr^.Options.Ttl;
      end;
    end;
  finally
    IcmpCloseHandle(h);
  end;
end;

function ReverseDnsName(const ip: string): string;
var
  addr: TSockAddrIn;
  host: array[0..255] of AnsiChar;
  r: Integer;
  a: AnsiString;
begin
  Result := '';
  FillChar(addr, SizeOf(addr), 0);
  a := AnsiString(ip);
  addr.sin_family := AF_INET;
  addr.sin_port := 0;
  addr.sin_addr.S_addr := inet_addr(PAnsiChar(a));
  if addr.sin_addr.S_addr = INADDR_NONE then Exit;
  FillChar(host, SizeOf(host), 0);
  r := GetNameInfo(PSockAddr(@addr), SizeOf(addr), @host[0], SizeOf(host), nil, 0, 4 {NI_NAMEREQD});
  if r <> 0 then Exit;
  Result := string(AnsiString(PAnsiChar(@host[0])));
  Result := Trim(Result);
  while (Result <> '') and (Result[Length(Result)] = '.') do SetLength(Result, Length(Result) - 1);
  if (Result = '') or (Result = ip) or SameText(Result, 'localhost') then Exit('');
  if Length(Result) > 120 then SetLength(Result, 120);
end;

{ ------------------------------------------------------------------ NetBIOS }

function BuildNbQuery(tid: Integer): TByteArray;
var
  p: TByteArray;
  name: array[0..15] of Byte;
  pos, i: Integer;
begin
  SetLength(p, 12 + 34 + 4);
  FillChar(p[0], Length(p), 0);
  p[0] := Byte((tid shr 8) and $FF);
  p[1] := Byte(tid and $FF);
  p[5] := $01; { QDCOUNT = 1 }
  p[12] := $20;
  FillChar(name, SizeOf(name), 0);
  name[0] := Ord('*');
  pos := 13;
  for i := 0 to 15 do
  begin
    p[pos] := Ord('A') + ((name[i] shr 4) and $0F);
    Inc(pos);
    p[pos] := Ord('A') + (name[i] and $0F);
    Inc(pos);
  end;
  p[pos] := 0; Inc(pos);
  p[pos] := 0; Inc(pos);
  p[pos] := $21; Inc(pos);
  p[pos] := 0; Inc(pos);
  p[pos] := 1; Inc(pos);
  SetLength(p, pos);
  Result := p;
end;

function SkipNbName(const data: TByteArray; var off: Integer): Boolean;
var
  guard: Integer;
  len: Byte;
begin
  guard := 0;
  while (off < Length(data)) and (guard < 128) do
  begin
    Inc(guard);
    len := data[off];
    if len = 0 then
    begin
      Inc(off);
      Exit(True);
    end;
    if (len and $C0) = $C0 then
    begin
      Inc(off, 2);
      Exit(off <= Length(data));
    end;
    Inc(off, 1 + len);
  end;
  Result := False;
end;

function ParseNbResponse(const data: TByteArray; out info: TNetBiosInfo): Boolean;
var
  qd, an, off, q, i, j, typ, rdLength, count, suffix: Integer;
  rawName: string;
  c: Byte;
  group: Boolean;
  host, fallbackHost, workgroup: string;
begin
  Result := False;
  info.Found := False;
  info.Name := '';
  info.Workgroup := '';
  if Length(data) < 12 then Exit;
  if (data[2] and $80) = 0 then Exit;
  qd := (data[4] shl 8) or data[5];
  an := (data[6] shl 8) or data[7];
  if an < 1 then Exit;
  off := 12;
  for q := 0 to qd - 1 do
  begin
    if off >= Length(data) then Exit;
    if not SkipNbName(data, off) then Exit;
    Inc(off, 4);
  end;
  if not SkipNbName(data, off) then Exit;
  if off + 10 > Length(data) then Exit;
  typ := (data[off] shl 8) or data[off + 1];
  rdLength := (data[off + 8] shl 8) or data[off + 9];
  Inc(off, 10);
  if (typ <> $0021) or (off + 1 > Length(data)) then Exit;
  count := data[off];
  Inc(off);
  if count <= 0 then Exit;
  host := '';
  fallbackHost := '';
  workgroup := '';
  for i := 0 to count - 1 do
  begin
    if off + 18 > Length(data) then Break;
    rawName := '';
    for j := 0 to 14 do
    begin
      c := data[off + j];
      if (c >= 32) and (c < 127) then rawName := rawName + Chr(c) else rawName := rawName + ' ';
    end;
    rawName := Trim(rawName);
    suffix := data[off + 15];
    group := (data[off + 16] and $80) <> 0;
    Inc(off, 18);
    if rawName = '' then Continue;
    if Copy(rawName, 1, 16) = #$01#$02'__MSBROWSE__' then Continue;
    if (Pos('IS~', UpperCase(rawName)) = 1) or (Copy(rawName, 1, 2) = '__') then Continue;
    if group then
    begin
      if (suffix = 0) and (workgroup = '') then workgroup := rawName;
    end
    else
    begin
      if (suffix = 0) and (host = '') then host := rawName
      else if (suffix = $20) and (fallbackHost = '') then fallbackHost := rawName;
    end;
  end;
  if host = '' then host := fallbackHost;
  info.Name := host;
  info.Workgroup := workgroup;
  info.Found := (host <> '') or (workgroup <> '');
  Result := info.Found;
end;

function WaitReadable(s: TSocket; timeoutMs: Integer): Boolean;
var
  fds: TFDSet;
  tv: TTimeVal;
begin
  fds.fd_count := 1;
  fds.fd_array[0] := s;
  tv.tv_sec := timeoutMs div 1000;
  tv.tv_usec := (timeoutMs mod 1000) * 1000;
  Result := select(0, @fds, nil, nil, @tv) > 0;
end;

function NetBiosResolve(const ip: string): TNetBiosInfo;
var
  s: TSocket;
  attempt, tid, n, fromLen: Integer;
  query: TByteArray;
  buf: TByteArray;
  toAddr: TSockAddrIn;
  fromAddr: TSockAddrIn;
  a: AnsiString;
begin
  Result.Found := False;
  Result.Name := '';
  Result.Workgroup := '';
  if not FWinsockActive then Exit;
  for attempt := 0 to 1 do
  begin
    s := socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if s = INVALID_SOCKET then Exit;
    try
      FillChar(toAddr, SizeOf(toAddr), 0);
      a := AnsiString(ip);
      toAddr.sin_family := AF_INET;
      toAddr.sin_port := htons(137);
      toAddr.sin_addr.S_addr := inet_addr(PAnsiChar(a));
      tid := 1 + Random(65534);
      query := BuildNbQuery(tid);
      if sendto(s, @query[0], Length(query), 0, @toAddr, SizeOf(toAddr)) = SOCKET_ERROR then
        Continue;
      if not WaitReadable(s, IfThen(attempt = 0, 650, 450)) then Continue;
      SetLength(buf, 1024);
      fromLen := SizeOf(fromAddr);
      FillChar(fromAddr, SizeOf(fromAddr), 0);
      n := recvfrom(s, @buf[0], Length(buf), 0, @fromAddr, @fromLen);
      if n <= 0 then Continue;
      SetLength(buf, n);
      if ParseNbResponse(buf, Result) and Result.Found then Exit;
    finally
      CloseSocketSafe(s);
    end;
  end;
end;

initialization
  FWinsockActive := WSAStartup($0202, FWSAData) = 0;

finalization
  if FWinsockActive then
  begin
    WSACleanup;
    FWinsockActive := False;
  end;

end.
