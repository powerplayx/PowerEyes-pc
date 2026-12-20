unit pe_bluetooth;
{ Bluetooth Analyzer view for PowerEyes-Lazarus. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Graphics, Controls, Forms, ExtCtrls, LCLType, Windows, Math,
  pe_types, pe_theme, pe_gdiplus, pe_controls, pe_bt;

type
  TBluetoothSortColumn = (bsName, bsSignal, bsType, bsStatus);

  TBluetoothAnalyzerControl = class(TCustomControl)
  private
    FDevices: TBluetoothDeviceList;
    FDisplay: TList;
    FGraphDevices: TList;
    FWorker: TBluetoothScanThread;
    FTimer: TTimer;
    FRefreshButton: TPEButton;
    FAutoToggle: TPEToggleSwitch;
    FActive, FScanning: Boolean;
    FLastError: string;
    FLastScanTime: TDateTime;
    FNextAutoTick: QWord;
    FSelectedFilter: Integer;
    FSelectedAddress: string;
    FSortColumn: TBluetoothSortColumn;
    FSortAscending: Boolean;
    FChipHover: Integer;
    FChipRects: array[0..3] of TRect;
    FSignalCardRect, FListCardRect, FDetailsCardRect: TRect;
    FListTitleRect, FListHeaderRect, FListBodyRect: TRect;
    FListTrackRect, FListThumbRect: TRect;
    FListColRects: array[TBluetoothSortColumn] of TRect;
    FListColShown: array[TBluetoothSortColumn] of Boolean;
    FListFirstRow, FListVisibleRows, FRowH: Integer;
    FListTitleH, FListHeaderH: Integer;
    FListScrollVisible, FDraggingThumb: Boolean;
    FListDragOffset: Integer;
    FListHoverRow, FListHoverCol: Integer;
    FGraphHover: TBluetoothDevice;
    FGraphRowRects: array of TRect;
    procedure TimerTick(Sender: TObject);
    procedure RefreshButtonClick(Sender: TObject);
    procedure AutoToggleClick(Sender: TObject);
    procedure UpdateGeometry;
    procedure LayoutChildren;
    procedure RebuildDisplay;
    procedure TriggerScan;
    procedure FinishScan;
    procedure ClampListScroll;
    procedure SetListFirstRow(value: Integer);
    procedure EnsureSelectedVisible;
    procedure EnsureSelection;
    procedure SelectDevice(dev: TBluetoothDevice);
    function SelectedDevice: TBluetoothDevice;
    function RowIndexAt(X, Y: Integer): Integer;
    function ColumnAt(X, Y: Integer): Integer;
    function ChipAt(X, Y: Integer): Integer;
    function GraphDeviceAt(X, Y: Integer): TBluetoothDevice;
    function CompareDevices(a, b: TBluetoothDevice): Integer;
    procedure SortByColumn(col: TBluetoothSortColumn);
    procedure SetFilter(filter: Integer);
    function HeaderSubtitle: UnicodeString;
    procedure DrawFilterChips(g: GpGraphics; dc: HDC);
    procedure DrawSignalCard(g: GpGraphics; dc: HDC);
    procedure DrawListCard(g: GpGraphics; dc: HDC);
    procedure DrawDetailsCard(g: GpGraphics; dc: HDC);
    procedure DrawDeviceRow(g: GpGraphics; dc: HDC; dev: TBluetoothDevice; const row: TRect;
      selected, hover: Boolean);
    procedure DrawEmptyBlock(g: GpGraphics; dc: HDC; const area: TRect;
      const glyph: string; const titleMsg, bodyMsg: UnicodeString; scanning: Boolean);
    procedure DrawCardBackground(g: GpGraphics; const r: TRect);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ApplyTheme;
    procedure SetActive(value: Boolean);
    procedure RefreshNow;
    property Scanning: Boolean read FScanning;
  end;

implementation

function MakeRect(l, t, r, b: Integer): TRect;
begin
  Result.Left := l;
  Result.Top := t;
  Result.Right := r;
  Result.Bottom := b;
end;

function PointInRect(const r: TRect; X, Y: Integer): Boolean;
begin
  Result := (X >= r.Left) and (X < r.Right) and (Y >= r.Top) and (Y < r.Bottom);
end;

function EmptyRect: TRect;
begin
  Result := MakeRect(0, 0, 0, 0);
end;

function BTName(dev: TBluetoothDevice): UnicodeString;
begin
  if dev = nil then Result := '' else Result := UTF8Decode(dev.DisplayName);
end;

function BTSignalColor(signal: Integer): TColor;
begin
  if signal >= 70 then Result := Pal.Green
  else if signal >= 40 then Result := Pal.Amber
  else Result := Pal.Red;
end;

function BTKindColor(kind: TBluetoothKind): TColor;
begin
  case kind of
    bkClassic: Result := Pal.Blue;
    bkLE: Result := Pal.Accent;
    bkDual: Result := Pal.Violet;
  else
    Result := Pal.Muted;
  end;
end;

function BTKindShort(kind: TBluetoothKind): string;
begin
  case kind of
    bkClassic: Result := 'Classic';
    bkLE: Result := 'Bluetooth LE';
    bkDual: Result := 'LE + Classic';
  else
    Result := 'Unknown';
  end;
end;

function BTStatusText(dev: TBluetoothDevice): string;
begin
  if dev = nil then Exit('');
  if dev.Connected then Result := 'Connected'
  else if dev.Paired then Result := 'Paired'
  else if dev.Remembered then Result := 'Remembered'
  else Result := 'Discovered';
end;

function BTStatusColor(dev: TBluetoothDevice): TColor;
begin
  if dev = nil then Exit(Pal.Muted);
  if dev.Connected then Result := Pal.Green
  else if dev.Paired then Result := Pal.Blue
  else if dev.Remembered then Result := Pal.Violet
  else Result := Pal.Muted;
end;

function BTTypeGlyph(dev: TBluetoothDevice): string;
var
  c: string;
begin
  Result := GLYPH_BLUETOOTH;
  if dev = nil then Exit;
  c := dev.Category;
  if c = 'Phone' then Result := GLYPH_PHONE
  else if c = 'Computer' then Result := GLYPH_LAPTOP
  else if c = 'Audio' then Result := GLYPH_MEDIA
  else if c = 'Media' then Result := GLYPH_MEDIA
  else if c = 'Wearable' then Result := GLYPH_CLOCK
  else if c = 'Health' then Result := GLYPH_CLOCK
  else if c = 'Network' then Result := GLYPH_NETWORK
  else if c = 'Input' then Result := GLYPH_SIGNAL;
end;

function BTFilterMatch(dev: TBluetoothDevice; filter: Integer): Boolean;
begin
  if dev = nil then Exit(False);
  case filter of
    1: Result := (dev.Kind = bkLE) or (dev.Kind = bkDual);
    2: Result := (dev.Kind = bkClassic) or (dev.Kind = bkDual);
    3: Result := dev.Connected;
  else
    Result := True;
  end;
end;

function BTSignalBars(signal: Integer): Integer;
begin
  if signal >= 80 then Result := 4
  else if signal >= 60 then Result := 3
  else if signal >= 40 then Result := 2
  else if signal >= 20 then Result := 1
  else Result := 0;
end;

function CompareGraphSignal(Item1, Item2: Pointer): Integer;
var
  a, b: TBluetoothDevice;
begin
  a := TBluetoothDevice(Item1);
  b := TBluetoothDevice(Item2);
  if a.Signal > b.Signal then Result := -1
  else if a.Signal < b.Signal then Result := 1
  else
  begin
    Result := CompareText(string(BTName(a)), string(BTName(b)));
    if Result = 0 then Result := CompareText(a.Address, b.Address);
  end;
end;

{ ------------------------------------------------------- TBluetoothAnalyzerControl }

constructor TBluetoothAnalyzerControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := True;
  Color := Pal.Bg;
  FDevices := TBluetoothDeviceList.Create;
  FDisplay := TList.Create;
  FGraphDevices := TList.Create;
  FWorker := nil;
  FActive := False;
  FScanning := False;
  FLastError := '';
  FLastScanTime := 0;
  FNextAutoTick := 0;
  FSelectedFilter := 0;
  FSelectedAddress := '';
  FSortColumn := bsSignal;
  FSortAscending := False;
  FChipHover := -1;
  FListFirstRow := 0;
  FListVisibleRows := 0;
  FListHoverRow := -1;
  FListHoverCol := -1;
  FListScrollVisible := False;
  FDraggingThumb := False;
  FListDragOffset := 0;
  FGraphHover := nil;
  FGraphRowRects := nil;

  FRefreshButton := TPEButton.Create(Self);
  FRefreshButton.Parent := Self;
  FRefreshButton.ButtonStyle := bsSecondary;
  FRefreshButton.Color := Pal.Bg;
  FRefreshButton.SetLabel('Refresh', GLYPH_REFRESH);
  FRefreshButton.OnClick := @RefreshButtonClick;

  FAutoToggle := TPEToggleSwitch.Create(Self, 'Auto refresh', True);
  FAutoToggle.Parent := Self;
  FAutoToggle.Color := Pal.Bg;
  FAutoToggle.OnClick := @AutoToggleClick;

  FTimer := TTimer.Create(Self);
  FTimer.Interval := 200;
  FTimer.Enabled := False;
  FTimer.OnTimer := @TimerTick;

  Width := S(1000);
  Height := S(600);
  UpdateGeometry;
end;

destructor TBluetoothAnalyzerControl.Destroy;
begin
  FTimer.Enabled := False;
  if FWorker <> nil then
  begin
    FWorker.WaitFor;
    FWorker.Free;
    FWorker := nil;
  end;
  FGraphDevices.Free;
  FDisplay.Free;
  FDevices.Free;
  inherited Destroy;
end;

procedure TBluetoothAnalyzerControl.ApplyTheme;
begin
  Color := Pal.Bg;
  FRefreshButton.Color := Pal.Bg;
  FAutoToggle.Color := Pal.Bg;
  Invalidate;
end;

procedure TBluetoothAnalyzerControl.SetActive(value: Boolean);
begin
  if FActive = value then
  begin
    if value then Invalidate;
    Exit;
  end;
  FActive := value;
  if FActive then
  begin
    FTimer.Enabled := True;
    if (FWorker <> nil) and FWorker.Finished then FinishScan;
    if (FWorker = nil) and (not FScanning) then
      FNextAutoTick := GetTickCount64;
    Invalidate;
  end
  else
    FTimer.Enabled := False;
end;

procedure TBluetoothAnalyzerControl.RefreshNow;
begin
  TriggerScan;
end;

procedure TBluetoothAnalyzerControl.TriggerScan;
begin
  if FWorker <> nil then Exit;
  FLastError := '';
  FScanning := True;
  FNextAutoTick := High(QWord);
  FRefreshButton.Enabled := False;
  FRefreshButton.SetLabel('Scanning…', '');
  FWorker := TBluetoothScanThread.Create;
  FWorker.Start;
  Invalidate;
end;

procedure TBluetoothAnalyzerControl.FinishScan;
var
  fresh: TBluetoothDeviceList;
  errMsg: string;
begin
  if FWorker = nil then Exit;
  FWorker.WaitFor;
  fresh := FWorker.DetachDevices;
  errMsg := FWorker.ErrorText;
  FWorker.Free;
  FWorker := nil;
  FScanning := False;
  FRefreshButton.Enabled := True;
  FRefreshButton.SetLabel('Refresh', GLYPH_REFRESH);
  FLastError := errMsg;
  FDevices.Free;
  if fresh <> nil then FDevices := fresh
  else FDevices := TBluetoothDeviceList.Create;
  FLastScanTime := Now;
  FNextAutoTick := GetTickCount64 + 2200;
  RebuildDisplay;
end;

procedure TBluetoothAnalyzerControl.TimerTick(Sender: TObject);
begin
  if (FWorker <> nil) and FWorker.Finished then FinishScan;
  if not FActive then Exit;
  if FScanning then
  begin
    Invalidate;
    Exit;
  end;
  if (FWorker = nil) and FAutoToggle.Checked and (GetTickCount64 >= FNextAutoTick) then
    TriggerScan;
end;

procedure TBluetoothAnalyzerControl.RefreshButtonClick(Sender: TObject);
begin
  TriggerScan;
end;

procedure TBluetoothAnalyzerControl.AutoToggleClick(Sender: TObject);
begin
  if FAutoToggle.Checked then
    FNextAutoTick := GetTickCount64 + 300;
  Invalidate;
end;

procedure TBluetoothAnalyzerControl.LayoutChildren;
begin
  if (FRefreshButton = nil) or (FAutoToggle = nil) then Exit;
  FRefreshButton.SetBounds(Max(0, Width - S(2) - S(112)), S(10), S(112), S(34));
  FAutoToggle.SetBounds(Max(0, FRefreshButton.Left - S(10) - S(150)), S(10), S(150), S(34));
end;

procedure TBluetoothAnalyzerControl.ClampListScroll;
var
  maxFirst: Integer;
begin
  maxFirst := Max(0, FDisplay.Count - FListVisibleRows);
  if FListFirstRow > maxFirst then FListFirstRow := maxFirst;
  if FListFirstRow < 0 then FListFirstRow := 0;
end;

procedure TBluetoothAnalyzerControl.SetListFirstRow(value: Integer);
begin
  FListFirstRow := value;
  ClampListScroll;
  UpdateGeometry;
  Invalidate;
end;

procedure TBluetoothAnalyzerControl.UpdateGeometry;
var
  cLE, cClassic, cConnected, i, chipX, chipY, chipH, chipW, chipTextW: Integer;
  bottomTop, gap, totalW, listW: Integer;
  innerLeft, contentRight, bodyWidth, x, fixedSum, flex: Integer;
  showType, showStatus: Boolean;
  bodyH, trackH, thumbH, thumbY, maxFirst: Integer;
  cols: array[0..3] of TBluetoothSortColumn;
  coll: TBluetoothSortColumn;
  counts: array[0..3] of Integer;
  labels: array[0..3] of string;
begin
  if Width <= 0 then Exit;
  LayoutChildren;

  cLE := 0; cClassic := 0; cConnected := 0;
  for i := 0 to FDevices.Count - 1 do
  begin
    if (TBluetoothDevice(FDevices[i]).Kind = bkLE) or
       (TBluetoothDevice(FDevices[i]).Kind = bkDual) then Inc(cLE);
    if (TBluetoothDevice(FDevices[i]).Kind = bkClassic) or
       (TBluetoothDevice(FDevices[i]).Kind = bkDual) then Inc(cClassic);
    if TBluetoothDevice(FDevices[i]).Connected then Inc(cConnected);
  end;
  labels[0] := 'All'; labels[1] := 'Bluetooth LE';
  labels[2] := 'Classic'; labels[3] := 'Connected';
  counts[0] := FDevices.Count; counts[1] := cLE;
  counts[2] := cClassic; counts[3] := cConnected;

  chipY := S(68);
  chipH := S(28);
  chipX := S(4);
  for i := 0 to 3 do
  begin
    chipTextW := ThemeTextWidth(labels[i], pfSmallStrong) + S(7) +
      ThemeTextWidth(IntToStr(counts[i]), pfSmallStrong);
    chipW := chipTextW + S(22);
    FChipRects[i] := MakeRect(chipX, chipY, chipX + chipW, chipY + chipH);
    Inc(chipX, chipW + S(6));
  end;

  FSignalCardRect := MakeRect(S(2), S(106), Width - S(2), S(106) + S(148));

  bottomTop := FSignalCardRect.Bottom + S(12);
  gap := S(12);
  totalW := Width - S(4);
  listW := Round((totalW - gap) * 0.60);
  if listW < S(440) then listW := (totalW - gap) div 2;
  if listW < S(240) then listW := Max(S(200), totalW - gap - S(280));
  FListCardRect := MakeRect(S(2), bottomTop, S(2) + listW, Height - S(2));
  FDetailsCardRect := MakeRect(FListCardRect.Right + gap, bottomTop, Width - S(2), Height - S(2));

  FListTitleH := S(36);
  FListHeaderH := S(28);
  FRowH := S(56);
  FListTitleRect := MakeRect(FListCardRect.Left + S(8), FListCardRect.Top,
    FListCardRect.Right - S(8), FListCardRect.Top + FListTitleH);
  FListHeaderRect := MakeRect(FListCardRect.Left + S(8), FListCardRect.Top + FListTitleH,
    FListCardRect.Right - S(8), FListCardRect.Top + FListTitleH + FListHeaderH);
  FListBodyRect := MakeRect(FListCardRect.Left + S(8), FListHeaderRect.Bottom,
    FListCardRect.Right - S(8), FListCardRect.Bottom - S(8));

  for coll := Low(TBluetoothSortColumn) to High(TBluetoothSortColumn) do
  begin
    FListColRects[coll] := EmptyRect;
    FListColShown[coll] := False;
  end;

  innerLeft := FListBodyRect.Left;
  contentRight := FListCardRect.Right - S(18);
  bodyWidth := Max(0, contentRight - innerLeft);
  showType := bodyWidth >= S(400);
  showStatus := bodyWidth >= S(500);
  fixedSum := S(104);
  if showType then Inc(fixedSum, S(132));
  if showStatus then Inc(fixedSum, S(112));
  if bodyWidth - fixedSum < S(80) then
  begin
    showStatus := False;
    fixedSum := S(104);
    if showType then Inc(fixedSum, S(132));
  end;
  if bodyWidth - fixedSum < S(70) then
  begin
    showType := False;
    fixedSum := S(104);
  end;
  flex := Max(S(60), bodyWidth - fixedSum);

  cols[0] := bsName; cols[1] := bsSignal; cols[2] := bsType; cols[3] := bsStatus;
  x := innerLeft;
  for i := 0 to 3 do
  begin
    case cols[i] of
      bsName:
        begin
          FListColRects[bsName] := MakeRect(x, FListHeaderRect.Top, x + flex, FListHeaderRect.Bottom);
          Inc(x, flex);
          FListColShown[bsName] := True;
        end;
      bsSignal:
        begin
          FListColRects[bsSignal] := MakeRect(x, FListHeaderRect.Top, x + S(104), FListHeaderRect.Bottom);
          Inc(x, S(104));
          FListColShown[bsSignal] := True;
        end;
      bsType:
        if showType then
        begin
          FListColRects[bsType] := MakeRect(x, FListHeaderRect.Top, x + S(132), FListHeaderRect.Bottom);
          Inc(x, S(132));
          FListColShown[bsType] := True;
        end;
      bsStatus:
        if showStatus then
        begin
          FListColRects[bsStatus] := MakeRect(x, FListHeaderRect.Top, x + S(112), FListHeaderRect.Bottom);
          Inc(x, S(112));
          FListColShown[bsStatus] := True;
        end;
    end;
  end;

  bodyH := Max(0, FListBodyRect.Bottom - FListBodyRect.Top);
  FListVisibleRows := bodyH div Max(1, FRowH);
  maxFirst := Max(0, FDisplay.Count - FListVisibleRows);
  if FListFirstRow > maxFirst then FListFirstRow := maxFirst;
  if FListFirstRow < 0 then FListFirstRow := 0;
  FListScrollVisible := FDisplay.Count > FListVisibleRows;
  FListTrackRect := MakeRect(FListCardRect.Right - S(11), FListBodyRect.Top + S(2),
    FListCardRect.Right - S(6), FListBodyRect.Bottom - S(2));
  if FListScrollVisible and (bodyH > 0) then
  begin
    trackH := FListTrackRect.Bottom - FListTrackRect.Top;
    thumbH := Max(S(26), Round(trackH * (FListVisibleRows / Double(FDisplay.Count))));
    if thumbH > trackH then thumbH := trackH;
    if maxFirst > 0 then
      thumbY := FListTrackRect.Top + Round((trackH - thumbH) * (FListFirstRow / Double(maxFirst)))
    else
      thumbY := FListTrackRect.Top;
    FListThumbRect := MakeRect(FListTrackRect.Left, thumbY, FListTrackRect.Right, thumbY + thumbH);
  end
  else
    FListThumbRect := EmptyRect;
  if FListHoverCol > 3 then FListHoverCol := -1;
end;

procedure TBluetoothAnalyzerControl.DrawCardBackground(g: GpGraphics; const r: TRect);
begin
  GpFillRoundVGrad(g, Pal.CardTop, Pal.CardBottom, r.Left + 0.5, r.Top + 0.5,
    r.Right - r.Left - 1, r.Bottom - r.Top - 1, S(14));
  GpDrawRound(g, Pal.BorderLight, r.Left + 0.5, r.Top + 0.5,
    r.Right - r.Left - 1, r.Bottom - r.Top - 1, S(14), SF(1), 190);
end;

procedure TBluetoothAnalyzerControl.SetFilter(filter: Integer);
begin
  if FSelectedFilter = filter then Exit;
  FSelectedFilter := filter;
  FListFirstRow := 0;
  RebuildDisplay;
end;

function TBluetoothAnalyzerControl.CompareDevices(a, b: TBluetoothDevice): Integer;
var
  c: Integer;
  ua, ub: UnicodeString;
begin
  { Unknown signal strength always sorts last, in either direction. }
  if (FSortColumn = bsSignal) and (a.HasRSSI <> b.HasRSSI) then
  begin
    if a.HasRSSI then Result := -1 else Result := 1;
    Exit;
  end;

  ua := UTF8Decode(a.DeviceType);
  ub := UTF8Decode(b.DeviceType);
  case FSortColumn of
    bsName: c := CompareText(BTName(a), BTName(b));
    bsSignal: c := CompareValue(a.Signal, b.Signal);
    bsType: c := CompareText(ua, ub);
    bsStatus: c := CompareValue(Ord(a.Kind), Ord(b.Kind));
  else
    c := 0;
  end;
  if c <> 0 then
  begin
    if FSortAscending then Result := c else Result := -c;
    Exit;
  end;
  if a.Signal <> b.Signal then Result := CompareValue(b.Signal, a.Signal)
  else
  begin
    Result := CompareText(BTName(a), BTName(b));
    if Result = 0 then Result := CompareText(a.Address, b.Address);
  end;
end;

procedure TBluetoothAnalyzerControl.SortByColumn(col: TBluetoothSortColumn);
begin
  if FSortColumn = col then FSortAscending := not FSortAscending
  else
  begin
    FSortColumn := col;
    if col = bsSignal then FSortAscending := False else FSortAscending := True;
  end;
  FListFirstRow := 0;
  RebuildDisplay;
end;

procedure TBluetoothAnalyzerControl.EnsureSelection;
var
  i: Integer;
  dev: TBluetoothDevice;
begin
  if FSelectedAddress <> '' then
  begin
    for i := 0 to FDisplay.Count - 1 do
      if TBluetoothDevice(FDisplay[i]).Address = FSelectedAddress then Exit;
  end;
  FSelectedAddress := '';
  for i := 0 to FDisplay.Count - 1 do
    if TBluetoothDevice(FDisplay[i]).Connected then
    begin
      FSelectedAddress := TBluetoothDevice(FDisplay[i]).Address;
      Exit;
    end;
  if FDisplay.Count > 0 then
  begin
    dev := TBluetoothDevice(FDisplay[0]);
    if dev <> nil then FSelectedAddress := dev.Address;
  end;
end;

procedure TBluetoothAnalyzerControl.EnsureSelectedVisible;
var
  i: Integer;
begin
  if FSelectedAddress = '' then Exit;
  for i := 0 to FDisplay.Count - 1 do
    if TBluetoothDevice(FDisplay[i]).Address = FSelectedAddress then
    begin
      if i < FListFirstRow then SetListFirstRow(i)
      else if i >= FListFirstRow + FListVisibleRows then
        SetListFirstRow(i - FListVisibleRows + 1);
      Exit;
    end;
end;

procedure TBluetoothAnalyzerControl.SelectDevice(dev: TBluetoothDevice);
begin
  if dev = nil then Exit;
  FSelectedAddress := dev.Address;
  if CanFocus then SetFocus;
  EnsureSelectedVisible;
  Invalidate;
end;

function TBluetoothAnalyzerControl.SelectedDevice: TBluetoothDevice;
var
  i: Integer;
begin
  Result := nil;
  if FSelectedAddress = '' then Exit;
  for i := 0 to FDisplay.Count - 1 do
    if TBluetoothDevice(FDisplay[i]).Address = FSelectedAddress then
      Exit(TBluetoothDevice(FDisplay[i]));
end;

procedure TBluetoothAnalyzerControl.RebuildDisplay;
var
  i, j: Integer;
  dev: TBluetoothDevice;
  oldSelected: string;
begin
  oldSelected := FSelectedAddress;
  FDisplay.Clear;
  for i := 0 to FDevices.Count - 1 do
  begin
    dev := TBluetoothDevice(FDevices[i]);
    if not BTFilterMatch(dev, FSelectedFilter) then Continue;
    j := 0;
    while (j < FDisplay.Count) and (CompareDevices(TBluetoothDevice(FDisplay[j]), dev) <= 0) do
      Inc(j);
    FDisplay.Insert(j, dev);
  end;

  FGraphDevices.Clear;
  FGraphHover := nil;
  for i := 0 to FDisplay.Count - 1 do
  begin
    dev := TBluetoothDevice(FDisplay[i]);
    if dev.HasRSSI then FGraphDevices.Add(dev);
  end;
  FGraphDevices.Sort(@CompareGraphSignal);
  while FGraphDevices.Count > 5 do FGraphDevices.Delete(FGraphDevices.Count - 1);
  SetLength(FGraphRowRects, 0);

  EnsureSelection;
  ClampListScroll;
  UpdateGeometry;
  if FSelectedAddress <> oldSelected then EnsureSelectedVisible;
  Invalidate;
end;

function TBluetoothAnalyzerControl.HeaderSubtitle: UnicodeString;
var
  i, cLE, cClassic, cPaired: Integer;
  dev: TBluetoothDevice;
  parts: UnicodeString;
begin
  cLE := 0; cClassic := 0; cPaired := 0;
  for i := 0 to FDevices.Count - 1 do
  begin
    dev := TBluetoothDevice(FDevices[i]);
    if (dev.Kind = bkLE) or (dev.Kind = bkDual) then Inc(cLE);
    if (dev.Kind = bkClassic) or (dev.Kind = bkDual) then Inc(cClassic);
    if dev.Paired then Inc(cPaired);
  end;
  if FScanning and (FDevices.Count = 0) then Exit('Scanning nearby Bluetooth devices…');
  if (FDevices.Count = 0) and (FLastError <> '') then Exit('Bluetooth scanning is currently unavailable');
  if FDevices.Count = 0 then Exit('No Bluetooth devices found');
  parts := IntToStr(FDevices.Count) + ' devices found';
  if cLE > 0 then parts := parts + '  ·  ' + IntToStr(cLE) + ' Bluetooth LE';
  if cClassic > 0 then parts := parts + '  ·  ' + IntToStr(cClassic) + ' classic';
  if cPaired > 0 then parts := parts + '  ·  ' + IntToStr(cPaired) + ' paired';
  if FScanning then parts := 'Refreshing…  ·  ' + parts;
  Result := parts;
end;

function TBluetoothAnalyzerControl.ChipAt(X, Y: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to 3 do
    if PointInRect(FChipRects[i], X, Y) then Exit(i);
end;

function TBluetoothAnalyzerControl.ColumnAt(X, Y: Integer): Integer;
var
  coll: TBluetoothSortColumn;
begin
  Result := -1;
  for coll := Low(TBluetoothSortColumn) to High(TBluetoothSortColumn) do
    if FListColShown[coll] and PointInRect(FListColRects[coll], X, Y) then Exit(Ord(coll));
end;

function TBluetoothAnalyzerControl.RowIndexAt(X, Y: Integer): Integer;
var
  row: Integer;
begin
  Result := -1;
  if (X < FListBodyRect.Left) or (X >= FListBodyRect.Right) then Exit;
  if (Y < FListBodyRect.Top) or (Y >= FListBodyRect.Bottom) then Exit;
  if FListVisibleRows <= 0 then Exit;
  row := FListFirstRow + (Y - FListBodyRect.Top) div Max(1, FRowH);
  if (row < FListFirstRow) or (row >= FListFirstRow + FListVisibleRows) then Exit;
  if row >= FDisplay.Count then Exit;
  Result := row;
end;

function TBluetoothAnalyzerControl.GraphDeviceAt(X, Y: Integer): TBluetoothDevice;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to High(FGraphRowRects) do
    if PointInRect(FGraphRowRects[i], X, Y) then
    begin
      if i < FGraphDevices.Count then Exit(TBluetoothDevice(FGraphDevices[i]));
      Exit;
    end;
end;

procedure TBluetoothAnalyzerControl.Resize;
begin
  inherited Resize;
  UpdateGeometry;
  Invalidate;
end;

procedure TBluetoothAnalyzerControl.Paint;
var
  dc: HDC;
  g: GpGraphics;
  subText: UnicodeString;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Color, 0, 0, Width, Height);
    UpdateGeometry;
    SetLength(FGraphRowRects, 0);

    ThemeDrawText(dc, 'Bluetooth Analyzer', pfH1, Pal.Text, S(4), S(6), Width div 2, S(26), []);
    subText := HeaderSubtitle;
    ThemeDrawText(dc, ThemeFit(subText, Max(S(100), Width - S(276)), pfSmall), pfSmall, Pal.Dim,
      S(4), S(36), Max(S(100), Width - S(276)), S(18), [tsEllipsis]);
    DrawFilterChips(g, dc);
    DrawSignalCard(g, dc);
    DrawListCard(g, dc);
    DrawDetailsCard(g, dc);
  finally
    EndGp(g);
  end;
end;

{ ------------------------------------------------------------------- drawing }

procedure TBluetoothAnalyzerControl.DrawFilterChips(g: GpGraphics; dc: HDC);
const
  LABELS: array[0..3] of string = ('All', 'Bluetooth LE', 'Classic', 'Connected');
var
  i, tx, ty, tw, numX, cLE, cClassic, cConnected, k: Integer;
  active, hover: Boolean;
  fillColor, borderColor, textColor: TColor;
  countText: string;
  counts: array[0..3] of Integer;
  r: TRect;
begin
  cLE := 0; cClassic := 0; cConnected := 0;
  for k := 0 to FDevices.Count - 1 do
  begin
    if (TBluetoothDevice(FDevices[k]).Kind = bkLE) or
       (TBluetoothDevice(FDevices[k]).Kind = bkDual) then Inc(cLE);
    if (TBluetoothDevice(FDevices[k]).Kind = bkClassic) or
       (TBluetoothDevice(FDevices[k]).Kind = bkDual) then Inc(cClassic);
    if TBluetoothDevice(FDevices[k]).Connected then Inc(cConnected);
  end;
  counts[0] := FDevices.Count; counts[1] := cLE; counts[2] := cClassic; counts[3] := cConnected;

  for i := 0 to 3 do
  begin
    r := FChipRects[i];
    active := FSelectedFilter = i;
    hover := FChipHover = i;
    if active then
    begin
      fillColor := MixColor(Pal.Bg, Pal.Accent, 28 / 255);
      borderColor := MixColor(Pal.Bg, Pal.Accent, 140 / 255);
      textColor := Pal.Accent;
    end
    else if hover then
    begin
      fillColor := Pal.Hover;
      borderColor := Pal.BorderLight;
      textColor := Pal.Text;
    end
    else
    begin
      fillColor := MixColor(Pal.Bg, Pal.Surface, 190 / 255);
      borderColor := Pal.Border;
      textColor := Pal.Dim;
    end;
    GpFillRound(g, fillColor, r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top, S(14));
    GpDrawRound(g, borderColor, r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top, S(14), SF(1));
    tw := ThemeTextWidth(LABELS[i], pfSmallStrong);
    tx := r.Left + S(11);
    ty := r.Top + (r.Bottom - r.Top - ThemeFontHeight(pfSmallStrong)) div 2;
    ThemeDrawText(dc, LABELS[i], pfSmallStrong, textColor, tx, ty, tw + S(2),
      ThemeFontHeight(pfSmallStrong), []);
    numX := tx + tw + S(7);
    countText := IntToStr(counts[i]);
    if active then textColor := MixColor(Pal.Accent, Pal.Text, 0.18) else textColor := Pal.Muted;
    ThemeDrawText(dc, countText, pfSmallStrong, textColor, numX, ty, S(38),
      ThemeFontHeight(pfSmallStrong), []);
  end;
end;

procedure TBluetoothAnalyzerControl.DrawSignalCard(g: GpGraphics; dc: HDC);
var
  i, x1, x2, yBar, trackH, fillW, rowH, nameW: Integer;
  rowRect: TRect;
  dev: TBluetoothDevice;
  selected, hover: Boolean;
  t: Single;
  rssiText: UnicodeString;
  barColor: TColor;
  emptyMsg: UnicodeString;
begin
  DrawCardBackground(g, FSignalCardRect);
  ThemeDrawText(dc, 'SIGNAL OVERVIEW', pfTiny, Pal.Accent, FSignalCardRect.Left + S(16),
    FSignalCardRect.Top + S(10), S(180), S(14), []);
  ThemeDrawText(dc, 'RSSI (dBm)', pfTinyRegular, Pal.Muted, FSignalCardRect.Right - S(86),
    FSignalCardRect.Top + S(10), S(72), S(14), [tsRight]);

  SetLength(FGraphRowRects, FGraphDevices.Count);
  rowH := S(21);
  nameW := S(132);
  for i := 0 to FGraphDevices.Count - 1 do
  begin
    dev := TBluetoothDevice(FGraphDevices[i]);
    rowRect := MakeRect(FSignalCardRect.Left + S(8), FSignalCardRect.Top + S(30) + i * rowH,
      FSignalCardRect.Right - S(8), FSignalCardRect.Top + S(30) + (i + 1) * rowH - S(1));
    FGraphRowRects[i] := rowRect;
    selected := dev.Address = FSelectedAddress;
    hover := dev = FGraphHover;
    if selected then
      GpFillRound(g, Pal.ListSelected, rowRect.Left, rowRect.Top, rowRect.Right - rowRect.Left,
        rowRect.Bottom - rowRect.Top, S(7))
    else if hover then
      GpFillRound(g, Pal.Hover, rowRect.Left, rowRect.Top, rowRect.Right - rowRect.Left,
        rowRect.Bottom - rowRect.Top, S(7));

    ThemeDrawText(dc, ThemeFit(BTName(dev), nameW, pfSmall), pfSmall, Pal.TextSoft,
      rowRect.Left + S(8), rowRect.Top, nameW, rowRect.Bottom - rowRect.Top, [tsVCenter, tsEllipsis]);

    x1 := rowRect.Left + S(146);
    x2 := rowRect.Right - S(72);
    trackH := S(6);
    yBar := rowRect.Top + (rowRect.Bottom - rowRect.Top - trackH) div 2;
    GpFillRound(g, Pal.ScrollTrack, x1, yBar, x2 - x1, trackH, trackH / 2);
    t := (dev.RSSI + 100) / 80.0;
    if t < 0 then t := 0;
    if t > 1 then t := 1;
    fillW := Round((x2 - x1) * t);
    if fillW < S(4) then fillW := S(4);
    barColor := BTSignalColor(dev.Signal);
    GpFillRound(g, barColor, x1, yBar, fillW, trackH, trackH / 2, 225);

    rssiText := UTF8Decode(Format('%d dBm', [dev.RSSI]));
    ThemeDrawText(dc, rssiText, pfMonoSmall, Pal.TextSoft, rowRect.Right - S(68),
      rowRect.Top, S(60), rowRect.Bottom - rowRect.Top, [tsRight, tsVCenter]);
  end;

  if FGraphDevices.Count = 0 then
  begin
    if FScanning then emptyMsg := 'Listening for Bluetooth LE advertisements…'
    else if FLastError <> '' then emptyMsg := 'Bluetooth LE scan data is unavailable'
    else emptyMsg := 'No Bluetooth LE signal data yet';
    ThemeDrawText(dc, emptyMsg, pfBody, Pal.Dim, FSignalCardRect.Left + S(30),
      FSignalCardRect.Top + S(50), FSignalCardRect.Right - FSignalCardRect.Left - S(60), S(40),
      [tsCenter, tsVCenter]);
    if not FScanning and (FLastError = '') then
      ThemeDrawText(dc, 'Signal strength is reported by Bluetooth LE advertisements; classic inquiry only confirms presence.',
        pfSmall, Pal.Muted, FSignalCardRect.Left + S(30), FSignalCardRect.Top + S(92),
        FSignalCardRect.Right - FSignalCardRect.Left - S(60), S(32), [tsCenter, tsWordWrap]);
  end;
end;

procedure TBluetoothAnalyzerControl.DrawEmptyBlock(g: GpGraphics; dc: HDC; const area: TRect;
  const glyph: string; const titleMsg, bodyMsg: UnicodeString; scanning: Boolean);
var
  cx, cy, box, tileLeft, tileTop, titleY, textW, titleH, bodyH, arcSize: Integer;
  compact: Boolean;
  titleFit: UnicodeString;
  angle: Integer;
begin
  compact := (area.Bottom - area.Top) < S(170);
  cx := (area.Left + area.Right) div 2;
  if compact then box := S(42) else box := S(56);
  if compact then
    cy := area.Top + Max(S(8), (area.Bottom - area.Top) div 2 - S(64))
  else
    cy := area.Top + Max(S(20), (area.Bottom - area.Top) div 2 - S(96));
  tileLeft := cx - box div 2;
  tileTop := cy;
  GpFillRound(g, Pal.EmptyTile, tileLeft, tileTop, box, box, S(16));
  GpDrawRound(g, Pal.BorderLight, tileLeft, tileTop, box, box, S(16), SF(1));
  if scanning then
  begin
    arcSize := box + S(14);
    angle := Integer(GetTickCount64 div 18) mod 360;
    GpDrawArc(g, Pal.Accent, tileLeft + box div 2 - arcSize div 2,
      tileTop + box div 2 - arcSize div 2, arcSize, arcSize, angle, 110, Max(SF(2), SF(1.5)), 210, True);
  end;
  ThemeDrawText(dc, glyph, pfIconLarge, Pal.Accent, tileLeft, tileTop, box, box, [tsCenter, tsVCenter]);
  textW := Max(S(120), Min(area.Right - area.Left - S(24), S(420)));
  titleH := ThemeFontHeight(pfBodyStrong) + S(4);
  if compact then titleY := tileTop + box + S(12)
  else titleY := tileTop + box + S(18);
  titleFit := ThemeFit(titleMsg, textW, pfBodyStrong);
  ThemeDrawText(dc, titleFit, pfBodyStrong, Pal.Text, cx - textW div 2, titleY, textW, titleH,
    [tsCenter, tsEllipsis]);
  if bodyMsg <> '' then
  begin
    bodyH := Max(S(18), area.Bottom - (titleY + titleH + S(6)) - S(4));
    if bodyH > S(14) then
    begin
      if compact then
        ThemeDrawText(dc, bodyMsg, pfSmall, Pal.Dim, cx - textW div 2, titleY + titleH + S(6), textW,
          Min(bodyH, ThemeTextHeight(dc, bodyMsg, pfSmall, textW) + S(6)), [tsCenter, tsWordWrap])
      else
        ThemeDrawText(dc, bodyMsg, pfBody, Pal.Dim, cx - textW div 2, titleY + titleH + S(6), textW,
          Min(bodyH, ThemeTextHeight(dc, bodyMsg, pfBody, textW) + S(6)), [tsCenter, tsWordWrap]);
    end;
  end;
end;

procedure TBluetoothAnalyzerControl.DrawDeviceRow(g: GpGraphics; dc: HDC; dev: TBluetoothDevice;
  const row: TRect; selected, hover: Boolean);
var
  col: TRect;
  x, tx, tw, iconSize, barsX, barBottom, barW, barGap, count, i, level, heightBar: Integer;
  nameText, addressText, signalText, rssiText, typeText, categoryText, linkText, statusText: UnicodeString;
  signalColor, kindColor, statusColor, iconBg: TColor;
  textValue: string;
begin
  if selected then
  begin
    GpFillRound(g, Pal.ListSelected, row.Left, row.Top, row.Right - row.Left, row.Bottom - row.Top, S(10));
    GpDrawRound(g, Pal.Accent, row.Left, row.Top, row.Right - row.Left, row.Bottom - row.Top, S(10), SF(1), 95);
    GpFillRound(g, Pal.Accent, row.Left + S(1), row.Top + S(10), S(3), row.Bottom - row.Top - S(20), SF(1.5));
  end
  else if hover then
    GpFillRound(g, Pal.Hover, row.Left, row.Top, row.Right - row.Left, row.Bottom - row.Top, S(10));

  kindColor := BTKindColor(dev.Kind);
  signalColor := BTSignalColor(dev.Signal);
  statusColor := BTStatusColor(dev);

  if FListColShown[bsName] then
  begin
    col := FListColRects[bsName];
    x := col.Left + S(8);
    iconSize := S(28);
    iconBg := MixColor(Pal.CardBottom, kindColor, 0.14);
    GpFillRound(g, iconBg, x, row.Top + S(13), iconSize, iconSize, S(8));
    ThemeDrawText(dc, BTTypeGlyph(dev), pfIconSmall, kindColor, x, row.Top + S(13), iconSize,
      iconSize, [tsCenter, tsVCenter]);
    tx := x + iconSize + S(8);
    tw := col.Right - tx - S(4);
    nameText := BTName(dev);
    ThemeDrawText(dc, ThemeFit(nameText, tw, pfBodyStrong), pfBodyStrong, Pal.Text, tx,
      row.Top + S(7), tw, S(20), [tsVCenter]);
    addressText := UTF8Decode(dev.Address);
    if addressText = '' then addressText := '—';
    ThemeDrawText(dc, ThemeFit(addressText, tw, pfMonoSmall), pfMonoSmall, Pal.Muted, tx,
      row.Top + S(29), tw, S(16), [tsVCenter]);
  end;

  if FListColShown[bsSignal] then
  begin
    col := FListColRects[bsSignal];
    if dev.HasRSSI then
    begin
      barsX := col.Left + S(8);
      barW := S(4);
      barGap := S(2);
      barBottom := row.Top + S(25);
      count := BTSignalBars(dev.Signal);
      for i := 0 to 3 do
      begin
        case i of
          0: heightBar := S(5);
          1: heightBar := S(9);
          2: heightBar := S(13);
        else
          heightBar := S(17);
        end;
        level := barBottom - heightBar;
        if i < count then GpFillRound(g, signalColor, barsX + i * (barW + barGap), level, barW, heightBar, SF(1))
        else GpFillRound(g, Pal.ScrollTrack, barsX + i * (barW + barGap), level, barW, heightBar, SF(1));
      end;
      tx := barsX + 4 * (barW + barGap) + S(4);
      tw := col.Right - tx - S(3);
      signalText := UTF8Decode(IntToStr(dev.Signal) + '%');
      ThemeDrawText(dc, signalText, pfBodyStrong, Pal.Text, tx, row.Top + S(7), tw, S(20),
        [tsVCenter, tsEllipsis]);
      rssiText := UTF8Decode(Format('%d dBm', [dev.RSSI]));
      ThemeDrawText(dc, rssiText, pfMonoSmall, Pal.Muted, barsX, row.Top + S(28),
        col.Right - barsX - S(2), S(16), [tsVCenter, tsEllipsis]);
    end
    else
    begin
      ThemeDrawText(dc, '—', pfBodyStrong, Pal.Muted, col.Left + S(8), row.Top + S(7),
        col.Right - col.Left - S(12), S(20), [tsVCenter]);
      ThemeDrawText(dc, 'No RSSI', pfSmall, Pal.Muted, col.Left + S(8), row.Top + S(29),
        col.Right - col.Left - S(12), S(16), [tsVCenter]);
    end;
  end;

  if FListColShown[bsType] then
  begin
    col := FListColRects[bsType];
    tx := col.Left + S(4);
    tw := col.Right - tx - S(2);
    typeText := UTF8Decode(dev.DeviceType);
    if typeText = '' then typeText := 'Bluetooth device';
    ThemeDrawText(dc, ThemeFit(typeText, tw, pfBodyStrong), pfBodyStrong, Pal.TextSoft, tx,
      row.Top + S(7), tw, S(20), [tsVCenter]);
    categoryText := UTF8Decode(dev.Category);
    if categoryText <> '' then
      ThemeDrawText(dc, ThemeFit(categoryText, tw, pfSmall), pfSmall, Pal.Muted, tx,
        row.Top + S(29), tw, S(16), [tsVCenter]);
  end;

  if FListColShown[bsStatus] then
  begin
    col := FListColRects[bsStatus];
    tx := col.Left + S(4);
    tw := col.Right - tx - S(2);
    textValue := BTKindShort(dev.Kind);
    linkText := UTF8Decode(textValue);
    ThemeDrawText(dc, ThemeFit(linkText, tw, pfBodyStrong), pfBodyStrong, kindColor, tx,
      row.Top + S(7), tw, S(20), [tsVCenter]);
    statusText := UTF8Decode(BTStatusText(dev));
    ThemeDrawText(dc, ThemeFit(statusText, tw, pfSmall), pfSmall, statusColor, tx,
      row.Top + S(29), tw, S(16), [tsVCenter]);
  end;
end;

procedure TBluetoothAnalyzerControl.DrawListCard(g: GpGraphics; dc: HDC);
var
  i, rowY, rowIndex, tx, tw, arrowX, arrowY: Integer;
  dev: TBluetoothDevice;
  rowRect: TRect;
  col: TBluetoothSortColumn;
  labelText: UnicodeString;
  active: Boolean;
  labelColor: TColor;
  tri: array[0..2] of GpPointF;
  titleRight: UnicodeString;
  colLabels: array[TBluetoothSortColumn] of string;
  emptyTitle, emptyMsg: UnicodeString;
  emptyIcon: string;
  titleText: string;
begin
  DrawCardBackground(g, FListCardRect);

  titleText := 'DEVICES';
  ThemeDrawText(dc, titleText, pfTiny, Pal.Accent, FListCardRect.Left + S(14),
    FListCardRect.Top + S(10), S(160), S(14), []);
  if FScanning then
    titleRight := 'Scanning…'
  else if FLastError <> '' then
    titleRight := 'Scan issue'
  else
    titleRight := IntToStr(FDisplay.Count) + ' shown  ·  updated ' + FormatDateTime('hh:nn:ss', FLastScanTime);
  ThemeDrawText(dc, ThemeFit(titleRight, FListCardRect.Right - FListCardRect.Left - S(170), pfTinyRegular),
    pfTinyRegular, Pal.Muted, FListCardRect.Left + S(150), FListCardRect.Top + S(10),
    FListCardRect.Right - FListCardRect.Left - S(164), S(14), [tsRight, tsEllipsis]);

  colLabels[bsName] := 'DEVICE';
  colLabels[bsSignal] := 'SIGNAL';
  colLabels[bsType] := 'TYPE';
  colLabels[bsStatus] := 'STATUS';

  for col := Low(TBluetoothSortColumn) to High(TBluetoothSortColumn) do
  begin
    if not FListColShown[col] then Continue;
    active := FSortColumn = col;
    if active then labelColor := Pal.TextSoft
    else if FListHoverCol = Ord(col) then labelColor := Pal.Text
    else labelColor := Pal.Muted;
    tx := FListColRects[col].Left + S(8);
    tw := FListColRects[col].Right - tx - S(2);
    ThemeDrawText(dc, colLabels[col], pfTiny, labelColor, tx, FListHeaderRect.Top, tw,
      FListHeaderRect.Bottom - FListHeaderRect.Top, [tsVCenter, tsEllipsis]);
    if active then
    begin
      arrowX := tx + ThemeTextWidth(colLabels[col], pfTiny) + S(5);
      arrowY := (FListHeaderRect.Top + FListHeaderRect.Bottom) div 2;
      if FSortAscending then
      begin
        tri[0].X := arrowX; tri[0].Y := arrowY + SF(2.5);
        tri[1].X := arrowX + SF(7); tri[1].Y := arrowY + SF(2.5);
        tri[2].X := arrowX + SF(3.5); tri[2].Y := arrowY - SF(2.5);
      end
      else
      begin
        tri[0].X := arrowX; tri[0].Y := arrowY - SF(2.5);
        tri[1].X := arrowX + SF(7); tri[1].Y := arrowY - SF(2.5);
        tri[2].X := arrowX + SF(3.5); tri[2].Y := arrowY + SF(2.5);
      end;
      GpFillPolygon(g, Pal.Accent, tri);
    end;
  end;
  GpDrawLine(g, Pal.Border, FListCardRect.Left + S(10), FListHeaderRect.Bottom - 1,
    FListCardRect.Right - S(10), FListHeaderRect.Bottom - 1, SF(1));

  if FDisplay.Count = 0 then
  begin
    if FScanning then
    begin
      emptyIcon := GLYPH_BLUETOOTH;
      emptyTitle := 'Scanning for Bluetooth devices…';
      emptyMsg := 'Asking the radio for classic and Bluetooth LE devices. This takes a few seconds.';
    end
    else if FLastError <> '' then
    begin
      emptyIcon := GLYPH_WARNING;
      emptyTitle := 'Bluetooth scan unavailable';
      emptyMsg := FLastError;
    end
    else if FDevices.Count > 0 then
    begin
      emptyIcon := GLYPH_BLUETOOTH;
      emptyTitle := 'No devices in this filter';
      emptyMsg := 'Choose another filter above, or select All to see every device.';
    end
    else
    begin
      emptyIcon := GLYPH_BLUETOOTH;
      emptyTitle := 'No Bluetooth devices found';
      emptyMsg := 'Make sure Bluetooth is on and nearby devices are discoverable, then press Refresh.';
    end;
    DrawEmptyBlock(g, dc, FListBodyRect, emptyIcon, emptyTitle, emptyMsg, FScanning);
  end
  else
  begin
    for i := 0 to FListVisibleRows - 1 do
    begin
      rowIndex := FListFirstRow + i;
      if rowIndex >= FDisplay.Count then Break;
      rowY := FListBodyRect.Top + i * FRowH;
      rowRect := MakeRect(FListBodyRect.Left, rowY + S(2), FListCardRect.Right - S(18), rowY + FRowH - S(2));
      dev := TBluetoothDevice(FDisplay[rowIndex]);
      DrawDeviceRow(g, dc, dev, rowRect, dev.Address = FSelectedAddress, rowIndex = FListHoverRow);
    end;
    if FListScrollVisible and (FListThumbRect.Bottom > FListThumbRect.Top) then
    begin
      GpFillRound(g, Pal.ScrollTrack, FListTrackRect.Left, FListTrackRect.Top,
        FListTrackRect.Right - FListTrackRect.Left, FListTrackRect.Bottom - FListTrackRect.Top,
        (FListTrackRect.Right - FListTrackRect.Left) / 2);
      if FDraggingThumb then
        GpFillRound(g, Pal.ScrollThumbHover, FListThumbRect.Left, FListThumbRect.Top,
          FListThumbRect.Right - FListThumbRect.Left, FListThumbRect.Bottom - FListThumbRect.Top,
          (FListThumbRect.Right - FListThumbRect.Left) / 2)
      else
        GpFillRound(g, Pal.ScrollThumb, FListThumbRect.Left, FListThumbRect.Top,
          FListThumbRect.Right - FListThumbRect.Left, FListThumbRect.Bottom - FListThumbRect.Top,
          (FListThumbRect.Right - FListThumbRect.Left) / 2);
    end;
  end;
end;

procedure TBluetoothAnalyzerControl.DrawDetailsCard(g: GpGraphics; dc: HDC);
var
  dev: TBluetoothDevice;
  padX, x, y, cardW, maxY, tagW, tagH, tagX, percentW, meterW, meterH: Integer;
  nameText, fitted, tagText, percentText, rssiText, vendorText, valueText: UnicodeString;
  signalColor, tagColor: TColor;

  procedure DetailRow(const rowLabel, rowValue: UnicodeString; valueColor: TColor);
  var
    valueToDraw: UnicodeString;
  begin
    if y + S(23) > maxY then Exit;
    ThemeDrawText(dc, rowLabel, pfSmall, Pal.Muted, x, y, S(96), S(22), [tsVCenter]);
    if rowValue = '' then valueToDraw := '—' else valueToDraw := rowValue;
    ThemeDrawText(dc, ThemeFit(valueToDraw, cardW - S(102), pfBody), pfBody, valueColor,
      x + S(102), y, cardW - S(102), S(22), [tsVCenter]);
    Inc(y, S(23));
  end;

begin
  DrawCardBackground(g, FDetailsCardRect);
  dev := SelectedDevice;
  if dev = nil then
  begin
    if FScanning and (FDevices.Count = 0) then
      DrawEmptyBlock(g, dc, FDetailsCardRect, GLYPH_BLUETOOTH, 'Waiting for Bluetooth data',
        'Device type, signal strength and advertisement details will appear as soon as the scan finishes.', True)
    else
      DrawEmptyBlock(g, dc, FDetailsCardRect, GLYPH_BLUETOOTH, 'Select a device',
        'Choose a device from the list or the signal overview to inspect its details.', False);
    Exit;
  end;

  padX := S(16);
  x := FDetailsCardRect.Left + padX;
  y := FDetailsCardRect.Top + S(14);
  cardW := FDetailsCardRect.Right - FDetailsCardRect.Left - 2 * padX;
  maxY := FDetailsCardRect.Bottom - S(8);

  nameText := BTName(dev);
  tagText := UTF8Decode(BTStatusText(dev));
  tagColor := BTStatusColor(dev);
  if tagText <> '' then
  begin
    tagH := S(22);
    tagW := ThemeTextWidth(tagText, pfSmallStrong) + S(18);
    tagX := FDetailsCardRect.Right - padX - tagW;
    GpFillRound(g, tagColor, tagX, FDetailsCardRect.Top + S(13), tagW, tagH, tagH / 2, 24);
    GpDrawRound(g, tagColor, tagX, FDetailsCardRect.Top + S(13), tagW, tagH, tagH / 2, SF(1), 85);
    ThemeDrawText(dc, tagText, pfSmallStrong, tagColor, tagX, FDetailsCardRect.Top + S(13), tagW,
      tagH, [tsCenter, tsVCenter]);
    fitted := ThemeFit(nameText, cardW - tagW - S(10), pfH2);
  end
  else
    fitted := ThemeFit(nameText, cardW, pfH2);
  ThemeDrawText(dc, fitted, pfH2, Pal.Text, x, y, cardW, S(24), [tsVCenter]);
  Inc(y, S(27));
  if dev.Address = '' then rssiText := '—' else rssiText := UTF8Decode(dev.Address);
  ThemeDrawText(dc, ThemeFit(rssiText, cardW, pfMonoSmall), pfMonoSmall, Pal.Muted,
    x, y, cardW, S(16), [tsVCenter]);
  Inc(y, S(21));
  GpDrawLine(g, Pal.Border, x, y, x + cardW, y, SF(1), 120);
  Inc(y, S(10));

  if dev.HasRSSI then
  begin
    signalColor := BTSignalColor(dev.Signal);
    percentText := UTF8Decode(IntToStr(dev.Signal) + '%');
    ThemeDrawText(dc, percentText, pfH1, signalColor, x, y, S(96), S(30), [tsVCenter]);
    percentW := ThemeTextWidth(percentText, pfH1);
    ThemeDrawText(dc, 'signal', pfSmall, Pal.Muted, x + percentW + S(8), y + S(9), S(80), S(16), [tsVCenter]);
    ThemeDrawText(dc, UTF8Decode(Format('%d dBm', [dev.RSSI])), pfMono, Pal.TextSoft,
      x + cardW - S(110), y, S(110), S(30), [tsRight, tsVCenter]);
    Inc(y, S(34));
    meterW := cardW;
    meterH := S(8);
    GpFillRound(g, Pal.ScrollTrack, x, y, meterW, meterH, meterH / 2);
    if dev.Signal > 0 then
      GpFillRound(g, signalColor, x, y, Max(SF(8), meterW * dev.Signal / 100), meterH, meterH / 2);
    Inc(y, S(18));
  end
  else
  begin
    ThemeDrawText(dc, '—', pfH1, Pal.Muted, x, y, S(60), S(30), [tsVCenter]);
    ThemeDrawText(dc, 'Signal not reported', pfSmall, Pal.Dim, x + S(46), y + S(7), cardW - S(46),
      S(20), [tsVCenter]);
    Inc(y, S(38));
  end;

  DetailRow('Type', UTF8Decode(dev.DeviceType), Pal.Text);
  DetailRow('Transport', UTF8Decode(BTKindShort(dev.Kind)), BTKindColor(dev.Kind));
  DetailRow('Address type', UTF8Decode(dev.AddressTypeLabel), Pal.Text);
  if dev.AdvertisementType <> '' then
    DetailRow('Adv type', UTF8Decode(dev.AdvertisementType), Pal.Text)
  else
    DetailRow('Adv type', '', Pal.Text);

  vendorText := '';
  if dev.Vendor <> '' then vendorText := UTF8Decode(dev.Vendor);
  if dev.CompanyId >= 0 then
  begin
    if vendorText <> '' then vendorText := vendorText + '  (' + UnicodeString(Format('0x%.4X', [dev.CompanyId])) + ')'
    else vendorText := UnicodeString(Format('Company 0x%.4X', [dev.CompanyId]));
  end;
  DetailRow('Vendor', vendorText, Pal.Text);

  if dev.ManufacturerData <> '' then
    DetailRow('Mfg data', UTF8Decode(dev.ManufacturerData), Pal.Text)
  else
    DetailRow('Mfg data', '', Pal.Text);

  if dev.ServiceUuids <> '' then
    DetailRow('Services', UTF8Decode(dev.ServiceUuids), Pal.Text)
  else
    DetailRow('Services', '', Pal.Text);

  if (dev.Kind <> bkClassic) then
  begin
    if dev.HasTxPower then
      DetailRow('TX power', UnicodeString(Format('%d dBm', [dev.TxPower])), Pal.Text)
    else
      DetailRow('TX power', '', Pal.Text);
  end;

  if dev.ClassOfDevice <> 0 then
    DetailRow('Class', UnicodeString(Format('0x%.6X', [dev.ClassOfDevice])), Pal.Text);

  if dev.Paired then valueText := 'Paired'
  else if dev.Remembered then valueText := 'Remembered'
  else valueText := '';
  DetailRow('Pairing', valueText, BTStatusColor(dev));

  if dev.LastSeen > 0 then
    valueText := UTF8Decode(FormatDateTime('yyyy-mm-dd hh:nn:ss', dev.LastSeen))
  else
    valueText := '';
  DetailRow('Last seen', valueText, Pal.Text);

  if dev.LastUsed > 0 then
    valueText := UTF8Decode(FormatDateTime('yyyy-mm-dd hh:nn:ss', dev.LastUsed))
  else
    valueText := '';
  DetailRow('Last used', valueText, Pal.Text);
end;

{ -------------------------------------------------------------------- input }

procedure TBluetoothAnalyzerControl.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  chip, row, col: Integer;
  dev: TBluetoothDevice;
  newHover: Boolean;
begin
  if FDraggingThumb then
  begin
    if (FDisplay.Count > FListVisibleRows) and
       (FListTrackRect.Bottom - FListTrackRect.Top > FListThumbRect.Bottom - FListThumbRect.Top) then
      SetListFirstRow(Round((Y - FListTrackRect.Top - FListDragOffset) *
        (FDisplay.Count - FListVisibleRows) /
        ((FListTrackRect.Bottom - FListTrackRect.Top) - (FListThumbRect.Bottom - FListThumbRect.Top))));
    inherited MouseMove(Shift, X, Y);
    Exit;
  end;

  chip := ChipAt(X, Y);
  row := RowIndexAt(X, Y);
  col := -1;
  if PointInRect(FListHeaderRect, X, Y) then col := ColumnAt(X, Y);
  dev := GraphDeviceAt(X, Y);
  newHover := (chip <> FChipHover) or (row <> FListHoverRow) or (col <> FListHoverCol) or
    (dev <> FGraphHover);
  if newHover then
  begin
    FChipHover := chip;
    FListHoverRow := row;
    FListHoverCol := col;
    FGraphHover := dev;
    Invalidate;
  end;
  if (chip >= 0) or (row >= 0) or (col >= 0) or (dev <> nil) or
     PointInRect(FListThumbRect, X, Y) then
    Cursor := crHandPoint
  else
    Cursor := crDefault;
  inherited MouseMove(Shift, X, Y);
end;

procedure TBluetoothAnalyzerControl.MouseLeave;
begin
  if (FChipHover >= 0) or (FListHoverRow >= 0) or (FListHoverCol >= 0) or (FGraphHover <> nil) then
  begin
    FChipHover := -1;
    FListHoverRow := -1;
    FListHoverCol := -1;
    FGraphHover := nil;
    Invalidate;
  end;
  Cursor := crDefault;
  inherited MouseLeave;
end;

procedure TBluetoothAnalyzerControl.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  chip, row, col, page: Integer;
  dev: TBluetoothDevice;
begin
  if Button = mbLeft then
  begin
    chip := ChipAt(X, Y);
    if chip >= 0 then
    begin
      SetFilter(chip);
      inherited MouseDown(Button, Shift, X, Y);
      Exit;
    end;

    if FListScrollVisible and PointInRect(FListThumbRect, X, Y) then
    begin
      FDraggingThumb := True;
      FListDragOffset := Y - FListThumbRect.Top;
      MouseCapture := True;
      Cursor := crSizeNS;
      inherited MouseDown(Button, Shift, X, Y);
      Exit;
    end;
    if FListScrollVisible and PointInRect(FListTrackRect, X, Y) then
    begin
      page := Max(1, FListVisibleRows);
      if Y < FListThumbRect.Top then SetListFirstRow(FListFirstRow - page)
      else if Y > FListThumbRect.Bottom then SetListFirstRow(FListFirstRow + page);
      inherited MouseDown(Button, Shift, X, Y);
      Exit;
    end;

    if PointInRect(FListHeaderRect, X, Y) then
    begin
      col := ColumnAt(X, Y);
      if col >= 0 then
      begin
        SortByColumn(TBluetoothSortColumn(col));
        inherited MouseDown(Button, Shift, X, Y);
        Exit;
      end;
    end;

    row := RowIndexAt(X, Y);
    if row >= 0 then
    begin
      SelectDevice(TBluetoothDevice(FDisplay[row]));
      inherited MouseDown(Button, Shift, X, Y);
      Exit;
    end;

    dev := GraphDeviceAt(X, Y);
    if dev <> nil then
    begin
      SelectDevice(dev);
      inherited MouseDown(Button, Shift, X, Y);
      Exit;
    end;

    if CanFocus then SetFocus;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TBluetoothAnalyzerControl.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if FDraggingThumb then
  begin
    FDraggingThumb := False;
    MouseCapture := False;
    Cursor := crDefault;
    Invalidate;
  end;
  inherited MouseUp(Button, Shift, X, Y);
end;

function TBluetoothAnalyzerControl.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  steps: Integer;
begin
  Result := False;
  if FDisplay.Count > FListVisibleRows then
  begin
    steps := WheelDelta div 120;
    if steps = 0 then
    begin
      if WheelDelta > 0 then steps := 1 else steps := -1;
    end;
    SetListFirstRow(FListFirstRow - steps * 2);
    Result := True;
  end;
  if not Result then Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
end;

procedure TBluetoothAnalyzerControl.KeyDown(var Key: Word; Shift: TShiftState);
var
  index, target: Integer;
begin
  if FDisplay.Count > 0 then
  begin
    index := -1;
    target := 0;
    while target < FDisplay.Count do
    begin
      if TBluetoothDevice(FDisplay[target]).Address = FSelectedAddress then
      begin
        index := target;
        Break;
      end;
      Inc(target);
    end;
    target := index;
    if Key = VK_DOWN then
    begin
      if index < 0 then target := 0 else target := Min(FDisplay.Count - 1, index + 1);
    end
    else if Key = VK_UP then
    begin
      if index < 0 then target := 0 else target := Max(0, index - 1);
    end
    else if Key = VK_NEXT then
    begin
      if index < 0 then target := 0 else target := Min(FDisplay.Count - 1, index + Max(1, FListVisibleRows) - 1);
    end
    else if Key = VK_PRIOR then
    begin
      if index < 0 then target := 0 else target := Max(0, index - Max(1, FListVisibleRows) + 1);
    end
    else if Key = VK_HOME then target := 0
    else if Key = VK_END then target := FDisplay.Count - 1
    else target := index;
    if (target <> index) and (target >= 0) then
    begin
      SelectDevice(TBluetoothDevice(FDisplay[target]));
      Key := 0;
    end;
  end;
  inherited KeyDown(Key, Shift);
end;

end.
