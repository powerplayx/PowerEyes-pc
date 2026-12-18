unit pe_scanner;
{ Scan orchestration: ARP/ICMP discovery, parallel enrichment, UPnP, mDNS and classification. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Windows, SyncObjs, pe_types, pe_net, pe_probe, pe_ssdp, pe_mdns, pe_classifier, pe_ports;

type
  TScannerEngine = class
  private
    FTarget: TScanTarget;
    FOptions: TScanOptions;
    FToken: TPECancelToken;
    FQueue: TScanEventQueue;
    FDevices: TDeviceList;
    FLock: TCriticalSection;
    FDiscoverIps: TStringList;
    FNextDiscover: Integer;
    FDiscoverCount: Integer;
    FHostTotal: Integer;
    FHostDone: Integer;
    FEnrichList: TList;
    FNextEnrich: Integer;
    FEnrichTotal: Integer;
    FEnriched: Integer;
    FStartedAt: TDateTime;
    FClockStart: QWord;
    FSsdp: TSsdpResult;
    FMdns: TMdnsResult;
    FError: string;
    procedure EmitPhase(const name: string; completed, total, percent: Integer);
    procedure EmitProgress(const phase: string; completed, total, percent: Integer; const ip: string);
    procedure EmitDevice(device: TDeviceInfo; kind: TScanEventKind; const phase: string);
    function DeviceCount: Integer;
    function NextDiscoveryIp(out ip: string): Boolean;
    function NextEnrichDevice(out device: TDeviceInfo): Boolean;
    procedure DiscoveryDone(const ip: string);
    procedure EnrichDone(const ip: string);
    procedure ProbeHost(const ip: string);
    procedure EnrichDevice(device: TDeviceInfo);
    procedure ApplyHttpBanners(device: TDeviceInfo);
    procedure ApplySsdp;
    procedure ApplyMdns;
    function CreateLocalDevice: TDeviceInfo;
    procedure WaitThreads(list: TList);
  public
    constructor Create(target: TScanTarget; options: TScanOptions; token: TPECancelToken; queue: TScanEventQueue);
    destructor Destroy; override;
    function Run: TScanResult;
    property ErrorText: string read FError;
  end;

  TScanWorker = class(TThread)
  private
    FEngine: TScannerEngine;
    FQueue: TScanEventQueue;
    FToken: TPECancelToken;
    FOptions: TScanOptions;
    FResult: TScanResult;
    procedure PushFailureEvent(const msg: string);
    function GetErrorText: string;
  public
    constructor Create(target: TScanTarget; options: TScanOptions);
    destructor Destroy; override;
    procedure Execute; override;
    procedure CancelScan;
    function TakeResult: TScanResult;
    property Events: TScanEventQueue read FQueue;
    property Token: TPECancelToken read FToken;
    property ErrorText: string read GetErrorText;
  end;

implementation

uses
  Math, DateUtils, pe_vendor;

type
  TDiscoveryWorker = class(TThread)
  private
    FEngine: TScannerEngine;
  protected
    procedure Execute; override;
  public
    constructor Create(engine: TScannerEngine);
  end;

  TEnrichWorker = class(TThread)
  private
    FEngine: TScannerEngine;
  protected
    procedure Execute; override;
  public
    constructor Create(engine: TScannerEngine);
  end;

  TSsdpProtocolThread = class(TThread)
  private
    FLocalIp: string;
    FWaitMs: Integer;
    FToken: TPECancelToken;
    FResult: TSsdpResult;
  protected
    procedure Execute; override;
  public
    constructor Create(const localIp: string; waitMs: Integer; token: TPECancelToken);
    destructor Destroy; override;
    property ScanResult: TSsdpResult read FResult;
  end;

  TMdnsProtocolThread = class(TThread)
  private
    FLocalIp: string;
    FDeviceIps: TStringList;
    FBrowseServices: Boolean;
    FWaitMs: Integer;
    FToken: TPECancelToken;
    FResult: TMdnsResult;
  protected
    procedure Execute; override;
  public
    constructor Create(const localIp: string; ips: TStrings; browseServices: Boolean; waitMs: Integer; token: TPECancelToken);
    destructor Destroy; override;
    property ScanResult: TMdnsResult read FResult;
  end;

  TReverseDnsThread = class(TThread)
  private
    FIp: string;
    FResult: string;
  protected
    procedure Execute; override;
  public
    constructor Create(const ip: string);
  end;

  TNetBiosThread = class(TThread)
  private
    FIp: string;
    FInfo: TNetBiosInfo;
  protected
    procedure Execute; override;
  public
    constructor Create(const ip: string);
  end;

function ShouldAddMdnsService(const serviceType: string; port: Integer): Boolean;
begin
  Result := False;
  if (port <= 0) or (port > 65535) then Exit;
  if (serviceType = '_http._tcp.local') or (serviceType = '_https._tcp.local') then
    Exit(PortIsWeb(port));
  if PortIsWeb(port) or (port >= 1024) then Exit(True);
  Result := (port = 22) or (port = 139) or (port = 445) or (port = 548) or (port = 554) or (port = 631);
end;

function ServicePortExists(device: TDeviceInfo; port: Integer): Boolean;
var
  i: Integer;
begin
  for i := 0 to device.Services.Count - 1 do
    if TPEServiceInfo(device.Services[i]).Port = port then Exit(True);
  Result := False;
end;

function ParseUrlPort(const url: string; out scheme: string): Integer;
var
  p, slash, colon: Integer;
  hostPort: string;
begin
  Result := 0;
  scheme := '';
  p := Pos('://', url);
  if p <= 0 then Exit;
  scheme := LowerCase(Copy(url, 1, p - 1));
  hostPort := Copy(url, p + 3, MaxInt);
  slash := Pos('/', hostPort);
  if slash > 0 then hostPort := Copy(hostPort, 1, slash - 1);
  colon := Pos(':', hostPort);
  if colon > 0 then
    Result := StrToIntDef(Copy(hostPort, colon + 1, MaxInt), 0)
  else if scheme = 'https' then Result := 443
  else if scheme = 'http' then Result := 80;
end;

{ ---------------------------------------------------------- protocol threads }

constructor TSsdpProtocolThread.Create(const localIp: string; waitMs: Integer; token: TPECancelToken);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FLocalIp := localIp;
  FWaitMs := waitMs;
  FToken := token;
  FResult := nil;
end;

destructor TSsdpProtocolThread.Destroy;
begin
  FResult.Free;
  inherited Destroy;
end;

procedure TSsdpProtocolThread.Execute;
begin
  try
    FResult := SsdpDiscover(FLocalIp, FWaitMs, FToken);
  except
    FResult := nil;
  end;
end;

constructor TMdnsProtocolThread.Create(const localIp: string; ips: TStrings; browseServices: Boolean;
  waitMs: Integer; token: TPECancelToken);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FLocalIp := localIp;
  FDeviceIps := TStringList.Create;
  FDeviceIps.Assign(ips);
  FBrowseServices := browseServices;
  FWaitMs := waitMs;
  FToken := token;
  FResult := nil;
end;

destructor TMdnsProtocolThread.Destroy;
begin
  FResult.Free;
  FDeviceIps.Free;
  inherited Destroy;
end;

procedure TMdnsProtocolThread.Execute;
begin
  try
    FResult := MdnsDiscover(FLocalIp, FDeviceIps, FBrowseServices, FWaitMs, FToken);
  except
    FResult := nil;
  end;
end;

{ ------------------------------------------------------------------ workers }

constructor TReverseDnsThread.Create(const ip: string);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FIp := ip;
  FResult := '';
end;

procedure TReverseDnsThread.Execute;
begin
  try
    FResult := ReverseDnsName(FIp);
  except
    FResult := '';
  end;
end;

constructor TNetBiosThread.Create(const ip: string);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FIp := ip;
  FillChar(FInfo, SizeOf(FInfo), 0);
end;

procedure TNetBiosThread.Execute;
begin
  try
    FInfo := NetBiosResolve(FIp);
  except
    FillChar(FInfo, SizeOf(FInfo), 0);
  end;
end;

constructor TDiscoveryWorker.Create(engine: TScannerEngine);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FEngine := engine;
end;

procedure TDiscoveryWorker.Execute;
var
  ip: string;
begin
  while (not FEngine.FToken.IsCancelled) and FEngine.NextDiscoveryIp(ip) do
  begin
    if FEngine.FToken.IsCancelled then Break;
    FEngine.ProbeHost(ip);
    FEngine.DiscoveryDone(ip);
  end;
end;

constructor TEnrichWorker.Create(engine: TScannerEngine);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FEngine := engine;
end;

procedure TEnrichWorker.Execute;
var
  device: TDeviceInfo;
begin
  while (not FEngine.FToken.IsCancelled) and FEngine.NextEnrichDevice(device) do
  begin
    if FEngine.FToken.IsCancelled then Break;
    FEngine.EnrichDevice(device);
    FEngine.EnrichDone(device.IP);
  end;
end;

{ ------------------------------------------------------------- TScannerEngine }

constructor TScannerEngine.Create(target: TScanTarget; options: TScanOptions; token: TPECancelToken; queue: TScanEventQueue);
begin
  inherited Create;
  FTarget := target;
  FOptions := options;
  FToken := token;
  FQueue := queue;
  FLock := TCriticalSection.Create;
  FDevices := TDeviceList.Create;
  FDiscoverIps := TStringList.Create;
  FEnrichList := TList.Create;
  FStartedAt := Now;
end;

destructor TScannerEngine.Destroy;
begin
  FSsdp.Free;
  FMdns.Free;
  FEnrichList.Free;
  FDiscoverIps.Free;
  FDevices.Free;
  FLock.Free;
  inherited Destroy;
end;

function TScannerEngine.DeviceCount: Integer;
begin
  FLock.Enter;
  try
    Result := FDevices.Count;
  finally
    FLock.Leave;
  end;
end;

function TScannerEngine.NextDiscoveryIp(out ip: string): Boolean;
begin
  Result := False;
  ip := '';
  FLock.Enter;
  try
    if FNextDiscover < FDiscoverIps.Count then
    begin
      ip := FDiscoverIps[FNextDiscover];
      Inc(FNextDiscover);
      Result := True;
    end;
  finally
    FLock.Leave;
  end;
end;

function TScannerEngine.NextEnrichDevice(out device: TDeviceInfo): Boolean;
begin
  Result := False;
  device := nil;
  FLock.Enter;
  try
    if FNextEnrich < FEnrichList.Count then
    begin
      device := TDeviceInfo(FEnrichList[FNextEnrich]);
      Inc(FNextEnrich);
      Result := True;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TScannerEngine.EmitPhase(const name: string; completed, total, percent: Integer);
var
  ev: TScanEvent;
begin
  ev := TScanEvent.Create;
  ev.Kind := ekPhase;
  ev.Phase := name;
  ev.Completed := completed;
  ev.Total := total;
  ev.OverallPercent := percent;
  ev.DevicesFound := DeviceCount;
  ev.TargetDisplay := FTarget.Display;
  FQueue.Push(ev);
end;

procedure TScannerEngine.EmitProgress(const phase: string; completed, total, percent: Integer; const ip: string);
var
  ev: TScanEvent;
begin
  ev := TScanEvent.Create;
  ev.Kind := ekHostProgress;
  ev.IP := ip;
  ev.Phase := phase;
  ev.Completed := completed;
  ev.Total := total;
  ev.OverallPercent := percent;
  ev.DevicesFound := DeviceCount;
  ev.PhaseIndex := 0;
  FQueue.Push(ev);
end;

procedure TScannerEngine.EmitDevice(device: TDeviceInfo; kind: TScanEventKind; const phase: string);
var
  ev: TScanEvent;
  snap: TDeviceInfo;
  count: Integer;
begin
  FLock.Enter;
  try
    snap := device.Clone;
    count := FDevices.Count;
  finally
    FLock.Leave;
  end;
  ev := TScanEvent.Create;
  ev.Kind := kind;
  ev.IP := device.IP;
  ev.Device := snap;
  ev.Phase := phase;
  ev.DevicesFound := count;
  ev.TargetDisplay := FTarget.Display;
  FQueue.Push(ev);
end;

procedure TScannerEngine.DiscoveryDone(const ip: string);
var
  done, total, pct: Integer;
begin
  FLock.Enter;
  try
    Inc(FHostDone);
    done := FHostDone;
    total := FHostTotal;
  finally
    FLock.Leave;
  end;
  if total <= 0 then pct := 55 else pct := Min(55, done * 55 div total);
  if not FToken.IsCancelled then
    EmitProgress('Discovering live hosts', done, total, pct, ip);
end;

procedure TScannerEngine.EnrichDone(const ip: string);
var
  done, total, pct: Integer;
begin
  FLock.Enter;
  try
    Inc(FEnriched);
    done := FEnriched;
    total := FEnrichTotal;
  finally
    FLock.Leave;
  end;
  if total <= 0 then pct := 100 else pct := 55 + Min(42, done * 42 div total);
  if not FToken.IsCancelled then
    EmitProgress('Fingerprinting devices', done, total, pct, ip);
end;

procedure TScannerEngine.ProbeHost(const ip: string);
var
  mac: string;
  ms, ttl, devCount: Integer;
  pingOk: Boolean;
  device: TDeviceInfo;
  added: Boolean;
begin
  mac := ArpLookup(ip);
  ttl := 0;
  ms := IcmpPing(ip, 500, ttl);
  pingOk := ms >= 0;
  if (mac = '') and (not pingOk) then Exit;
  if (FToken.IsCancelled) then Exit;
  if IsMulticastMac(mac) then mac := '';
  device := TDeviceInfo.Create;
  added := False;
  try
    device.IP := ip;
    device.MAC := NormalizeMac(mac);
    device.IsLocal := (FTarget.Adapter <> nil) and (ip = FTarget.Adapter.Ipv4);
    device.IsGateway := (FTarget.Adapter <> nil) and (ip = FTarget.Adapter.Gateway);
    device.FirstSeen := Now;
    device.LastSeen := device.FirstSeen;
    if pingOk then
    begin
      device.LatencyMs := ms;
      if ttl > 0 then device.TTL := ttl;
      device.AddSource('ICMP');
    end;
    if device.MAC <> '' then device.AddSource('ARP');
    if device.IsLocal then device.AddSource('This PC');
    if (device.MAC = '') and device.IsLocal and (FTarget.Adapter <> nil) then
      device.MAC := NormalizeMac(FTarget.Adapter.Mac);
    TDeviceClassifier.Apply(device);
    FLock.Enter;
    try
      FDevices.Add(device);
      added := True;
      devCount := FDevices.Count;
    finally
      FLock.Leave;
    end;
    EmitDevice(device, ekDeviceFound, 'Discovering live hosts');
  except
    if not added then device.Free;
    raise;
  end;
end;

function TScannerEngine.CreateLocalDevice: TDeviceInfo;
begin
  Result := TDeviceInfo.Create;
  Result.IP := FTarget.Adapter.Ipv4;
  Result.MAC := NormalizeMac(FTarget.Adapter.Mac);
  Result.IsLocal := True;
  Result.IsGateway := FTarget.Adapter.Ipv4 = FTarget.Adapter.Gateway;
  Result.FirstSeen := Now;
  Result.LastSeen := Result.FirstSeen;
  Result.AddSource('This PC');
  if Result.MAC <> '' then Result.AddSource('ARP');
  TDeviceClassifier.Apply(Result);
end;

procedure TScannerEngine.ApplyHttpBanners(device: TDeviceInfo);
var
  pass, i: Integer;
  svc: TPEServiceInfo;
  preferred: Boolean;
begin
  if device.Services.Count = 0 then Exit;
  for pass := 0 to 1 do
  begin
    for i := 0 to device.Services.Count - 1 do
    begin
      svc := TPEServiceInfo(device.Services[i]);
      if not svc.IsWeb then Continue;
      preferred := (svc.Port = 80) or (svc.Port = 443) or (svc.Port = 5000) or (svc.Port = 8080);
      if ((pass = 0) and not preferred) or ((pass = 1) and preferred) then Continue;
      if (device.HttpTitle = '') and (svc.Title <> '') then device.HttpTitle := svc.Title;
      if (device.HttpServer = '') and (svc.Banner <> '') then device.HttpServer := svc.Banner;
      if (device.HttpTitle <> '') and (device.HttpServer <> '') then Exit;
    end;
  end;
end;

procedure TScannerEngine.EnrichDevice(device: TDeviceInfo);
var
  services: TList;
  i: Integer;
  nb: TNetBiosInfo;
  host: string;
  dnsThread: TReverseDnsThread;
  nbThread: TNetBiosThread;
begin
  dnsThread := nil;
  nbThread := nil;
  try
    if FOptions.ResolveNames and (not device.IsLocal) then
    begin
      dnsThread := TReverseDnsThread.Create(device.IP);
      dnsThread.Start;
    end;
    if FOptions.ResolveNames then
    begin
      nbThread := TNetBiosThread.Create(device.IP);
      nbThread.Start;
    end;
    services := ScanServices(device.IP, FOptions.DeepScan, FToken);
    if services <> nil then
    begin
      for i := 0 to device.Services.Count - 1 do TObject(device.Services[i]).Free;
      device.Services.Clear;
      while services.Count > 0 do
      begin
        device.Services.Add(services[0]);
        services.Delete(0);
      end;
      services.Free;
      ApplyHttpBanners(device);
    end;
    if FToken.IsCancelled then Exit;
    if FOptions.ResolveNames then
    begin
      if nbThread <> nil then
      begin
        nbThread.WaitFor;
        nb := nbThread.FInfo;
        if nb.Found then
        begin
          if nb.Name <> '' then device.NetBiosName := nb.Name;
          if nb.Workgroup <> '' then device.Workgroup := nb.Workgroup;
        end;
      end;
      if (dnsThread <> nil) then
      begin
        dnsThread.WaitFor;
        host := dnsThread.FResult;
        if (host <> '') and (device.Hostname = '') then device.Hostname := host;
      end;
    end;
    if FToken.IsCancelled then Exit;
    TDeviceClassifier.Apply(device);
    EmitDevice(device, ekDeviceUpdated, 'Fingerprinting devices');
  except
    { Keep whatever was learned before the failure. }
  end;
  if (dnsThread <> nil) and (not dnsThread.Finished) then
  begin
    dnsThread.WaitFor;
  end;
  if (nbThread <> nil) and (not nbThread.Finished) then
  begin
    nbThread.WaitFor;
  end;
  dnsThread.Free;
  nbThread.Free;
end;

function TScannerEngine.Run: TScanResult;
var
  i, count, workers, concurrency: Integer;
  localFound, hasLocal: Boolean;
  device: TDeviceInfo;
  threadList: TList;
  worker: TThread;
  ssdpThread: TSsdpProtocolThread;
  mdnsThread: TMdnsProtocolThread;
  mdnsIps: TStringList;
  cancelled: Boolean;
  elapsed: QWord;
  resultDevices: TDeviceList;
  svcCount: Integer;
  ev: TScanEvent;
begin
  FStartedAt := Now;
  FClockStart := GetTickCount64;
  FError := '';
  FSsdp := nil;
  FMdns := nil;
  ssdpThread := nil;
  mdnsThread := nil;
  mdnsIps := nil;
  cancelled := False;
  try
    VendorEnsureLoaded;
    { SSDP runs alongside host discovery. }
    if FOptions.UpnpDiscovery and (FTarget.Adapter <> nil) then
    begin
      ssdpThread := TSsdpProtocolThread.Create(FTarget.Adapter.Ipv4, 2000, FToken);
      ssdpThread.Start;
    end;

    { Build the address list, excluding this PC when requested. }
    for i := 0 to FTarget.Addresses.Count - 1 do
    begin
      if (not FOptions.IncludeLocal) and (FTarget.Adapter <> nil) and
         (FTarget.Addresses[i] = FTarget.Adapter.Ipv4) then Continue;
      FDiscoverIps.Add(FTarget.Addresses[i]);
    end;
    FHostTotal := FDiscoverIps.Count;
    EmitPhase('Discovering live hosts', 0, FHostTotal, 0);

    threadList := TList.Create;
    try
      workers := Min(FHostTotal, 128);
      if workers < 1 then workers := 1;
      for i := 0 to workers - 1 do
      begin
        worker := TDiscoveryWorker.Create(Self);
        threadList.Add(worker);
      end;
      { Give threads that have not yet started a chance to do so. }
      for i := 0 to threadList.Count - 1 do TThread(threadList[i]).Start;
      WaitThreads(threadList);
    finally
      for i := 0 to threadList.Count - 1 do
      begin
        TThread(threadList[i]).WaitFor;
        TThread(threadList[i]).Free;
      end;
      threadList.Free;
    end;

    if FToken.IsCancelled then
      cancelled := True
    else
    begin
      { Make sure this PC is listed when it is inside the scanned range. }
      hasLocal := (FTarget.Adapter <> nil) and (FTarget.Addresses.IndexOf(FTarget.Adapter.Ipv4) >= 0);
      localFound := hasLocal and (FDevices.FindByIP(FTarget.Adapter.Ipv4) <> nil);
      if FOptions.IncludeLocal and hasLocal and (not localFound) then
      begin
        device := CreateLocalDevice;
        FLock.Enter;
        try
          FDevices.Add(device);
        finally
          FLock.Leave;
        end;
        EmitDevice(device, ekDeviceFound, 'Discovering live hosts');
      end;

      { Start mDNS once the live-host set is known. }
      mdnsIps := TStringList.Create;
      if (FDevices.Count > 0) and (FOptions.ResolveNames or FOptions.DeepScan) and (FTarget.Adapter <> nil) then
      begin
        for i := 0 to FDevices.Count - 1 do mdnsIps.Add(TDeviceInfo(FDevices[i]).IP);
        mdnsThread := TMdnsProtocolThread.Create(FTarget.Adapter.Ipv4, mdnsIps, FOptions.DeepScan, 1600, FToken);
        mdnsThread.Start;
      end;

      FEnrichList.Clear;
      for i := 0 to FDevices.Count - 1 do FEnrichList.Add(FDevices[i]);
      FEnrichTotal := FEnrichList.Count;
      EmitPhase('Fingerprinting devices', 0, FEnrichTotal, 55);
      if (FEnrichTotal > 0) and (not cancelled) then
      begin
        if FOptions.DeepScan then concurrency := 16 else concurrency := 24;
        concurrency := Min(concurrency, FEnrichTotal);
        threadList := TList.Create;
        try
          for i := 0 to concurrency - 1 do
          begin
            worker := TEnrichWorker.Create(Self);
            threadList.Add(worker);
          end;
          for i := 0 to threadList.Count - 1 do TThread(threadList[i]).Start;
          WaitThreads(threadList);
        finally
          for i := 0 to threadList.Count - 1 do
          begin
            TThread(threadList[i]).WaitFor;
            TThread(threadList[i]).Free;
          end;
          threadList.Free;
        end;
      end;
    end;

    if FToken.IsCancelled then
      cancelled := True;

    if not cancelled then
      EmitPhase('Collecting device details', 0, FEnrichTotal, 97);

    { Join the discovery protocol threads. }
    if ssdpThread <> nil then
    begin
      ssdpThread.WaitFor;
      FSsdp := ssdpThread.ScanResult;
      ssdpThread.FResult := nil;
      ssdpThread.Free;
      ssdpThread := nil;
    end;
    if mdnsThread <> nil then
    begin
      mdnsThread.WaitFor;
      FMdns := mdnsThread.ScanResult;
      mdnsThread.FResult := nil;
      mdnsThread.Free;
      mdnsThread := nil;
    end;

    if not cancelled then
    begin
      ApplySsdp;
      ApplyMdns;
      for i := 0 to FDevices.Count - 1 do
      begin
        if FToken.IsCancelled then
        begin
          cancelled := True;
          Break;
        end;
        device := TDeviceInfo(FDevices[i]);
        ApplyHttpBanners(device);
        TDeviceClassifier.Apply(device);
        EmitDevice(device, ekDeviceUpdated, 'Finishing');
        if FDevices.Count > 0 then
          EmitProgress('Finishing', i + 1, FDevices.Count, 97 + (i + 1) * 3 div FDevices.Count, device.IP);
      end;
    end;
  except
    on E: Exception do
    begin
      FError := E.Message;
      cancelled := FToken.IsCancelled;
    end;
  end;

  { Make sure protocol threads are not left running if an exception escaped. }
  if ssdpThread <> nil then
  begin
    ssdpThread.WaitFor;
    ssdpThread.Free;
    ssdpThread := nil;
  end;
  if mdnsThread <> nil then
  begin
    mdnsThread.WaitFor;
    mdnsThread.Free;
    mdnsThread := nil;
  end;
  mdnsIps.Free;

  elapsed := GetTickCount64 - FClockStart;
  if FToken.IsCancelled then cancelled := True;

  { Build the immutable result. }
  resultDevices := TDeviceList.Create;
  svcCount := 0;
  for i := 0 to FDevices.Count - 1 do
  begin
    device := TDeviceInfo(FDevices[i]);
    device.LastSeen := Now;
    device.IsOnline := True;
    Inc(svcCount, device.Services.Count);
    resultDevices.Add(device.Clone);
  end;

  Result := TScanResult.Create;
  Result.Devices.Free;
  Result.Devices := resultDevices;
  Result.DurationMs := Int64(elapsed);
  Result.Cancelled := cancelled;
  Result.ServiceCount := svcCount;
  Result.TargetDisplay := FTarget.Display;
  Result.StartedAt := FStartedAt;
  Result.FinishedAt := Now;

  ev := TScanEvent.Create;
  ev.Kind := ekCompleted;
  ev.Cancelled := cancelled;
  ev.ElapsedMs := Int64(elapsed);
  ev.DevicesFound := resultDevices.Count;
  ev.ServiceCount := svcCount;
  ev.TargetDisplay := FTarget.Display;
  ev.OverallPercent := 100;
  ev.Phase := 'Scan complete';
  if cancelled then ev.Phase := 'Scan stopped';
  ev.Message := FError;
  FQueue.Push(ev);
end;

procedure TScannerEngine.WaitThreads(list: TList);
var
  i: Integer;
begin
  for i := 0 to list.Count - 1 do
    TThread(list[i]).WaitFor;
end;

procedure TScannerEngine.ApplySsdp;
var
  i: Integer;
  info: TUpnpDeviceInfo;
  device: TDeviceInfo;
  svc: TPEServiceInfo;
  port: Integer;
  scheme, fullPres, baseUrl: string;
  j: Integer;
begin
  if FSsdp = nil then Exit;
  for i := 0 to FSsdp.Devices.Count - 1 do
  begin
    info := TUpnpDeviceInfo(FSsdp.Devices[i]);
    device := FDevices.FindByIP(info.IP);
    if device = nil then Continue;
    if (device.UpnpFriendlyName = '') and (info.FriendlyName <> '') then device.UpnpFriendlyName := info.FriendlyName;
    if (device.UpnpManufacturer = '') and (info.Manufacturer <> '') then device.UpnpManufacturer := info.Manufacturer;
    if (device.UpnpModel = '') and (info.ModelName <> '') then device.UpnpModel := info.ModelName;
    if (device.UpnpModelNumber = '') and (info.ModelNumber <> '') then device.UpnpModelNumber := info.ModelNumber;
    if (device.UpnpDeviceType = '') and (info.DeviceType <> '') then device.UpnpDeviceType := info.DeviceType;
    if (device.UpnpPresentationUrl = '') and (info.PresentationUrl <> '') then device.UpnpPresentationUrl := info.PresentationUrl;
    if (device.UpnpServer = '') and (info.Server <> '') then device.UpnpServer := info.Server;
    device.AddSource('UPnP');

    port := ParseUrlPort(info.Location, scheme);
    if (port > 0) and (not ServicePortExists(device, port)) then
    begin
      svc := TPEServiceInfo.Create;
      svc.Port := port;
      svc.Protocol := 'upnp';
      svc.Name := 'UPnP description';
      svc.Scheme := 'http';
      if scheme = 'https' then svc.Scheme := 'https';
      device.UpsertService(svc);
    end;

    if device.UpnpPresentationUrl <> '' then
    begin
      baseUrl := info.Location;
      fullPres := device.UpnpPresentationUrl;
      if Pos('://', fullPres) = 0 then
      begin
        if Copy(fullPres, 1, 1) = '/' then
        begin
          port := ParseUrlPort(baseUrl, scheme);
          if Pos('://', baseUrl) > 0 then
            baseUrl := scheme + '://' + Copy(baseUrl, Pos('://', baseUrl) + 3, MaxInt);
          j := Pos('/', Copy(baseUrl, Pos('://', baseUrl) + 3, MaxInt));
          if j > 0 then
            baseUrl := Copy(baseUrl, 1, Pos('://', baseUrl) + 2 + j - 1);
          fullPres := baseUrl + fullPres;
        end
        else
        begin
          j := LastDelimiter('/', baseUrl);
          if j > 0 then fullPres := Copy(baseUrl, 1, j) + fullPres;
        end;
      end;
      port := ParseUrlPort(fullPres, scheme);
      if (port > 0) and ((scheme = 'http') or (scheme = 'https')) and PortIsWeb(port) then
      begin
        for j := 0 to device.Services.Count - 1 do
        begin
          svc := TPEServiceInfo(device.Services[j]);
          if (svc.Port = port) and (svc.Protocol = 'tcp') and (not svc.IsWeb) then
          begin
            svc.IsWeb := True;
            svc.Scheme := scheme;
          end;
        end;
      end;
    end;
  end;
end;

procedure TScannerEngine.ApplyMdns;
var
  i, j: Integer;
  device: TDeviceInfo;
  value, recHost, recFriendly, recModel: string;
  rec: TMdnsServiceRecord;
  svc: TPEServiceInfo;
  found: Boolean;
begin
  if FMdns = nil then Exit;
  for i := 0 to FDevices.Count - 1 do
  begin
    device := TDeviceInfo(FDevices[i]);
    found := False;
    value := FMdns.NamesByIp.Values[device.IP];
    if (value <> '') and (device.MdnsName = '') then
    begin
      device.MdnsName := value;
      found := True;
    end;
    value := FMdns.FriendlyByIp.Values[device.IP];
    if (value <> '') and (device.MdnsFriendlyName = '') then
    begin
      device.MdnsFriendlyName := value;
      found := True;
    end;
    value := FMdns.ModelByIp.Values[device.IP];
    if (value <> '') and (device.MdnsModel = '') then
    begin
      device.MdnsModel := value;
      found := True;
    end;
    if found then
    begin
      device.MdnsResponder := True;
      device.AddSource('mDNS');
    end;
  end;

  for i := 0 to FMdns.Services.Count - 1 do
  begin
    rec := TMdnsServiceRecord(FMdns.Services[i]);
    device := FDevices.FindByIP(rec.IP);
    if device = nil then Continue;
    if (device.MdnsName = '') and (rec.Host <> '') then device.MdnsName := rec.Host;
    if (device.MdnsFriendlyName = '') and (rec.FriendlyName <> '') then device.MdnsFriendlyName := rec.FriendlyName;
    if (device.MdnsModel = '') and (rec.Model <> '') then device.MdnsModel := rec.Model;
    if device.MdnsServiceTypes.IndexOf(rec.ServiceType) < 0 then
      device.MdnsServiceTypes.Add(rec.ServiceType);
    device.AddSource('mDNS');
    device.MdnsResponder := True;
    if (not ServicePortExists(device, rec.Port)) and ShouldAddMdnsService(rec.ServiceType, rec.Port) then
    begin
      svc := TPEServiceInfo.Create;
      svc.Port := rec.Port;
      svc.Protocol := 'mdns';
      svc.Name := rec.ServiceName;
      device.UpsertService(svc);
    end;
  end;
end;

{ --------------------------------------------------------------- TScanWorker }

constructor TScanWorker.Create(target: TScanTarget; options: TScanOptions);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FOptions := options;
  FToken := TPECancelToken.Create;
  FQueue := TScanEventQueue.Create;
  FEngine := TScannerEngine.Create(target, options, FToken, FQueue);
  FResult := nil;
end;

destructor TScanWorker.Destroy;
begin
  FResult.Free;
  FEngine.Free;
  FOptions.Free;
  FQueue.Free;
  FToken.Free;
  inherited Destroy;
end;

function TScanWorker.GetErrorText: string;
begin
  Result := FEngine.ErrorText;
end;

procedure TScanWorker.PushFailureEvent(const msg: string);
var
  ev: TScanEvent;
begin
  ev := TScanEvent.Create;
  ev.Kind := ekCompleted;
  ev.Message := msg;
  ev.Cancelled := FToken.IsCancelled;
  ev.TargetDisplay := FEngine.FTarget.Display;
  ev.OverallPercent := 100;
  ev.Phase := 'Scan failed';
  FQueue.Push(ev);
end;

procedure TScanWorker.Execute;
begin
  try
    FResult := FEngine.Run;
  except
    on E: Exception do
    begin
      FResult := nil;
      PushFailureEvent(E.Message);
    end;
  end;
end;

procedure TScanWorker.CancelScan;
begin
  FToken.Cancel;
end;

function TScanWorker.TakeResult: TScanResult;
begin
  Result := FResult;
  FResult := nil;
end;

end.
