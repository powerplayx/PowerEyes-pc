unit pe_wlan;
{ Windows Native WLAN API access for the PowerEyes Wi-Fi Analyzer. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Windows;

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

{ --------------------------------------------------------------- WLAN types }

type
  TWlanGuid = record
    Data1: DWORD;
    Data2: Word;
    Data3: Word;
    Data4: array[0..7] of Byte;
  end;
  PWlanGuid = ^TWlanGuid;

  TWlanSsid = record
    uSSIDLength: ULONG;
    ucSSID: array[0..31] of Byte;
  end;

  PWlanInterfaceInfo = ^TWlanInterfaceInfo;
  TWlanInterfaceInfo = record
    InterfaceGuid: TWlanGuid;
    strInterfaceDescription: array[0..255] of WideChar;
    isState: DWORD;
  end;

  PWlanInterfaceInfoList = ^TWlanInterfaceInfoList;
  TWlanInterfaceInfoList = record
    dwNumberOfItems: DWORD;
    dwIndex: DWORD;
    InterfaceInfo: array[0..0] of TWlanInterfaceInfo;
  end;

  PWlanAvailableNetwork = ^TWlanAvailableNetwork;
  TWlanAvailableNetwork = record
    strProfileName: array[0..255] of WideChar;
    dot11Ssid: TWlanSsid;
    dot11BssType: DWORD;
    uNumberOfBssids: ULONG;
    bNetworkConnectable: BOOL;
    wlanNotConnectableReason: DWORD;
    uNumberOfPhyTypes: ULONG;
    dot11PhyTypes: array[0..7] of DWORD;
    bMorePhyTypes: BOOL;
    wlanSignalQuality: ULONG;
    bSecurityEnabled: BOOL;
    dot11DefaultAuthAlgorithm: DWORD;
    dot11DefaultCipherAlgorithm: DWORD;
    dwFlags: DWORD;
    dwReserved: DWORD;
  end;

  PWlanAvailableNetworkList = ^TWlanAvailableNetworkList;
  TWlanAvailableNetworkList = record
    dwNumberOfItems: DWORD;
    dwIndex: DWORD;
    Network: array[0..0] of TWlanAvailableNetwork;
  end;

  PWlanBssEntry = ^TWlanBssEntry;
  TWlanBssEntry = record
    dot11Ssid: TWlanSsid;
    uPhyId: ULONG;
    dot11Bssid: array[0..5] of Byte;
    dot11BssType: DWORD;
    dot11BssPhyType: DWORD;
    lRssi: LONG;
    uLinkQuality: ULONG;
    bInRegDomain: Byte;
    usBeaconPeriod: USHORT;
    ullTimestamp: QWord;
    ullHostTimestamp: QWord;
    usCapabilityInformation: USHORT;
    ulChCenterFrequency: ULONG;
    uRateSetLength: ULONG;
    usRateSet: array[0..125] of USHORT;
    ulIeOffset: ULONG;
    ulIeSize: ULONG;
  end;

  PWlanBssList = ^TWlanBssList;
  TWlanBssList = record
    dwTotalSize: DWORD;
    dwNumberOfItems: DWORD;
    wlanBssEntries: array[0..0] of TWlanBssEntry;
  end;

  TWiFiAvailableInfo = class
  public
    SSID: RawByteString;
    SecurityEnabled: Boolean;
    Connected: Boolean;
    AuthAlgorithm: DWORD;
    CipherAlgorithm: DWORD;
    SignalQuality: Integer;
  end;

const
  WLAN_AVAILABLE_NETWORK_CONNECTED_FLAG = $00000001;
  DOT11_BSS_TYPE_INFRASTRUCTURE = 1;
  WLAN_CLIENT_VERSION = 2;
  WLAN_SCAN_WAIT_MS = 2200;

function WlanOpenHandle(dwClientVersion: DWORD; pReserved: Pointer; out pdwNegotiatedVersion: DWORD;
  out phClientHandle: THandle): DWORD; stdcall; external 'wlanapi.dll' name 'WlanOpenHandle';
function WlanCloseHandle(hClientHandle: THandle; pReserved: Pointer): DWORD; stdcall; external 'wlanapi.dll' name 'WlanCloseHandle';
function WlanEnumInterfaces(hClientHandle: THandle; pReserved: Pointer;
  out ppInterfaceList: PWlanInterfaceInfoList): DWORD; stdcall; external 'wlanapi.dll' name 'WlanEnumInterfaces';
function WlanScan(hClientHandle: THandle; pInterfaceGuid: PWlanGuid; pDot11Ssid: Pointer;
  pIeData: Pointer; pReserved: Pointer): DWORD; stdcall; external 'wlanapi.dll' name 'WlanScan';
function WlanGetAvailableNetworkList(hClientHandle: THandle; pInterfaceGuid: PWlanGuid; dwFlags: DWORD;
  pReserved: Pointer; out ppAvailableNetworkList: PWlanAvailableNetworkList): DWORD; stdcall;
  external 'wlanapi.dll' name 'WlanGetAvailableNetworkList';
function WlanGetNetworkBssList(hClientHandle: THandle; pInterfaceGuid: PWlanGuid; pDot11Ssid: Pointer;
  dot11BssType: Integer; bSecurityEnabled: BOOL; pReserved: Pointer;
  out ppWlanBssList: PWlanBssList): DWORD; stdcall; external 'wlanapi.dll' name 'WlanGetNetworkBssList';
procedure WlanFreeMemory(pMemory: Pointer); stdcall; external 'wlanapi.dll' name 'WlanFreeMemory';

{ --------------------------------------------------------------- helpers }

function SsidRaw(const ssid: TWlanSsid): RawByteString;
var
  len: Integer;
begin
  len := Integer(ssid.uSSIDLength);
  if len < 0 then len := 0;
  if len > 32 then len := 32;
  SetLength(Result, len);
  if len > 0 then Move(ssid.ucSSID[0], Result[1], len);
end;

function BssEntryAt(list: PWlanBssList; index: Integer): PWlanBssEntry;
begin
  Result := PWlanBssEntry(PByte(@list^.wlanBssEntries[0]) + PtrUInt(index) * SizeOf(TWlanBssEntry));
end;

function AvailableNetworkAt(list: PWlanAvailableNetworkList; index: Integer): PWlanAvailableNetwork;
begin
  Result := PWlanAvailableNetwork(PByte(@list^.Network[0]) + PtrUInt(index) * SizeOf(TWlanAvailableNetwork));
end;

function InterfaceInfoAt(list: PWlanInterfaceInfoList; index: Integer): PWlanInterfaceInfo;
begin
  Result := PWlanInterfaceInfo(PByte(@list^.InterfaceInfo[0]) + PtrUInt(index) * SizeOf(TWlanInterfaceInfo));
end;

function AuthAlgorithmLabel(value: DWORD): string;
begin
  case value of
    1: Result := 'Open';
    2: Result := 'Shared Key';
    3: Result := 'WPA-Enterprise';
    4: Result := 'WPA-Personal';
    5: Result := 'WPA-None';
    6: Result := 'WPA2-Enterprise';
    7: Result := 'WPA2-Personal';
    8: Result := 'WPA3-Enterprise 192-bit';
    9: Result := 'WPA3-Personal';
    10: Result := 'OWE';
    11: Result := 'WPA3-Enterprise';
  else
    Result := 'Secured';
  end;
end;

function CipherAlgorithmLabel(value: DWORD): string;
begin
  case value of
    0: Result := 'None';
    1: Result := 'WEP-40';
    2: Result := 'TKIP';
    4: Result := 'CCMP';
    5: Result := 'WEP-104';
    6: Result := 'BIP';
    8: Result := 'GCMP';
    9: Result := 'GCMP-256';
    10: Result := 'CCMP-256';
    11: Result := 'BIP-GMAC-128';
    12: Result := 'BIP-GMAC-256';
    13: Result := 'BIP-CMAC-256';
  else
    Result := 'Cipher ' + IntToStr(value);
  end;
end;

function PhyTypeLabel(value: DWORD): string;
begin
  case value of
    1: Result := 'FHSS';
    2: Result := 'DSSS (802.11)';
    3: Result := 'IR';
    4: Result := 'OFDM (802.11a)';
    5: Result := 'HR-DSSS (802.11b)';
    6: Result := 'ERP (802.11g)';
    7: Result := 'Wi-Fi 4 (802.11n)';
    8: Result := 'Wi-Fi 5 (802.11ac)';
    9: Result := 'WiGig (802.11ad)';
    10: Result := 'Wi-Fi 6 (802.11ax)';
    11: Result := 'Wi-Fi 7 (802.11be)';
  else
    Result := '802.11';
  end;
end;

function SecurityText(info: TWiFiAvailableInfo): string;
begin
  if info = nil then Exit('Unknown');
  if (info.CipherAlgorithm = 1) or (info.CipherAlgorithm = 5) then Exit('WEP');
  if (not info.SecurityEnabled) or ((info.AuthAlgorithm = 1) and (info.CipherAlgorithm = 0)) then
    Exit('Open');
  if info.AuthAlgorithm = 2 then Exit('WEP');
  Result := AuthAlgorithmLabel(info.AuthAlgorithm);
end;

function CipherText(info: TWiFiAvailableInfo): string;
begin
  if info = nil then Exit('');
  Result := CipherAlgorithmLabel(info.CipherAlgorithm);
end;

function FrequencyToBandChannel(freqKHz: ULONG; out bandIndex, channel: Integer; out bandLabel: string): Boolean;
var
  mhz: Integer;
begin
  Result := False;
  bandIndex := -1;
  channel := 0;
  bandLabel := 'Unknown';
  if freqKHz = 0 then Exit;
  mhz := Integer(freqKHz div 1000);
  if (mhz >= 2412) and (mhz <= 2472) then
  begin
    bandIndex := 0;
    channel := (mhz - 2407) div 5;
    bandLabel := '2.4 GHz';
    Result := True;
  end
  else if mhz = 2484 then
  begin
    bandIndex := 0;
    channel := 14;
    bandLabel := '2.4 GHz';
    Result := True;
  end
  else if (mhz >= 5000) and (mhz <= 5900) then
  begin
    bandIndex := 1;
    channel := (mhz - 5000) div 5;
    bandLabel := '5 GHz';
    Result := True;
  end
  else if (mhz >= 5955) and (mhz <= 7125) then
  begin
    bandIndex := 2;
    channel := (mhz - 5950) div 5;
    bandLabel := '6 GHz';
    Result := True;
  end;
end;

function FindAvailable(avail: TList; const ssid: RawByteString): TWiFiAvailableInfo;
var
  i: Integer;
  info: TWiFiAvailableInfo;
begin
  Result := nil;
  for i := 0 to avail.Count - 1 do
  begin
    info := TWiFiAvailableInfo(avail[i]);
    if info.SSID = ssid then Exit(info);
  end;
end;

procedure AddAvailable(avail: TList; const ssid: RawByteString; securityEnabled, connected: Boolean;
  auth, cipher: DWORD; signalQuality: Integer);
var
  info: TWiFiAvailableInfo;
begin
  if ssid = '' then Exit;
  info := FindAvailable(avail, ssid);
  if info = nil then
  begin
    info := TWiFiAvailableInfo.Create;
    info.SSID := ssid;
    info.SecurityEnabled := securityEnabled;
    info.Connected := connected;
    info.AuthAlgorithm := auth;
    info.CipherAlgorithm := cipher;
    info.SignalQuality := signalQuality;
    avail.Add(info);
    Exit;
  end;
  { Prefer the connected entry; otherwise keep the strongest signal. }
  if connected and (not info.Connected) then
  begin
    info.Connected := True;
    info.SecurityEnabled := securityEnabled;
    info.AuthAlgorithm := auth;
    info.CipherAlgorithm := cipher;
    info.SignalQuality := signalQuality;
  end
  else if (connected = info.Connected) and (signalQuality > info.SignalQuality) then
  begin
    info.SecurityEnabled := securityEnabled;
    info.AuthAlgorithm := auth;
    info.CipherAlgorithm := cipher;
    info.SignalQuality := signalQuality;
  end;
end;

function WlanErrorText(const action: string; code: DWORD): string;
begin
  case code of
    5: Result := action + ' was denied (error 5). Windows Location access for desktop apps may be disabled. ' +
      'Enable Settings > Privacy & security > Location, then refresh.';
    50: Result := 'The wireless LAN service does not support ' + action + ' (error 50).';
    1062: Result := 'The Wireless AutoConfig service (WlanSvc) is not running.';
    1168: Result := 'The wireless adapter was not found (error 1168).';
  else
    Result := action + ' failed (error ' + IntToStr(code) + ').';
  end;
end;

function BestBssForSsid(list: TWiFiNetworkList; const ssid: RawByteString): TWiFiNetwork;
var
  i: Integer;
  n: TWiFiNetwork;
begin
  Result := nil;
  for i := 0 to list.Count - 1 do
  begin
    n := TWiFiNetwork(list[i]);
    if n.Hidden or (n.SSID <> ssid) then Continue;
    if (Result = nil) or (n.Signal > Result.Signal) then Result := n;
  end;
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

{ --------------------------------------------------------------- scanning }

function ScanWiFiNetworks(out errorText: string): TWiFiNetworkList;
var
  handle: THandle;
  negotiated: DWORD;
  resultCode: DWORD;
  interfaceList: PWlanInterfaceInfoList;
  availList: PWlanAvailableNetworkList;
  bssList: PWlanBssList;
  ifaceCount, i, j, ifaceIndex: Integer;
  ifaceGuid: PWlanGuid;
  availInfo: TList;
  info: TWiFiAvailableInfo;
  bssEntry: PWlanBssEntry;
  network: TWiFiNetwork;
  ssid: RawByteString;
  securityEnabled, connected: Boolean;
  auth, cipher, freq: DWORD;
  bandIndex, channel, signalQuality: Integer;
  bandLabel, bssid: string;
  firstError: string;
  bssSuccess: Boolean;
  existing: TWiFiNetwork;
  networks: TWiFiNetworkList;
  availNet: PWlanAvailableNetwork;

  procedure NoteError(const messageText: string);
  begin
    if firstError = '' then firstError := messageText;
  end;

begin
  Result := nil;
  errorText := '';
  interfaceList := nil;
  handle := 0;
  networks := nil;
  availInfo := nil;
  try
    resultCode := WlanOpenHandle(WLAN_CLIENT_VERSION, nil, negotiated, handle);
    if resultCode <> 0 then
    begin
      errorText := WlanErrorText('Opening the Windows WLAN service', resultCode);
      Exit;
    end;

    resultCode := WlanEnumInterfaces(handle, nil, interfaceList);
    if resultCode <> 0 then
    begin
      errorText := WlanErrorText('Enumerating wireless adapters', resultCode);
      Exit;
    end;
    if (interfaceList = nil) or (interfaceList^.dwNumberOfItems = 0) then
    begin
      errorText := 'No wireless network adapter was found.';
      Exit;
    end;

    ifaceCount := interfaceList^.dwNumberOfItems;
    { WlanScan is asynchronous; ask every WLAN interface to scan, then wait. }
    for i := 0 to ifaceCount - 1 do
    begin
      ifaceGuid := @InterfaceInfoAt(interfaceList, i)^.InterfaceGuid;
      WlanScan(handle, ifaceGuid, nil, nil, nil);
    end;
    Sleep(WLAN_SCAN_WAIT_MS);

    networks := TWiFiNetworkList.Create;
    availInfo := TList.Create;
    firstError := '';
    bssSuccess := False;

    for ifaceIndex := 0 to ifaceCount - 1 do
    begin
      ifaceGuid := @InterfaceInfoAt(interfaceList, ifaceIndex)^.InterfaceGuid;

      { Security, cipher and "connected" flags come from the available-network list. }
      availList := nil;
      resultCode := WlanGetAvailableNetworkList(handle, ifaceGuid, 0, nil, availList);
      if resultCode = 0 then
      begin
        try
          if availList <> nil then
          begin
            for i := 0 to Integer(availList^.dwNumberOfItems) - 1 do
            begin
              availNet := AvailableNetworkAt(availList, i);
              ssid := SsidRaw(availNet^.dot11Ssid);
              if ssid = '' then Continue;
              securityEnabled := availNet^.bSecurityEnabled;
              connected := (availNet^.dwFlags and WLAN_AVAILABLE_NETWORK_CONNECTED_FLAG) <> 0;
              AddAvailable(availInfo, ssid, securityEnabled, connected,
                availNet^.dot11DefaultAuthAlgorithm, availNet^.dot11DefaultCipherAlgorithm,
                Integer(availNet^.wlanSignalQuality));
            end;
          end;
        finally
          if availList <> nil then WlanFreeMemory(availList);
        end;
      end
      else
        NoteError(WlanErrorText('Reading nearby networks', resultCode));

      { Per-BSSID signal, channel and radio information. }
      bssList := nil;
      resultCode := WlanGetNetworkBssList(handle, ifaceGuid, nil, DOT11_BSS_TYPE_INFRASTRUCTURE,
        False, nil, bssList);
      if resultCode = 0 then
      begin
        bssSuccess := True;
        try
          if bssList <> nil then
          begin
            for i := 0 to Integer(bssList^.dwNumberOfItems) - 1 do
            begin
              bssEntry := BssEntryAt(bssList, i);
              ssid := SsidRaw(bssEntry^.dot11Ssid);
              bssid := Format('%.2X:%.2X:%.2X:%.2X:%.2X:%.2X',
                [bssEntry^.dot11Bssid[0], bssEntry^.dot11Bssid[1], bssEntry^.dot11Bssid[2],
                 bssEntry^.dot11Bssid[3], bssEntry^.dot11Bssid[4], bssEntry^.dot11Bssid[5]]);
              info := nil;
              if ssid <> '' then info := FindAvailable(availInfo, ssid);

              signalQuality := Integer(bssEntry^.uLinkQuality);
              if signalQuality > 100 then signalQuality := 100;
              if signalQuality < 0 then signalQuality := 0;
              if (signalQuality = 0) and (bssEntry^.lRssi < 0) then
              begin
                signalQuality := 2 * (Integer(bssEntry^.lRssi) + 100);
                if signalQuality < 0 then signalQuality := 0;
                if signalQuality > 100 then signalQuality := 100;
              end;

              freq := bssEntry^.ulChCenterFrequency;
              FrequencyToBandChannel(freq, bandIndex, channel, bandLabel);

              { If the same BSSID is reported twice (e.g. multiple adapters), keep the stronger sample. }
              existing := nil;
              for j := 0 to networks.Count - 1 do
              begin
                network := TWiFiNetwork(networks[j]);
                if network.BSSID = bssid then
                begin
                  existing := network;
                  Break;
                end;
              end;
              if (existing <> nil) and (existing.Signal >= signalQuality) then Continue;
              if existing <> nil then
              begin
                network := existing;
              end
              else
              begin
                network := TWiFiNetwork.Create;
                networks.Add(network);
              end;

              network.SSID := ssid;
              network.BSSID := bssid;
              network.Hidden := ssid = '';
              network.Signal := signalQuality;
              network.RSSI := Integer(bssEntry^.lRssi);
              network.FrequencyMHz := Integer(freq div 1000);
              network.BandIndex := bandIndex;
              network.BandLabel := bandLabel;
              network.Channel := channel;
              network.Radio := PhyTypeLabel(bssEntry^.dot11BssPhyType);
              if network.Hidden then
              begin
                network.Security := 'Hidden';
                network.Cipher := '';
              end
              else
              begin
                network.Security := SecurityText(info);
                network.Cipher := CipherText(info);
              end;
            end;
          end;
        finally
          if bssList <> nil then WlanFreeMemory(bssList);
        end;
      end
      else
        NoteError(WlanErrorText('Reading channel details', resultCode));
    end;

    { Mark the strongest BSSID of each connected SSID as the active connection. }
    for i := 0 to availInfo.Count - 1 do
    begin
      info := TWiFiAvailableInfo(availInfo[i]);
      if not info.Connected then Continue;
      network := BestBssForSsid(networks, info.SSID);
      if network <> nil then network.Connected := True;
    end;

    networks.Sort(@CompareNetworkSignal);
    if (networks.Count = 0) and (not bssSuccess) then
    begin
      if firstError = '' then firstError := 'The wireless adapter did not return any Wi-Fi scan data.';
      errorText := firstError;
      networks.Free;
      networks := nil;
      Result := nil;
      Exit;
    end;
    if (networks.Count = 0) and (firstError <> '') then
      errorText := firstError;

    Result := networks;
    networks := nil;
  finally
    availInfo.Free;
    networks.Free;
    if interfaceList <> nil then WlanFreeMemory(interfaceList);
    if handle <> 0 then WlanCloseHandle(handle, nil);
  end;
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

{ ----------------------------------------------------------- classes/threads }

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
