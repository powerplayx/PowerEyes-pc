unit pe_bt;
{ Bluetooth discovery for the PowerEyes Bluetooth Analyzer.
  Classic devices are enumerated through the Windows Bluetooth API (with an
  active inquiry) and Bluetooth LE advertisements are collected through the
  Windows Runtime BluetoothLEAdvertisementWatcher. Both run in one worker. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Windows;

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
  SyncObjs, pe_vendor;

const
  BLUETOOTH_MAX_NAME_SIZE = 248;
  ERROR_NO_MORE_ITEMS_ = 259;
  CLASSIC_TIMEOUT_MULTIPLIER = 2;
  BLE_SCAN_WINDOW_MS = 3200;

  IID_IUnknown_: TGUID = '{00000000-0000-0000-c000-000000000046}';
  IID_IAgileObject_: TGUID = '{94ea2b94-e9cc-49e0-c0ff-ee64ca8f5b90}';
  IID_IBluetoothLEAdvertisementWatcher_: TGUID = '{a6ac336f-f3d3-4297-8d6c-c81ea6623f40}';
  IID_IBluetoothLEAdvertisementWatcher2_: TGUID = '{01bf26bc-b164-5805-90a3-e8a7997ff225}';
  IID_IBluetoothLEAdvertisementReceivedEventArgs2_: TGUID = '{12d9c87b-0399-5f0e-a348-53b02b6b162e}';
  IID_IBufferByteAccess_: TGUID = '{905a0fef-bc53-11df-8c49-001e4fc686da}';
  IID_ReceivedTypedEventHandler_: TGUID = '{90eb4eca-d465-5ea0-a61c-033c8c5ecef2}';

type
  HSTRING_ = Pointer;
  PPointerArray = ^TInterfaceVTable;
  TInterfaceVTable = array[0..63] of Pointer;

  TCOMQueryInterface = function(This: Pointer; constref iid: TGUID; out intf: Pointer): HRESULT; stdcall;
  TCOMAddRef = function(This: Pointer): LongInt; stdcall;
  TCOMRelease = function(This: Pointer): LongInt; stdcall;
  TGetPointer = function(This: Pointer; out value: Pointer): HRESULT; stdcall;
  TGetUInt32 = function(This: Pointer; out value: UInt32): HRESULT; stdcall;
  TGetUInt16 = function(This: Pointer; out value: Word): HRESULT; stdcall;
  TGetInt32 = function(This: Pointer; out value: Integer): HRESULT; stdcall;
  TGetInt16 = function(This: Pointer; out value: SmallInt): HRESULT; stdcall;
  TGetQWord = function(This: Pointer; out value: QWord): HRESULT; stdcall;
  TGetByte = function(This: Pointer; out value: Byte): HRESULT; stdcall;
  TGetGuid = function(This: Pointer; out value: TGUID): HRESULT; stdcall;
  TNoArg = function(This: Pointer): HRESULT; stdcall;
  TPutInt32 = function(This: Pointer; value: Integer): HRESULT; stdcall;
  TAddEventHandler = function(This: Pointer; handler: Pointer; out token: Int64): HRESULT; stdcall;
  TRemoveEventHandler = function(This: Pointer; token: Int64): HRESULT; stdcall;
  TVectorGetPointerAt = function(This: Pointer; index: UInt32; out value: Pointer): HRESULT; stdcall;
  TVectorGetGuidAt = function(This: Pointer; index: UInt32; out value: TGUID): HRESULT; stdcall;

  TWindowsCreateStringFn = function(sourceString: PWideChar; length: UInt32;
    out stringOut: HSTRING_): HRESULT; stdcall;
  TWindowsDeleteStringFn = function(stringIn: HSTRING_): HRESULT; stdcall;
  TWindowsGetStringRawBufferFn = function(stringIn: HSTRING_; out length: UInt32): PWideChar; stdcall;
  TRoInitializeFn = function(initType: Integer): HRESULT; stdcall;
  TRoUninitializeFn = procedure; stdcall;
  TRoActivateInstanceFn = function(activatableClassId: HSTRING_; out instance: Pointer): HRESULT; stdcall;

  { Classic Bluetooth API records (bluetoothapis.h). }
  TBluetoothAddress = record
    case Integer of
      0: (ullLong: QWord);
      1: (rgBytes: array[0..5] of Byte);
  end;

  TBluetoothDeviceInfo = record
    dwSize: DWORD;
    Address: TBluetoothAddress;
    ulClassofDevice: DWORD;
    fConnected: BOOL;
    fRemembered: BOOL;
    fAuthenticated: BOOL;
    stLastSeen: SYSTEMTIME;
    stLastUsed: SYSTEMTIME;
    szName: array[0..BLUETOOTH_MAX_NAME_SIZE - 1] of WideChar;
  end;

  TBluetoothFindRadioParams = record
    dwSize: DWORD;
  end;

  TBluetoothDeviceSearchParams = record
    dwSize: DWORD;
    fReturnAuthenticated: BOOL;
    fReturnRemembered: BOOL;
    fReturnUnknown: BOOL;
    fReturnConnected: BOOL;
    fIssueInquiry: BOOL;
    cTimeoutMultiplier: Byte;
    hRadio: THandle;
  end;

  { Raw COM delegate used for BluetoothLEAdvertisementWatcher.Received. }
  PBleHandler = ^TBleHandler;
  TBleHandlerVtbl = record
    QueryInterface: TCOMQueryInterface;
    AddRef: TCOMAddRef;
    Release: TCOMRelease;
    Invoke: function(This, sender, args: Pointer): HRESULT; stdcall;
  end;
  PBleHandlerVtbl = ^TBleHandlerVtbl;

  TBleCollector = class
  public
    Lock: TCriticalSection;
    Devices: TBluetoothDeviceList;
    Done: Boolean;
    RefCount: LongInt;
    constructor Create;
    destructor Destroy; override;
    procedure AddRef;
    procedure Release;
  end;

  TBleHandler = record
    Vtbl: PBleHandlerVtbl;
    RefCount: LongInt;
    Collector: TBleCollector;
  end;

var
  BleHandlerVtblGlobal: TBleHandlerVtbl;
  ComBaseCreateString: TWindowsCreateStringFn = nil;
  ComBaseDeleteString: TWindowsDeleteStringFn = nil;
  ComBaseGetStringRawBuffer: TWindowsGetStringRawBufferFn = nil;
  ComBaseRoInitialize: TRoInitializeFn = nil;
  ComBaseRoUninitialize: TRoUninitializeFn = nil;
  ComBaseRoActivateInstance: TRoActivateInstanceFn = nil;
  WinRtAvailable: Boolean = False;

function BluetoothFindFirstRadio(var p: TBluetoothFindRadioParams; out phRadio: THandle): THandle; stdcall; external 'bthprops.cpl' name 'BluetoothFindFirstRadio';
function BluetoothFindNextRadio(hFind: THandle; out phRadio: THandle): BOOL; stdcall; external 'bthprops.cpl' name 'BluetoothFindNextRadio';
function BluetoothFindRadioClose(hFind: THandle): BOOL; stdcall; external 'bthprops.cpl' name 'BluetoothFindRadioClose';
function BluetoothFindFirstDevice(var p: TBluetoothDeviceSearchParams; var info: TBluetoothDeviceInfo): THandle; stdcall; external 'bthprops.cpl' name 'BluetoothFindFirstDevice';
function BluetoothFindNextDevice(hFind: THandle; var info: TBluetoothDeviceInfo): BOOL; stdcall; external 'bthprops.cpl' name 'BluetoothFindNextDevice';
function BluetoothFindDeviceClose(hFind: THandle): BOOL; stdcall; external 'bthprops.cpl' name 'BluetoothFindDeviceClose';

procedure InitComBase;
var
  lib: HMODULE;
begin
  lib := LoadLibrary('combase.dll');
  if lib = 0 then Exit;
  ComBaseCreateString := TWindowsCreateStringFn(GetProcAddress(lib, 'WindowsCreateString'));
  ComBaseDeleteString := TWindowsDeleteStringFn(GetProcAddress(lib, 'WindowsDeleteString'));
  ComBaseGetStringRawBuffer := TWindowsGetStringRawBufferFn(GetProcAddress(lib, 'WindowsGetStringRawBuffer'));
  ComBaseRoInitialize := TRoInitializeFn(GetProcAddress(lib, 'RoInitialize'));
  ComBaseRoUninitialize := TRoUninitializeFn(GetProcAddress(lib, 'RoUninitialize'));
  ComBaseRoActivateInstance := TRoActivateInstanceFn(GetProcAddress(lib, 'RoActivateInstance'));
  WinRtAvailable := (ComBaseCreateString <> nil) and (ComBaseDeleteString <> nil) and
    (ComBaseGetStringRawBuffer <> nil) and (ComBaseRoInitialize <> nil) and
    (ComBaseRoUninitialize <> nil) and (ComBaseRoActivateInstance <> nil);
end;

{ ----------------------------------------------------------- small helpers }

function Vtbl(obj: Pointer): PPointerArray; inline;
begin
  Result := PPointerArray(PPointer(obj)^);
end;

function HResultHex(code: HRESULT): string;
begin
  Result := Format('0x%.8X', [Cardinal(code)]);
end;

function TrimError(const text: string): string;
begin
  Result := StringReplace(Trim(text), #13, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #10, ' ', [rfReplaceAll]);
end;

function FormatBluetoothAddress(value: QWord): string;
begin
  Result := Format('%.2X:%.2X:%.2X:%.2X:%.2X:%.2X',
    [(value shr 40) and $FF, (value shr 32) and $FF, (value shr 24) and $FF,
     (value shr 16) and $FF, (value shr 8) and $FF, value and $FF]);
end;

function AddressFromInfo(const info: TBluetoothDeviceInfo): string;
begin
  Result := Format('%.2X:%.2X:%.2X:%.2X:%.2X:%.2X',
    [info.Address.rgBytes[5], info.Address.rgBytes[4], info.Address.rgBytes[3],
     info.Address.rgBytes[2], info.Address.rgBytes[1], info.Address.rgBytes[0]]);
end;

function SystemTimeValue(const st: SYSTEMTIME): TDateTime;
begin
  Result := 0;
  if (st.wYear < 1601) or (st.wMonth < 1) or (st.wMonth > 12) or (st.wDay < 1) or
     (st.wDay > 31) then Exit;
  try
    Result := EncodeDate(st.wYear, st.wMonth, st.wDay) +
      EncodeTime(st.wHour, st.wMinute, st.wSecond, 0);
  except
    Result := 0;
  end;
end;

function BytesToHex(const data: array of Byte; maxBytes: Integer): string;
var
  i, n: Integer;
begin
  Result := '';
  n := Length(data);
  if n > maxBytes then n := maxBytes;
  for i := 0 to n - 1 do
  begin
    if i > 0 then Result := Result + ' ';
    Result := Result + Format('%.2X', [data[i]]);
  end;
  if Length(data) > n then Result := Result + ' …';
end;

function UuidText(const g: TGUID): string;
begin
  { Bluetooth SIG base UUID: 0000xxxx-0000-1000-8000-00805F9B34FB. }
  if (g.Data2 = $0000) and (g.Data3 = $1000) and (g.Data4[0] = $80) and
     (g.Data4[1] = $00) and (g.Data4[2] = $00) and (g.Data4[3] = $80) and
     (g.Data4[4] = $5F) and (g.Data4[5] = $9B) and (g.Data4[6] = $34) and
     (g.Data4[7] = $FB) then
  begin
    if (g.Data1 and $FFFF0000) = 0 then
      Result := Format('0x%.4X', [g.Data1 and $FFFF])
    else
      Result := GUIDToString(g);
    Exit;
  end;
  Result := GUIDToString(g);
  if (Length(Result) > 2) and (Result[1] = '{') and (Result[Length(Result)] = '}') then
    Result := Copy(Result, 2, Length(Result) - 2);
end;

function HResultMessagePrefix(const action: string; code: HRESULT): string;
begin
  if code = HRESULT($80070005) then
    Result := action + ' was denied. Turn on Bluetooth and allow nearby-device access.'
  else if code = HRESULT($8007048F) then
    Result := action + ' failed because the Bluetooth radio is off.'
  else
    Result := action + ' failed (' + HResultHex(code) + ').';
end;

{ ----------------------------------------------------- device type decoding }

procedure DecodeClassOfDevice(cod: DWORD; out category, deviceType: string);
var
  major, minor: Integer;
  service: DWORD;
begin
  category := 'Other';
  deviceType := 'Bluetooth device';
  if cod = 0 then Exit;
  major := (cod shr 8) and $1F;
  minor := (cod shr 2) and $3F;
  service := cod shr 13;
  case major of
    0:
      begin
        if (service and $40) <> 0 then
        begin
          category := 'Audio';
          deviceType := 'Audio device';
        end
        else if (service and $80) <> 0 then
        begin
          category := 'Phone';
          deviceType := 'Phone accessory';
        end
        else if (service and $04) <> 0 then
        begin
          category := 'Network';
          deviceType := 'Network device';
        end;
      end;
    1:
      begin
        category := 'Computer';
        case minor of
          1: deviceType := 'Desktop PC';
          2: deviceType := 'Server';
          3: deviceType := 'Laptop';
          4: deviceType := 'Handheld PC';
          5: deviceType := 'Palm-size PC';
          6: deviceType := 'Wearable computer';
          7: deviceType := 'Tablet';
        else
          deviceType := 'Computer';
        end;
      end;
    2:
      begin
        category := 'Phone';
        case minor of
          1: deviceType := 'Cellular phone';
          2: deviceType := 'Cordless phone';
          3: deviceType := 'Smartphone';
          4: deviceType := 'Modem / voice gateway';
        else
          deviceType := 'Phone';
        end;
      end;
    3:
      begin
        category := 'Network';
        deviceType := 'Network access point';
      end;
    4:
      begin
        category := 'Audio';
        case minor of
          1: deviceType := 'Headset';
          2: deviceType := 'Hands-free headset';
          4: deviceType := 'Microphone';
          5: deviceType := 'Speaker';
          6: deviceType := 'Headphones';
          7: deviceType := 'Portable audio player';
          8: deviceType := 'Car audio';
          9: deviceType := 'Set-top box';
          10: deviceType := 'Hi-Fi audio';
          11: deviceType := 'VCR';
          12: deviceType := 'Video camera';
          13: deviceType := 'Camcorder';
          14: deviceType := 'Video monitor';
          15: deviceType := 'Display with speakers';
          16: deviceType := 'Video conferencing';
          18: deviceType := 'Gaming device';
        else
          deviceType := 'Audio / video device';
        end;
      end;
    5:
      begin
        category := 'Input';
        case minor of
          1: deviceType := 'Joystick';
          2: deviceType := 'Game controller';
          3: deviceType := 'Remote control';
          4: deviceType := 'Sensing device';
          5: deviceType := 'Digitizer tablet';
          6: deviceType := 'Card reader';
          7: deviceType := 'Digital pen';
          8: deviceType := 'Barcode scanner';
          9: deviceType := 'Handheld game console';
          10: deviceType := 'PDA';
          11: deviceType := 'Portable media player';
          12: deviceType := 'Keyboard';
          13: deviceType := 'Mouse';
          14: deviceType := 'Keyboard / mouse combo';
        else
          deviceType := 'Peripheral';
        end;
      end;
    6:
      begin
        category := 'Imaging';
        case minor of
          4: deviceType := 'Display';
          8: deviceType := 'Camera';
          16: deviceType := 'Scanner';
          32: deviceType := 'Printer';
        else
          deviceType := 'Imaging device';
        end;
      end;
    7:
      begin
        category := 'Wearable';
        case minor of
          1: deviceType := 'Smartwatch';
          2: deviceType := 'Pager';
          3: deviceType := 'Wearable jacket';
          4: deviceType := 'Smart helmet';
          5: deviceType := 'Smart glasses';
        else
          deviceType := 'Wearable device';
        end;
      end;
    8:
      begin
        category := 'Other';
        case minor of
          1: deviceType := 'Robot';
          2: deviceType := 'Toy vehicle';
          3: deviceType := 'Toy doll';
          4: deviceType := 'Toy controller';
          5: deviceType := 'Game controller';
        else
          deviceType := 'Toy';
        end;
      end;
    9:
      begin
        category := 'Health';
        case minor of
          1: deviceType := 'Blood-pressure monitor';
          2: deviceType := 'Thermometer';
          3: deviceType := 'Weighing scale';
          4: deviceType := 'Glucose meter';
          5: deviceType := 'Pulse oximeter';
          6: deviceType := 'Heart-rate sensor';
          7: deviceType := 'Health data display';
          8: deviceType := 'Step counter';
          9: deviceType := 'Body composition analyzer';
          10: deviceType := 'Peak flow monitor';
          11: deviceType := 'Medication monitor';
          12: deviceType := 'Knee prosthesis';
          13: deviceType := 'Ankle prosthesis';
          14: deviceType := 'Prosthetic arm';
          15: deviceType := 'Insulin pump';
          16: deviceType := 'Health sensor';
        else
          deviceType := 'Health device';
        end;
      end;
    31:
      begin
        category := 'Other';
        deviceType := 'Bluetooth device';
      end;
  end;
end;

procedure DecodeAppearance(appearance: Word; out category, deviceType: string);
var
  cat, val: Integer;
begin
  category := 'Other';
  deviceType := 'Bluetooth LE device';
  if appearance = 0 then Exit;
  cat := appearance shr 6;
  val := appearance and $3F;
  case cat of
    1: begin category := 'Phone'; deviceType := 'Phone'; end;
    2: begin category := 'Computer'; deviceType := 'Computer'; end;
    3:
      begin
        category := 'Wearable';
        case val of
          1: deviceType := 'Sports watch';
          2: deviceType := 'Running watch';
        else
          deviceType := 'Smartwatch';
        end;
      end;
    4: begin category := 'Other'; deviceType := 'Clock'; end;
    5: begin category := 'Other'; deviceType := 'Display'; end;
    6: begin category := 'Input'; deviceType := 'Remote control'; end;
    7: begin category := 'Wearable'; deviceType := 'Smart glasses'; end;
    8: begin category := 'Other'; deviceType := 'Tag'; end;
    9: begin category := 'Other'; deviceType := 'Keyring'; end;
    10: begin category := 'Media'; deviceType := 'Media player'; end;
    11: begin category := 'Other'; deviceType := 'Barcode scanner'; end;
    12: begin category := 'Health'; deviceType := 'Thermometer'; end;
    13: begin category := 'Health'; deviceType := 'Heart-rate sensor'; end;
    14: begin category := 'Health'; deviceType := 'Blood-pressure monitor'; end;
    15:
      begin
        category := 'Input';
        case val of
          1: deviceType := 'Keyboard';
          2: deviceType := 'Mouse';
          3: deviceType := 'Joystick';
          4: deviceType := 'Game controller';
        else
          deviceType := 'Input device';
        end;
      end;
    16: begin category := 'Health'; deviceType := 'Glucose meter'; end;
    17: begin category := 'Health'; deviceType := 'Running / walking sensor'; end;
    18: begin category := 'Health'; deviceType := 'Cycling sensor'; end;
    19: begin category := 'Health'; deviceType := 'Pulse oximeter'; end;
    20: begin category := 'Health'; deviceType := 'Weight scale'; end;
    21: begin category := 'Other'; deviceType := 'Outdoor sensor'; end;
    28: begin category := 'Health'; deviceType := 'Hearing aid'; end;
    37: begin category := 'Audio'; deviceType := 'Wearable audio device'; end;
  else
    begin
      category := 'Other';
      deviceType := Format('Bluetooth LE device (appearance 0x%.4X)', [appearance]);
    end;
  end;
end;

{ ----------------------------------------------------- company identification }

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

{ ------------------------------------------------------------ TBluetoothDevice }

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

{ ------------------------------------------------------------ TBluetoothDeviceList }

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

{ --------------------------------------------------------------- BLE collector }

constructor TBleCollector.Create;
begin
  inherited Create;
  Lock := TCriticalSection.Create;
  Devices := TBluetoothDeviceList.Create;
  Done := False;
  RefCount := 1;
end;

destructor TBleCollector.Destroy;
begin
  Devices.Free;
  Lock.Free;
  inherited Destroy;
end;

procedure TBleCollector.AddRef;
begin
  InterlockedIncrement(RefCount);
end;

procedure TBleCollector.Release;
begin
  if InterlockedDecrement(RefCount) = 0 then Free;
end;

{ ------------------------------------------------------------- BLE COM handler }

function BleHandler_QueryInterface(This: Pointer; constref iid: TGUID; out intf: Pointer): HRESULT; stdcall;
begin
  if IsEqualGUID(iid, IID_IUnknown_) or IsEqualGUID(iid, IID_IAgileObject_) or
     IsEqualGUID(iid, IID_ReceivedTypedEventHandler_) then
  begin
    intf := This;
    InterlockedIncrement(PBleHandler(This)^.RefCount);
    Result := S_OK;
  end
  else
  begin
    intf := nil;
    Result := E_NOINTERFACE;
  end;
end;

function BleHandler_AddRef(This: Pointer): LongInt; stdcall;
begin
  Result := InterlockedIncrement(PBleHandler(This)^.RefCount);
end;

function BleHandler_Release(This: Pointer): LongInt; stdcall;
var
  h: PBleHandler;
  c: TBleCollector;
begin
  h := PBleHandler(This);
  Result := InterlockedDecrement(h^.RefCount);
  if Result = 0 then
  begin
    c := h^.Collector;
    h^.Collector := nil;
    Dispose(h);
    if c <> nil then c.Release;
  end;
end;

function ReadBufferBytes(buf: Pointer; out data: TBytes): Boolean;
var
  acc: Pointer;
  raw: Pointer;
  len: UInt32;
begin
  Result := False;
  SetLength(data, 0);
  if buf = nil then Exit;
  acc := nil;
  if TCOMQueryInterface(Vtbl(buf)^[0])(buf, IID_IBufferByteAccess_, acc) <> 0 then Exit;
  if acc = nil then Exit;
  try
    len := 0;
    if TGetUInt32(Vtbl(buf)^[7])(buf, len) <> 0 then Exit;
    if len > 4096 then len := 4096;
    raw := nil;
    if TGetPointer(Vtbl(acc)^[3])(acc, raw) <> 0 then Exit;
    if raw = nil then Exit;
    SetLength(data, len);
    if len > 0 then Move(raw^, data[0], len);
    Result := True;
  finally
    TCOMRelease(Vtbl(acc)^[2])(acc);
  end;
end;

procedure MergeBleIntoDevice(dev: TBluetoothDevice; rssi: SmallInt;
  const name, manufacturerData, serviceUuids, advType: string; addrType: Integer;
  appearance: Word; hasTx, txPower: Integer; companyId: Integer);
begin
  if dev.Kind = bkClassic then dev.Kind := bkDual;
  if dev.Name = '' then dev.Name := name
  else if name <> '' then dev.Name := name;
  if not dev.HasRSSI or (rssi > dev.RSSI) then
  begin
    dev.HasRSSI := True;
    dev.RSSI := rssi;
    dev.Signal := BluetoothRSSIToSignal(rssi);
  end;
  if addrType >= 0 then
  begin
    if (dev.Kind = bkDual) and (addrType = 0) then dev.AddressType := 0
    else if dev.AddressType < 0 then dev.AddressType := addrType
    else if dev.Kind = bkLE then dev.AddressType := addrType;
  end;
  if appearance <> 0 then dev.Appearance := appearance;
  if hasTx <> 0 then
  begin
    dev.HasTxPower := True;
    dev.TxPower := txPower;
  end;
  if manufacturerData <> '' then
  begin
    dev.ManufacturerData := manufacturerData;
    if companyId >= 0 then dev.CompanyId := companyId;
  end;
  if serviceUuids <> '' then dev.ServiceUuids := serviceUuids;
  if advType <> '' then dev.AdvertisementType := advType;
  dev.LastSeen := Now;
end;

function BleHandler_Invoke(This, sender, args: Pointer): HRESULT; stdcall;
var
  h: PBleHandler;
  c: TBleCollector;
  av: PPointerArray;
  adv, adv2, vec, item, buf, ref: Pointer;
  rssi: SmallInt;
  addr: QWord;
  addrType, advType, i, companyId, firstCompanyId, txPower, hasTx: Integer;
  count: UInt32;
  appearance: Word;
  localName, manufacturerData, serviceUuids, advTypeText, addrText: string;
  nameU: UnicodeString;
  hname: HSTRING_;
  pname: PWideChar;
  nlen: UInt32;
  data: TBytes;
  guid: TGUID;
  dev: TBluetoothDevice;
  part: string;
  company: Word;
  b: Byte;
  txVal: SmallInt;

  procedure ReleasePtr(p: Pointer);
  begin
    if p <> nil then TCOMRelease(Vtbl(p)^[2])(p);
  end;

begin
  Result := S_OK;
  h := PBleHandler(This);
  c := h^.Collector;
  if (c = nil) or (args = nil) then Exit;
  try
    av := Vtbl(args);
    rssi := 0;
    if TGetInt16(av^[6])(args, rssi) <> 0 then Exit;
    addr := 0;
    if TGetQWord(av^[7])(args, addr) <> 0 then Exit;
    advType := 0;
    TGetInt32(av^[8])(args, advType);
    addrType := -1;
    txPower := 0;
    hasTx := 0;
    adv2 := nil;
    if TCOMQueryInterface(av^[0])(args, IID_IBluetoothLEAdvertisementReceivedEventArgs2_, adv2) = 0 then
    begin
      if adv2 <> nil then
      begin
        try
          TGetInt32(Vtbl(adv2)^[6])(adv2, addrType);
          ref := nil;
          if (TGetPointer(Vtbl(adv2)^[7])(adv2, ref) = 0) and (ref <> nil) then
          begin
            txVal := 0;
            if TGetInt16(Vtbl(ref)^[6])(ref, txVal) = 0 then
            begin
              txPower := txVal;
              hasTx := 1;
            end;
            TCOMRelease(Vtbl(ref)^[2])(ref);
          end;
        finally
          TCOMRelease(Vtbl(adv2)^[2])(adv2);
        end;
      end
      else
        addrType := -1;
    end;

    localName := '';
    manufacturerData := '';
    serviceUuids := '';
    appearance := 0;
    firstCompanyId := -1;

    adv := nil;
    if TGetPointer(av^[10])(args, adv) = 0 then
    begin
      if adv <> nil then
      begin
        try
          hname := nil;
          if (TGetPointer(Vtbl(adv)^[8])(adv, hname) = 0) and (hname <> nil) then
          begin
            pname := ComBaseGetStringRawBuffer(hname, nlen);
            SetString(nameU, pname, nlen);
            localName := UTF8Encode(nameU);
            ComBaseDeleteString(hname);
          end;

          { Service UUIDs. }
          vec := nil;
          if TGetPointer(Vtbl(adv)^[10])(adv, vec) = 0 then
          begin
            if vec <> nil then
            begin
              try
                count := 0;
                TGetUInt32(Vtbl(vec)^[7])(vec, count);
                for i := 0 to Min(Integer(count) - 1, 15) do
                begin
                  if TVectorGetGuidAt(Vtbl(vec)^[6])(vec, i, guid) <> 0 then Continue;
                  part := UuidText(guid);
                  if serviceUuids <> '' then serviceUuids := serviceUuids + ', ';
                  serviceUuids := serviceUuids + part;
                end;
              finally
                ReleasePtr(vec);
              end;
            end;
          end;

          { Manufacturer data. }
          vec := nil;
          if TGetPointer(Vtbl(adv)^[11])(adv, vec) = 0 then
          begin
            if vec <> nil then
            begin
              try
                count := 0;
                TGetUInt32(Vtbl(vec)^[7])(vec, count);
                for i := 0 to Min(Integer(count) - 1, 7) do
                begin
                  item := nil;
                  if TVectorGetPointerAt(Vtbl(vec)^[6])(vec, i, item) <> 0 then Continue;
                  if item = nil then Continue;
                  try
                    company := 0;
                    if TGetUInt16(Vtbl(item)^[6])(item, company) = 0 then
                    begin
                      if firstCompanyId < 0 then firstCompanyId := Integer(company);
                      companyId := Integer(company);
                      part := Format('%.4X', [company]);
                      if BluetoothCompanyName(companyId) <> '' then
                        part := part + ' (' + BluetoothCompanyName(companyId) + ')';
                      buf := nil;
                      if TGetPointer(Vtbl(item)^[8])(item, buf) = 0 then
                      begin
                        if buf <> nil then
                        begin
                          try
                            if ReadBufferBytes(buf, data) and (Length(data) > 0) then
                              part := part + ': ' + BytesToHex(data, 32);
                          finally
                            ReleasePtr(buf);
                          end;
                        end;
                      end;
                      if manufacturerData <> '' then manufacturerData := manufacturerData + '; ';
                      manufacturerData := manufacturerData + part;
                    end;
                  finally
                    ReleasePtr(item);
                  end;
                end;
              finally
                ReleasePtr(vec);
              end;
            end;
          end;

          { Data sections: appearance (0x19) and TX power level (0x0A). }
          vec := nil;
          if TGetPointer(Vtbl(adv)^[12])(adv, vec) = 0 then
          begin
            if vec <> nil then
            begin
              try
                count := 0;
                TGetUInt32(Vtbl(vec)^[7])(vec, count);
                for i := 0 to Min(Integer(count) - 1, 31) do
                begin
                  item := nil;
                  if TVectorGetPointerAt(Vtbl(vec)^[6])(vec, i, item) <> 0 then Continue;
                  if item = nil then Continue;
                  try
                    b := 0;
                    if TGetByte(Vtbl(item)^[6])(item, b) <> 0 then Continue;
                    buf := nil;
                    if TGetPointer(Vtbl(item)^[8])(item, buf) <> 0 then Continue;
                    if buf = nil then Continue;
                    try
                      if not ReadBufferBytes(buf, data) then Continue;
                      if (b = $19) and (Length(data) >= 2) then
                      begin
                        appearance := Word(data[0]) or (Word(data[1]) shl 8);
                      end
                      else if (b = $0A) and (Length(data) >= 1) then
                      begin
                        txPower := ShortInt(data[0]);
                        hasTx := 1;
                      end;
                    finally
                      ReleasePtr(buf);
                    end;
                  finally
                    ReleasePtr(item);
                  end;
                end;
              finally
                ReleasePtr(vec);
              end;
            end;
          end;
        finally
          ReleasePtr(adv);
        end;
      end;
    end;

    case advType of
      0: advTypeText := 'Connectable undirected';
      1: advTypeText := 'Connectable directed';
      2: advTypeText := 'Scannable undirected';
      3: advTypeText := 'Non-connectable';
      4: advTypeText := 'Scan response';
      5: advTypeText := 'Extended';
    else
      advTypeText := '';
    end;

    addrText := FormatBluetoothAddress(addr);
    c.Lock.Enter;
    try
      if c.Done or (c.Devices = nil) then Exit;
      dev := c.Devices.FindByAddress(addrText);
      if dev = nil then
      begin
        dev := TBluetoothDevice.Create;
        dev.Address := addrText;
        dev.Kind := bkLE;
        c.Devices.Add(dev);
      end;
      MergeBleIntoDevice(dev, rssi, localName, manufacturerData, serviceUuids,
        advTypeText, addrType, appearance, hasTx, txPower, firstCompanyId);
    finally
      c.Lock.Leave;
    end;
  except
    { A malformed advertisement must never take down the scan thread. }
    Result := S_OK;
  end;
end;

{ ---------------------------------------------------------- classic discovery }

procedure AddClassicInfo(list: TBluetoothDeviceList; const info: TBluetoothDeviceInfo);
var
  addr, name: string;
  dev: TBluetoothDevice;
  d: TDateTime;
begin
  addr := AddressFromInfo(info);
  if addr = '' then Exit;
  dev := list.FindByAddress(addr);
  if dev = nil then
  begin
    dev := TBluetoothDevice.Create;
    dev.Address := addr;
    dev.Kind := bkClassic;
    dev.AddressType := 0;
    list.Add(dev);
  end;
  if info.ulClassofDevice <> 0 then dev.ClassOfDevice := info.ulClassofDevice;
  if info.fConnected then dev.Connected := True;
  if info.fRemembered then dev.Remembered := True;
  if info.fAuthenticated then dev.Paired := True;
  if info.szName[0] <> #0 then
  begin
    name := UTF8Encode(UnicodeString(PWideChar(@info.szName[0])));
    if name <> '' then dev.Name := name;
  end;
  d := SystemTimeValue(info.stLastSeen);
  if d > 0 then dev.LastSeen := d;
  d := SystemTimeValue(info.stLastUsed);
  if d > 0 then dev.LastUsed := d;
end;

function ClassicErrorText(const action: string; code: DWORD): string;
var
  msg: string;
begin
  msg := TrimError(SysErrorMessage(code));
  if msg = '' then msg := 'error ' + IntToStr(code);
  Result := action + ' failed: ' + msg + ' (' + IntToStr(code) + ').';
end;

function ScanClassicDevices(out errorText: string): TBluetoothDeviceList;
var
  radioParams: TBluetoothFindRadioParams;
  radioHandle: THandle;
  radioFind: THandle;
  searchParams: TBluetoothDeviceSearchParams;
  devFind: THandle;
  info: TBluetoothDeviceInfo;
  lastErr: DWORD;
  firstErr: string;
  foundRadio, radioOk: Boolean;
  devices: TBluetoothDeviceList;
  lastDeviceErr: DWORD;

  procedure CloseRadioHandle;
  begin
    if radioHandle <> 0 then
    begin
      CloseHandle(radioHandle);
      radioHandle := 0;
    end;
  end;

begin
  Result := nil;
  errorText := '';
  devices := TBluetoothDeviceList.Create;
  firstErr := '';
  foundRadio := False;
  radioOk := False;
  radioHandle := 0;
  radioFind := 0;
  try
    radioParams.dwSize := SizeOf(radioParams);
    radioFind := BluetoothFindFirstRadio(radioParams, radioHandle);
    if radioFind = 0 then
    begin
      lastErr := GetLastError;
      if (lastErr = 0) or (lastErr = ERROR_NO_MORE_ITEMS_) then
        errorText := 'No Bluetooth radio was found.'
      else
        errorText := ClassicErrorText('Enumerating Bluetooth radios', lastErr);
      Exit;
    end;
    foundRadio := True;

    while True do
    begin
      try
        FillChar(searchParams, SizeOf(searchParams), 0);
        searchParams.dwSize := SizeOf(searchParams);
        searchParams.fReturnAuthenticated := True;
        searchParams.fReturnRemembered := True;
        searchParams.fReturnUnknown := True;
        searchParams.fReturnConnected := True;
        searchParams.fIssueInquiry := True;
        searchParams.cTimeoutMultiplier := CLASSIC_TIMEOUT_MULTIPLIER;
        searchParams.hRadio := radioHandle;

        FillChar(info, SizeOf(info), 0);
        info.dwSize := SizeOf(info);
        devFind := BluetoothFindFirstDevice(searchParams, info);
        lastDeviceErr := GetLastError;
        if devFind <> 0 then
        begin
          radioOk := True;
          try
            repeat
              AddClassicInfo(devices, info);
            until not BluetoothFindNextDevice(devFind, info);
          finally
            BluetoothFindDeviceClose(devFind);
          end;
        end
        else
        begin
          if (lastDeviceErr = 0) or (lastDeviceErr = ERROR_NO_MORE_ITEMS_) then
            radioOk := True
          else if firstErr = '' then
            firstErr := ClassicErrorText('Classic Bluetooth inquiry', lastDeviceErr);
        end;
      finally
        CloseRadioHandle;
      end;
      if not BluetoothFindNextRadio(radioFind, radioHandle) then Break;
    end;
  finally
    if radioFind <> 0 then BluetoothFindRadioClose(radioFind);
    CloseRadioHandle;
  end;

  if (devices.Count = 0) and (not radioOk) and (firstErr <> '') then
  begin
    errorText := firstErr;
    devices.Free;
    Exit;
  end;
  if (devices.Count = 0) and (not foundRadio) then
  begin
    if errorText = '' then errorText := 'No Bluetooth radio was found.';
    devices.Free;
    Exit;
  end;
  Result := devices;
end;

{ ------------------------------------------------------------ merging helpers }

procedure MergeClassicIntoCollector(c: TBleCollector; classic: TBluetoothDeviceList);
var
  i, j: Integer;
  src, dst: TBluetoothDevice;
begin
  if classic = nil then Exit;
  for i := 0 to classic.Count - 1 do
  begin
    src := TBluetoothDevice(classic.Items[i]);
    c.Lock.Enter;
    try
      if c.Done or (c.Devices = nil) then Continue;
      dst := c.Devices.FindByAddress(src.Address);
      if dst = nil then
      begin
        classic.Items[i] := nil;
        c.Devices.Add(src);
        Continue;
      end;
      if dst.Kind = bkLE then dst.Kind := bkDual;
      dst.AddressType := 0;
      dst.ClassOfDevice := src.ClassOfDevice;
      dst.Connected := dst.Connected or src.Connected;
      dst.Remembered := dst.Remembered or src.Remembered;
      dst.Paired := dst.Paired or src.Paired;
      if (dst.Name = '') and (src.Name <> '') then dst.Name := src.Name;
      if src.LastSeen > dst.LastSeen then dst.LastSeen := src.LastSeen;
      if src.LastUsed > dst.LastUsed then dst.LastUsed := src.LastUsed;
    finally
      c.Lock.Leave;
    end;
  end;
  { Anything moved into the collector was nulled out; free the rest. }
  for j := classic.Count - 1 downto 0 do
    if classic.Items[j] = nil then classic.Delete(j);
  classic.Free;
end;

procedure FinalizeDevices(list: TBluetoothDeviceList);
var
  i: Integer;
  dev: TBluetoothDevice;
  category, deviceType: string;
begin
  if list = nil then Exit;
  for i := 0 to list.Count - 1 do
  begin
    dev := TBluetoothDevice(list.Items[i]);
    if dev.ClassOfDevice <> 0 then
    begin
      DecodeClassOfDevice(dev.ClassOfDevice, category, deviceType);
      dev.Category := category;
      dev.DeviceType := deviceType;
    end
    else if dev.Appearance <> 0 then
    begin
      DecodeAppearance(dev.Appearance, category, deviceType);
      dev.Category := category;
      dev.DeviceType := deviceType;
    end
    else
    begin
      dev.Category := 'Other';
      dev.DeviceType := 'Bluetooth device';
    end;

    { A few standard GATT service UUIDs are a strong hint at the device class. }
    if (dev.DeviceType = 'Bluetooth device') or (dev.DeviceType = 'Bluetooth LE device') then
    begin
      if Pos('0x1812', dev.ServiceUuids) > 0 then
      begin
        dev.Category := 'Input';
        dev.DeviceType := 'Human interface device';
      end
      else if Pos('0x180D', dev.ServiceUuids) > 0 then
      begin
        dev.Category := 'Health';
        dev.DeviceType := 'Heart-rate sensor';
      end
      else if Pos('0x1809', dev.ServiceUuids) > 0 then
      begin
        dev.Category := 'Health';
        dev.DeviceType := 'Thermometer';
      end
      else if Pos('0x1814', dev.ServiceUuids) > 0 then
      begin
        dev.Category := 'Health';
        dev.DeviceType := 'Running / walking sensor';
      end
      else if (Pos('0x1816', dev.ServiceUuids) > 0) or
        (Pos('0x1818', dev.ServiceUuids) > 0) then
      begin
        dev.Category := 'Health';
        dev.DeviceType := 'Cycling sensor';
      end
      else if Pos('0x181D', dev.ServiceUuids) > 0 then
      begin
        dev.Category := 'Health';
        dev.DeviceType := 'Weight scale';
      end
      else if Pos('0x1826', dev.ServiceUuids) > 0 then
      begin
        dev.Category := 'Health';
        dev.DeviceType := 'Fitness machine';
      end
      else if (Pos('0x110A', dev.ServiceUuids) > 0) or
        (Pos('0x110B', dev.ServiceUuids) > 0) then
      begin
        dev.Category := 'Audio';
        dev.DeviceType := 'Audio device';
      end
      else if (Pos('0x1108', dev.ServiceUuids) > 0) or
        (Pos('0x111E', dev.ServiceUuids) > 0) then
      begin
        dev.Category := 'Audio';
        dev.DeviceType := 'Headset';
      end
      else if (Pos('0x110E', dev.ServiceUuids) > 0) or
        (Pos('0x1124', dev.ServiceUuids) > 0) then
      begin
        dev.Category := 'Input';
        dev.DeviceType := 'Remote control';
      end;
    end;

    if dev.CompanyId >= 0 then
      dev.Vendor := BluetoothCompanyName(dev.CompanyId);
    if dev.Vendor = '' then
    begin
      if (dev.Kind = bkClassic) or (dev.Kind = bkDual) or (dev.AddressType = 0) then
        dev.Vendor := VendorLookup(dev.Address);
    end;
    if dev.HasRSSI then dev.Signal := BluetoothRSSIToSignal(dev.RSSI);
  end;
end;

{ ---------------------------------------------------------- BLE watcher setup }

procedure ReleaseWatcherPtr(var p: Pointer);
begin
  if p <> nil then
  begin
    TCOMRelease(Vtbl(p)^[2])(p);
    p := nil;
  end;
end;

function StartBleWatcher(collector: TBleCollector; out watcher: Pointer; out handler: PBleHandler;
  out token: Int64; out errorText: string): Boolean;
var
  cls: UnicodeString;
  hcls: HSTRING_;
  inst, w2: Pointer;
  hr: HRESULT;
  vt: PPointerArray;
  h: PBleHandler;
begin
  Result := False;
  watcher := nil;
  handler := nil;
  token := 0;
  errorText := '';
  if not WinRtAvailable then
  begin
    errorText := 'Bluetooth LE scanning requires Windows 10 or later.';
    Exit;
  end;
  cls := 'Windows.Devices.Bluetooth.Advertisement.BluetoothLEAdvertisementWatcher';
  hcls := nil;
  hr := ComBaseCreateString(PWideChar(cls), Length(cls), hcls);
  if hr <> 0 then
  begin
    errorText := HResultMessagePrefix('Preparing Bluetooth LE scanning', hr);
    Exit;
  end;
  inst := nil;
  try
    hr := ComBaseRoActivateInstance(hcls, inst);
  finally
    ComBaseDeleteString(hcls);
  end;
  if (hr <> 0) or (inst = nil) then
  begin
    errorText := HResultMessagePrefix('Starting Bluetooth LE scanning', hr);
    Exit;
  end;
  try
    hr := TCOMQueryInterface(Vtbl(inst)^[0])(inst, IID_IBluetoothLEAdvertisementWatcher_, watcher);
  finally
    TCOMRelease(Vtbl(inst)^[2])(inst);
  end;
  if (hr <> 0) or (watcher = nil) then
  begin
    errorText := HResultMessagePrefix('Opening the Bluetooth LE watcher', hr);
    Exit;
  end;

  vt := Vtbl(watcher);
  { Active scanning asks nearby devices for their scan-response data (name etc.). }
  TPutInt32(vt^[12])(watcher, 1);
  { Extended advertisements are available on Windows 10 2004 and later. }
  w2 := nil;
  if TCOMQueryInterface(vt^[0])(watcher, IID_IBluetoothLEAdvertisementWatcher2_, w2) = 0 then
  begin
    if w2 <> nil then
    begin
      TPutInt32(Vtbl(w2)^[7])(w2, 1);
      TCOMRelease(Vtbl(w2)^[2])(w2);
    end;
  end;

  h := nil;
  New(h);
  try
    FillChar(h^, SizeOf(h^), 0);
    h^.Vtbl := nil;
  finally
  end;
  { The vtable is a static record initialised below. }
  h^.Vtbl := @BleHandlerVtblGlobal;
  h^.RefCount := 1;
  h^.Collector := collector;
  collector.AddRef;
  token := 0;
  hr := TAddEventHandler(vt^[19])(watcher, h, token);
  if hr <> 0 then
  begin
    errorText := HResultMessagePrefix('Registering the Bluetooth LE receiver', hr);
    BleHandler_Release(h);
    ReleaseWatcherPtr(watcher);
    Exit;
  end;

  hr := TNoArg(vt^[17])(watcher);
  if hr <> 0 then
  begin
    errorText := HResultMessagePrefix('Starting Bluetooth LE scanning', hr);
    TRemoveEventHandler(vt^[20])(watcher, token);
    BleHandler_Release(h);
    ReleaseWatcherPtr(watcher);
    Exit;
  end;
  handler := h;
  Result := True;
end;

procedure StopBleWatcher(var watcher: Pointer; var handler: PBleHandler; token: Int64);
var
  status: Integer;
  started: QWord;
  vt: PPointerArray;
begin
  if watcher <> nil then
  begin
    vt := Vtbl(watcher);
    TNoArg(vt^[18])(watcher);
    TRemoveEventHandler(vt^[20])(watcher, token);
    { Stop is asynchronous; wait briefly for the watcher to reach Stopped/Aborted. }
    started := GetTickCount64;
    repeat
      status := 0;
      TGetInt32(vt^[10])(watcher, status);
      if (status = 3) or (status = 4) or (status = 0) then Break;
      Sleep(10);
    until GetTickCount64 - started > 1500;
    ReleaseWatcherPtr(watcher);
  end;
  if handler <> nil then
  begin
    BleHandler_Release(handler);
    handler := nil;
  end;
end;

{ ------------------------------------------------------------ public scanning }

function ScanBluetoothDevices(out errorText: string): TBluetoothDeviceList;
var
  collector: TBleCollector;
  devices, classic: TBluetoothDeviceList;
  watcher: Pointer;
  handler: PBleHandler;
  token: Int64;
  roHr: HRESULT;
  roInit: Boolean;
  bleOk, classicOk: Boolean;
  bleErr, classicErr: string;
  startTick: QWord;
begin
  Result := nil;
  errorText := '';
  collector := TBleCollector.Create;
  devices := nil;
  watcher := nil;
  handler := nil;
  token := 0;
  bleOk := False;
  classicOk := False;
  bleErr := '';
  classicErr := '';
  classic := nil;

  roHr := 0;
  roInit := False;
  if not WinRtAvailable then
    bleErr := 'Bluetooth LE scanning requires Windows 10 or later.'
  else
  begin
    roHr := ComBaseRoInitialize(1); { RO_INIT_MULTITHREADED }
    roInit := (roHr = S_OK) or (roHr = S_FALSE);
    if not roInit and (roHr <> HRESULT($80010106)) then
      bleErr := HResultMessagePrefix('Initialising Bluetooth LE scanning', roHr)
    else
    begin
      try
        if StartBleWatcher(collector, watcher, handler, token, bleErr) then
          bleOk := True;
      except
        on E: Exception do
        begin
          bleErr := 'Bluetooth LE scanning failed: ' + E.Message;
          if watcher <> nil then ReleaseWatcherPtr(watcher);
          if handler <> nil then
          begin
            BleHandler_Release(handler);
            handler := nil;
          end;
        end;
      end;
    end;
  end;
  startTick := GetTickCount64;

  try
    classic := ScanClassicDevices(classicErr);
    classicOk := classic <> nil;
    if classic <> nil then
    begin
      MergeClassicIntoCollector(collector, classic);
      classic := nil;
    end;

    { Give the LE watcher a minimum window even when classic inquiry is fast. }
    while (bleOk) and (GetTickCount64 - startTick < BLE_SCAN_WINDOW_MS) do
      Sleep(20);

    if bleOk then StopBleWatcher(watcher, handler, token);

    collector.Lock.Enter;
    try
      collector.Done := True;
      devices := collector.Devices;
      collector.Devices := nil;
    finally
      collector.Lock.Leave;
    end;
    FinalizeDevices(devices);
  finally
    if bleOk then StopBleWatcher(watcher, handler, token);
    if classic <> nil then classic.Free;
    if roInit then ComBaseRoUninitialize;
    collector.Release;
  end;

  if (not bleOk) and (not classicOk) then
  begin
    errorText := 'Bluetooth scanning is unavailable.';
    if classicErr <> '' then errorText := errorText + ' ' + classicErr;
    if bleErr <> '' then errorText := errorText + ' ' + bleErr;
  end;
  Result := devices;
  if devices = nil then Result := TBluetoothDeviceList.Create;
end;

{ --------------------------------------------------------- scan thread class }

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

initialization
  BleHandlerVtblGlobal.QueryInterface := @BleHandler_QueryInterface;
  BleHandlerVtblGlobal.AddRef := @BleHandler_AddRef;
  BleHandlerVtblGlobal.Release := @BleHandler_Release;
  BleHandlerVtblGlobal.Invoke := @BleHandler_Invoke;
  InitComBase;

end.
