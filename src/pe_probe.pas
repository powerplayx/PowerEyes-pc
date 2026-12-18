unit pe_probe;
{ TCP port scanning, HTTP title/server probing and line-banner grabbing. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Windows, winsock2, pe_types;

function ScanServices(const ip: string; deep: Boolean; token: TPECancelToken): TList;
function ConnectTcpTimeout(const ip: string; port: Integer; timeoutMs: Integer): TSocket;
function HttpGetRaw(const host: string; port: Integer; const path: string; timeoutMs: Integer;
  out statusLine: string): string;

implementation

uses
  Math, pe_ports;

const
  HTTP_MAX_BYTES = 32768;

function FDIsSetSocket(s: TSocket; const fds: TFDSet): Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 0 to Integer(fds.fd_count) - 1 do
    if fds.fd_array[i] = s then Exit(True);
end;

function ConnectTcpTimeout(const ip: string; port: Integer; timeoutMs: Integer): TSocket;
var
  s: TSocket;
  addr: TSockAddrIn;
  nb: u_long;
  r, err, errLen: Integer;
  fds: TFDSet;
  tv: TTimeVal;
  a: AnsiString;
  t: DWORD;
begin
  Result := INVALID_SOCKET;
  s := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if s = INVALID_SOCKET then Exit;
  try
    FillChar(addr, SizeOf(addr), 0);
    a := AnsiString(ip);
    addr.sin_family := AF_INET;
    addr.sin_port := htons(Word(port));
    addr.sin_addr.S_addr := inet_addr(PAnsiChar(a));
    if addr.sin_addr.S_addr = INADDR_NONE then Exit;
    nb := 1;
    ioctlsocket(s, FIONBIO, nb);
    r := connect(s, @addr, SizeOf(addr));
    if r = SOCKET_ERROR then
    begin
      err := WSAGetLastError;
      if (err <> WSAEWOULDBLOCK) and (err <> WSAEINPROGRESS) then Exit;
      fds.fd_count := 1;
      fds.fd_array[0] := s;
      tv.tv_sec := timeoutMs div 1000;
      tv.tv_usec := (timeoutMs mod 1000) * 1000;
      if select(0, nil, @fds, nil, @tv) <= 0 then Exit;
      err := 0;
      errLen := SizeOf(err);
      if getsockopt(s, SOL_SOCKET, SO_ERROR, err, errLen) <> 0 then Exit;
      if err <> 0 then Exit;
    end;
    nb := 0;
    ioctlsocket(s, FIONBIO, nb);
    t := timeoutMs;
    setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, t, SizeOf(t));
    setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, t, SizeOf(t));
    Result := s;
    s := INVALID_SOCKET;
  finally
    if s <> INVALID_SOCKET then closesocket(s);
  end;
end;

function SendAll(s: TSocket; const data: AnsiString): Boolean;
var
  sent, total, n: Integer;
begin
  Result := False;
  total := Length(data);
  sent := 0;
  while sent < total do
  begin
    n := send(s, @data[sent + 1], total - sent, 0);
    if n <= 0 then Exit;
    Inc(sent, n);
  end;
  Result := True;
end;

function HttpGetRaw(const host: string; port: Integer; const path: string; timeoutMs: Integer;
  out statusLine: string): string;
var
  s: TSocket;
  req, buf: AnsiString;
  n, total: Integer;
  t: DWORD;
  hostHeader: string;
