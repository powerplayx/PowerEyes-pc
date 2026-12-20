unit pe_mdns;
{ Multicast DNS browser for reverse host names and common LAN service types. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Windows, winsock2, pe_types;

type
  TMdnsServiceRecord = class
  public
    IP: string;
    Instance: string;
    ServiceType: string;
    ServiceName: string;
    FriendlyName: string;
    Model: string;
    Host: string;
    Port: Integer;
  end;

  TMdnsResult = class
  public
    NamesByIp: TStringList;
    FriendlyByIp: TStringList;
    ModelByIp: TStringList;
    Services: TList;
    constructor Create;
    destructor Destroy; override;
  end;

function FriendlyMdnsServiceName(const serviceType: string): string;
function MdnsDiscover(const localIp: string; deviceIps: TStrings; browseServices: Boolean;
  waitMs: Integer; token: TPECancelToken): TMdnsResult;

var
  MdnsDebugPackets: Integer = 0;
  MdnsDebugRecords: Integer = 0;
  MdnsDebugBound5353: Boolean = False;
  MdnsDebugQueryLen: Integer = 0;
  MdnsDebugSendResult: Integer = -999;
  MdnsDebugHex: string = '';

implementation

uses
  Math;

const
  ServiceTypes: array[0..26] of string = (
    '_googlecast._tcp.local', '_airplay._tcp.local', '_raop._tcp.local', '_ipp._tcp.local',
    '_ipps._tcp.local', '_printer._tcp.local', '_pdl-datastream._tcp.local', '_http._tcp.local',
    '_https._tcp.local', '_workstation._tcp.local', '_smb._tcp.local', '_ssh._tcp.local',
    '_sftp-ssh._tcp.local', '_rfb._tcp.local', '_companion-link._tcp.local',
    '_spotify-connect._tcp.local', '_homekit._tcp.local', '_hap._tcp.local', '_matter._tcp.local',
    '_androidtvremote2._tcp.local', '_amzn-wplay._tcp.local', '_esphomelib._tcp.local',
    '_axis-video._tcp.local', '_rtsp._tcp.local', '_kdeconnect._udp.local', '_adb-tls-connect._tcp.local',
    '_services._dns-sd._udp.local');

type
  TByteArray = array of Byte;

  TMDnsRecord = class
  public
    Owner: string;
    RType: Integer;
    RClass: Integer;
    TTL: LongWord;
    Target: string;
    Text: string;
    Port: Integer;
    A: string;
  end;

  TIPMreq = record
    imr_multiaddr: TInAddr;
    imr_interface: TInAddr;
  end;

function FriendlyMdnsServiceName(const serviceType: string): string;
begin
  if serviceType = '_googlecast._tcp.local' then Result := 'Google Cast'
  else if serviceType = '_airplay._tcp.local' then Result := 'AirPlay'
  else if serviceType = '_raop._tcp.local' then Result := 'AirPlay Audio'
  else if serviceType = '_ipp._tcp.local' then Result := 'IPP Printing'
  else if serviceType = '_ipps._tcp.local' then Result := 'IPPS Printing'
  else if serviceType = '_printer._tcp.local' then Result := 'LPD Printing'
  else if serviceType = '_pdl-datastream._tcp.local' then Result := 'RAW Printing'
  else if serviceType = '_http._tcp.local' then Result := 'Web Service'
  else if serviceType = '_https._tcp.local' then Result := 'Secure Web Service'
  else if serviceType = '_workstation._tcp.local' then Result := 'Workstation'
  else if serviceType = '_smb._tcp.local' then Result := 'SMB File Sharing'
  else if serviceType = '_ssh._tcp.local' then Result := 'SSH'
  else if serviceType = '_sftp-ssh._tcp.local' then Result := 'SFTP'
  else if serviceType = '_rfb._tcp.local' then Result := 'Screen Sharing'
  else if serviceType = '_companion-link._tcp.local' then Result := 'Apple Continuity'
  else if serviceType = '_spotify-connect._tcp.local' then Result := 'Spotify Connect'
  else if (serviceType = '_homekit._tcp.local') or (serviceType = '_hap._tcp.local') then Result := 'HomeKit'
  else if serviceType = '_matter._tcp.local' then Result := 'Matter'
  else if serviceType = '_androidtvremote2._tcp.local' then Result := 'Android TV Remote'
  else if serviceType = '_amzn-wplay._tcp.local' then Result := 'Amazon Device'
  else if serviceType = '_esphomelib._tcp.local' then Result := 'ESPHome'
  else if serviceType = '_axis-video._tcp.local' then Result := 'Axis Camera'
  else if serviceType = '_rtsp._tcp.local' then Result := 'RTSP'
  else if serviceType = '_kdeconnect._udp.local' then Result := 'KDE Connect'
  else if serviceType = '_adb-tls-connect._tcp.local' then Result := 'Android Debug Bridge'
  else Result := 'mDNS Service';
end;

function NormalizeName(const name: string): string;
begin
  Result := LowerCase(Trim(name));
  while (Result <> '') and (Result[Length(Result)] = '.') do SetLength(Result, Length(Result) - 1);
end;

function CleanHost(const name: string): string;
var
  s: string;
begin
  s := Trim(name);
  while (s <> '') and (s[Length(s)] = '.') do SetLength(s, Length(s) - 1);
  if (Length(s) > 6) and SameText(Copy(s, Length(s) - 5, 6), '.local') then
    s := Copy(s, 1, Length(s) - 6);
  if (s <> '') and (s[1] = '_') then s := '';
  Result := s;
end;

function CleanFriendlyName(const name: string): string;
var
  s, inside: string;
  open: Integer;
  ipv: LongWord;
begin
  s := Trim(name);
  if (Length(s) > 2) and (s[Length(s)] = ')') then
  begin
    open := LastDelimiter(' (', s);
    if open > 0 then
    begin
      inside := Trim(Copy(s, open + 2, Length(s) - open - 2));
      if ParseIPv4(inside, ipv) then
        s := Trim(Copy(s, 1, open));
    end;
  end;
  Result := s;
end;

function GetTxtValue(const txt, key: string): string;
var
  parts: TStringArray;
  i, eq: Integer;
  part: string;
begin
  Result := '';
  if txt = '' then Exit;
  parts := txt.Split(['|']);
  for i := 0 to High(parts) do
  begin
    eq := Pos('=', parts[i]);
    if eq <= 1 then Continue;
    part := Trim(Copy(parts[i], 1, eq - 1));
    if SameText(part, key) then Exit(Trim(Copy(parts[i], eq + 1, MaxInt)));
  end;
end;

function ReverseName(const ip: string): string;
var
  v: LongWord;
begin
  Result := '';
  if not ParseIPv4(ip, v) then Exit;
  Result := IntToStr(v and $FF) + '.' + IntToStr((v shr 8) and $FF) + '.' +
            IntToStr((v shr 16) and $FF) + '.' + IntToStr((v shr 24) and $FF) + '.in-addr.arpa';
end;

function BuildQuery(names: TStrings; startIdx, count: Integer): TByteArray;
var
  buf: TByteArray;
  bufLen: Integer;
  i, j, startPos: Integer;
  lbl, name: string;
  procedure AddByte(b: Byte);
  begin
    if bufLen >= Length(buf) then SetLength(buf, Max(64, Length(buf) * 2));
    buf[bufLen] := b;
    Inc(bufLen);
  end;
  procedure AddString(const s: AnsiString);
  var
    k: Integer;
  begin
    for k := 1 to Length(s) do AddByte(Ord(s[k]));
  end;
begin
  Result := nil;
  if count <= 0 then Exit;
  SetLength(buf, 512);
  bufLen := 0;
  AddByte(0); AddByte(0); { transaction id }
  AddByte(0); AddByte(0); { flags: standard query }
  AddByte(Byte((count shr 8) and $FF)); AddByte(Byte(count and $FF));
  for i := 1 to 6 do AddByte(0);
  for i := 0 to count - 1 do
  begin
    name := Trim(names[startIdx + i]);
    while (name <> '') and (name[Length(name)] = '.') do SetLength(name, Length(name) - 1);
    startPos := 1;
    for j := 1 to Length(name) + 1 do
    begin
      if (j > Length(name)) or (name[j] = '.') then
      begin
        lbl := Copy(name, startPos, j - startPos);
        if Length(lbl) > 63 then Exit(nil);
        AddByte(Length(lbl));
        AddString(AnsiString(lbl));
        startPos := j + 1;
        if j > Length(name) then Break;
      end;
    end;
    AddByte(0);
    AddByte(0); AddByte(12); { PTR }
    AddByte($80); AddByte($01); { QU + IN }
  end;
  SetLength(buf, bufLen);
  Result := buf;
end;

function ReadName(const data: TByteArray; var off: Integer; out name: string): Boolean;
var
  labels: string;
  pos, nextPos, jumps, lenByte, ptr, i: Integer;
  lbl: string;
begin
  Result := False;
  name := '';
  labels := '';
  pos := off;
  nextPos := -1;
  jumps := 0;
  while (pos < Length(data)) and (jumps < 32) do
  begin
    lenByte := data[pos];
    if lenByte = 0 then
    begin
      Inc(pos);
      if nextPos < 0 then nextPos := pos;
      off := nextPos;
      name := labels;
      Exit(True);
    end;
    if (lenByte and $C0) = $C0 then
    begin
      if pos + 1 >= Length(data) then Exit;
      ptr := ((lenByte and $3F) shl 8) or data[pos + 1];
      if nextPos < 0 then nextPos := pos + 2;
      if (ptr >= Length(data)) or (ptr = pos) then Exit;
      pos := ptr;
      Inc(jumps);
      Continue;
    end;
    if (lenByte and $C0) <> 0 then Exit;
    Inc(pos);
    if pos + lenByte > Length(data) then Exit;
    lbl := '';
    for i := 0 to lenByte - 1 do lbl := lbl + Chr(data[pos + i]);
    if labels = '' then labels := lbl else labels := labels + '.' + lbl;
    Inc(pos, lenByte);
  end;
  Result := False;
end;

procedure ParsePacket(const data: TByteArray; records: TList);
var
  flags, qd, an, ns, ar, off, i, total, qtype, rdLen, rdata, nextOff, ptrPos: Integer;
  owner, target: string;
  rtype, rclass: Integer;
  ttl: LongWord;
  rec: TMDnsRecord;
  pos, lenByte: Integer;
  txt: string;
begin
  if Length(data) < 12 then Exit;
  flags := (data[2] shl 8) or data[3];
  if (flags and $8000) = 0 then Exit;
  qd := (data[4] shl 8) or data[5];
  an := (data[6] shl 8) or data[7];
  ns := (data[8] shl 8) or data[9];
  ar := (data[10] shl 8) or data[11];
  off := 12;
  for i := 0 to qd - 1 do
  begin
    if not ReadName(data, off, target) then Exit;
    Inc(off, 4);
  end;
  total := an + ns + ar;
  for i := 0 to total - 1 do
  begin
    if not ReadName(data, off, owner) then Exit;
    if off + 10 > Length(data) then Exit;
    rtype := (data[off] shl 8) or data[off + 1];
    rclass := (data[off + 2] shl 8) or data[off + 3];
    ttl := (LongWord(data[off + 4]) shl 24) or (LongWord(data[off + 5]) shl 16) or
           (LongWord(data[off + 6]) shl 8) or LongWord(data[off + 7]);
    rdLen := (data[off + 8] shl 8) or data[off + 9];
    rdata := off + 10;
    nextOff := rdata + rdLen;
    if nextOff > Length(data) then Exit;
    rec := TMDnsRecord.Create;
    rec.Owner := owner;
    rec.RType := rtype;
    rec.RClass := rclass;
    rec.TTL := ttl;
    if rtype = 12 then
    begin
      ptrPos := rdata;
      if ReadName(data, ptrPos, target) then rec.Target := target
      else
      begin
        rec.Free;
        Exit;
      end;
    end
    else if (rtype = 33) and (rdLen >= 6) then
    begin
      rec.Port := (data[rdata + 4] shl 8) or data[rdata + 5];
      ptrPos := rdata + 6;
      if ReadName(data, ptrPos, target) then rec.Target := target
      else
      begin
        rec.Free;
        Exit;
      end;
    end
    else if rtype = 16 then
    begin
      txt := '';
      pos := rdata;
      while pos < nextOff do
      begin
        lenByte := data[pos];
        Inc(pos);
        if (lenByte <= 0) or (pos + lenByte > nextOff) then Break;
        if txt <> '' then txt := txt + '|';
        for ptrPos := 0 to lenByte - 1 do txt := txt + Chr(data[pos + ptrPos]);
        Inc(pos, lenByte);
      end;
      rec.Text := txt;
    end
    else if (rtype = 1) and (rdLen = 4) then
    begin
      rec.A := IntToStr(data[rdata]) + '.' + IntToStr(data[rdata + 1]) + '.' +
               IntToStr(data[rdata + 2]) + '.' + IntToStr(data[rdata + 3]);
    end
    else
    begin
      rec.Free;
      off := nextOff;
      Continue;
    end;
    records.Add(rec);
    off := nextOff;
  end;
end;

function FindRecordByOwner(list: TList; const owner: string; wantType: Integer): TMDnsRecord;
var
  i: Integer;
  r: TMDnsRecord;
begin
  Result := nil;
  for i := 0 to list.Count - 1 do
  begin
    r := TMDnsRecord(list[i]);
    if (r.RType = wantType) and (NormalizeName(r.Owner) = NormalizeName(owner)) then Exit(r);
  end;
end;

procedure BuildResult(records: TList; deviceIps: TStrings; result: TMdnsResult);
var
  aMap, txtMap: TStringList;
  ptrs, srvs: TList;
  i, k, at: Integer;
  r, srv, rec: TMDnsRecord;
  owner, ipAddr, targetHost, instance, friendly, suffix, instanceName: string;
  wantedReverse: TStringList;
  ip: string;
  serviceTypeSet: TStringList;
  hasRecord: Boolean;
  mrec: TMdnsServiceRecord;
  existing: TMdnsServiceRecord;
  txt, model: string;
begin
  aMap := TStringList.Create;
  txtMap := TStringList.Create;
  ptrs := TList.Create;
  srvs := TList.Create;
  wantedReverse := TStringList.Create;
  serviceTypeSet := TStringList.Create;
  serviceTypeSet.CaseSensitive := False;
  try
    for i := 0 to High(ServiceTypes) do serviceTypeSet.Add(ServiceTypes[i]);
    for i := 0 to records.Count - 1 do
    begin
      r := TMDnsRecord(records[i]);
      if (r.RType = 1) and (r.A <> '') then
        aMap.Values[NormalizeName(r.Owner)] := r.A
      else if r.RType = 12 then
        ptrs.Add(r)
      else if (r.RType = 33) and (r.Target <> '') then
        srvs.Add(r)
      else if r.RType = 16 then
      begin
        owner := NormalizeName(r.Owner);
        if txtMap.Values[owner] = '' then txtMap.Values[owner] := r.Text
        else txtMap.Values[owner] := txtMap.Values[owner] + '|' + r.Text;
      end;
    end;

    { Reverse PTR answers give us "<host>.local" for a known LAN address. }
    for i := 0 to deviceIps.Count - 1 do
    begin
      ip := deviceIps[i];
      targetHost := ReverseName(ip);
      if targetHost <> '' then
      begin
        wantedReverse.Add(targetHost + '=' + ip);
      end;
    end;
    for i := 0 to ptrs.Count - 1 do
    begin
      r := TMDnsRecord(ptrs[i]);
      owner := NormalizeName(r.Owner);
      k := wantedReverse.IndexOfName(owner);
      if k >= 0 then
      begin
        ip := wantedReverse.ValueFromIndex[k];
        targetHost := CleanHost(r.Target);
        if (targetHost <> '') and (result.NamesByIp.Values[ip] = '') then
          result.NamesByIp.Values[ip] := targetHost;
      end;
    end;

    for i := 0 to ptrs.Count - 1 do
    begin
      r := TMDnsRecord(ptrs[i]);
      owner := NormalizeName(r.Owner);
      if serviceTypeSet.IndexOf(owner) < 0 then Continue;
      if owner = '_services._dns-sd._udp.local' then Continue;
      instance := r.Target;
      if instance = '' then Continue;
      srv := FindRecordByOwner(srvs, instance, 33);
      if srv = nil then Continue;
      targetHost := srv.Target;
      ipAddr := aMap.Values[NormalizeName(targetHost)];
      if ipAddr = '' then Continue;
      txt := txtMap.Values[NormalizeName(instance)];

      mrec := TMdnsServiceRecord.Create;
      mrec.IP := ipAddr;
      mrec.Instance := instance;
      mrec.ServiceType := owner;
      mrec.ServiceName := FriendlyMdnsServiceName(owner);
      mrec.Host := CleanHost(targetHost);
      mrec.Port := srv.Port;
      friendly := GetTxtValue(txt, 'fn');
      if friendly = '' then friendly := GetTxtValue(txt, 'n');
      friendly := CleanFriendlyName(friendly);
      if friendly = '' then
      begin
        suffix := '.' + owner;
        instanceName := instance;
        at := Pos(suffix, LowerCase(instanceName));
        if at > 0 then instanceName := Copy(instanceName, 1, at - 1);
        friendly := Trim(instanceName);
        while (friendly <> '') and (friendly[Length(friendly)] = '.') do SetLength(friendly, Length(friendly) - 1);
      end;
      mrec.FriendlyName := friendly;
      model := GetTxtValue(txt, 'md');
      mrec.Model := model;
      if (mrec.Port <= 0) or (mrec.Port > 65535) then
      begin
        mrec.Free;
        Continue;
      end;
      hasRecord := False;
      for k := 0 to result.Services.Count - 1 do
      begin
        existing := TMdnsServiceRecord(result.Services[k]);
        if SameText(existing.Instance, mrec.Instance) and SameText(existing.ServiceType, mrec.ServiceType) then
        begin
          hasRecord := True;
          Break;
        end;
      end;
      if not hasRecord then result.Services.Add(mrec);
      if (mrec.Host <> '') and (result.NamesByIp.Values[ipAddr] = '') then
        result.NamesByIp.Values[ipAddr] := mrec.Host;
      if (mrec.FriendlyName <> '') and (result.FriendlyByIp.Values[ipAddr] = '') then
        result.FriendlyByIp.Values[ipAddr] := mrec.FriendlyName;
      if (mrec.Model <> '') and (result.ModelByIp.Values[ipAddr] = '') then
        result.ModelByIp.Values[ipAddr] := mrec.Model;
      if hasRecord then mrec.Free;
    end;
  finally
    for i := 0 to records.Count - 1 do TObject(records[i]).Free;
    records.Clear;
    aMap.Free;
    txtMap.Free;
    ptrs.Free;
    srvs.Free;
    wantedReverse.Free;
    serviceTypeSet.Free;
  end;
end;

function MdnsDiscover(const localIp: string; deviceIps: TStrings; browseServices: Boolean;
  waitMs: Integer; token: TPECancelToken): TMdnsResult;
var
  s: TSocket;
  reuse, ttl: Integer;
  addr, mcast, fromAddr: TSockAddrIn;
  ipm: TIPMreq;
  bound5353: Boolean;
  i, j, r, n, fromLen, startIdx, count, chunk: Integer;
  q: TByteArray;
  serviceQuery: TByteArray;
  reverseNames: TStrings;
  rev: string;
  buf: array[0..8999] of Byte;
  data: TByteArray;
  records: TList;
  fds: TFDSet;
  tv: TTimeVal;
  startTick: QWord;
  resent: Boolean;
  localA, mcastA: AnsiString;
  gotAny: Boolean;
  serviceTypeList: TStringList;
  nb: u_long;
begin
  Result := TMdnsResult.Create;
  MdnsDebugPackets := 0;
  MdnsDebugRecords := 0;
  MdnsDebugBound5353 := False;
  MdnsDebugQueryLen := 0;
  MdnsDebugSendResult := -999;
  MdnsDebugHex := '';
  records := TList.Create;
  reverseNames := TStringList.Create;
  serviceTypeList := TStringList.Create;
  try
    for i := 0 to High(ServiceTypes) do serviceTypeList.Add(ServiceTypes[i]);
    s := socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if s = INVALID_SOCKET then Exit;
    try
      reuse := 1;
      setsockopt(s, SOL_SOCKET, SO_REUSEADDR, reuse, SizeOf(reuse));
      FillChar(addr, SizeOf(addr), 0);
      addr.sin_family := AF_INET;
      addr.sin_port := 0;
      addr.sin_addr.S_addr := INADDR_ANY;
      bound5353 := False;
      if bind(s, @addr, SizeOf(addr)) <> 0 then Exit;
      MdnsDebugBound5353 := bound5353;
      if localIp <> '' then
      begin
        localA := AnsiString(localIp);
        ipm.imr_interface.S_addr := inet_addr(PAnsiChar(localA));
        ipm.imr_multiaddr.S_addr := inet_addr('224.0.0.251');
        { Interface/membership selection is optional; default route is used if it fails. }
        if bound5353 then
          setsockopt(s, IPPROTO_IP, IP_ADD_MEMBERSHIP, ipm, SizeOf(ipm));
        setsockopt(s, IPPROTO_IP, IP_MULTICAST_IF, ipm.imr_interface, SizeOf(ipm.imr_interface));
      end;
      FillChar(mcast, SizeOf(mcast), 0);
      mcast.sin_family := AF_INET;
      mcast.sin_port := htons(5353);
      mcast.sin_addr.S_addr := inet_addr('224.0.0.251');

      serviceQuery := nil;
      if browseServices then
      begin
        serviceQuery := BuildQuery(serviceTypeList, 0, serviceTypeList.Count);
        if serviceQuery <> nil then
        begin
          MdnsDebugQueryLen := Length(serviceQuery);
          MdnsDebugHex := '';
          for i := 0 to 59 do
            if i < Length(serviceQuery) then
              MdnsDebugHex := MdnsDebugHex + IntToHex(serviceQuery[i], 2);
          MdnsDebugSendResult := sendto(s, @serviceQuery[0], Length(serviceQuery), 0, @mcast, SizeOf(mcast));
        end;
      end;

      for i := 0 to deviceIps.Count - 1 do
      begin
        rev := ReverseName(deviceIps[i]);
        if rev <> '' then reverseNames.Add(rev);
      end;
      for startIdx := 0 to (reverseNames.Count - 1) div 24 do
      begin
        chunk := reverseNames.Count - startIdx * 24;
        if chunk > 24 then chunk := 24;
        if chunk <= 0 then Break;
        q := BuildQuery(reverseNames, startIdx * 24, chunk);
        if q <> nil then
          sendto(s, @q[0], Length(q), 0, @mcast, SizeOf(mcast));
      end;

      nb := 1;
      ioctlsocket(s, FIONBIO, nb);
      startTick := GetTickCount64;
      resent := False;
      while (GetTickCount64 - startTick) < QWord(waitMs) do
      begin
        if (token <> nil) and token.IsCancelled then Break;
        if (not resent) and browseServices and (serviceQuery <> nil) and
           (GetTickCount64 - startTick > QWord(waitMs div 2)) then
        begin
          resent := True;
          sendto(s, @serviceQuery[0], Length(serviceQuery), 0, @mcast, SizeOf(mcast));
        end;
        fds.fd_count := 1;
        fds.fd_array[0] := s;
        tv.tv_sec := 0;
        tv.tv_usec := 15000;
        r := select(0, @fds, nil, nil, @tv);
        if r <= 0 then Continue;
        gotAny := False;
        while True do
        begin
          fromLen := SizeOf(fromAddr);
          FillChar(fromAddr, SizeOf(fromAddr), 0);
          n := recvfrom(s, @buf[0], SizeOf(buf), 0, @fromAddr, @fromLen);
          if n <= 0 then Break;
          gotAny := True;
          if (n >= 12) and (n <= 9000) then
          begin
            SetLength(data, n);
            Move(buf[0], data[0], n);
            try
              ParsePacket(data, records);
              Inc(MdnsDebugPackets);
              MdnsDebugRecords := records.Count;
            except
              { Ignore malformed datagrams. }
            end;
          end;
        end;
        if not gotAny then Continue;
      end;
    finally
      closesocket(s);
    end;
    BuildResult(records, deviceIps, Result);
  finally
    for i := 0 to records.Count - 1 do TObject(records[i]).Free;
    records.Free;
    reverseNames.Free;
    serviceTypeList.Free;
  end;
end;

{ ------------------------------------------------------------- TMdnsResult }

constructor TMdnsResult.Create;
begin
  inherited Create;
  NamesByIp := TStringList.Create;
  FriendlyByIp := TStringList.Create;
  ModelByIp := TStringList.Create;
  Services := TList.Create;
end;

destructor TMdnsResult.Destroy;
var
  i: Integer;
begin
  for i := 0 to Services.Count - 1 do TObject(Services[i]).Free;
  Services.Free;
  NamesByIp.Free;
  FriendlyByIp.Free;
  ModelByIp.Free;
  inherited Destroy;
end;

end.
