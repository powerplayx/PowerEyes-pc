unit pe_wlan;
{ Linux Wi-Fi analyzer backend.  It queries NetworkManager through the
  command-line client (nmcli), which is available on most desktop Linux
  installations and does not require the application to run as root. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes;

type
  TWiFiNetwork = class
  public
    SSID: RawByteString;      { raw SSID bytes, normally UTF-8 }
    BSSID: string;
    Security: string;
    Cipher: string;
    Radio: string;
    BandLabel: string;
    BandIndex: Integer;       { 0 = 2.4 GHz, 1 = 5 GHz, 2 = 6 GHz, -1 = unknown }
    Channel: Integer;
    FrequencyMHz: Integer;
    Signal: Integer;          { 0..100 }
    RSSI: Integer;            { dBm }
    Connected: Boolean;
    Hidden: Boolean;
  end;

  TWiFiNetworkList = class(TList)
  public
    destructor Destroy; override;
    procedure ClearAndFree;
  end;

  TWiFiScanThread = class(TThread)
  private
    FNetworks: TWiFiNetworkList;
    FErrorText: string;
  protected
    procedure Execute; override;
  public
    constructor Create;
    destructor Destroy; override;
    function DetachNetworks: TWiFiNetworkList;
    property ErrorText: string read FErrorText;
  end;

function ScanWiFiNetworks(out errorText: string): TWiFiNetworkList;
function BandDisplayName(bandIndex: Integer): string;
function WiFiBandForKey(bandIndex: Integer): Byte;
procedure WiFiBandChannelLimits(bandIndex: Integer; out minChannel, maxChannel: Integer);

implementation

uses
  Process, Math;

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
    deadline := GetTickCount64 + 15000;
    while p.Running do
    begin
      Drain;
      if GetTickCount64 >= deadline then
      begin
        p.Terminate(-1);
        Break;
      end;
      Sleep(15);
    end;
    Drain;
    exitCode := p.ExitStatus;
    Result := True;
  except
    Result := False;
  end;
  p.Free;
end;

function SplitFields(const line: string): TStringArray;
var
  cur: string;
  i, n: Integer;
  ch: Char;

  procedure AddField;
  begin
    n := Length(Result);
    SetLength(Result, n + 1);
    Result[n] := cur;
    cur := '';
  end;

begin
  SetLength(Result, 0);
  cur := '';
  i := 1;
  while i <= Length(line) do
  begin
    ch := line[i];
    if ch = '\' then
    begin
      Inc(i);
      if i <= Length(line) then
      begin
        cur := cur + line[i];
        Inc(i);
      end;
    end
    else if ch = ':' then
    begin
      AddField;
      Inc(i);
    end
    else
    begin
      cur := cur + ch;
      Inc(i);
    end;
  end;
  AddField;
end;

function FrequencyBand(freqMHz: Integer; out bandIndex: Integer; out bandLabel: string): Boolean;
begin
  Result := False;
  if freqMHz <= 0 then
  begin
    bandIndex := -1;
    bandLabel := '';
    Exit;
  end;
  if freqMHz < 3000 then
  begin
    bandIndex := 0;
    bandLabel := '2.4 GHz';
  end
  else if freqMHz < 5925 then
  begin
    bandIndex := 1;
    bandLabel := '5 GHz';
  end
  else
  begin
    bandIndex := 2;
    bandLabel := '6 GHz';
  end;
  Result := True;
end;

function ChannelFromFrequency(freqMHz: Integer): Integer;
begin
  Result := 0;
  if (freqMHz >= 2412) and (freqMHz <= 2472) then
    Result := (freqMHz - 2407) div 5
  else if freqMHz = 2484 then
    Result := 14
  else if (freqMHz >= 5000) and (freqMHz <= 5900) then
    Result := (freqMHz - 5000) div 5
  else if freqMHz >= 5955 then
    Result := 1 + (freqMHz - 5955) div 5;
end;

function SecurityLabel(const raw: string): string;
var
  s: string;
begin
  s := UpperCase(raw);
  if (s = '') or (s = '--') or (s = 'NONE') then Exit('Open');
  if Pos('WPA3', s) > 0 then Exit('WPA3-Personal');
  if Pos('WPA2', s) > 0 then Exit('WPA2-Personal');
  if Pos('WPA', s) > 0 then Exit('WPA-Personal');
  if Pos('OWE', s) > 0 then Exit('OWE');
  if Pos('WEP', s) > 0 then Exit('WEP');
  Result := Trim(raw);
  if Result = '' then Result := 'Secured';
end;

function CipherLabel(const raw, security: string): string;
var
  s, sec: string;
begin
  s := UpperCase(raw);
  sec := UpperCase(security);
  if Pos('WEP', s) > 0 then Exit('WEP');
  if Pos('WPA3', s) > 0 then Exit('CCMP');
  if Pos('WPA2', s) > 0 then
  begin
    if Pos('WEP', sec) > 0 then Exit('WEP');
    Exit('CCMP');
  end;
  if Pos('WPA', s) > 0 then Exit('TKIP');
  Result := '';
end;

function RadioLabel(freqMHz: Integer): string;
begin
  if freqMHz >= 5925 then Result := '802.11ax'
  else if freqMHz >= 5000 then Result := '802.11ac'
  else if freqMHz >= 2400 then Result := '802.11n'
  else Result := '802.11';
end;

function CompareNetworkSignal(Item1, Item2: Pointer): Integer;
var
  a, b: TWiFiNetwork;
begin
  a := TWiFiNetwork(Item1);
  b := TWiFiNetwork(Item2);
  if a.Signal > b.Signal then Result := -1
  else if a.Signal < b.Signal then Result := 1
  else if a.Hidden <> b.Hidden then
  begin
    if a.Hidden then Result := 1 else Result := -1;
  end
  else Result := CompareStr(string(a.SSID), string(b.SSID));
end;

function NetworkByBssid(list: TWiFiNetworkList; const bssid: string): TWiFiNetwork;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to list.Count - 1 do
    if TWiFiNetwork(list[i]).BSSID = bssid then Exit(TWiFiNetwork(list[i]));
end;

function ValidBssid(const value: string): Boolean;
var
  i, colon: Integer;
  hex: Integer;
begin
  Result := False;
  if Length(value) <> 17 then Exit;
  hex := 0;
  colon := 0;
  for i := 1 to Length(value) do
  begin
    if value[i] = ':' then
    begin
      if (i = 1) or (i = Length(value)) then Exit;
      Inc(colon);
    end
    else if value[i] in ['0'..'9', 'A'..'F', 'a'..'f'] then
      Inc(hex)
    else
      Exit;
  end;
  Result := (colon = 5) and (hex = 12);
end;

function ScanWithNmcli(const rescan: Boolean; out output: string; out exitCode: Integer): Boolean;
var
  args: array of string;
begin
  if rescan then
  begin
    SetLength(args, 8);
    args[0] := '-t'; args[1] := '-f'; args[2] := 'IN-USE,SSID,BSSID,SIGNAL,CHAN,FREQ,SECURITY';
    args[3] := 'dev'; args[4] := 'wifi'; args[5] := 'list'; args[6] := '--rescan'; args[7] := 'yes';
  end
  else
  begin
    SetLength(args, 6);
    args[0] := '-t'; args[1] := '-f'; args[2] := 'IN-USE,SSID,BSSID,SIGNAL,CHAN,FREQ,SECURITY';
    args[3] := 'dev'; args[4] := 'wifi'; args[5] := 'list';
  end;
  Result := RunCapture('nmcli', args, output, exitCode);
end;

function ScanWiFiNetworks(out errorText: string): TWiFiNetworkList;
var
  output: string;
  exitCode, i: Integer;
  lines, fields: TStringArray;
  net, existing: TWiFiNetwork;
  bssid, ssid, securityRaw, freqText, chanText, signalText, inUse: string;
  freq, signal, channel, bandIndex: Integer;
  bandLabel, line, radio, security: string;
  networks: TWiFiNetworkList;
  p: Integer;

  function ExtractNumber(const text: string): Integer;
  var
    j, start: Integer;
    s: string;
  begin
    Result := 0;
    s := '';
    start := 0;
    for j := 1 to Length(text) do
    begin
      if text[j] in ['0'..'9'] then
      begin
        if start = 0 then start := j;
      end
      else if start > 0 then
      begin
        s := Copy(text, start, j - start);
        Break;
      end;
    end;
    if (s = '') and (start > 0) then s := Copy(text, start, MaxInt);
    Result := StrToIntDef(s, 0);
  end;

begin
  errorText := '';
  networks := TWiFiNetworkList.Create;
  Result := nil;
  if not ScanWithNmcli(True, output, exitCode) then
  begin
    networks.Free;
    errorText := 'Wi-Fi scanning requires NetworkManager (nmcli). Install NetworkManager to use the Wi-Fi Analyzer.';
    Exit;
  end;
  if (exitCode <> 0) or (Trim(output) = '') then
  begin
    { Rescanning may be denied while another scan is in progress; retry with
      the cached list. }
    if not ScanWithNmcli(False, output, exitCode) then
    begin
      networks.Free;
      errorText := 'Wi-Fi scanning requires NetworkManager (nmcli). Install NetworkManager to use the Wi-Fi Analyzer.';
      Exit;
    end;
  end;
  if (exitCode <> 0) or (Trim(output) = '') then
  begin
    line := Trim(output);
    if Pos(#10, line) > 0 then line := Copy(line, 1, Pos(#10, line) - 1);
    if line = '' then line := 'NetworkManager returned no Wi-Fi scan data.';
    networks.Free;
    errorText := 'Wi-Fi scan failed: ' + line;
    Exit;
  end;

  lines := nil;
  SetLength(lines, 0);
  while output <> '' do
  begin
    p := Pos(#10, output);
    if p > 0 then
    begin
      SetLength(lines, Length(lines) + 1);
      lines[High(lines)] := Copy(output, 1, p - 1);
      Delete(output, 1, p);
    end
    else
    begin
      SetLength(lines, Length(lines) + 1);
      lines[High(lines)] := output;
      output := '';
    end;
  end;

  for i := 0 to High(lines) do
  begin
    line := lines[i];
    if (line <> '') and (line[Length(line)] = #13) then
      line := Copy(line, 1, Length(line) - 1);
    if Trim(line) = '' then Continue;
    fields := SplitFields(line);
    if Length(fields) < 7 then Continue;
    inUse := Trim(fields[0]);
    ssid := fields[1];
    bssid := UpperCase(Trim(fields[2]));
    signalText := fields[3];
    chanText := fields[4];
    freqText := fields[5];
    securityRaw := fields[6];

    if (ssid = '--') then ssid := '';
    if not ValidBssid(bssid) then Continue;

    freq := ExtractNumber(freqText);
    channel := StrToIntDef(chanText, 0);
    if (channel <= 0) and (freq > 0) then channel := ChannelFromFrequency(freq);
    signal := StrToIntDef(signalText, 0);
    if signal < 0 then signal := 0;
    if signal > 100 then signal := 100;
    FrequencyBand(freq, bandIndex, bandLabel);
    security := SecurityLabel(securityRaw);
    radio := RadioLabel(freq);

    existing := NetworkByBssid(networks, bssid);
    if (existing <> nil) and (existing.Signal >= signal) then Continue;
    if existing <> nil then
      net := existing
    else
    begin
      net := TWiFiNetwork.Create;
      networks.Add(net);
    end;
    net.SSID := RawByteString(ssid);
    net.BSSID := bssid;
    net.Security := security;
    if net.Security = 'Hidden' then net.Cipher := ''
    else net.Cipher := CipherLabel(securityRaw, security);
    net.Radio := radio;
    net.BandLabel := bandLabel;
    net.BandIndex := bandIndex;
    net.Channel := channel;
    net.FrequencyMHz := freq;
    net.Signal := signal;
    net.RSSI := signal div 2 - 100;
    net.Connected := Pos('*', inUse) > 0;
    net.Hidden := ssid = '';
    if net.Hidden then
    begin
      net.Security := 'Hidden';
      net.Cipher := '';
    end;
  end;

  if networks.Count = 0 then
    errorText := '';
  networks.Sort(@CompareNetworkSignal);
  Result := networks;
end;

function BandDisplayName(bandIndex: Integer): string;
begin
  case bandIndex of
    0: Result := '2.4 GHz';
    1: Result := '5 GHz';
    2: Result := '6 GHz';
  else
    Result := 'Unknown';
  end;
end;

function WiFiBandForKey(bandIndex: Integer): Byte;
begin
  case bandIndex of
    0: Result := 2;
    1: Result := 5;
    2: Result := 6;
  else
    Result := 0;
  end;
end;

procedure WiFiBandChannelLimits(bandIndex: Integer; out minChannel, maxChannel: Integer);
begin
  case bandIndex of
    0: begin minChannel := 1; maxChannel := 14; end;
    1: begin minChannel := 32; maxChannel := 177; end;
    2: begin minChannel := 1; maxChannel := 233; end;
  else
    begin minChannel := 1; maxChannel := 14; end;
  end;
end;

destructor TWiFiNetworkList.Destroy;
begin
  ClearAndFree;
  inherited Destroy;
end;

procedure TWiFiNetworkList.ClearAndFree;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do TObject(Items[i]).Free;
  Clear;
end;

constructor TWiFiScanThread.Create;
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FNetworks := nil;
  FErrorText := '';
end;

destructor TWiFiScanThread.Destroy;
begin
  FNetworks.Free;
  inherited Destroy;
end;

function TWiFiScanThread.DetachNetworks: TWiFiNetworkList;
begin
  Result := FNetworks;
  FNetworks := nil;
end;

procedure TWiFiScanThread.Execute;
begin
  try
    FNetworks := ScanWiFiNetworks(FErrorText);
  except
    on E: Exception do
    begin
      FNetworks := nil;
      FErrorText := 'Wi-Fi scan failed: ' + E.Message;
    end;
  end;
end;

end.
