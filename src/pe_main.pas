unit pe_main;
{ Main window and application workflow for PowerEyes-Lazarus. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Graphics, Controls, Forms, Dialogs, ExtCtrls, StdCtrls, LCLType, Windows,
  Clipbrd, LCLIntf,
{$IFDEF MSWINDOWS}
  ShellApi,
{$ENDIF}
  pe_types, pe_theme, pe_gdiplus, pe_controls, pe_views, pe_scanner, pe_export, pe_settings,
  pe_net, pe_ports, pe_mdns, pe_wifi, pe_bluetooth;

type
  TMainForm = class(TForm)
  private
    FSettings: TAppSettings;
    FAdapters: TAdapterList;
    FCurrentAdapter: TAdapterInfo;
    FCurrentTarget: TScanTarget;
    FActiveTarget: TScanTarget;
    FTopBar: TTopBar;
    FSidebar: TSidebarPanel;
    FSearchBox: TPEInputBox;
    FExportButton: TPEButton;
    FFilterChips: TPEFilterChips;
    FDeviceList: TDeviceListControl;
    FDetails: TDetailsPanel;
    FWiFi: TWiFiAnalyzerControl;
    FBluetooth: TBluetoothAnalyzerControl;
    FViewMode: Integer;
    FScanTimer, FAutoScanTimer, FStatusTimer: TTimer;
    FDevices: TStringList;
    FWorker: TScanWorker;
    FScanning, FStopping: Boolean;
    FCurrentPhase: string;
    FOverallPercent: Integer;
    FSearchQuery: string;
    FStatusAfterFlash: string;
    FHeaderSubtitle: string;
    FLastResultValid: Boolean;
    FLastScanClock: TDateTime;
    FLastScanDurationMs: Int64;
    FLastScanCancelled: Boolean;
    FLastTargetDisplay: string;
    FAllowAutoScan: Boolean;
    FMainX, FMainY, FMainW, FHeaderSearchX: Integer;
    // Event handlers
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormResize(Sender: TObject);
    procedure FormPaint(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure TopBarAboutClicked(Sender: TObject);
    procedure TopBarThemeClicked(Sender: TObject);
    procedure TopBarViewChanged(Sender: TObject; index: Integer);
    procedure ScanButtonClick(Sender: TObject);
    procedure AdapterSelected(Sender: TObject);
    procedure RangeChanged(Sender: TObject);
    procedure RangeEnter(Sender: TObject);
    procedure ToggleChanged(Sender: TObject);
    procedure SearchChanged(Sender: TObject);
    procedure SearchEscape(Sender: TObject);
    procedure ExportClicked(Sender: TObject);
    procedure FilterChanged(Sender: TObject);
    procedure DeviceSelectionChanged(Sender: TObject);
    procedure DeviceActivated(Sender: TObject);
    procedure DeviceContextRequested(Sender: TObject; device: TDeviceInfo; const screenPoint: TPoint);
    procedure DetailOpenUrl(Sender: TObject; const url: string);
    procedure DetailCopyRequested(Sender: TObject);
    procedure ScanTimerTick(Sender: TObject);
    procedure AutoScanTimerTick(Sender: TObject);
    procedure StatusTimerTick(Sender: TObject);
    // Application logic
    procedure InitializeData;
    procedure SaveSettings;
    procedure ToggleTheme;
    procedure ApplyThemeToUi;
    procedure SetViewMode(index: Integer);
    procedure LayoutChildren;
    function ValidateRange: Boolean;
    function BuildOptions: TScanOptions;
    procedure StartScan;
    procedure StopScan;
    procedure UpdateScanProgress;
    function PhaseTitle: string;
    procedure ProcessScanEvent(ev: TScanEvent);
    procedure CompleteFromEvent(ev: TScanEvent);
    procedure RefreshView;
    procedure UpdateEmptyState(total, shownCount: Integer);
    procedure UpdateHeaderText;
    procedure UpdateFooter(shownCount, total: Integer);
    procedure SyncDetailsFromSelection;
    procedure ClearDeviceStore;
    function BuildOrderedDevices: TList;
    function MatchesSearch(d: TDeviceInfo; const query: string): Boolean;
    procedure ShowAbout;
    procedure OpenUrl(const url: string);
    procedure OpenPrimaryWeb;
    procedure CopyText(const msg: string; const status: string);
    procedure CopySelectedDeviceInfo;
    procedure ExportInventory;
    procedure FlashStatus(const msg: string; tone: TTopTone; const revertText: string);
    function RevertStatusText: string;
    function RevertTone: TTopTone;
    procedure FocusSearch;
    procedure SelectSortDefault;
    function OrderedTargetDevices: TList;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

implementation

uses
  Math;

function DeviceCountText(n: Integer): string;
begin
  if n = 1 then Result := '1 device' else Result := IntToStr(n) + ' devices';
end;

function ServiceCountText(n: Integer): string;
begin
  if n = 1 then Result := '1 service' else Result := IntToStr(n) + ' services';
end;

function SecondsText(ms: Int64): string;
begin
  Result := IntToStr(ms div 1000) + '.' + IntToStr((ms mod 1000) div 100);
end;

{ ------------------------------------------------------------------ TMainForm }

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSettings := TAppSettings.Load;
  ThemeApply(FSettings.DarkTheme);
  FAdapters := NetworkAdaptersDiscover;
  FDevices := TStringList.Create;
  FDevices.CaseSensitive := False;
  FDevices.Sorted := False;
  FWorker := nil;
  FScanning := False;
  FStopping := False;
  FStatusAfterFlash := 'Ready';
  FLastResultValid := False;
  FAllowAutoScan := False;
  FCurrentTarget := nil;
  FActiveTarget := nil;
  FCurrentAdapter := nil;
  FSearchQuery := '';
  FCurrentPhase := '';
  FOverallPercent := 0;
  FViewMode := 0;

  Caption := 'PowerEyes — LAN Device Scanner';
  Color := Pal.Bg;
  Position := poScreenCenter;
  Width := S(1440);
  Height := S(900);
  Constraints.MinWidth := S(1100);
  Constraints.MinHeight := S(620);
  KeyPreview := True;
  DoubleBuffered := True;

  FTopBar := TTopBar.Create(Self);
  FTopBar.Parent := Self;

  FSidebar := TSidebarPanel.Create(Self);
  FSidebar.Parent := Self;

  FSearchBox := TPEInputBox.Create(Self);
  FSearchBox.Parent := Self;
  FSearchBox.Color := Pal.Bg;
  FSearchBox.CueText := 'Search devices, IPs, vendors…';
  FSearchBox.GlyphText := GLYPH_SEARCH;

  FExportButton := TPEButton.Create(Self);
  FExportButton.Parent := Self;
  FExportButton.ButtonStyle := bsSecondary;
  FExportButton.Color := Pal.Bg;
  FExportButton.SetLabel('Export', GLYPH_DOWNLOAD);
  FExportButton.Enabled := False;

  FFilterChips := TPEFilterChips.Create(Self);
  FFilterChips.Parent := Self;
  FFilterChips.Color := Pal.Bg;

  FDeviceList := TDeviceListControl.Create(Self);
  FDeviceList.Parent := Self;
  FDeviceList.Color := Pal.Bg;

  FDetails := TDetailsPanel.Create(Self);
  FDetails.Parent := Self;
  FDetails.Color := Pal.Bg;

  FWiFi := TWiFiAnalyzerControl.Create(Self);
  FWiFi.Parent := Self;
  FWiFi.Color := Pal.Bg;
  FWiFi.Visible := False;

  FBluetooth := TBluetoothAnalyzerControl.Create(Self);
  FBluetooth.Parent := Self;
  FBluetooth.Color := Pal.Bg;
  FBluetooth.Visible := False;

  FScanTimer := TTimer.Create(Self);
  FScanTimer.Interval := 50;
  FScanTimer.Enabled := False;
  FScanTimer.OnTimer := @ScanTimerTick;
  FAutoScanTimer := TTimer.Create(Self);
  FAutoScanTimer.Interval := 450;
  FAutoScanTimer.Enabled := False;
  FAutoScanTimer.OnTimer := @AutoScanTimerTick;
  FStatusTimer := TTimer.Create(Self);
  FStatusTimer.Interval := 3600;
  FStatusTimer.Enabled := False;
  FStatusTimer.OnTimer := @StatusTimerTick;

  OnShow := @FormShow;
  OnClose := @FormClose;
  OnResize := @FormResize;
  OnPaint := @FormPaint;
  OnKeyDown := @FormKeyDown;

  FTopBar.OnAboutClicked := @TopBarAboutClicked;
  FTopBar.OnThemeClicked := @TopBarThemeClicked;
  FTopBar.OnViewChanged := @TopBarViewChanged;
  FSidebar.ScanButton.OnClick := @ScanButtonClick;
  FSidebar.AdapterBox.OnSelect := @AdapterSelected;
  FSidebar.RangeBox.OnValueChanged := @RangeChanged;
  FSidebar.RangeBox.OnEnterPressed := @RangeEnter;
  FSidebar.DeepToggle.OnClick := @ToggleChanged;
  FSidebar.NamesToggle.OnClick := @ToggleChanged;
  FSidebar.UpnpToggle.OnClick := @ToggleChanged;
  FSidebar.LocalToggle.OnClick := @ToggleChanged;
  FSearchBox.OnValueChanged := @SearchChanged;
  FSearchBox.OnEscape := @SearchEscape;
  FExportButton.OnClick := @ExportClicked;
  FFilterChips.OnChanged := @FilterChanged;
  FDeviceList.OnSelectionChanged := @DeviceSelectionChanged;
  FDeviceList.OnDeviceActivated := @DeviceActivated;
  FDeviceList.OnContextRequested := @DeviceContextRequested;
  FDetails.OnOpenUrl := @DetailOpenUrl;
  FDetails.OnCopyRequested := @DetailCopyRequested;

  FTopBar.SetStatus('Ready', ttGreen, False);
  FSidebar.Radar.SetCaption('Ready to scan', '');
  InitializeData;
  LayoutChildren;
  FAllowAutoScan := True;
end;

destructor TMainForm.Destroy;
begin
  if FWorker <> nil then
  begin
    FWorker.CancelScan;
    FWorker.WaitFor;
    FWorker.Free;
    FWorker := nil;
  end;
  FStatusTimer.Enabled := False;
  FScanTimer.Enabled := False;
  FAutoScanTimer.Enabled := False;
  if FWiFi <> nil then FWiFi.SetActive(False);
  if FBluetooth <> nil then FBluetooth.SetActive(False);
  ClearDeviceStore;
  FDevices.Free;
  FCurrentTarget.Free;
  FAdapters.Free;
  FSettings.Free;
  FWiFi.Free;
  FWiFi := nil;
  FBluetooth.Free;
  FBluetooth := nil;
  inherited Destroy;
end;

procedure TMainForm.FormShow(Sender: TObject);
begin
  ApplyDarkTitleBar(Handle, ThemeIsDark);
  WindowState := wsMaximized;
  if FAllowAutoScan and (FAdapters.Count > 0) and (FCurrentTarget <> nil) then
    FAutoScanTimer.Enabled := True;
end;

procedure TMainForm.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  FAutoScanTimer.Enabled := False;
  FScanTimer.Enabled := False;
  FStatusTimer.Enabled := False;
  if FWiFi <> nil then FWiFi.SetActive(False);
  if FBluetooth <> nil then FBluetooth.SetActive(False);
  if FWorker <> nil then
  begin
    FWorker.CancelScan;
    while not FWorker.Finished do
    begin
      Application.ProcessMessages;
      Sleep(10);
    end;
    FWorker.WaitFor;
    FWorker.Free;
    FWorker := nil;
  end;
  FScanning := False;
  FStopping := False;
  SaveSettings;
  CloseAction := caFree;
end;

procedure TMainForm.FormResize(Sender: TObject);
begin
  LayoutChildren;
  Invalidate;
end;

procedure TMainForm.FormPaint(Sender: TObject);
var
  dc: HDC;
  g: GpGraphics;
  titleW, titleH, subW, subY: Integer;
  titleText, subText: string;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Pal.Bg, 0, 0, ClientWidth, ClientHeight);
    if FViewMode <> 0 then Exit;
    if (FMainW <= 0) or (FHeaderSearchX <= 0) then Exit;
    titleText := 'Network inventory';
    titleH := S(26);
    titleW := Min(FHeaderSearchX - FMainX - S(12), FMainW);
    if titleW > S(60) then
    begin
      ThemeDrawText(dc, ThemeFit(titleText, titleW, pfH1), pfH1, Pal.Text, FMainX, FMainY - S(2),
        titleW, titleH, []);
      subY := FMainY + S(25);
      subW := Max(S(80), FHeaderSearchX - FMainX - S(10));
      subText := ThemeFit(FHeaderSubtitle, subW, pfSmall);
      ThemeDrawText(dc, subText, pfSmall, Pal.Dim, FMainX, subY, subW, S(18), []);
    end;
  finally
    EndGp(g);
  end;
end;

procedure TMainForm.LayoutChildren;
var
  w, h, topH, sideW, detailsW, margin, gap, mainLeft, panelTop, panelBottom, detailsX: Integer;
  exportW, exportH, gapX, searchW, searchX, searchY, listTop: Integer;
begin
  if (FTopBar = nil) or (FSidebar = nil) or (FSearchBox = nil) or (FExportButton = nil) or
     (FFilterChips = nil) or (FDeviceList = nil) or (FDetails = nil) or (FWiFi = nil) or
     (FBluetooth = nil) then Exit;
  w := ClientWidth;
  h := ClientHeight;
  topH := S(56);
  FTopBar.SetBounds(0, 0, w, topH);

  if FViewMode >= 1 then
  begin
    FSidebar.Visible := False;
    FSearchBox.Visible := False;
    FExportButton.Visible := False;
    FFilterChips.Visible := False;
    FDeviceList.Visible := False;
    FDetails.Visible := False;
    FWiFi.Visible := FViewMode = 1;
    FBluetooth.Visible := FViewMode = 2;
    FWiFi.SetBounds(S(16), topH + S(8), Max(S(300), w - S(32)),
      Max(S(300), h - topH - S(18)));
    FBluetooth.SetBounds(S(16), topH + S(8), Max(S(300), w - S(32)),
      Max(S(300), h - topH - S(18)));
    FMainX := 0;
    FMainY := 0;
    FMainW := 0;
    FHeaderSearchX := 0;
    Invalidate;
    Exit;
  end;

  FWiFi.Visible := False;
  FBluetooth.Visible := False;
  FSidebar.Visible := True;
  FSearchBox.Visible := True;
  FExportButton.Visible := True;
  FFilterChips.Visible := True;
  FDeviceList.Visible := True;
  FDetails.Visible := True;
  sideW := Min(S(276), Max(S(246), w div 5));
  detailsW := S(326);
  margin := S(16);
  gap := S(14);
  mainLeft := sideW + S(18);

  FSidebar.SetBounds(0, topH, sideW, Max(0, h - topH));
  panelTop := topH + margin;
  panelBottom := h - margin;
  detailsX := w - margin - detailsW;
  FDetails.SetBounds(detailsX, panelTop, detailsW, Max(0, panelBottom - panelTop));
  FMainX := mainLeft;
  FMainW := Max(S(300), detailsX - gap - mainLeft);
  FMainY := topH + S(16);

  exportW := S(92);
  exportH := S(34);
  gapX := S(8);
  searchW := Min(S(190), Max(S(120), FMainW - S(180) - exportW - gapX));
  searchX := FMainX + FMainW - exportW - gapX - searchW;
  searchY := topH + S(13);
  FSearchBox.SetBounds(searchX, searchY, searchW, S(34));
  FHeaderSearchX := searchX;
  FExportButton.SetBounds(FMainX + FMainW - exportW, searchY, exportW, exportH);
  FFilterChips.SetBounds(FMainX, topH + S(62), FMainW, S(27));
  listTop := topH + S(98);
  FDeviceList.SetBounds(FMainX, listTop, FMainW, Max(S(180), h - listTop - margin));
  Invalidate;
end;

function TMainForm.ValidateRange: Boolean;
var
  err: string;
  target: TScanTarget;
begin
  if FCurrentAdapter = nil then
  begin
    Result := False;
    FCurrentTarget.Free;
    FCurrentTarget := nil;
    FSidebar.RangeBox.Invalid := True;
    FSidebar.SetHint('No active network adapter found.', True);
    if not FScanning then FSidebar.ScanButton.Enabled := False;
    Exit;
  end;
  target := TRangeParser.Parse(FSidebar.RangeBox.Value, FCurrentAdapter, err);
  if target = nil then
  begin
    Result := False;
    FCurrentTarget.Free;
    FCurrentTarget := nil;
    FSidebar.RangeBox.Invalid := True;
    FSidebar.SetHint(err, True);
    if not FScanning then FSidebar.ScanButton.Enabled := False;
    Exit;
  end;
  FCurrentTarget.Free;
  FCurrentTarget := target;
  Result := True;
  FSidebar.RangeBox.Invalid := False;
  if target.HostCount = 1 then
    FSidebar.SetHint('1 address  ·  ' + target.Adapter.Cidr, False)
  else
    FSidebar.SetHint(IntToStr(target.HostCount) + ' addresses  ·  ' + target.Adapter.Cidr, False);
  if not FScanning then
  begin
    FSidebar.ScanButton.Enabled := True;
    FSidebar.Radar.SetCaption('Ready to scan', target.Display + '  ·  ' + IntToStr(target.HostCount) + ' addresses');
  end;
end;

procedure TMainForm.InitializeData;
var
  labels: TStringList;
  i, selected, initialRange, dummy: Integer;
  test: TScanTarget;
  probeError, rang: string;
  target: TScanTarget;
begin
  FSidebar.DeepToggle.Checked := FSettings.DeepScan;
  FSidebar.NamesToggle.Checked := FSettings.ResolveNames;
  FSidebar.UpnpToggle.Checked := FSettings.UpnpDiscovery;
  FSidebar.LocalToggle.Checked := FSettings.IncludeLocal;

  if FAdapters.Count = 0 then
  begin
    FCurrentAdapter := nil;
    labels := TStringList.Create;
    try
      labels.Add('No active network adapter');
      FSidebar.AdapterBox.SetItems(labels, 0);
    finally
      labels.Free;
    end;
    FSidebar.AdapterBox.Enabled := False;
    FSidebar.AdapterBox.GlyphText := GLYPH_WARNING;
    FSidebar.RangeBox.Value := '';
    FSidebar.RangeBox.Enabled := False;
    FSidebar.DeepToggle.Enabled := False;
    FSidebar.NamesToggle.Enabled := False;
    FSidebar.UpnpToggle.Enabled := False;
    FSidebar.LocalToggle.Enabled := False;
    FSidebar.ScanButton.Enabled := False;
    FSidebar.SetHint('No active network adapter found.', True);
    FTopBar.SetStatus('No active network adapter', ttRed, False);
    FSidebar.Radar.SetState(False, 0, 'No network connection',
      'Connect to Wi-Fi or Ethernet, then restart PowerEyes.', nil);
    RefreshView;
    Exit;
  end;

  selected := 0;
  for i := 0 to FAdapters.Count - 1 do
    if TAdapterInfo(FAdapters[i]).Id = FSettings.AdapterId then
    begin
      selected := i;
      Break;
    end;
  FCurrentAdapter := TAdapterInfo(FAdapters[selected]);
  labels := TStringList.Create;
  try
    for i := 0 to FAdapters.Count - 1 do labels.Add(TAdapterInfo(FAdapters[i]).LabelText);
    FSidebar.AdapterBox.SetItems(labels, selected);
  finally
    labels.Free;
  end;
  rang := DefaultRangeForAdapter(FCurrentAdapter);
  if (selected = 0) and (FSettings.Range <> '') then
  begin
    test := TRangeParser.Parse(FSettings.Range, FCurrentAdapter, probeError);
    if test <> nil then
    begin
      rang := FSettings.Range;
      test.Free;
    end;
  end;
  FSidebar.RangeBox.Value := rang;
  ValidateRange;
  RefreshView;
end;

procedure TMainForm.SaveSettings;
begin
  if FSettings = nil then Exit;
  if FCurrentAdapter <> nil then FSettings.AdapterId := FCurrentAdapter.Id;
  FSettings.Range := FSidebar.RangeBox.Value;
  FSettings.DeepScan := FSidebar.DeepToggle.Checked;
  FSettings.ResolveNames := FSidebar.NamesToggle.Checked;
  FSettings.UpnpDiscovery := FSidebar.UpnpToggle.Checked;
  FSettings.IncludeLocal := FSidebar.LocalToggle.Checked;
  FSettings.DarkTheme := ThemeIsDark;
  FSettings.Save;
end;

procedure TMainForm.ApplyThemeToUi;
begin
  Color := Pal.Bg;
  FTopBar.ApplyTheme;
  FSidebar.ApplyTheme;
  FSearchBox.Color := Pal.Bg;
  FSearchBox.ApplyTheme;
  FExportButton.Color := Pal.Bg;
  FExportButton.Invalidate;
  FFilterChips.Color := Pal.Bg;
  FFilterChips.Invalidate;
  FDeviceList.ApplyTheme;
  FDetails.ApplyTheme;
  FWiFi.ApplyTheme;
  FBluetooth.ApplyTheme;
  ApplyDarkTitleBar(Handle, ThemeIsDark);
  Invalidate;
  Update;
end;

procedure TMainForm.ToggleTheme;
begin
  FSettings.DarkTheme := not ThemeIsDark;
  ThemeApply(FSettings.DarkTheme);
  ApplyThemeToUi;
  SaveSettings;
end;

procedure TMainForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_F6 then
  begin
    SetViewMode((FViewMode + 1) mod 3);
    Key := 0;
  end
  else if Key = VK_F5 then
  begin
    if FViewMode = 1 then FWiFi.RefreshNow
    else if FViewMode = 2 then FBluetooth.RefreshNow
    else if FScanning then StopScan else StartScan;
    Key := 0;
  end
  else if (Key = VK_ESCAPE) and FScanning and (FViewMode = 0) then
  begin
    StopScan;
    Key := 0;
  end
  else if (ssCtrl in Shift) and (Key = Ord('F')) and (FViewMode = 0) then
  begin
    FocusSearch;
    Key := 0;
  end
  else if (ssCtrl in Shift) and (Key = Ord('E')) and (FViewMode = 0) then
  begin
    if FExportButton.Enabled then ExportInventory;
    Key := 0;
  end
  else if (ssCtrl in Shift) and (Key = Ord('T')) then
  begin
    ToggleTheme;
    Key := 0;
  end;
end;

procedure TMainForm.FocusSearch;
begin
  FSearchBox.Editor.SetFocus;
  FSearchBox.SelectAll;
end;

procedure TMainForm.TopBarAboutClicked(Sender: TObject);
begin
  ShowAbout;
end;

procedure TMainForm.TopBarThemeClicked(Sender: TObject);
begin
  ToggleTheme;
end;

procedure TMainForm.TopBarViewChanged(Sender: TObject; index: Integer);
begin
  SetViewMode(index);
end;

procedure TMainForm.SetViewMode(index: Integer);
begin
  if index < 0 then index := 0;
  if index > 2 then index := 2;
  if FViewMode = index then
  begin
    FTopBar.SetViewIndex(index);
    Exit;
  end;
  FViewMode := index;
  FTopBar.SetViewIndex(index);
  if index = 1 then Caption := 'PowerEyes — Wi-Fi Analyzer'
  else if index = 2 then Caption := 'PowerEyes — Bluetooth Analyzer'
  else Caption := 'PowerEyes — LAN Device Scanner';
  FWiFi.SetActive(index = 1);
  FBluetooth.SetActive(index = 2);
  LayoutChildren;
  if index = 1 then FWiFi.SetFocus
  else if index = 2 then FBluetooth.SetFocus;
  Invalidate;
end;

procedure TMainForm.ScanButtonClick(Sender: TObject);
begin
  if FScanning then StopScan else StartScan;
end;

procedure TMainForm.AdapterSelected(Sender: TObject);
var
  idx: Integer;
begin
  if FAdapters.Count = 0 then Exit;
  idx := FSidebar.AdapterBox.SelectedIndex;
  if (idx < 0) or (idx >= FAdapters.Count) then Exit;
  FCurrentAdapter := TAdapterInfo(FAdapters[idx]);
  if not FScanning then
  begin
    FSidebar.RangeBox.Value := DefaultRangeForAdapter(FCurrentAdapter);
    ValidateRange;
    FSidebar.Radar.SetCaption('Ready to scan', FCurrentAdapter.LabelText);
  end;
end;

procedure TMainForm.RangeChanged(Sender: TObject);
begin
  ValidateRange;
end;

procedure TMainForm.RangeEnter(Sender: TObject);
begin
  if not FScanning then StartScan;
end;

procedure TMainForm.ToggleChanged(Sender: TObject);
begin
  SaveSettings;
end;

procedure TMainForm.SearchChanged(Sender: TObject);
begin
  FSearchQuery := Trim(FSearchBox.Value);
  RefreshView;
end;

procedure TMainForm.SearchEscape(Sender: TObject);
begin
  if FSearchBox.Value <> '' then FSearchBox.Value := '';
end;

procedure TMainForm.FilterChanged(Sender: TObject);
begin
  RefreshView;
end;

procedure TMainForm.DeviceSelectionChanged(Sender: TObject);
begin
  SyncDetailsFromSelection;
end;

procedure TMainForm.DeviceActivated(Sender: TObject);
begin
  OpenPrimaryWeb;
end;

procedure TMainForm.DetailOpenUrl(Sender: TObject; const url: string);
begin
  OpenUrl(url);
end;

procedure TMainForm.DetailCopyRequested(Sender: TObject);
begin
  CopySelectedDeviceInfo;
end;

procedure TMainForm.ExportClicked(Sender: TObject);
begin
  ExportInventory;
end;

function TMainForm.BuildOptions: TScanOptions;
begin
  Result := TScanOptions.Create;
  Result.DeepScan := FSidebar.DeepToggle.Checked;
  Result.ResolveNames := FSidebar.NamesToggle.Checked;
  Result.UpnpDiscovery := FSidebar.UpnpToggle.Checked;
  Result.IncludeLocal := FSidebar.LocalToggle.Checked;
  Result.MaxHosts := PE_MAX_HOSTS;
end;

procedure TMainForm.ClearDeviceStore;
var
  i: Integer;
begin
  for i := 0 to FDevices.Count - 1 do TObject(FDevices.Objects[i]).Free;
  FDevices.Clear;
end;

function TMainForm.BuildOrderedDevices: TList;
var
  i, j: Integer;
  d: TDeviceInfo;
begin
  Result := TList.Create;
  for i := 0 to FDevices.Count - 1 do
  begin
    d := TDeviceInfo(FDevices.Objects[i]);
    j := 0;
    while (j < Result.Count) and (IPToUInt(TDeviceInfo(Result[j]).IP) <= IPToUInt(d.IP)) do Inc(j);
    Result.Insert(j, d);
  end;
end;

function TMainForm.OrderedTargetDevices: TList;
begin
  Result := BuildOrderedDevices;
end;

function TMainForm.MatchesSearch(d: TDeviceInfo; const query: string): Boolean;
var
  hay, q: string;
  i: Integer;
  s: TPEServiceInfo;
begin
  if query = '' then Exit(True);
  hay := d.IP + ' ' + d.MAC + ' ' + d.Name + ' ' + d.BestHostName + ' ' + d.Hostname + ' ' +
    d.NetBiosName + ' ' + d.MdnsName + ' ' + d.MdnsFriendlyName + ' ' + d.Vendor + ' ' +
    d.DeviceType + ' ' + d.Category + ' ' + d.OS + ' ' + d.UpnpFriendlyName + ' ' +
    d.UpnpManufacturer + ' ' + d.UpnpModel + ' ' + d.UpnpModelNumber + ' ' + d.HttpTitle + ' ' +
    d.Workgroup + ' ' + StringReplace(d.Sources.CommaText, ',', ' ', [rfReplaceAll]);
  for i := 0 to d.Services.Count - 1 do
  begin
    s := TPEServiceInfo(d.Services[i]);
    hay := hay + ' ' + IntToStr(s.Port) + ' ' + s.Name + ' ' + s.Title + ' ' + s.Banner;
  end;
  q := LowerCase(query);
  Result := Pos(q, LowerCase(hay)) > 0;
end;

procedure TMainForm.UpdateEmptyState(total, shownCount: Integer);
begin
  if shownCount > 0 then Exit;
  if FAdapters.Count = 0 then
    FDeviceList.SetEmptyState('No network adapter found',
      'Connect to Wi-Fi or Ethernet, then restart PowerEyes to scan your LAN.', False)
  else if total > 0 then
    FDeviceList.SetEmptyState('No matching devices',
      'Try a different search term or switch the category filter back to All.', False)
  else if FScanning then
    FDeviceList.SetEmptyState('Scanning your network…',
      'Looking for live hosts, service banners, names and UPnP descriptions. Results appear as they are found.', True)
  else if FLastResultValid then
    FDeviceList.SetEmptyState('No devices found',
      'No live hosts answered in ' + FLastTargetDisplay + '. Try widening the range or checking the network adapter.', False)
  else
    FDeviceList.SetEmptyState('Ready when you are',
      'Choose your network and press Start scan to discover every device on your LAN.', False);
end;

procedure TMainForm.UpdateHeaderText;
var
  allCount, serviceCount, i: Integer;
  target, parts: string;
begin
  allCount := FDevices.Count;
  serviceCount := 0;
  for i := 0 to FDevices.Count - 1 do
    Inc(serviceCount, TDeviceInfo(FDevices.Objects[i]).Services.Count);
  if FScanning and (FActiveTarget <> nil) then target := FActiveTarget.Display
  else if FLastResultValid then target := FLastTargetDisplay
  else if FCurrentTarget <> nil then target := FCurrentTarget.Display
  else target := '';
  if allCount = 0 then
  begin
    if FScanning then FHeaderSubtitle := 'Scanning ' + target + ' …'
    else if target <> '' then FHeaderSubtitle := 'Ready to scan  ·  ' + target
    else FHeaderSubtitle := 'No devices discovered yet';
  end
  else
  begin
    parts := DeviceCountText(allCount) + '  ·  ' + ServiceCountText(serviceCount);
    if target <> '' then parts := parts + '  ·  ' + target;
    FHeaderSubtitle := parts;
  end;
  Invalidate;
end;

procedure TMainForm.UpdateFooter(shownCount, total: Integer);
var
  leftText, rightText, dur: string;
begin
  if FScanning then Exit;
  if not FLastResultValid then
  begin
    FDeviceList.SetFooter('No scan yet', 'Ready');
    Exit;
  end;
  if total = 0 then leftText := '0 devices'
  else if shownCount = total then leftText := DeviceCountText(total) + ' discovered'
  else leftText := 'Showing ' + IntToStr(shownCount) + ' of ' + IntToStr(total) + ' devices';
  dur := SecondsText(FLastScanDurationMs);
  rightText := 'Last scan ' + FormatDateTime('hh:nn:ss', FLastScanClock) + '  ·  ' + dur + ' s';
  FDeviceList.SetFooter(leftText, rightText);
end;

procedure TMainForm.RefreshView;
var
  all, filtered: TList;
  counts: array[0..6] of Integer;
  i, categoryIndex, total, serviceCount: Integer;
  d: TDeviceInfo;
  category: string;
  selected: TDeviceInfo;
begin
  if FDeviceList = nil then Exit;
  all := BuildOrderedDevices;
  try
    FillChar(counts, SizeOf(counts), 0);
    total := all.Count;
    counts[0] := total;
    for i := 0 to all.Count - 1 do
    begin
      d := TDeviceInfo(all[i]);
      for categoryIndex := 1 to 6 do
        if SameText(d.Category, PE_CATEGORIES[categoryIndex]) then
        begin
          Inc(counts[categoryIndex]);
          Break;
        end;
    end;
    categoryIndex := FFilterChips.SelectedIndex;
    if (categoryIndex < 0) or (categoryIndex > 6) then categoryIndex := 0;
    category := PE_CATEGORIES[categoryIndex];
    filtered := TList.Create;
    try
      for i := 0 to all.Count - 1 do
      begin
        d := TDeviceInfo(all[i]);
        if (categoryIndex = 0) or SameText(d.Category, category) then
          if MatchesSearch(d, FSearchQuery) then filtered.Add(d);
      end;
      FFilterChips.SetCounts(counts);
      FDeviceList.SetItems(filtered);
      UpdateEmptyState(total, filtered.Count);
      UpdateHeaderText;
      UpdateFooter(filtered.Count, total);
      selected := FDeviceList.DeviceSelected;
      if (selected = nil) and (FDeviceList.ItemCount > 0) then
        FDeviceList.SelectFirstIfNone;
      SyncDetailsFromSelection;
      FExportButton.Enabled := (FDevices.Count > 0) and (not FScanning);
    finally
      filtered.Free;
    end;
  finally
    all.Free;
  end;
  serviceCount := 0;
  if serviceCount = 0 then ;
end;

procedure TMainForm.SyncDetailsFromSelection;
var
  d: TDeviceInfo;
begin
  d := FDeviceList.DeviceSelected;
  if d = nil then
  begin
    FDetails.SetDevice(nil);
    Exit;
  end;
  if FDetails.Device <> d then FDetails.SetDevice(d)
  else FDetails.RefreshDevice(d);
end;

procedure TMainForm.StartScan;
var
  options: TScanOptions;
begin
  if FScanning then Exit;
  if (not ValidateRange) or (FCurrentTarget = nil) then
  begin
    MessageBeep(MB_ICONEXCLAMATION);
    Exit;
  end;
  FScanning := True;
  FStopping := False;
  FCurrentPhase := 'Discovering live hosts';
  FOverallPercent := 0;
  FLastResultValid := False;
  FLastScanCancelled := False;
  FLastScanDurationMs := 0;
  FLastTargetDisplay := FCurrentTarget.Display;
  FActiveTarget := FCurrentTarget;
  FStatusTimer.Enabled := False;
  FStatusAfterFlash := 'Ready';

  FDeviceList.SetItems(nil);
  FDetails.SetDevice(nil);
  ClearDeviceStore;
  FFilterChips.SetSelectedIndexSilent(0);
  FSearchQuery := '';
  if FSearchBox.Value <> '' then
    FSearchBox.Value := ''
  else
    RefreshView;
  FSidebar.SetScanningState(True, False);
  FSidebar.Radar.SetState(True, 0, 'Discovering hosts', FActiveTarget.Display + '  ·  0 found', nil);
  FTopBar.SetStatus('Scanning · 0%', ttAccent, True);
  FExportButton.Enabled := False;
  SaveSettings;

  options := BuildOptions;
  FWorker := TScanWorker.Create(FActiveTarget, options);
  FScanTimer.Enabled := True;
  FWorker.Start;
  UpdateScanProgress;
end;

procedure TMainForm.StopScan;
begin
  if (not FScanning) or FStopping then Exit;
  FStopping := True;
  if FWorker <> nil then FWorker.CancelScan;
  FSidebar.SetScanningState(True, True);
  UpdateScanProgress;
end;

function TMainForm.PhaseTitle: string;
var
  p: string;
begin
  p := LowerCase(FCurrentPhase);
  if Copy(p, 1, 8) = 'discover' then Result := 'Discovering hosts'
  else if Copy(p, 1, 11) = 'fingerprint' then Result := 'Fingerprinting devices'
  else if Copy(p, 1, 7) = 'collect' then Result := 'Collecting details'
  else if Copy(p, 1, 8) = 'finishing' then Result := 'Finishing up'
  else if FCurrentPhase = '' then Result := 'Scanning'
  else Result := FCurrentPhase;
end;

procedure TMainForm.UpdateScanProgress;
var
  devices: TList;
  titleText, subText, targetText: string;
  n: Integer;
begin
  if not FScanning then Exit;
  n := FDevices.Count;
  targetText := '';
  if FActiveTarget <> nil then targetText := FActiveTarget.Display;
  if FStopping then
  begin
    FTopBar.SetStatus('Stopping…', ttAmber, True);
    devices := BuildOrderedDevices;
    try
      FSidebar.Radar.SetState(True, FOverallPercent, 'Stopping scan…', targetText, devices);
    finally
      devices.Free;
    end;
  end
  else
  begin
    FTopBar.SetStatus('Scanning · ' + IntToStr(FOverallPercent) + '%', ttAccent, True);
    devices := BuildOrderedDevices;
    try
      titleText := PhaseTitle + '  ·  ' + IntToStr(FOverallPercent) + '%';
      if n = 1 then subText := targetText + '  ·  1 found'
      else subText := targetText + '  ·  ' + IntToStr(n) + ' found';
      FSidebar.Radar.SetState(True, FOverallPercent, titleText, subText, devices);
    finally
      devices.Free;
    end;
  end;
  if n = 1 then
    FDeviceList.SetFooter(PhaseTitle + ' …', IntToStr(FOverallPercent) + '%  ·  1 device found')
  else
    FDeviceList.SetFooter(PhaseTitle + ' …', IntToStr(FOverallPercent) + '%  ·  ' + IntToStr(n) + ' devices found');
end;

procedure TMainForm.ProcessScanEvent(ev: TScanEvent);
var
  idx: Integer;
  d: TDeviceInfo;
begin
  case ev.Kind of
    ekPhase, ekHostProgress:
      begin
        if ev.Phase <> '' then FCurrentPhase := ev.Phase;
        if ev.OverallPercent > FOverallPercent then FOverallPercent := ev.OverallPercent;
        if FOverallPercent > 100 then FOverallPercent := 100;
        UpdateScanProgress;
      end;
    ekDeviceFound, ekDeviceUpdated:
      begin
        if (ev.Device <> nil) and (ev.IP <> '') then
        begin
          idx := FDevices.IndexOf(ev.Device.IP);
          if idx >= 0 then
          begin
            TDeviceInfo(FDevices.Objects[idx]).AssignFrom(ev.Device);
            ev.Device.Free;
            ev.Device := nil;
          end
          else
          begin
            FDevices.AddObject(ev.Device.IP, ev.Device);
            ev.Device := nil;
          end;
          RefreshView;
          UpdateScanProgress;
        end;
      end;
    ekLog:
      ;
    ekCompleted:
      ;
  end;
  d := nil;
end;

procedure TMainForm.ScanTimerTick(Sender: TObject);
var
  ev: TScanEvent;
  finished: Boolean;
begin
  if FWorker = nil then
  begin
    FScanTimer.Enabled := False;
    Exit;
  end;
  finished := False;
  while not finished do
  begin
    ev := FWorker.Events.Pop;
    if ev = nil then Break;
    try
      if ev.Kind = ekCompleted then
      begin
        CompleteFromEvent(ev);
        finished := True;
      end
      else
        ProcessScanEvent(ev);
    finally
      ev.Free;
    end;
  end;
end;

procedure TMainForm.CompleteFromEvent(ev: TScanEvent);
var
  res: TScanResult;
  failure, wasStopping, cancelled: Boolean;
  errMsg: string;
  count, i: Integer;
  devices: TList;
  titleText, subText, statusText: string;
  durText: string;
begin
  if FWorker = nil then Exit;
  FWorker.WaitFor;
  res := FWorker.TakeResult;
  errMsg := FWorker.ErrorText;
  FScanTimer.Enabled := False;
  FWorker.Free;
  FWorker := nil;
  wasStopping := FStopping;
  FScanning := False;
  FStopping := False;
  FActiveTarget := nil;
  FSidebar.SetScanningState(False, False);

  failure := (res = nil) or (ev.Phase = 'Scan failed');
  if failure then
  begin
    if errMsg = '' then errMsg := ev.Message;
    FLastResultValid := False;
    FTopBar.SetStatus('Scan failed', ttRed, False);
    devices := BuildOrderedDevices;
    try
      if errMsg <> '' then
        FSidebar.Radar.SetState(False, 0, 'Scan failed', errMsg, devices)
      else
        FSidebar.Radar.SetState(False, 0, 'Scan failed', 'No results were returned.', devices);
    finally
      devices.Free;
    end;
    FExportButton.Enabled := FDevices.Count > 0;
    RefreshView;
    res.Free;
    if errMsg <> '' then
      MessageDlg('PowerEyes could not complete the scan.' + #13#10#13#10 + errMsg, mtError, [mbOK], 0);
    Exit;
  end;

  cancelled := res.Cancelled or wasStopping;
  FLastResultValid := True;
  FLastScanClock := res.FinishedAt;
  FLastScanDurationMs := res.DurationMs;
  FLastScanCancelled := cancelled;
  FLastTargetDisplay := res.TargetDisplay;
  count := FDevices.Count;
  devices := BuildOrderedDevices;
  try
    if cancelled then
    begin
      statusText := 'Scan stopped · ' + DeviceCountText(count);
      FTopBar.SetStatus(statusText, ttAmber, False);
      FStatusAfterFlash := statusText;
      subText := DeviceCountText(count) + ' found  ·  ' + SecondsText(res.DurationMs) + ' s';
      FSidebar.Radar.SetState(False, 100, 'Scan stopped', subText, devices);
    end
    else
    begin
      statusText := 'Scan complete · ' + DeviceCountText(count);
      FTopBar.SetStatus(statusText, ttGreen, False);
      FStatusAfterFlash := statusText;
      subText := 'Last scan  ·  ' + SecondsText(res.DurationMs) + ' s  ·  ' + res.TargetDisplay;
      FSidebar.Radar.SetState(False, 100, DeviceCountText(count) + ' found', subText, devices);
    end;
  finally
    devices.Free;
  end;
  FStatusTimer.Enabled := False;
  FExportButton.Enabled := count > 0;
  RefreshView;
  if (FDeviceList.DeviceSelected = nil) and (FDeviceList.ItemCount > 0) then
    FDeviceList.SelectFirstIfNone;
  res.Free;
end;

procedure TMainForm.AutoScanTimerTick(Sender: TObject);
begin
  FAutoScanTimer.Enabled := False;
  if (not FScanning) and (FCurrentTarget <> nil) then StartScan;
end;

procedure TMainForm.StatusTimerTick(Sender: TObject);
begin
  FStatusTimer.Enabled := False;
  if not FScanning then
    FTopBar.SetStatus(FStatusAfterFlash, RevertTone, False);
end;

function TMainForm.RevertTone: TTopTone;
begin
  if not FLastResultValid then Result := ttGreen
  else if FLastScanCancelled then Result := ttAmber
  else Result := ttGreen;
end;

function TMainForm.RevertStatusText: string;
var
  n: Integer;
begin
  if not FLastResultValid then Exit('Ready');
  n := FDevices.Count;
  if FLastScanCancelled then Result := 'Scan stopped · ' + DeviceCountText(n)
  else Result := 'Scan complete · ' + DeviceCountText(n);
end;

procedure TMainForm.FlashStatus(const msg: string; tone: TTopTone; const revertText: string);
begin
  FStatusAfterFlash := revertText;
  FTopBar.SetStatus(msg, tone, False);
  FStatusTimer.Enabled := False;
  FStatusTimer.Enabled := True;
end;

procedure TMainForm.ShowAbout;
var
  about: TAboutForm;
begin
  about := TAboutForm.Create(Self);
  try
    about.ShowModal;
  finally
    about.Free;
  end;
end;

procedure TMainForm.OpenUrl(const url: string);
var
  lower: string;
{$IFDEF MSWINDOWS}
  u: UnicodeString;
{$ENDIF}
begin
  if url = '' then Exit;
  lower := LowerCase(url);
  if (Copy(lower, 1, 7) <> 'http://') and (Copy(lower, 1, 8) <> 'https://') then Exit;
  try
{$IFDEF MSWINDOWS}
    u := UTF8Decode(url);
    if ShellExecuteW(Handle, 'open', PWideChar(u), nil, nil, SW_SHOWNORMAL) <= 32 then
      MessageDlg('Could not open the web interface.' + #13#10#13#10 + url, mtWarning, [mbOK], 0);
{$ELSE}
    if not LCLIntf.OpenURL(url) then
      MessageDlg('Could not open the web interface.' + #13#10#13#10 + url, mtWarning, [mbOK], 0);
{$ENDIF}
  except
    on E: Exception do
      MessageDlg('Could not open the web interface.' + #13#10#13#10 + E.Message + #13#10#13#10 + url,
        mtWarning, [mbOK], 0);
  end;
end;

procedure TMainForm.OpenPrimaryWeb;
var
  d: TDeviceInfo;
  svc: TPEServiceInfo;
begin
  d := FDeviceList.DeviceSelected;
  if d = nil then Exit;
  svc := d.PrimaryWebService;
  if svc <> nil then OpenUrl(svc.Url(d.IP));
end;

procedure TMainForm.CopyText(const msg: string; const status: string);
begin
  try
    Clipboard.AsText := msg;
    FlashStatus(status, ttGreen, RevertStatusText);
  except
    { Clipboard access can fail when another app holds it. }
  end;
end;

procedure TMainForm.CopySelectedDeviceInfo;
var
  d: TDeviceInfo;
begin
  d := FDetails.Device;
  if d = nil then Exit;
  CopyText(BuildPlainText(d), 'Device details copied');
end;

procedure TMainForm.DeviceContextRequested(Sender: TObject; device: TDeviceInfo; const screenPoint: TPoint);
var
  items: TPopupItemList;
  picked, actionId: Integer;
  web: TPEServiceInfo;
begin
  if device = nil then Exit;
  items := TPopupItemList.Create;
  try
    web := device.PrimaryWebService;
    if web <> nil then
    begin
      items.AddItem('Open web interface', GLYPH_GLOBE, True, True, False, 1);
      items.AddSeparator;
    end;
    items.AddItem('Copy IP address', GLYPH_COPY, True, False, False, 2);
    if device.MAC <> '' then items.AddItem('Copy MAC address', GLYPH_COPY, True, False, False, 3);
    items.AddItem('Copy device details', GLYPH_COPY, True, False, False, 4);
    items.AddSeparator;
    items.AddItem('Export inventory…', GLYPH_DOWNLOAD, True, False, False, 5);
    picked := TPEPopupMenu.ShowAt(items, S(226), screenPoint);
    if (picked < 0) or (picked >= items.Count) then Exit;
    actionId := TPopupItem(items[picked]).Id;
    case actionId of
      1: if web <> nil then OpenUrl(web.Url(device.IP));
      2: CopyText(device.IP, 'IP address copied');
      3: if device.MAC <> '' then CopyText(device.MAC, 'MAC address copied');
      4: CopyText(BuildPlainText(device), 'Device details copied');
      5: ExportInventory;
    end;
  finally
    items.Free;
  end;
end;

procedure TMainForm.ExportInventory;
var
  dlg: TSaveDialog;
  path, ext, fileName, target: string;
  devices, selected: TDeviceList;
  i: Integer;
  durationMs: Int64;
begin
  if FDevices.Count = 0 then Exit;
  dlg := TSaveDialog.Create(Self);
  try
    dlg.Title := 'Export network inventory';
    dlg.Filter := 'CSV spreadsheet (*.csv)|*.csv|JSON data (*.json)|*.json|HTML report (*.html)|*.html';
    dlg.FilterIndex := 1;
    dlg.DefaultExt := 'csv';
    dlg.FileName := 'PowerEyes_Inventory_' + FormatDateTime('yyyymmdd_hhnnss', Now) + '.csv';
    if not dlg.Execute then Exit;
    path := dlg.FileName;
    ext := LowerCase(ExtractFileExt(path));
    if ext = '' then
    begin
      if dlg.FilterIndex = 2 then path := path + '.json'
      else if dlg.FilterIndex = 3 then path := path + '.html'
      else path := path + '.csv';
    end;
    selected := TDeviceList.Create;
    devices := selected;
    try
      devices.ClearAndFree;
      for i := 0 to FDevices.Count - 1 do
        if TDeviceInfo(FDevices.Objects[i]).IP <> '' then
          devices.Add(TDeviceInfo(FDevices.Objects[i]));
      if FLastResultValid then target := FLastTargetDisplay
      else if FCurrentTarget <> nil then target := FCurrentTarget.Display
      else target := '';
      if FLastResultValid then durationMs := FLastScanDurationMs else durationMs := 0;
      SaveExport(path, devices, target, Now, durationMs);
      devices.Clear;
      fileName := ExtractFileName(path);
      FlashStatus('Exported · ' + fileName, ttGreen, RevertStatusText);
    finally
      devices.Clear;
      selected.Free;
    end;
  except
    on E: Exception do
      MessageDlg('Could not write the export file.' + #13#10#13#10 + E.Message, mtError, [mbOK], 0);
  end;
  dlg.Free;
end;

procedure TMainForm.SelectSortDefault;
begin
  // Reserved for sort resets; the list keeps its own sort state.
end;

end.
