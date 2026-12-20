unit pe_net;
{ Linux network helpers: adapter discovery through iproute2, ARP through
  /proc/net/arp, ICMP echo through an unprivileged Linux ping socket, reverse
  DNS through libc, and the shared NetBIOS name query. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, winsock2, pe_types;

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
  Math, Process;

const
  NI_NAMEREQD = 8;

type
  TByteArray = array of Byte;
  TIcmpHeader = packed record
    IType: Byte;
    Code: Byte;
    Checksum: Word;
    Id: Word;
    Seq: Word;
  end;
  TIcmpEcho = packed record
    Header: TIcmpHeader;
    Data: array[0..15] of Byte;
  end;

var
  FWSAData: TWSAData;
  FWinsockActive: Boolean = False;

function c_getnameinfo(sa: PSockAddr; salen: Integer; host: PAnsiChar; hostlen: DWORD;
  serv: PAnsiChar; servlen: DWORD; flags: Integer): Integer; cdecl; external 'c' name 'getnameinfo';
function c_getpid: LongInt; cdecl; external 'c' name 'getpid';

function RunCapture(const exe: string; const args: array of string;
  out output: string; out exitCode: Integer): Boolean;
var
  p: TProcess;
  i: Integer;
  buf: array[0..4095] of Byte;
  n: Integer;
  deadline: QWord;

  procedure Drain;
  var
    k: Integer;
  begin
    while p.Output.NumBytesAvailable > 0 do
    begin
      k := p.Output.Read(buf[0], SizeOf(buf));
      if k <= 0 then Break;
      SetLength(output, Length(output) + k);
      Move(buf[0], output[Length(output) - k + 1], k);
    end;
  end;

begin
  Result := False;
  output := '';
  exitCode := -1;
  p := TProcess.Create(nil);
  try
    p.Executable := exe;
    for i := 0 to High(args) do p.Parameters.Add(args[i]);
    p.Options := [poUsePipes, poStderrToOutPut];
    p.Execute;
    deadline := GetTickCount64 + 10000;
    while p.Running do
    begin
      Drain;
      if GetTickCount64 >= deadline then
      begin
        p.Terminate(-1);
        Break;
      end;
      Sleep(10);
    end;
    Drain;
    exitCode := p.ExitStatus;
    Result := True;
  except
    Result := False;
  end;
  p.Free;
end;

function SplitWhitespace(const line: string): TStringArray;
var
  i, n: Integer;
  cur: string;

  procedure AddWord;
  begin
    if cur = '' then Exit;
    n := Length(Result);
    SetLength(Result, n + 1);
    Result[n] := cur;
    cur := '';
  end;

begin
  SetLength(Result, 0);
  cur := '';
  for i := 1 to Length(line) do
  begin
    if line[i] in [' ', #9, #13, #10] then
      AddWord
    else
      cur := cur + line[i];
  end;
  AddWord;
end;

function ReadTextFileLite(const path: string): string;
var
  sl: TStringList;
begin
  Result := '';
  if not FileExists(path) then Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(path);
      Result := sl.Text;
    except
      Result := '';
    end;
  finally
    sl.Free;
  end;
end;

function ReadSysValue(const path: string): string;
begin
  Result := Trim(StringReplace(ReadTextFileLite(path), #10, ' ', [rfReplaceAll]));
  Result := Trim(Result);
end;

function AdapterGateway(const routes, ifname: string): string;
var
  words: TStringArray;
  i, j, k: Integer;
  line, dev: string;
begin
  Result := '';
  { The route lines are easier to inspect as individual strings. }
  i := 1;
  while i <= Length(routes) do
  begin
    j := i;
    while (j <= Length(routes)) and (routes[j] <> #10) do Inc(j);
    line := Trim(Copy(routes, i, j - i));
    if line <> '' then
    begin
      words := SplitWhitespace(line);
      dev := '';
      for k := 0 to High(words) do
        if (words[k] = 'dev') and (k + 1 <= High(words)) then dev := words[k + 1];
      if (SameText(dev, ifname)) then
        for k := 0 to High(words) do
          if (words[k] = 'via') and (k + 1 <= High(words)) then
            Exit(words[k + 1]);
    end;
    i := j + 1;
  end;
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

function InterfaceLabel(const ifname: string; wireless: Boolean): string;
var
  driverText, uevent: string;
  sl: TStringList;
  i: Integer;
begin
  if wireless then Result := 'Wi-Fi'
  else if (Copy(ifname, 1, 2) = 'en') or (Copy(ifname, 1, 3) = 'eth') then
    Result := 'Ethernet'
  else
    Result := 'Other';
  driverText := '';
  uevent := '/sys/class/net/' + ifname + '/device/uevent';
  if FileExists(uevent) then
  begin
    sl := TStringList.Create;
    try
      try
        sl.LoadFromFile(uevent);
        for i := 0 to sl.Count - 1 do
          if Copy(sl[i], 1, 7) = 'DRIVER=' then
          begin
            driverText := Copy(sl[i], 8, MaxInt);
            Break;
          end;
      except
        driverText := '';
      end;
    finally
      sl.Free;
    end;
  end;
  Result := Result + ' (' + ifname + ')';
  if driverText <> '' then Result := Result + ' · ' + driverText;
end;

function NetworkAdaptersDiscover: TAdapterList;
var
  addrOut, routeOut, gatewayOut: string;
  addrExit, routeExit: Integer;
  lines: TStringArray;
  words: TStringArray;
  i, j, prefix, slashPos: Integer;
  line, ifname, cidr, ip, mac, speedText, desc: string;
  info: TAdapterInfo;
  wireless: Boolean;
  speed: Integer;
begin
  Result := TAdapterList.Create;
  if not RunCapture('ip', ['-o', '-4', 'addr', 'show', 'up', 'scope', 'global'], addrOut, addrExit) then
    Exit;
  if (addrExit <> 0) or (Trim(addrOut) = '') then
  begin
    if not RunCapture('ip', ['-o', '-4', 'addr', 'show', 'up'], addrOut, addrExit) then Exit;
    if (addrExit <> 0) or (Trim(addrOut) = '') then Exit;
  end;
  gatewayOut := '';
  routeOut := '';
  if RunCapture('ip', ['route', 'show', 'default'], routeOut, routeExit) and (routeExit = 0) then
    gatewayOut := routeOut;

  { Split the ip -o output into lines. }
  lines := nil;
  line := '';
  for i := 1 to Length(addrOut) do
  begin
    if addrOut[i] = #10 then
    begin
      SetLength(lines, Length(lines) + 1);
      lines[High(lines)] := line;
      line := '';
    end
    else if addrOut[i] <> #13 then
      line := line + addrOut[i];
  end;
  if line <> '' then
  begin
    SetLength(lines, Length(lines) + 1);
    lines[High(lines)] := line;
  end;

  for i := 0 to High(lines) do
  begin
    words := SplitWhitespace(lines[i]);
    if Length(words) < 4 then Continue;
    { Example: 3: wlan0 inet 192.168.1.104/24 brd ... }
    ifname := '';
    cidr := '';
    for j := 0 to High(words) do
    begin
      if (j = 1) and (Pos(':', words[j]) = 0) then ifname := words[j]
      else if SameText(words[j], 'inet') and (j + 1 <= High(words)) then cidr := words[j + 1];
    end;
    if (ifname = '') or (ifname = 'lo') or (cidr = '') then Continue;
    slashPos := Pos('/', cidr);
    if slashPos <= 1 then Continue;
    ip := Copy(cidr, 1, slashPos - 1);
    prefix := StrToIntDef(Copy(cidr, slashPos + 1, MaxInt), 0);
    if (prefix < 8) or (prefix > 32) then Continue;
    if Copy(ip, 1, 4) = '127.' then Continue;

    wireless := DirectoryExists('/sys/class/net/' + ifname + '/wireless') or
      (Copy(ifname, 1, 2) = 'wl');
    mac := ReadSysValue('/sys/class/net/' + ifname + '/address');
    if (mac = '00:00:00:00:00:00') or (mac = '') then
    begin
      { Some point-to-point interfaces genuinely have no MAC. }
      mac := '';
    end;
    speedText := ReadSysValue('/sys/class/net/' + ifname + '/speed');
    speed := StrToIntDef(speedText, -1);
    if speed < 0 then speed := 0;
    desc := InterfaceLabel(ifname, wireless);
    info := TAdapterInfo.Create;
    info.Id := ifname;
    info.Name := ifname;
    info.Description := desc;
    info.Ipv4 := ip;
    info.PrefixLength := prefix;
    info.Mask := MaskToText(prefix);
    info.Gateway := AdapterGateway(gatewayOut, ifname);
    info.Mac := NormalizeMac(mac);
    if wireless then info.TypeLabel := 'Wi-Fi'
    else if (Copy(ifname, 1, 2) = 'en') or (Copy(ifname, 1, 3) = 'eth') then
      info.TypeLabel := 'Ethernet'
    else info.TypeLabel := 'Other';
    info.IsWireless := wireless;
    info.IsUp := True;
    info.SpeedMbps := speed;
    Result.Add(info);
  end;
  Result.Sort(@CompareAdapters);
end;

function ArpLookup(const ip: string): string;
var
  sl: TStringList;
  i: Integer;
  words: TStringArray;
  line, flags: string;
begin
  Result := '';
  if not FileExists('/proc/net/arp') then Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile('/proc/net/arp');
    except
      Exit;
    end;
    for i := 0 to sl.Count - 1 do
    begin
      line := Trim(sl[i]);
      if (line = '') or (Pos('IP address', line) > 0) then Continue;
      words := SplitWhitespace(line);
      if Length(words) < 4 then Continue;
      if words[0] <> ip then Continue;
      flags := words[2];
      if flags = '0x0' then Continue;
      if (Length(words) > 3) and (words[3] <> '00:00:00:00:00:00') and
         (words[3] <> '00:00:00:00:00:00') then
        Result := NormalizeMac(words[3]);
      Exit;
    end;
  finally
    sl.Free;
  end;
end;

function IcmpChecksum(const data; len: Integer): Word;
var
  p: PByte;
  i: Integer;
  sum: LongWord;
begin
  p := @data;
  sum := 0;
  i := 0;
  while i + 1 < len do
  begin
    sum := sum + (Word(p[i]) shl 8) + p[i + 1];
    Inc(i, 2);
  end;
  if i < len then
    sum := sum + (Word(p[i]) shl 8);
  while (sum shr 16) <> 0 do
    sum := (sum and $FFFF) + (sum shr 16);
  Result := Word(not sum);
end;

function IcmpPing(const ip: string; timeoutMs: Cardinal; out ttl: Integer): Integer;
var
  s: TSocket;
  destAddr, fromAddr: TSockAddrIn;
  fromLen, n, headerBytes: Integer;
  packet: TIcmpEcho;
  buf: array[0..511] of Byte;
  a: AnsiString;
  fds: TFDSet;
  tv: TTimeVal;
  startTick: QWord;
begin
  Result := -1;
  ttl := 0;
  s := socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP);
  if s = INVALID_SOCKET then Exit;
  try
    FillChar(destAddr, SizeOf(destAddr), 0);
    a := AnsiString(ip);
    destAddr.sin_family := AF_INET;
    destAddr.sin_port := 0;
    destAddr.sin_addr.S_addr := inet_addr(PAnsiChar(a));
    if destAddr.sin_addr.S_addr = INADDR_NONE then Exit;
    FillChar(packet, SizeOf(packet), 0);
    packet.Header.IType := 8;
    packet.Header.Code := 0;
    packet.Header.Id := Word(c_getpid and $FFFF);
    packet.Header.Seq := 1;
    Move(PAnsiChar('PowerEyes')^, packet.Data[0], 9);
    packet.Header.Checksum := 0;
    packet.Header.Checksum := htons(IcmpChecksum(packet, SizeOf(packet)));
    startTick := GetTickCount64;
    if sendto(s, @packet, SizeOf(packet), 0, PSockAddr(@destAddr), SizeOf(destAddr)) < 0 then
      Exit;
    fds.fd_count := 1;
    fds.fd_array[0] := s;
    tv.tv_sec := timeoutMs div 1000;
    tv.tv_usec := (timeoutMs mod 1000) * 1000;
    if select(0, @fds, nil, nil, @tv) <= 0 then Exit;
    FillChar(fromAddr, SizeOf(fromAddr), 0);
    fromLen := SizeOf(fromAddr);
    n := recvfrom(s, @buf[0], SizeOf(buf), 0, PSockAddr(@fromAddr), @fromLen);
    if n < 8 then Exit;
    headerBytes := 0;
    if ((buf[0] shr 4) = 4) and (n >= 28) then
      headerBytes := (buf[0] and $0F) * 4;
    if n - headerBytes < 8 then Exit;
    { Reply type 0 is an echo reply. }
    if buf[headerBytes] <> 0 then Exit;
    if fromAddr.sin_addr.S_addr <> destAddr.sin_addr.S_addr then Exit;
    Result := Integer(GetTickCount64 - startTick);
    ttl := 0;
  finally
    CloseSocketSafe(s);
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
  r := c_getnameinfo(PSockAddr(@addr), SizeOf(addr), @host[0], SizeOf(host),
    nil, 0, NI_NAMEREQD);
  if r <> 0 then Exit;
  Result := Trim(string(AnsiString(PAnsiChar(@host[0]))));
  while (Result <> '') and (Result[Length(Result)] = '.') do SetLength(Result, Length(Result) - 1);
  if (Result = '') or (Result = ip) or SameText(Result, 'localhost') then Exit('');
  if Length(Result) > 120 then SetLength(Result, 120);
end;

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
  p[5] := $01;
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
