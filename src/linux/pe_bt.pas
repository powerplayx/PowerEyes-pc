unit pe_bt;
{ Linux Bluetooth analyzer backend.

  Discovery and device metadata are read from BlueZ through the official
  bluetoothctl client.  The backend is read-only and uses no extra service of
  its own, mirroring the role of the Windows Classic/LE implementation. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes;

type
  TBluetoothKind = (bkClassic, bkLE, bkDual);

  TBluetoothDevice = class
  public
    Address: string;
    Name: string;
    Vendor: string;
    DeviceType: string;
    Category: string;
    Kind: TBluetoothKind;
    ClassOfDevice: DWORD;
    Appearance: Word;
    AddressType: Integer;      { -1 unknown, 0 public, 1 random }
    Connected: Boolean;
    Paired: Boolean;
    Remembered: Boolean;
    HasRSSI: Boolean;
    RSSI: Integer;             { dBm }
    Signal: Integer;           { 0..100 }
    HasTxPower: Boolean;
    TxPower: Integer;          { dBm }
    CompanyId: Integer;        { -1 = none }
    ManufacturerData: string;
    ServiceUuids: string;
    AdvertisementType: string;
    LastSeen: TDateTime;
    LastUsed: TDateTime;
    constructor Create;
    function DisplayName: string;
    function TransportLabel: string;
    function AddressTypeLabel: string;
  end;

  TBluetoothDeviceList = class(TList)
  public
    destructor Destroy; override;
    procedure ClearAndFree;
    function FindByAddress(const addr: string): TBluetoothDevice;
  end;

  TBluetoothScanThread = class(TThread)
  private
    FDevices: TBluetoothDeviceList;
    FErrorText: string;
  protected
    procedure Execute; override;
  public
    constructor Create;
    destructor Destroy; override;
    function DetachDevices: TBluetoothDeviceList;
    property ErrorText: string read FErrorText;
  end;

function ScanBluetoothDevices(out errorText: string): TBluetoothDeviceList;
function BluetoothRSSIToSignal(rssi: Integer): Integer;
function BluetoothCompanyName(id: Integer): string;
function BluetoothKindLabel(kind: TBluetoothKind): string;

implementation

uses
  Process, pe_vendor;

function BluetoothCompanyName(id: Integer): string;
begin
  case id of
    $0000: Result := 'Ericsson';
    $0001: Result := 'Nokia';
    $0002: Result := 'Intel';
    $0003: Result := 'IBM';
    $0004: Result := 'Toshiba';
    $0005: Result := '3Com';
    $0006: Result := 'Microsoft';
    $0007: Result := 'Lucent';
    $0008: Result := 'Motorola';
    $0009: Result := 'Infineon';
    $000A: Result := 'Qualcomm';
    $000D: Result := 'Texas Instruments';
    $004C: Result := 'Apple';
    $0059: Result := 'Nordic Semiconductor';
    $0075: Result := 'Samsung Electronics';
    $0087: Result := 'Garmin';
    $00E0: Result := 'Google';
    $02E5: Result := 'Espressif';
  else
    Result := '';
  end;
end;

function BluetoothKindLabel(kind: TBluetoothKind): string;
begin
  case kind of
    bkClassic: Result := 'Classic';
    bkLE: Result := 'Bluetooth LE';
    bkDual: Result := 'Bluetooth LE + Classic';
  else
    Result := 'Bluetooth';
  end;
end;

function BluetoothRSSIToSignal(rssi: Integer): Integer;
begin
  Result := (rssi + 100) * 2;
  if Result < 0 then Result := 0;
  if Result > 100 then Result := 100;
end;

constructor TBluetoothDevice.Create;
begin
  inherited Create;
  Kind := bkLE;
  AddressType := -1;
  CompanyId := -1;
  Signal := 0;
end;

function TBluetoothDevice.TransportLabel: string;
begin
  if Kind = bkClassic then Result := 'Classic'
  else if Kind = bkLE then Result := 'Bluetooth LE'
  else Result := 'Bluetooth LE + Classic';
end;

function TBluetoothDevice.AddressTypeLabel: string;
begin
  if Kind = bkClassic then Result := 'Public'
  else
    case AddressType of
      0: Result := 'Public';
      1: Result := 'Random';
    else
      Result := 'Unknown';
    end;
end;

function TBluetoothDevice.DisplayName: string;
begin
  if Name <> '' then Exit(Name);
  if (DeviceType <> '') and (DeviceType <> 'Bluetooth device') and
     (Pos('appearance', DeviceType) = 0) then
    Exit('Unnamed ' + LowerCase(DeviceType));
  if Vendor <> '' then Exit(Vendor + ' device');
  Result := 'Unnamed device';
end;

destructor TBluetoothDeviceList.Destroy;
begin
  ClearAndFree;
  inherited Destroy;
end;

procedure TBluetoothDeviceList.ClearAndFree;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do TObject(Items[i]).Free;
  Clear;
end;

function TBluetoothDeviceList.FindByAddress(const addr: string): TBluetoothDevice;
var
  i: Integer;
  d: TBluetoothDevice;
begin
  Result := nil;
  for i := 0 to Count - 1 do
  begin
    d := TBluetoothDevice(Items[i]);
    if SameText(d.Address, addr) then Exit(d);
  end;
end;

{ --------------------------------------------------------------- utilities }

function StripAnsi(const text: string): string;
var
  i, j: Integer;
begin
  Result := '';
  i := 1;
  while i <= Length(text) do
  begin
    if (text[i] = #27) and (i + 1 <= Length(text)) and (text[i + 1] = '[') then
    begin
      j := i + 2;
      while (j <= Length(text)) and not (text[j] in ['@'..'~']) do Inc(j);
      i := j + 1;
    end
    else
    begin
      Result := Result + text[i];
      Inc(i);
    end;
  end;
end;

function LinesOf(const text: string): TStringArray;
var
  sl: TStringList;
  i: Integer;
begin
  SetLength(Result, 0);
  sl := TStringList.Create;
  try
    sl.Text := text;
    SetLength(Result, sl.Count);
    for i := 0 to sl.Count - 1 do Result[i] := sl[i];
  finally
    sl.Free;
  end;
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
    if line[i] in [' ', #9, #13, #10] then AddWord
    else cur := cur + line[i];
  end;
  AddWord;
end;

function IsBluetoothAddress(const value: string): Boolean;
var
  i, colons, hex: Integer;
begin
  Result := False;
  if Length(value) <> 17 then Exit;
  colons := 0;
  hex := 0;
  for i := 1 to Length(value) do
  begin
    if value[i] = ':' then
    begin
      if (i = 1) or (i = Length(value)) then Exit;
      Inc(colons);
    end
    else if value[i] in ['0'..'9', 'A'..'F', 'a'..'f'] then
      Inc(hex)
    else
      Exit;
  end;
  Result := (colons = 5) and (hex = 12);
end;

function MapGet(list: TStringList; const key: string): string;
var
  i: Integer;
begin
  Result := '';
  if list = nil then Exit;
  for i := 0 to list.Count - 1 do
    if SameText(list.Names[i], key) then Exit(list.ValueFromIndex[i]);
end;

procedure MapSet(list: TStringList; const key, value: string);
var
  i: Integer;
begin
  for i := 0 to list.Count - 1 do
    if SameText(list.Names[i], key) then
    begin
      list.Values[list.Names[i]] := value;
      Exit;
    end;
  list.Values[key] := value;
end;

function RunCapture(const exe: string; const args: array of string;
  timeoutMs: Integer; out output: string; out exitCode: Integer): Boolean;
var
  p: TProcess;
  i: Integer;
  buf: array[0..4095] of Byte;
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
    deadline := GetTickCount64 + QWord(timeoutMs);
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

function AddressFromObjectPath(const path: string): string;
var
  p, i: Integer;
  s: string;
begin
  Result := '';
  p := Pos('dev_', path);
  if p = 0 then Exit;
  s := Copy(path, p + 4, MaxInt);
  i := 1;
  while (i <= Length(s)) and not (s[i] in ['/', ' ', #9, #13, #10]) do Inc(i);
  s := Copy(s, 1, i - 1);
  for i := 1 to Length(s) do
    if s[i] = '_' then s[i] := ':';
  s := UpperCase(s);
  if IsBluetoothAddress(s) then Result := s;
end;

function FirstErrorLine(const text: string): string;
var
  lines: TStringArray;
  i: Integer;
  line: string;
begin
  Result := '';
  lines := LinesOf(StripAnsi(text));
  for i := 0 to High(lines) do
  begin
    line := Trim(lines[i]);
    if line = '' then Continue;
    if (Pos('Failed', line) > 0) or (Pos('Error', line) > 0) or
       (Pos('No default controller', line) > 0) then
      Exit(line);
  end;
end;

function IconToDeviceType(const icon: string; cod: DWORD;
  out category, deviceType: string): string;
var
  s: string;
begin
  category := '';
  deviceType := 'Bluetooth device';
  s := LowerCase(Trim(icon));
  if s = 'input-keyboard' then
  begin category := 'Input'; deviceType := 'Keyboard'; end
  else if s = 'input-mouse' then
  begin category := 'Input'; deviceType := 'Mouse'; end
  else if s = 'input-gaming' then
  begin category := 'Input'; deviceType := 'Game Controller'; end
  else if s = 'input-tablet' then
  begin category := 'Input'; deviceType := 'Tablet'; end
  else if s = 'input' then
  begin category := 'Input'; deviceType := 'Input Device'; end
  else if (s = 'audio-headset') or (s = 'audio-headphones') then
  begin category := 'Audio'; deviceType := 'Headphones'; end
  else if s = 'audio-speakers' then
  begin category := 'Audio'; deviceType := 'Speaker'; end
  else if (s = 'audio-card') or (s = 'audio') then
  begin category := 'Audio'; deviceType := 'Audio Device'; end
  else if s = 'phone' then
  begin category := 'Phone'; deviceType := 'Phone'; end
  else if s = 'computer' then
  begin category := 'Computer'; deviceType := 'Computer'; end
  else if s = 'video-display' then
  begin category := 'Media'; deviceType := 'Display'; end
  else if (s = 'video-camera') or (s = 'camera-photo') or (s = 'camera-video') then
  begin category := 'Other'; deviceType := 'Camera'; end
  else if s = 'printer' then
  begin category := 'Other'; deviceType := 'Printer'; end
  else if (s = 'network-wireless') or (s = 'network') then
  begin category := 'Network'; deviceType := 'Network Device'; end
  else if s = 'multimedia-player' then
  begin category := 'Media'; deviceType := 'Media Player'; end
  else if s = 'wearable' then
  begin category := 'Wearable'; deviceType := 'Wearable'; end
  else if cod <> 0 then
  begin
    case (cod shr 8) and $1F of
      1: begin category := 'Computer'; deviceType := 'Computer'; end;
      2: begin category := 'Phone'; deviceType := 'Phone'; end;
      4: begin category := 'Audio'; deviceType := 'Audio/Video Device'; end;
      5: begin category := 'Input'; deviceType := 'Peripheral'; end;
      6: begin category := 'Other'; deviceType := 'Imaging Device'; end;
      7: begin category := 'Wearable'; deviceType := 'Wearable'; end;
      9: begin category := 'Health'; deviceType := 'Health Device'; end;
    end;
  end;
  Result := deviceType;
end;

procedure ParseDeviceInfo(const addr, infoText: string; dev: TBluetoothDevice;
  scanNames, scanRssi: TStringList);
var
  lines: TStringArray;
  i: Integer;
  line, name, aliasName, icon, value, uuidName: string;
  p, ip, k: Integer;
  hasLE, hasBREDR, sawMfg: Boolean;
  uuidList: TStringList;
  uuidText: string;

  procedure AddUuid(const n: string);
  begin
    if n = '' then Exit;
    if uuidList.IndexOf(n) >= 0 then Exit;
    uuidList.Add(n);
  end;

begin
  hasLE := False;
  hasBREDR := False;
  sawMfg := False;
  name := '';
  aliasName := '';
  icon := '';
  uuidList := TStringList.Create;
  try
    lines := LinesOf(StripAnsi(infoText));
    for i := 0 to High(lines) do
    begin
      line := Trim(lines[i]);
      if line = '' then Continue;
      if Copy(line, 1, 7) = 'Device ' then
      begin
        if Pos('(random)', line) > 0 then dev.AddressType := 1
        else if Pos('(public)', line) > 0 then dev.AddressType := 0;
        Continue;
      end;
      if Copy(line, 1, 5) = 'Name:' then
      begin
        name := Trim(Copy(line, 6, MaxInt));
        Continue;
      end;
      if Copy(line, 1, 6) = 'Alias:' then
      begin
        aliasName := Trim(Copy(line, 7, MaxInt));
        Continue;
      end;
      if Copy(line, 1, 6) = 'Class:' then
      begin
        value := Trim(Copy(line, 7, MaxInt));
        p := Pos('0x', LowerCase(value));
        if p > 0 then
        begin
          value := Copy(value, p + 2, MaxInt);
          ip := 1;
          while (ip <= Length(value)) and
            (value[ip] in ['0'..'9', 'A'..'F', 'a'..'f']) do Inc(ip);
          dev.ClassOfDevice := DWORD(StrToInt64Def('$' + Copy(value, 1, ip - 1), 0));
        end;
        Continue;
      end;
      if Copy(line, 1, 5) = 'Icon:' then
      begin
        icon := Trim(Copy(line, 6, MaxInt));
        Continue;
      end;
      if Copy(line, 1, 8) = 'Paired:' then
      begin
        if SameText(Trim(Copy(line, 9, MaxInt)), 'yes') then dev.Paired := True;
        Continue;
      end;
      if Copy(line, 1, 8) = 'Bonded:' then
      begin
        if SameText(Trim(Copy(line, 9, MaxInt)), 'yes') then dev.Remembered := True;
        Continue;
      end;
      if Copy(line, 1, 10) = 'Connected:' then
      begin
        if SameText(Trim(Copy(line, 11, MaxInt)), 'yes') then dev.Connected := True;
        Continue;
      end;
      if Copy(line, 1, 3) = 'LE.' then
      begin
        hasLE := True;
        if (Copy(line, 1, 10) = 'LE.Paired:') and
           SameText(Trim(Copy(line, 11, MaxInt)), 'yes') then dev.Paired := True;
        if (Copy(line, 1, 10) = 'LE.Bonded:') and
           SameText(Trim(Copy(line, 11, MaxInt)), 'yes') then dev.Remembered := True;
        if (Copy(line, 1, 13) = 'LE.Connected:') and
           SameText(Trim(Copy(line, 14, MaxInt)), 'yes') then dev.Connected := True;
        Continue;
      end;
      if Copy(line, 1, 6) = 'BREDR.' then
      begin
        hasBREDR := True;
        if (Copy(line, 1, 13) = 'BREDR.Paired:') and
           SameText(Trim(Copy(line, 14, MaxInt)), 'yes') then dev.Paired := True;
        if (Copy(line, 1, 13) = 'BREDR.Bonded:') and
           SameText(Trim(Copy(line, 14, MaxInt)), 'yes') then dev.Remembered := True;
        if (Copy(line, 1, 16) = 'BREDR.Connected:') and
           SameText(Trim(Copy(line, 17, MaxInt)), 'yes') then dev.Connected := True;
        Continue;
      end;
      if Copy(line, 1, 19) = 'ManufacturerData.Key' then
      begin
        value := Trim(Copy(line, Pos(':', line) + 1, MaxInt));
        p := Pos('0x', LowerCase(value));
        if p > 0 then
        begin
          value := Copy(value, p + 2, MaxInt);
          ip := 1;
          while (ip <= Length(value)) and
            (value[ip] in ['0'..'9', 'A'..'F', 'a'..'f']) do Inc(ip);
          if ip > 1 then dev.CompanyId := StrToIntDef('$' + Copy(value, 1, ip - 1), -1);
        end;
        Continue;
      end;
      if Copy(line, 1, 21) = 'ManufacturerData.Value' then
      begin
        sawMfg := True;
        Continue;
      end;
      if Copy(line, 1, 5) = 'UUID:' then
      begin
        value := Trim(Copy(line, 6, MaxInt));
        p := Pos('(', value);
        if p > 0 then
        begin
          uuidName := Trim(Copy(value, 1, p - 1));
          AddUuid(uuidName);
        end;
        Continue;
      end;
      if Copy(line, 1, 5) = 'RSSI:' then
      begin
        value := Trim(Copy(line, 6, MaxInt));
        p := Pos(' ', value);
        if p > 0 then value := Copy(value, 1, p - 1);
        dev.HasRSSI := True;
        dev.RSSI := StrToIntDef(value, 0);
        Continue;
      end;
      if sawMfg then
      begin
        if (line[1] in ['0'..'9', 'A'..'F', 'a'..'f']) and (Pos(':', line) = 0) and
           (dev.ManufacturerData = '') then
          dev.ManufacturerData := line;
        sawMfg := False;
      end;
    end;
  finally
    uuidText := '';
    for k := 0 to uuidList.Count - 1 do
    begin
      if k > 0 then uuidText := uuidText + ', ';
      uuidText := uuidText + uuidList[k];
    end;
    dev.ServiceUuids := uuidText;
    uuidList.Free;
  end;

  if name = '' then name := aliasName;
  if name = '' then name := MapGet(scanNames, addr);
  dev.Name := name;
  dev.Vendor := VendorLookup(addr);
  IconToDeviceType(icon, dev.ClassOfDevice, dev.Category, dev.DeviceType);
  if (scanRssi <> nil) and (not dev.HasRSSI) and (MapGet(scanRssi, addr) <> '') then
  begin
    dev.HasRSSI := True;
    dev.RSSI := StrToIntDef(MapGet(scanRssi, addr), 0);
  end;
  if dev.HasRSSI then dev.Signal := BluetoothRSSIToSignal(dev.RSSI);
  if hasLE and hasBREDR then dev.Kind := bkDual
  else if hasLE then dev.Kind := bkLE
  else if hasBREDR then dev.Kind := bkClassic;
  dev.LastSeen := Now;
end;

function ScanBluetoothDevices(out errorText: string): TBluetoothDeviceList;
var
  showOut, scanOut, devicesOut, infoOut: string;
  showCode, scanCode, devicesCode, infoCode: Integer;
  scanLines, deviceLines: TStringArray;
  scanNames, scanRssi, deviceNames, addresses, leSet, bredrSet: TStringList;
  i, p, q, count: Integer;
  line, seg, addr, rest, err, name: string;
  dev: TBluetoothDevice;
  list: TBluetoothDeviceList;

  procedure AddAddress(const a, n: string);
  begin
    if not IsBluetoothAddress(a) then Exit;
    if addresses.IndexOf(a) < 0 then addresses.Add(a);
    if n <> '' then MapSet(deviceNames, a, n);
  end;

  procedure ParseScanOutput;
  var
    lines: TStringArray;
    k, b, start: Integer;
    l, s, a, tail: string;
  begin
    lines := LinesOf(StripAnsi(scanOut));
    for k := 0 to High(lines) do
    begin
      l := lines[k];
      b := Pos(']', l);
      if b = 0 then Continue;
      s := Trim(Copy(l, b + 1, MaxInt));
      if s = '' then Continue;
      if Copy(s, 1, 7) = 'Device ' then
      begin
        a := Copy(s, 8, 17);
        if not IsBluetoothAddress(a) then Continue;
        a := UpperCase(a);
        tail := Trim(Copy(s, 25, MaxInt));
        if Copy(tail, 1, 5) = 'RSSI:' then
          MapSet(scanRssi, a, Trim(Copy(tail, 6, MaxInt)))
        else if Copy(tail, 1, 5) = 'Name:' then
          MapSet(scanNames, a, Trim(Copy(tail, 6, MaxInt)))
        else if Copy(tail, 1, 6) = 'Alias:' then
          MapSet(scanNames, a, Trim(Copy(tail, 7, MaxInt)))
        else if tail <> '' then
          MapSet(scanNames, a, tail);
        if addresses.IndexOf(a) < 0 then addresses.Add(a);
      end
      else if (Copy(s, 1, 3) = 'LE ') or (Copy(s, 1, 6) = 'BREDR ') then
      begin
        start := Pos('/', s);
        if start = 0 then Continue;
        if Copy(s, 1, 3) = 'LE ' then
          a := AddressFromObjectPath(Copy(s, start, MaxInt))
        else
          a := AddressFromObjectPath(Copy(s, start, MaxInt));
        if a = '' then Continue;
        if Copy(s, 1, 3) = 'LE ' then
        begin
          if leSet.IndexOf(a) < 0 then leSet.Add(a);
        end
        else
        begin
          if bredrSet.IndexOf(a) < 0 then bredrSet.Add(a);
        end;
        if addresses.IndexOf(a) < 0 then addresses.Add(a);
      end;
    end;
  end;

begin
  Result := nil;
  errorText := '';
  addresses := TStringList.Create;
  scanNames := TStringList.Create;
  scanRssi := TStringList.Create;
  deviceNames := TStringList.Create;
  leSet := TStringList.Create;
  bredrSet := TStringList.Create;
  list := TBluetoothDeviceList.Create;
  try
    scanNames.NameValueSeparator := '=';
    scanRssi.NameValueSeparator := '=';
    deviceNames.NameValueSeparator := '=';
    addresses.CaseSensitive := False;
    leSet.CaseSensitive := False;
    bredrSet.CaseSensitive := False;

    if not RunCapture('bluetoothctl', ['show'], 5000, showOut, showCode) then
    begin
      errorText := 'Bluetooth scanning requires BlueZ (bluetoothctl). Install BlueZ to use the Bluetooth Analyzer.';
      Result := nil;
      Exit;
    end;
    showOut := StripAnsi(showOut);
    if (showCode <> 0) or (Pos('Powered: yes', showOut) = 0) then
    begin
      if Pos('No default controller', showOut) > 0 then
        errorText := 'No Bluetooth adapter is available.'
      else if Pos('Powered: no', showOut) > 0 then
        errorText := 'Bluetooth is switched off. Turn Bluetooth on and try again.'
      else
        errorText := 'Bluetooth is switched off or no Bluetooth adapter is available.';
      Result := nil;
      Exit;
    end;

    err := '';
    if not RunCapture('bluetoothctl', ['--timeout', '5', 'scan', 'on'], 12000, scanOut, scanCode) then
      err := 'Bluetooth scan failed: bluetoothctl could not be started.'
    else if scanCode <> 0 then
      err := 'Bluetooth scan failed: ' + FirstErrorLine(scanOut);
    ParseScanOutput;

    if not RunCapture('bluetoothctl', ['devices'], 5000, devicesOut, devicesCode) then
    begin
      if err = '' then err := 'Bluetooth scan failed: bluetoothctl devices could not be started.';
    end
    else
    begin
      deviceLines := LinesOf(StripAnsi(devicesOut));
      for i := 0 to High(deviceLines) do
      begin
        line := Trim(deviceLines[i]);
        if Copy(line, 1, 7) <> 'Device ' then Continue;
        addr := UpperCase(Copy(line, 8, 17));
        if not IsBluetoothAddress(addr) then Continue;
        name := Trim(Copy(line, 25, MaxInt));
        AddAddress(addr, name);
      end;
    end;

    if (addresses.Count = 0) and (err <> '') then
    begin
      errorText := err;
      Result := nil;
      Exit;
    end;

    for i := 0 to addresses.Count - 1 do
    begin
      if i >= 128 then Break;
      addr := addresses[i];
      dev := TBluetoothDevice.Create;
      try
        dev.Address := addr;
        if leSet.IndexOf(addr) >= 0 then dev.Kind := bkLE
        else if bredrSet.IndexOf(addr) >= 0 then dev.Kind := bkClassic;
        infoOut := '';
        infoCode := -1;
        if RunCapture('bluetoothctl', ['info', addr], 4000, infoOut, infoCode) and
           (infoCode = 0) and (Trim(infoOut) <> '') then
          ParseDeviceInfo(addr, infoOut, dev, scanNames, scanRssi)
        else
        begin
          dev.Name := MapGet(scanNames, addr);
          if dev.Name = '' then dev.Name := MapGet(deviceNames, addr);
          dev.Vendor := VendorLookup(addr);
          dev.DeviceType := 'Bluetooth device';
          dev.LastSeen := Now;
          if MapGet(scanRssi, addr) <> '' then
          begin
            dev.HasRSSI := True;
            dev.RSSI := StrToIntDef(MapGet(scanRssi, addr), 0);
            dev.Signal := BluetoothRSSIToSignal(dev.RSSI);
          end;
        end;
        if dev.Name = '' then dev.Name := MapGet(deviceNames, addr);
        list.Add(dev);
      except
        dev.Free;
        raise;
      end;
    end;

    if (list.Count = 0) and (err <> '') then
    begin
      list.Free;
      errorText := err;
      Result := nil;
      Exit;
    end;
    Result := list;
    list := nil;
  finally
    addresses.Free;
    scanNames.Free;
    scanRssi.Free;
    deviceNames.Free;
    leSet.Free;
    bredrSet.Free;
    list.Free;
  end;
end;

constructor TBluetoothScanThread.Create;
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FDevices := nil;
  FErrorText := '';
end;

destructor TBluetoothScanThread.Destroy;
begin
  FDevices.Free;
  inherited Destroy;
end;

function TBluetoothScanThread.DetachDevices: TBluetoothDeviceList;
begin
  Result := FDevices;
  FDevices := nil;
end;

procedure TBluetoothScanThread.Execute;
begin
  try
    FDevices := ScanBluetoothDevices(FErrorText);
  except
    on E: Exception do
    begin
      FDevices := nil;
      FErrorText := 'Bluetooth scan failed: ' + E.Message;
    end;
  end;
end;

end.
