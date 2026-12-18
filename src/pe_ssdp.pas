unit pe_ssdp;
{ SSDP / UPnP discovery: M-SEARCH, description download and local XML extraction. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Windows, winsock2, pe_types;

type
  TUpnpDeviceInfo = class
  public
    IP: string;
    FriendlyName: string;
    Manufacturer: string;
    ModelName: string;
    ModelNumber: string;
    DeviceType: string;
    PresentationUrl: string;
    Server: string;
    Location: string;
    Score: Integer;
  end;

  TSsdpResult = class
  public
    Devices: TList;
    ResponseCount: Integer;
    constructor Create;
    destructor Destroy; override;
    procedure ClearDevices;
  end;

function SsdpDiscover(const localIp: string; waitMs: Integer; token: TPECancelToken): TSsdpResult;

implementation

uses
  Math, pe_probe;

type
  TSsdpResponse = class
  public
    IP: string;
    Location: string;
    Server: string;
    ST: string;
    USN: string;
  end;

function ParseHttpUrl(const url: string; out host, path: string; out port: Integer): Boolean;
var
  s, hostPort: string;
  slash, colon: Integer;
begin
  Result := False;
  host := '';
  path := '/';
  port := 80;
  s := Trim(url);
  if LowerCase(Copy(s, 1, 7)) = 'http://' then
    s := Copy(s, 8, MaxInt)
  else
    Exit; { HTTPS descriptions are not fetched. }
  slash := Pos('/', s);
  if slash > 0 then
  begin
    hostPort := Copy(s, 1, slash - 1);
    path := Copy(s, slash, MaxInt);
  end
  else
    hostPort := s;
  colon := Pos(':', hostPort);
  if colon > 0 then
  begin
    host := Copy(hostPort, 1, colon - 1);
    port := StrToIntDef(Copy(hostPort, colon + 1, MaxInt), 80);
  end
  else
    host := hostPort;
  Result := (host <> '') and (port > 0) and (port <= 65535) and (inet_addr(PAnsiChar(AnsiString(host))) <> INADDR_NONE);
end;

function DecodeXml(const value: string): string;
begin
  Result := value;
  Result := StringReplace(Result, '&amp;', '&', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '&lt;', '<', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '&quot;', '"', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '&apos;', '''', [rfReplaceAll, rfIgnoreCase]);
  Result := Trim(Result);
  if Length(Result) > 512 then SetLength(Result, 512);
end;

{ Returns the text of the first element whose local name matches (case-insensitive). }
function XmlText(const xml, localName: string): string;
var
  i, n, tagStart, tagEndCur, closePos: Integer;
  name, after: string;
  c: Char;
begin
  Result := '';
  n := Length(xml);
  i := 1;
  while i <= n do
  begin
    if xml[i] <> '<' then
    begin
      Inc(i);
      Continue;
    end;
    tagStart := i + 1;
    if (tagStart <= n) and (xml[tagStart] = '/') then
    begin
      { closing tag: skip to '>' }
      tagEndCur := tagStart;
      while (tagEndCur <= n) and (xml[tagEndCur] <> '>') do Inc(tagEndCur);
      i := tagEndCur + 1;
      Continue;
    end;
    tagEndCur := tagStart;
    while (tagEndCur <= n) and not (xml[tagEndCur] in ['>', ' ', #9, #10, #13, '/']) do
      Inc(tagEndCur);
    name := Copy(xml, tagStart, tagEndCur - tagStart);
    { strip namespace prefix }
    closePos := LastDelimiter(':', name);
    if closePos > 0 then name := Copy(name, closePos + 1, MaxInt);
    { skip to the end of the opening tag }
    while (tagEndCur <= n) and (xml[tagEndCur] <> '>') do Inc(tagEndCur);
    if (tagEndCur > n) then Break;
    if SameText(name, localName) then
    begin
      i := tagEndCur + 1;
      { collect content until the next tag }
      while (i <= n) and (xml[i] <> '<') do Inc(i);
      if i <= n then
      begin
        Result := DecodeXml(Copy(xml, tagEndCur + 1, i - tagEndCur - 1));
        if Result <> '' then Exit;
      end;
      Continue;
    end;
    { advance past nested content normally }
    i := tagEndCur + 1;
  end;
end;

function CleanUpnpName(const name: string): string;
var
  s: string;
  open, closeP: Integer;
  inside: string;
begin
  s := Trim(name);
  if (Length(s) > 2) and (s[Length(s)] = ')') then
  begin
    open := LastDelimiter('(', s);
    if open > 1 then
    begin
      inside := Trim(Copy(s, open + 1, Length(s) - open - 1));
      if (inet_addr(PAnsiChar(AnsiString(inside))) <> INADDR_NONE) then
        s := Trim(Copy(s, 1, open - 1));
    end;
  end;
  Result := s;
end;

function ScoreInfo(info: TUpnpDeviceInfo): Integer;
var
  all: string;
begin
  Result := 0;
  if info.FriendlyName <> '' then Inc(Result, 3);
  if info.Manufacturer <> '' then Inc(Result, 2);
  if info.ModelName <> '' then Inc(Result, 2);
  if info.PresentationUrl <> '' then Inc(Result, 1);
  all := LowerCase(info.FriendlyName + ' ' + info.Manufacturer + ' ' + info.ModelName + ' ' +
    info.DeviceType + ' ' + info.Location);
  if Pos('windows media player', all) > 0 then Dec(Result, 4);
  if Pos('microsoft corporation', all) > 0 then Dec(Result, 2);
  if Pos('internetgatewaydevice', all) > 0 then Inc(Result, 2);
  if Pos('mediarenderer', all) > 0 then Inc(Result, 1);
  if Pos('printer', all) > 0 then Inc(Result, 2);
  if (Pos('remotecontrolreceiver', all) > 0) or (Pos('maintvserver', all) > 0) then Dec(Result);
end;

function FetchDescription(const location: string): TUpnpDeviceInfo;
var
  host, path, status, xml, friendly, manufacturer, model, modelNumber, deviceType, presentation: string;
  port: Integer;
  info: TUpnpDeviceInfo;
begin
  Result := nil;
  if not ParseHttpUrl(location, host, path, port) then Exit;
  xml := HttpGetRaw(host, port, path, 1200, status);
  if xml = '' then Exit;
  if Pos('<root', LowerCase(xml)) < 0 then Exit;
  friendly := CleanUpnpName(XmlText(xml, 'friendlyName'));
  manufacturer := XmlText(xml, 'manufacturer');
  model := XmlText(xml, 'modelName');
  modelNumber := XmlText(xml, 'modelNumber');
  deviceType := XmlText(xml, 'deviceType');
  presentation := XmlText(xml, 'presentationURL');
  if (friendly = '') and (manufacturer = '') and (model = '') then Exit;
  info := TUpnpDeviceInfo.Create;
  info.FriendlyName := friendly;
  info.Manufacturer := manufacturer;
  info.ModelName := model;
  info.ModelNumber := modelNumber;
  info.DeviceType := deviceType;
  info.PresentationUrl := presentation;
  info.Location := location;
  Result := info;
end;

function ParseSsdpResponse(const text, remoteIp: string): TSsdpResponse;
var
  lines: TStringArray;
  i, colon, p: Integer;
  line, key, value: string;
begin
  Result := nil;
  if Copy(text, 1, 5) <> 'HTTP/' then Exit;
  Result := TSsdpResponse.Create;
  Result.IP := remoteIp;
  lines := text.Split([#10]);
  for i := 0 to High(lines) do
  begin
    line := Trim(lines[i]);
    colon := Pos(':', line);
    if colon <= 0 then Continue;
    key := UpperCase(Trim(Copy(line, 1, colon - 1)));
    value := Trim(Copy(line, colon + 1, MaxInt));
    if key = 'LOCATION' then Result.Location := value
    else if key = 'SERVER' then Result.Server := value
    else if key = 'ST' then Result.ST := value
    else if key = 'USN' then Result.USN := value;
  end;
  if Result.Location = '' then
  begin
    Result.Free;
    Result := nil;
  end;
end;

procedure UniqueAdd(list: TStrings; const value: string);
begin
  if (value <> '') and (list.IndexOf(value) < 0) then list.Add(value);
end;

function SsdpDiscover(const localIp: string; waitMs: Integer; token: TPECancelToken): TSsdpResult;
var
  s: TSocket;
  nb: u_long;
  mcast, ifAddr: TSockAddrIn;
  req: AnsiString;
  i, r, n, fromLen, resendCount: Integer;
  fds: TFDSet;
  tv: TTimeVal;
  buf: array[0..8191] of AnsiChar;
  fromAddr: TSockAddrIn;
  remoteIp, text, key, host, path, status, xml: string;
  response: TSsdpResponse;
  responses: TList;
  seen: TStringList;
  locations: TStringList;
  ttl: Integer;
  startTick, waitLeft: QWord;
  src, i2: string;
  candidate, info, merged, other: TUpnpDeviceInfo;
  candidates: TList;
  used: array of Boolean;
  bestScore, j: Integer;
  localA: AnsiString;
begin
  Result := TSsdpResult.Create;
  responses := TList.Create;
  locations := TStringList.Create;
  seen := TStringList.Create;
  candidates := TList.Create;
  try
    s := socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if s = INVALID_SOCKET then Exit;
    try
      ttl := 4;
      setsockopt(s, IPPROTO_IP, IP_MULTICAST_TTL, ttl, SizeOf(ttl));
      if localIp <> '' then
      begin
        localA := AnsiString(localIp);
        ifAddr.sin_addr.S_addr := inet_addr(PAnsiChar(localA));
        setsockopt(s, IPPROTO_IP, IP_MULTICAST_IF, ifAddr.sin_addr, SizeOf(ifAddr.sin_addr));
      end;
      req := 'M-SEARCH * HTTP/1.1'#13#10 +
             'HOST: 239.255.255.250:1900'#13#10 +
             'MAN: "ssdp:discover"'#13#10 +
             'MX: 1'#13#10 +
             'ST: ssdp:all'#13#10 +
             'USER-AGENT: Windows/10.0 UPnP/1.1 PowerEyes/1.0'#13#10#13#10;
      FillChar(mcast, SizeOf(mcast), 0);
      mcast.sin_family := AF_INET;
      mcast.sin_port := htons(1900);
      mcast.sin_addr.S_addr := inet_addr('239.255.255.250');
      sendto(s, @req[1], Length(req), 0, @mcast, SizeOf(mcast));
      nb := 1;
      ioctlsocket(s, FIONBIO, nb);
      startTick := GetTickCount64;
      resendCount := 0;
      while (GetTickCount64 - startTick) < QWord(waitMs) do
      begin
        if (token <> nil) and token.IsCancelled then Break;
        if (resendCount < 2) and (GetTickCount64 - startTick > QWord((resendCount + 1) * (waitMs div 3))) then
        begin
          Inc(resendCount);
          sendto(s, @req[1], Length(req), 0, @mcast, SizeOf(mcast));
        end;
        fds.fd_count := 1;
        fds.fd_array[0] := s;
        tv.tv_sec := 0;
        tv.tv_usec := 20000;
        r := select(0, @fds, nil, nil, @tv);
        if r <= 0 then Continue;
        while True do
        begin
          fromLen := SizeOf(fromAddr);
          FillChar(fromAddr, SizeOf(fromAddr), 0);
          n := recvfrom(s, @buf[0], SizeOf(buf), 0, @fromAddr, @fromLen);
          if n <= 0 then Break;
          remoteIp := string(AnsiString(PAnsiChar(inet_ntoa(fromAddr.sin_addr))));
          SetLength(text, n);
          Move(buf[0], text[1], n);
          response := ParseSsdpResponse(text, remoteIp);
          if response = nil then Continue;
          key := response.IP + '|' + response.Location + '|' + response.USN + '|' + response.ST;
          if seen.IndexOf(key) >= 0 then
          begin
            response.Free;
            Continue;
          end;
          seen.Add(key);
          responses.Add(response);
          UniqueAdd(locations, response.Location);
        end;
      end;
      Result.ResponseCount := responses.Count;
      if responses.Count = 0 then Exit;

      if locations.Count > 32 then
        while locations.Count > 32 do locations.Delete(locations.Count - 1);

      { Fetch unique HTTP description locations (bounded). }
      for i := 0 to locations.Count - 1 do
      begin
        if (token <> nil) and token.IsCancelled then Break;
        if LowerCase(Copy(locations[i], 1, 7)) <> 'http://' then Continue;
        if Length(locations[i]) > 512 then Continue;
        info := FetchDescription(locations[i]);
        if info = nil then Continue;
        candidate := info;
        { attach IP + SSDP server to the matching response }
        candidate.Server := '';
        for j := 0 to responses.Count - 1 do
        begin
          response := TSsdpResponse(responses[j]);
          if (response.Location = locations[i]) then
          begin
            candidate.IP := response.IP;
            if candidate.Server = '' then candidate.Server := response.Server;
            Break;
          end;
        end;
        if candidate.IP = '' then
        begin
          for j := 0 to responses.Count - 1 do
          begin
            response := TSsdpResponse(responses[j]);
            if SameText(response.Location, locations[i]) then
            begin
              candidate.IP := response.IP;
              if candidate.Server = '' then candidate.Server := response.Server;
              Break;
            end;
          end;
        end;
        if candidate.IP = '' then
        begin
          candidate.Free;
          Continue;
        end;
        candidate.Score := ScoreInfo(candidate);
        candidates.Add(candidate);
      end;

      { Merge candidates by IP, best score first. }
      SetLength(used, candidates.Count);
      for i := 0 to candidates.Count - 1 do used[i] := False;
      for i := 0 to candidates.Count - 1 do
      begin
        if used[i] then Continue;
        candidate := TUpnpDeviceInfo(candidates[i]);
        bestScore := candidate.Score;
        for j := i + 1 to candidates.Count - 1 do
        begin
          if used[j] then Continue;
          other := TUpnpDeviceInfo(candidates[j]);
          if SameText(other.IP, candidate.IP) and (other.Score > bestScore) then
          begin
            candidate := other;
            bestScore := other.Score;
          end;
        end;
        merged := TUpnpDeviceInfo.Create;
        merged.IP := candidate.IP;
        merged.FriendlyName := candidate.FriendlyName;
        merged.Manufacturer := candidate.Manufacturer;
        merged.ModelName := candidate.ModelName;
        merged.ModelNumber := candidate.ModelNumber;
        merged.DeviceType := candidate.DeviceType;
        merged.PresentationUrl := candidate.PresentationUrl;
        merged.Server := candidate.Server;
        merged.Location := candidate.Location;
        merged.Score := candidate.Score;
        for j := 0 to candidates.Count - 1 do
        begin
          if used[j] then Continue;
          other := TUpnpDeviceInfo(candidates[j]);
          if not SameText(other.IP, merged.IP) then Continue;
          used[j] := True;
          if merged.FriendlyName = '' then merged.FriendlyName := other.FriendlyName;
          if merged.Manufacturer = '' then merged.Manufacturer := other.Manufacturer;
          if merged.ModelName = '' then merged.ModelName := other.ModelName;
          if merged.ModelNumber = '' then merged.ModelNumber := other.ModelNumber;
          if merged.PresentationUrl = '' then merged.PresentationUrl := other.PresentationUrl;
          if merged.Server = '' then merged.Server := other.Server;
        end;
        Result.Devices.Add(merged);
      end;
    finally
      closesocket(s);
    end;
  finally
    for i := 0 to responses.Count - 1 do TObject(responses[i]).Free;
    responses.Free;
    locations.Free;
    seen.Free;
    for i := 0 to candidates.Count - 1 do TObject(candidates[i]).Free;
    candidates.Free;
  end;
end;

{ ---------------------------------------------------------------- TSsdpResult }

constructor TSsdpResult.Create;
begin
  inherited Create;
  Devices := TList.Create;
end;

destructor TSsdpResult.Destroy;
begin
  ClearDevices;
  Devices.Free;
  inherited Destroy;
end;

procedure TSsdpResult.ClearDevices;
var
  i: Integer;
begin
  for i := 0 to Devices.Count - 1 do TObject(Devices[i]).Free;
  Devices.Clear;
end;

end.