begin
  Result := '';
  statusLine := '';
  s := ConnectTcpTimeout(host, port, timeoutMs);
  if s = INVALID_SOCKET then Exit;
  try
    t := timeoutMs;
    setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, t, SizeOf(t));
    if (port = 80) or (port = 443) then hostHeader := host
    else hostHeader := host + ':' + IntToStr(port);
    req := 'GET ' + path + ' HTTP/1.1' + #13#10 +
           'Host: ' + hostHeader + #13#10 +
           'User-Agent: Mozilla/5.0 (PowerEyes LAN Scanner)' + #13#10 +
           'Accept: text/html,application/xhtml+xml,*/*' + #13#10 +
           'Accept-Encoding: identity' + #13#10 +
           'Connection: close' + #13#10#13#10;
    if not SendAll(s, req) then Exit;
    SetLength(buf, 4096);
    total := 0;
    while total < HTTP_MAX_BYTES do
    begin
      if total = Length(buf) then
      begin
        if Length(buf) >= HTTP_MAX_BYTES then Break;
        if Length(buf) * 2 > HTTP_MAX_BYTES then
          SetLength(buf, HTTP_MAX_BYTES)
        else
          SetLength(buf, Length(buf) * 2);
      end;
      n := recv(s, @buf[total + 1], Length(buf) - total, 0);
      if n <= 0 then Break;
      Inc(total, n);
    end;
    if total > 0 then
    begin
      SetLength(buf, total);
      Result := buf;
      if Pos(#13#10, Result) > 0 then statusLine := Copy(Result, 1, Pos(#13#10, Result) - 1)
      else if Pos(#10, Result) > 0 then statusLine := Copy(Result, 1, Pos(#10, Result) - 1);
    end;
  finally
    closesocket(s);
  end;
end;

function HtmlDecodeLite(const value: string): string;
var
  i, p, semi, code: Integer;
  u: string;
  entity: string;
begin
  Result := value;
  Result := StringReplace(Result, '&amp;', '&', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '&lt;', '<', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '&quot;', '"', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '&apos;', '''', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '&#39;', '''', [rfReplaceAll]);
  Result := StringReplace(Result, '&#x27;', '''', [rfReplaceAll]);
  Result := StringReplace(Result, '&nbsp;', ' ', [rfReplaceAll, rfIgnoreCase]);
  { Numeric character references. }
  i := 1;
  while i <= Length(Result) do
  begin
    if (Result[i] = '&') and (i + 2 <= Length(Result)) and (Result[i + 1] = '#') then
    begin
      p := i + 2;
      if (p <= Length(Result)) and (Result[p] in ['x', 'X']) then Inc(p);
      semi := p;
      while (semi <= Length(Result)) and (Result[semi] <> ';') and (semi - p < 8) do Inc(semi);
      if (semi <= Length(Result)) and (Result[semi] = ';') then
      begin
        entity := Copy(Result, i + 1, semi - i - 1);
        try
          if (Length(entity) > 0) and (entity[1] in ['x', 'X']) then
            code := StrToInt('$' + Copy(entity, 2, MaxInt))
          else
            code := StrToInt(Copy(entity, 2, MaxInt));
        except
          code := 0;
        end;
        if (code > 0) and (code <= $10FFFF) then
        begin
          u := '$' + IntToHex(code, 4);
          if code > $FFFF then u := '$' + IntToHex(code - $10000, 5);
          Result := Copy(Result, 1, i - 1) + UTF8Encode(UnicodeString(WideChar(code))) +
            Copy(Result, semi + 1, MaxInt);
        end;
      end;
    end;
    Inc(i);
  end;
end;

function StripTags(const value: string): string;
var
  i: Integer;
  inTag: Boolean;
begin
  Result := '';
  inTag := False;
  for i := 1 to Length(value) do
  begin
    if value[i] = '<' then inTag := True
    else if value[i] = '>' then inTag := False
    else if not inTag then Result := Result + value[i]
    else if inTag and (value[i] in [' ', #9, #10, #13]) then Result := Result + ' ';
  end;
end;

function CollapseSpaces(const value: string): string;
var
  i: Integer;
  prevSpace: Boolean;
begin
  Result := '';
  prevSpace := False;
  for i := 1 to Length(value) do
  begin
    if value[i] in [' ', #9, #10, #13] then
    begin
      if not prevSpace then Result := Result + ' ';
      prevSpace := True;
    end
    else
    begin
      Result := Result + value[i];
      prevSpace := False;
    end;
  end;
  Result := Trim(Result);
end;

procedure ParseHttpResponse(const text: string; svc: TPEServiceInfo);
var
  headerEnd, bodyStart, p, lineStart, lineEnd, colon, titleStart, titleEnd: Integer;
  lowerAll, headers, body, line, key, value, title: string;
begin
  headerEnd := Pos(#13#10#13#10, text);
  if headerEnd > 0 then
  begin
    headers := Copy(text, 1, headerEnd - 1);
    bodyStart := headerEnd + 4;
  end
  else
  begin
    headerEnd := Pos(#10#10, text);
    if headerEnd > 0 then
    begin
      headers := Copy(text, 1, headerEnd - 1);
      bodyStart := headerEnd + 2;
    end
    else
    begin
      headers := text;
      bodyStart := Length(text) + 1;
    end;
  end;
  if Copy(headers, 1, 5) <> 'HTTP/' then Exit;
  { Read header lines, looking for Server. }
  p := 1;
  while p <= Length(headers) do
  begin
    lineEnd := p;
    while (lineEnd <= Length(headers)) and not (headers[lineEnd] in [#13, #10]) do Inc(lineEnd);
    line := Copy(headers, p, lineEnd - p);
    colon := Pos(':', line);
    if colon > 1 then
    begin
      key := Trim(Copy(line, 1, colon - 1));
      if SameText(key, 'Server') then
      begin
        value := Trim(Copy(line, colon + 1, MaxInt));
        if Length(value) > 80 then SetLength(value, 80);
        svc.Banner := value;
        Break;
      end;
    end;
    while (lineEnd <= Length(headers)) and (headers[lineEnd] in [#13, #10]) do Inc(lineEnd);
    p := lineEnd;
  end;
  if bodyStart > Length(text) then Exit;
  body := Copy(text, bodyStart, MaxInt);
  lowerAll := LowerCase(body);
  titleStart := Pos('<title', lowerAll);
  if titleStart = 0 then Exit;
  p := titleStart;
  while (p <= Length(body)) and (body[p] <> '>') do Inc(p);
  if p > Length(body) then Exit;
  Inc(p);
  titleEnd := Pos('</title', lowerAll, p);
  if p = 0 then Exit;
  if titleEnd = 0 then TitleEnd := 0;
  if Pos('</title', lowerAll) > 0 then
  begin
    titleEnd := Pos('</title', lowerAll, p);
    if titleEnd > p then title := Copy(body, p, titleEnd - p)
    else Exit;
  end
  else Exit;
  title := HtmlDecodeLite(StripTags(title));
  title := CollapseSpaces(title);
  if Length(title) > 90 then
  begin
    title := Copy(title, 1, 90);
    title := TrimRight(title) + '…';
  end;
  svc.Title := title;
end;

procedure GrabHttp(const ip: string; svc: TPEServiceInfo);
var
  status: string;
  text: string;
begin
  if svc.Scheme = 'https' then Exit; { HTTPS ports are detected; TLS content probing is optional. }
  text := HttpGetRaw(ip, svc.Port, '/', 950, status);
  if text = '' then Exit;
  try
    ParseHttpResponse(text, svc);
  except
    { ignore malformed responses }
  end;
end;

procedure GrabLineBanner(const ip: string; svc: TPEServiceInfo);
var
  s: TSocket;
  buf: array[0..1023] of AnsiChar;
  n, i, startPos, nl: Integer;
  raw, clean: string;
  ch: Char;
  t: DWORD;
begin
  s := ConnectTcpTimeout(ip, svc.Port, 900);
  if s = INVALID_SOCKET then Exit;
  try
    t := 750;
    setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, t, SizeOf(t));
    FillChar(buf, SizeOf(buf), 0);
    n := recv(s, @buf[0], SizeOf(buf), 0);
    if n <= 0 then Exit;
    raw := Copy(string(AnsiString(PAnsiChar(@buf[0]))), 1, n);
    nl := Pos(#10, raw);
    if nl > 0 then raw := Copy(raw, 1, nl - 1);
    nl := Pos(#13, raw);
    if nl > 0 then raw := Copy(raw, 1, nl - 1);
    clean := '';
    for i := 1 to Length(raw) do
    begin
      ch := raw[i];
      if (Ord(ch) >= 32) and (Ord(ch) < 127) then clean := clean + ch;
    end;
    clean := Trim(clean);
    if Length(clean) > 100 then SetLength(clean, 100);
    if (svc.Port = 22) and (Copy(clean, 1, 4) = 'SSH-') then svc.Name := 'SSH';
    svc.Banner := clean;
  finally
    closesocket(s);
  end;
end;

function ScanServices(const ip: string; deep: Boolean; token: TPECancelToken): TList;
var
  ports: array of Integer;
  count, i, j, readyCount, err, errLen: Integer;
  socks: array of TSocket;
  pending, open: array of Boolean;
  s: TSocket;
  addr: TSockAddrIn;
  nb: u_long;
  r, timeout: Integer;
  fdsW, fdsE: TFDSet;
  tv: TTimeVal;
  deadline: QWord;
  remaining: Int64;
  svc, prev: TPEServiceInfo;
  found: TList;
  a: AnsiString;
begin
  Result := TList.Create;
  if deep then
  begin
    count := Length(DeepPorts);
    SetLength(ports, count);
    for i := 0 to count - 1 do ports[i] := DeepPorts[i];
    timeout := 420;
  end
  else
  begin
    count := Length(QuickPorts);
    SetLength(ports, count);
    for i := 0 to count - 1 do ports[i] := QuickPorts[i];
    timeout := 300;
  end;

  SetLength(socks, count);
  SetLength(pending, count);
  SetLength(open, count);
  for i := 0 to count - 1 do
  begin
    socks[i] := INVALID_SOCKET;
    pending[i] := False;
    open[i] := False;
  end;

  for i := 0 to count - 1 do
  begin
    if (token <> nil) and token.IsCancelled then Break;
    s := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if s = INVALID_SOCKET then Continue;
    socks[i] := s;
    FillChar(addr, SizeOf(addr), 0);
    a := AnsiString(ip);
    addr.sin_family := AF_INET;
    addr.sin_port := htons(Word(ports[i]));
    addr.sin_addr.S_addr := inet_addr(PAnsiChar(a));
    if addr.sin_addr.S_addr = INADDR_NONE then Continue;
    nb := 1;
    ioctlsocket(s, FIONBIO, nb);
    r := connect(s, @addr, SizeOf(addr));
    if r = 0 then
      open[i] := True
    else
    begin
      err := WSAGetLastError;
      if (err = WSAEWOULDBLOCK) or (err = WSAEINPROGRESS) then pending[i] := True;
    end;
  end;

  deadline := GetTickCount64 + QWord(timeout);
  while True do
  begin
    fdsW.fd_count := 0;
    fdsE.fd_count := 0;
    readyCount := 0;
    for i := 0 to count - 1 do
    begin
      if pending[i] then
      begin
        Inc(readyCount);
        if fdsW.fd_count < FD_SETSIZE then
        begin
          fdsW.fd_array[fdsW.fd_count] := socks[i];
          Inc(fdsW.fd_count);
        end;
        if fdsE.fd_count < FD_SETSIZE then
        begin
          fdsE.fd_array[fdsE.fd_count] := socks[i];
          Inc(fdsE.fd_count);
        end;
      end;
    end;
    if readyCount = 0 then Break;
    if (token <> nil) and token.IsCancelled then Break;
    if GetTickCount64 >= deadline then Break;
    remaining := Int64(deadline) - Int64(GetTickCount64);
    if remaining < 1 then Break;
    tv.tv_sec := remaining div 1000;
    tv.tv_usec := (remaining mod 1000) * 1000;
    r := select(0, nil, @fdsW, @fdsE, @tv);
    if r <= 0 then Break;
    for i := 0 to count - 1 do
    begin
      if not pending[i] then Continue;
      if FDIsSetSocket(socks[i], fdsW) or FDIsSetSocket(socks[i], fdsE) then
      begin
        if FDIsSetSocket(socks[i], fdsE) then
        begin
          pending[i] := False;
          Continue;
        end;
        err := 0;
        errLen := SizeOf(err);
        if getsockopt(socks[i], SOL_SOCKET, SO_ERROR, err, errLen) = 0 then
        begin
          if err = 0 then open[i] := True;
        end;
        pending[i] := False;
      end;
    end;
  end;

  for i := 0 to count - 1 do
  begin
    if socks[i] <> INVALID_SOCKET then
    begin
      closesocket(socks[i]);
      socks[i] := INVALID_SOCKET;
    end;
    if open[i] then
    begin
      svc := TPEServiceInfo.Create;
      svc.Port := ports[i];
      svc.Protocol := 'tcp';
      svc.Name := PortName(ports[i]);
      svc.IsWeb := PortIsWeb(ports[i]);
      if PortIsHttps(ports[i]) then svc.Scheme := 'https' else svc.Scheme := 'http';
      Result.Add(svc);
    end;
  end;
  if Result.Count = 0 then Exit;

  { Service enrichment: HTTP metadata and line banners. }
  found := TList.Create;
  try
    for i := 0 to Result.Count - 1 do found.Add(Result[i]);
    for i := 0 to found.Count - 1 do
    begin
      if (token <> nil) and token.IsCancelled then Break;
      svc := TPEServiceInfo(found[i]);
      if svc.IsWeb then
      begin
        if not svc.IsWeb then Continue;
        if svc.Scheme = 'https' then Continue;
        GrabHttp(ip, svc);
      end
      else if deep and PortHasLineBanner(svc.Port) then
        GrabLineBanner(ip, svc);
    end;
  finally
    found.Free;
  end;
end;

end.
