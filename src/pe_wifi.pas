unit pe_wifi;
{ Wi-Fi Analyzer view for PowerEyes-Lazarus. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Graphics, Controls, Forms, ExtCtrls, LCLType, Windows, Math,
  pe_types, pe_theme, pe_gdiplus, pe_controls, pe_wlan;

type
  TWiFiSortColumn = (wsName, wsSignal, wsChannel, wsSecurity, wsRadio);

  TWiFiBandRow = record
    BandIndex: Integer;
    RowTop, RowBottom: Integer;
    PlotTopY, BaselineY, MaxBarHeight: Integer;
    PlotLeft, PlotRight, ChannelMin, ChannelMax: Integer;
  end;

  TWiFiBarHit = record
    Rect: TRect;
    Network: TWiFiNetwork;
  end;

  TWiFiAnalyzerControl = class(TCustomControl)
  private
    FNetworks: TWiFiNetworkList;
    FDisplay: TList;
    FWorker: TWiFiScanThread;
    FTimer: TTimer;
    FRefreshButton: TPEButton;
    FAutoToggle: TPEToggleSwitch;
    FActive, FScanning: Boolean;
    FLastError: string;
    FLastScanTime: TDateTime;
    FNextAutoTick: QWord;
    FSelectedBand: Integer;
    FSelectedBSSID: string;
    FSortColumn: TWiFiSortColumn;
    FSortAscending: Boolean;
    FBandHover: Integer;
    FChipRects: array[0..3] of TRect;
    FGraphCardRect, FDetailsCardRect, FListCardRect: TRect;
    FListTitleRect, FListHeaderRect, FListBodyRect: TRect;
    FListTrackRect, FListThumbRect: TRect;
    FListColRects: array[TWiFiSortColumn] of TRect;
    FListColShown: array[TWiFiSortColumn] of Boolean;
    FListFirstRow, FListVisibleRows, FRowH: Integer;
    FListTitleH, FListHeaderH: Integer;
    FListScrollVisible, FDraggingThumb: Boolean;
    FListDragOffset: Integer;
    FListHoverRow, FListHoverCol: Integer;
    FBandRows: array[0..2] of TWiFiBandRow;
    FGraphRowH: Integer;
    FGraphBars: array of TWiFiBarHit;
    FGraphHoverNet: TWiFiNetwork;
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
    procedure SelectNetwork(net: TWiFiNetwork);
    function SelectedNetwork: TWiFiNetwork;
    function RowIndexAt(X, Y: Integer): Integer;
    function ColumnAt(X, Y: Integer): Integer;
    function ChipAt(X, Y: Integer): Integer;
    function BarAt(X, Y: Integer): TWiFiNetwork;
    function CompareNets(a, b: TWiFiNetwork): Integer;
    procedure SortByColumn(col: TWiFiSortColumn);
    procedure SetBandFilter(band: Integer);
    function HeaderSubtitle: UnicodeString;
    procedure DrawBandChips(g: GpGraphics; dc: HDC);
    procedure DrawGraphCard(g: GpGraphics; dc: HDC);
    procedure DrawListCard(g: GpGraphics; dc: HDC);
    procedure DrawDetailsCard(g: GpGraphics; dc: HDC);
    procedure DrawEmptyBlock(g: GpGraphics; dc: HDC; const area: TRect;
      const glyph: string; const titleMsg, bodyMsg: UnicodeString; scanning: Boolean);
    procedure DrawNetworkRow(g: GpGraphics; dc: HDC; net: TWiFiNetwork; const row: TRect;
      selected, hover: Boolean);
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

function WiFiBandColor(band: Integer): TColor;
begin
  case band of
    0: Result := Pal.Accent;
    1: Result := Pal.Blue;
    2: Result := Pal.Violet;
  else
    Result := Pal.Muted;
  end;
end;

function WiFiSignalColor(signal: Integer): TColor;
begin
  if signal >= 70 then Result := Pal.Green
  else if signal >= 40 then Result := Pal.Amber
  else Result := Pal.Red;
end;

function WiFiSecurityColor(const sec: string): TColor;
var
  s: string;
begin
  s := LowerCase(sec);
  if (s = 'open') or (s = '') then Result := Pal.Amber
  else if s = 'wep' then Result := Pal.Red
  else if (s = 'hidden') or (s = 'unknown') then Result := Pal.Muted
  else if Pos('wpa3', s) = 1 then Result := Pal.Accent
  else if s = 'owe' then Result := Pal.Violet
  else if Pos('wpa2', s) = 1 then Result := Pal.Blue
  else if Pos('wpa', s) = 1 then Result := Pal.Blue
  else if s = 'shared key' then Result := Pal.Amber
  else Result := Pal.TextSoft;
end;

function WiFiBarsFor(signal: Integer): Integer;
begin
  if signal >= 80 then Result := 4
  else if signal >= 60 then Result := 3
  else if signal >= 40 then Result := 2
  else if signal >= 20 then Result := 1
  else Result := 0;
end;

function WiFiDisplaySSID(net: TWiFiNetwork): UnicodeString;
begin
  if (net = nil) or net.Hidden or (net.SSID = '') then Exit('Hidden network');
  Result := UTF8Decode(net.SSID);
end;

procedure WiFiSplitRadio(const full: string; out mainLabel, techLabel: string);
var
  p: Integer;
begin
  mainLabel := full;
  techLabel := '';
  p := Pos(' (', full);
  if p > 0 then
  begin
    mainLabel := Copy(full, 1, p - 1);
    techLabel := Copy(full, p + 2, MaxInt);
    if (techLabel <> '') and (techLabel[Length(techLabel)] = ')') then
      SetLength(techLabel, Length(techLabel) - 1);
  end;
end;

function BandFromNetwork(net: TWiFiNetwork): Integer;
begin
  if net = nil then Result := -1 else Result := net.BandIndex;
end;

{ ------------------------------------------------------------- TWiFiAnalyzerControl }

constructor TWiFiAnalyzerControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := True;
  Color := Pal.Bg;
  FNetworks := TWiFiNetworkList.Create;
  FDisplay := TList.Create;
  FWorker := nil;
  FActive := False;
  FScanning := False;
  FLastError := '';
  FLastScanTime := 0;
  FNextAutoTick := 0;
  FSelectedBand := -1;
  FSelectedBSSID := '';
  FSortColumn := wsSignal;
  FSortAscending := False;
  FBandHover := -1;
  FListFirstRow := 0;
  FListVisibleRows := 0;
  FListHoverRow := -1;
  FListHoverCol := -1;
  FListScrollVisible := False;
  FDraggingThumb := False;
  FListDragOffset := 0;
  FGraphHoverNet := nil;
  FGraphRowH := S(58);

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

destructor TWiFiAnalyzerControl.Destroy;
begin
  FTimer.Enabled := False;
  if FWorker <> nil then
  begin
    FWorker.WaitFor;
    FWorker.Free;
    FWorker := nil;
  end;
  FNetworks.Free;
  FDisplay.Free;
  inherited Destroy;
end;

procedure TWiFiAnalyzerControl.ApplyTheme;
begin
  Color := Pal.Bg;
  FRefreshButton.Color := Pal.Bg;
  FAutoToggle.Color := Pal.Bg;
  Invalidate;
end;

procedure TWiFiAnalyzerControl.SetActive(value: Boolean);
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

procedure TWiFiAnalyzerControl.RefreshNow;
begin
  TriggerScan;
end;

procedure TWiFiAnalyzerControl.TriggerScan;
begin
  if FWorker <> nil then Exit;
  FLastError := '';
  FScanning := True;
  FNextAutoTick := High(QWord);
  FRefreshButton.Enabled := False;
  FRefreshButton.SetLabel('Scanning…', '');
  FWorker := TWiFiScanThread.Create;
  FWorker.Start;
  Invalidate;
end;

procedure TWiFiAnalyzerControl.FinishScan;
var
  fresh: TWiFiNetworkList;
  errMsg: string;
begin
  if FWorker = nil then Exit;
  FWorker.WaitFor;
  fresh := FWorker.DetachNetworks;
  errMsg := FWorker.ErrorText;
  FWorker.Free;
  FWorker := nil;
  FScanning := False;
  FRefreshButton.Enabled := True;
  FRefreshButton.SetLabel('Refresh', GLYPH_REFRESH);
  FLastError := errMsg;
  if fresh <> nil then
  begin
    FNetworks.Free;
    FNetworks := fresh;
  end
  else
  begin
    FNetworks.Free;
    FNetworks := TWiFiNetworkList.Create;
  end;
  FLastScanTime := Now;
  FNextAutoTick := GetTickCount64 + 2600;
  RebuildDisplay;
end;

procedure TWiFiAnalyzerControl.TimerTick(Sender: TObject);
begin
  if (FWorker <> nil) and FWorker.Finished then FinishScan;
  if not FActive then Exit;
  if FScanning then
  begin
    { Animate the scanning indicator while a scan is in flight. }
    Invalidate;
    Exit;
  end;
  if (FWorker = nil) and FAutoToggle.Checked and (GetTickCount64 >= FNextAutoTick) then
    TriggerScan;
end;

procedure TWiFiAnalyzerControl.RefreshButtonClick(Sender: TObject);
begin
  TriggerScan;
end;

procedure TWiFiAnalyzerControl.AutoToggleClick(Sender: TObject);
begin
  if FAutoToggle.Checked then
    FNextAutoTick := GetTickCount64 + 300;
  Invalidate;
end;

procedure TWiFiAnalyzerControl.LayoutChildren;
begin
  if (FRefreshButton = nil) or (FAutoToggle = nil) then Exit;
  FRefreshButton.SetBounds(Max(0, Width - S(2) - S(112)), S(10), S(112), S(34));
  FAutoToggle.SetBounds(Max(0, FRefreshButton.Left - S(10) - S(150)), S(10), S(150), S(34));
end;

procedure TWiFiAnalyzerControl.ClampListScroll;
var
  maxFirst: Integer;
begin
  maxFirst := Max(0, FDisplay.Count - FListVisibleRows);
  if FListFirstRow > maxFirst then FListFirstRow := maxFirst;
  if FListFirstRow < 0 then FListFirstRow := 0;
end;

procedure TWiFiAnalyzerControl.SetListFirstRow(value: Integer);
begin
  FListFirstRow := value;
  ClampListScroll;
  UpdateGeometry;
  Invalidate;
end;

procedure TWiFiAnalyzerControl.UpdateGeometry;
var
  c24, c5, c6: Integer;
  i, chipX, chipY, chipH, chipW, chipTextW: Integer;
  minCh, maxCh: Integer;
  bottomTop, gap, totalW, listW: Integer;
  innerLeft, innerRight, contentRight, bodyWidth, x: Integer;
  fixedSum, flex: Integer;
  showRadio: Boolean;
  bodyH, trackH, thumbH, maxFirst, thumbY: Integer;
  cols: array[0..4] of TWiFiSortColumn;
  coll: TWiFiSortColumn;
begin
  if Width <= 0 then Exit;
  LayoutChildren;

  c24 := 0; c5 := 0; c6 := 0;
  for i := 0 to FNetworks.Count - 1 do
  begin
    case TWiFiNetwork(FNetworks[i]).BandIndex of
      0: Inc(c24);
      1: Inc(c5);
      2: Inc(c6);
    end;
  end;
  chipY := S(68);
  chipH := S(28);
  chipX := S(4);
  for i := 0 to 3 do
  begin
    case i of
      0: chipTextW := ThemeTextWidth('All', pfSmallStrong) + S(7) + ThemeTextWidth(IntToStr(FNetworks.Count), pfSmallStrong);
      1: chipTextW := ThemeTextWidth('2.4 GHz', pfSmallStrong) + S(7) + ThemeTextWidth(IntToStr(c24), pfSmallStrong);
      2: chipTextW := ThemeTextWidth('5 GHz', pfSmallStrong) + S(7) + ThemeTextWidth(IntToStr(c5), pfSmallStrong);
    else
      chipTextW := ThemeTextWidth('6 GHz', pfSmallStrong) + S(7) + ThemeTextWidth(IntToStr(c6), pfSmallStrong);
    end;
    chipW := chipTextW + S(22);
    FChipRects[i] := MakeRect(chipX, chipY, chipX + chipW, chipY + chipH);
    Inc(chipX, chipW + S(6));
  end;

  FGraphCardRect := MakeRect(S(2), S(106), Width - S(2), S(106) + S(32) + 3 * S(58) + S(4));
  for i := 0 to 2 do
  begin
    FBandRows[i].BandIndex := i;
    FBandRows[i].RowTop := FGraphCardRect.Top + S(32) + i * S(58);
    FBandRows[i].RowBottom := FBandRows[i].RowTop + S(58);
    FBandRows[i].PlotTopY := FBandRows[i].RowTop + S(4);
    FBandRows[i].BaselineY := FBandRows[i].RowBottom - S(14);
    FBandRows[i].MaxBarHeight := FBandRows[i].BaselineY - FBandRows[i].PlotTopY - S(2);
    FBandRows[i].PlotLeft := FGraphCardRect.Left + S(74);
    FBandRows[i].PlotRight := FGraphCardRect.Right - S(18);
    WiFiBandChannelLimits(i, minCh, maxCh);
    FBandRows[i].ChannelMin := minCh;
    FBandRows[i].ChannelMax := maxCh;
  end;

  bottomTop := FGraphCardRect.Bottom + S(12);
  gap := S(12);
  totalW := Width - S(4);
  listW := Round((totalW - gap) * 0.60);
  if listW < S(440) then listW := (totalW - gap) div 2;
  if listW < S(240) then listW := Max(S(200), totalW - gap - S(280));
  FListCardRect := MakeRect(S(2), bottomTop, S(2) + listW, Height - S(2));
  FDetailsCardRect := MakeRect(FListCardRect.Right + gap, bottomTop, Width - S(2), Height - S(2));

  FListTitleH := S(36);
  FListHeaderH := S(28);
  FRowH := S(54);
  FListTitleRect := MakeRect(FListCardRect.Left + S(8), FListCardRect.Top,
    FListCardRect.Right - S(8), FListCardRect.Top + FListTitleH);
  FListHeaderRect := MakeRect(FListCardRect.Left + S(8), FListCardRect.Top + FListTitleH,
    FListCardRect.Right - S(8), FListCardRect.Top + FListTitleH + FListHeaderH);
  FListBodyRect := MakeRect(FListCardRect.Left + S(8), FListHeaderRect.Bottom,
    FListCardRect.Right - S(8), FListCardRect.Bottom - S(8));

  for coll := Low(TWiFiSortColumn) to High(TWiFiSortColumn) do
  begin
    FListColRects[coll] := EmptyRect;
    FListColShown[coll] := False;
  end;

  innerLeft := FListBodyRect.Left;
  contentRight := FListCardRect.Right - S(18);
  bodyWidth := Max(0, contentRight - innerLeft);
  showRadio := bodyWidth >= S(680);
  fixedSum := S(96) + S(84) + S(160);
  if showRadio then Inc(fixedSum, S(116));
  flex := bodyWidth - fixedSum;
  if (flex < S(110)) and showRadio then
  begin
    showRadio := False;
    Dec(fixedSum, S(116));
    flex := bodyWidth - fixedSum;
  end;
  if flex < S(90) then flex := Max(S(60), bodyWidth - fixedSum);

  cols[0] := wsName; cols[1] := wsSignal; cols[2] := wsChannel;
  cols[3] := wsSecurity; cols[4] := wsRadio;
  x := innerLeft;
  for i := 0 to 4 do
  begin
    if (cols[i] = wsRadio) and (not showRadio) then Continue;
    case cols[i] of
      wsName: begin
        FListColRects[wsName] := MakeRect(x, FListHeaderRect.Top, x + flex, FListHeaderRect.Bottom);
        Inc(x, flex);
      end;
      wsSignal: begin
        FListColRects[wsSignal] := MakeRect(x, FListHeaderRect.Top, x + S(96), FListHeaderRect.Bottom);
        Inc(x, S(96));
      end;
      wsChannel: begin
        FListColRects[wsChannel] := MakeRect(x, FListHeaderRect.Top, x + S(84), FListHeaderRect.Bottom);
        Inc(x, S(84));
      end;
      wsSecurity: begin
        FListColRects[wsSecurity] := MakeRect(x, FListHeaderRect.Top, x + S(160), FListHeaderRect.Bottom);
        Inc(x, S(160));
      end;
      wsRadio: begin
        FListColRects[wsRadio] := MakeRect(x, FListHeaderRect.Top, x + S(116), FListHeaderRect.Bottom);
        Inc(x, S(116));
      end;
    end;
    FListColShown[cols[i]] := True;
  end;
  if not showRadio then FListColRects[wsRadio] := EmptyRect;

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
  if FListHoverCol > 4 then FListHoverCol := -1;
end;

procedure TWiFiAnalyzerControl.DrawCardBackground(g: GpGraphics; const r: TRect);
begin
  GpFillRoundVGrad(g, Pal.CardTop, Pal.CardBottom, r.Left + 0.5, r.Top + 0.5,
    r.Right - r.Left - 1, r.Bottom - r.Top - 1, S(14));
  GpDrawRound(g, Pal.BorderLight, r.Left + 0.5, r.Top + 0.5,
    r.Right - r.Left - 1, r.Bottom - r.Top - 1, S(14), SF(1), 190);
end;

procedure TWiFiAnalyzerControl.SetBandFilter(band: Integer);
begin
  if FSelectedBand = band then Exit;
  FSelectedBand := band;
  FListFirstRow := 0;
  RebuildDisplay;
end;

function TWiFiAnalyzerControl.CompareNets(a, b: TWiFiNetwork): Integer;
var
  c: Integer;
begin
  case FSortColumn of
    wsName: c := CompareStr(string(a.SSID), string(b.SSID));
    wsSignal: c := CompareValue(a.Signal, b.Signal);
    wsChannel:
      begin
        c := CompareValue(a.BandIndex, b.BandIndex);
        if c = 0 then c := CompareValue(a.Channel, b.Channel);
      end;
    wsSecurity: c := CompareText(a.Security, b.Security);
    wsRadio: c := CompareText(a.Radio, b.Radio);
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
    Result := CompareStr(string(a.SSID), string(b.SSID));
    if Result = 0 then Result := CompareText(a.BSSID, b.BSSID);
  end;
end;

procedure TWiFiAnalyzerControl.SortByColumn(col: TWiFiSortColumn);
begin
  if FSortColumn = col then FSortAscending := not FSortAscending
  else
  begin
    FSortColumn := col;
    if col = wsSignal then FSortAscending := False else FSortAscending := True;
  end;
  FListFirstRow := 0;
  RebuildDisplay;
end;

procedure TWiFiAnalyzerControl.EnsureSelection;
var
  i: Integer;
  net: TWiFiNetwork;
begin
  if FSelectedBSSID <> '' then
  begin
    for i := 0 to FDisplay.Count - 1 do
      if TWiFiNetwork(FDisplay[i]).BSSID = FSelectedBSSID then Exit;
  end;
  { Prefer the network this PC is connected to when nothing is selected. }
  for i := 0 to FDisplay.Count - 1 do
    if TWiFiNetwork(FDisplay[i]).Connected then
    begin
      FSelectedBSSID := TWiFiNetwork(FDisplay[i]).BSSID;
      Exit;
    end;
  if FDisplay.Count > 0 then
  begin
    net := TWiFiNetwork(FDisplay[0]);
    if net <> nil then FSelectedBSSID := net.BSSID else FSelectedBSSID := '';
  end
  else
    FSelectedBSSID := '';
end;

procedure TWiFiAnalyzerControl.EnsureSelectedVisible;
var
  i: Integer;
begin
  if FSelectedBSSID = '' then Exit;
  for i := 0 to FDisplay.Count - 1 do
    if TWiFiNetwork(FDisplay[i]).BSSID = FSelectedBSSID then
    begin
      if i < FListFirstRow then SetListFirstRow(i)
      else if i >= FListFirstRow + FListVisibleRows then
        SetListFirstRow(i - FListVisibleRows + 1);
      Exit;
    end;
end;

procedure TWiFiAnalyzerControl.SelectNetwork(net: TWiFiNetwork);
begin
  if net = nil then Exit;
  FSelectedBSSID := net.BSSID;
  if CanFocus then SetFocus;
  EnsureSelectedVisible;
  Invalidate;
end;

function TWiFiAnalyzerControl.SelectedNetwork: TWiFiNetwork;
var
  i: Integer;
begin
  Result := nil;
  if FSelectedBSSID = '' then Exit;
  for i := 0 to FDisplay.Count - 1 do
    if TWiFiNetwork(FDisplay[i]).BSSID = FSelectedBSSID then Exit(TWiFiNetwork(FDisplay[i]));
end;

procedure TWiFiAnalyzerControl.RebuildDisplay;
var
  i, j, count: Integer;
  net: TWiFiNetwork;
  oldSelected: string;
begin
  oldSelected := FSelectedBSSID;
  FDisplay.Clear;
  count := FNetworks.Count;
  for i := 0 to count - 1 do
  begin
    net := TWiFiNetwork(FNetworks[i]);
    if (FSelectedBand >= 0) and (net.BandIndex <> FSelectedBand) then Continue;
    j := 0;
    while (j < FDisplay.Count) and (CompareNets(TWiFiNetwork(FDisplay[j]), net) <= 0) do Inc(j);
    FDisplay.Insert(j, net);
  end;
  EnsureSelection;
  ClampListScroll;
  UpdateGeometry;
  if FSelectedBSSID <> oldSelected then EnsureSelectedVisible;
  Invalidate;
end;

procedure TWiFiAnalyzerControl.Resize;
begin
  inherited Resize;
  UpdateGeometry;
  Invalidate;
end;

procedure TWiFiAnalyzerControl.Paint;
var
  dc: HDC;
  g: GpGraphics;
  i: Integer;
  titleText, subText: UnicodeString;
  titleW: Integer;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Color, 0, 0, Width, Height);
    UpdateGeometry;
    SetLength(FGraphBars, 0);

    titleText := 'Wi-Fi Analyzer';
    ThemeDrawText(dc, titleText, pfH1, Pal.Text, S(4), S(6), Width div 2, S(26), []);
    subText := HeaderSubtitle;
    ThemeDrawText(dc, ThemeFit(subText, Max(S(100), Width - S(276)), pfSmall), pfSmall, Pal.Dim,
      S(4), S(36), Max(S(100), Width - S(276)), S(18), [tsEllipsis]);
    DrawBandChips(g, dc);
    DrawGraphCard(g, dc);
    DrawListCard(g, dc);
    DrawDetailsCard(g, dc);
    i := 0;
  finally
    EndGp(g);
  end;
end;

function TWiFiAnalyzerControl.HeaderSubtitle: UnicodeString;
var
  c24, c5, c6, i: Integer;
  connected: TWiFiNetwork;
  parts: UnicodeString;
 begin
  c24 := 0; c5 := 0; c6 := 0;
  connected := nil;
  for i := 0 to FNetworks.Count - 1 do
  begin
    case TWiFiNetwork(FNetworks[i]).BandIndex of
      0: Inc(c24);
      1: Inc(c5);
      2: Inc(c6);
    end;
    if TWiFiNetwork(FNetworks[i]).Connected then connected := TWiFiNetwork(FNetworks[i]);
  end;
  if FScanning and (FNetworks.Count = 0) then Exit('Scanning nearby wireless networks…');
  if (FNetworks.Count = 0) and (FLastError <> '') then Exit('Wi-Fi scanning is currently unavailable');
  if FNetworks.Count = 0 then Exit('No wireless networks found');
  parts := IntToStr(FNetworks.Count) + ' networks nearby';
  if c24 > 0 then parts := parts + '  ·  ' + IntToStr(c24) + ' on 2.4 GHz';
  if c5 > 0 then parts := parts + '  ·  ' + IntToStr(c5) + ' on 5 GHz';
  if c6 > 0 then parts := parts + '  ·  ' + IntToStr(c6) + ' on 6 GHz';
  if connected <> nil then parts := parts + '  ·  Connected: ' + WiFiDisplaySSID(connected);
  if FScanning then parts := 'Refreshing…  ·  ' + parts;
  Result := parts;
end;

function TWiFiAnalyzerControl.ChipAt(X, Y: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to 3 do
    if PointInRect(FChipRects[i], X, Y) then Exit(i);
end;

function TWiFiAnalyzerControl.ColumnAt(X, Y: Integer): Integer;
var
  coll: TWiFiSortColumn;
begin
  Result := -1;
  for coll := Low(TWiFiSortColumn) to High(TWiFiSortColumn) do
    if FListColShown[coll] and PointInRect(FListColRects[coll], X, Y) then Exit(Ord(coll));
end;

function TWiFiAnalyzerControl.RowIndexAt(X, Y: Integer): Integer;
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

function TWiFiAnalyzerControl.BarAt(X, Y: Integer): TWiFiNetwork;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to High(FGraphBars) do
    if PointInRect(FGraphBars[i].Rect, X, Y) then Exit(FGraphBars[i].Network);
end;

procedure TWiFiAnalyzerControl.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  i, row, col, chip: Integer;
  net: TWiFiNetwork;
  newHover: Boolean;
begin
  if FDraggingThumb then
  begin
    if (FDisplay.Count > FListVisibleRows) and (FListTrackRect.Bottom - FListTrackRect.Top >
      FListThumbRect.Bottom - FListThumbRect.Top) then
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
  net := BarAt(X, Y);
  newHover := (chip <> FBandHover) or (row <> FListHoverRow) or (col <> FListHoverCol) or
    (net <> FGraphHoverNet);
  if newHover then
  begin
    FBandHover := chip;
    FListHoverRow := row;
    FListHoverCol := col;
    FGraphHoverNet := net;
    Invalidate;
  end;
  if (chip >= 0) or (row >= 0) or (col >= 0) or (net <> nil) or PointInRect(FListThumbRect, X, Y) then
    Cursor := crHandPoint
  else
    Cursor := crDefault;
  inherited MouseMove(Shift, X, Y);
end;

procedure TWiFiAnalyzerControl.MouseLeave;
begin
  if (FBandHover >= 0) or (FListHoverRow >= 0) or (FListHoverCol >= 0) or (FGraphHoverNet <> nil) then
  begin
    FBandHover := -1;
    FListHoverRow := -1;
    FListHoverCol := -1;
    FGraphHoverNet := nil;
    Invalidate;
  end;
  Cursor := crDefault;
  inherited MouseLeave;
end;

procedure TWiFiAnalyzerControl.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  chip, row, col: Integer;
  net: TWiFiNetwork;
  page: Integer;
begin
  if Button = mbLeft then
  begin
    chip := ChipAt(X, Y);
    if chip >= 0 then
    begin
      case chip of
        0: SetBandFilter(-1);
        1: SetBandFilter(0);
        2: SetBandFilter(1);
        3: SetBandFilter(2);
      end;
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
        SortByColumn(TWiFiSortColumn(col));
        inherited MouseDown(Button, Shift, X, Y);
        Exit;
      end;
    end;

    row := RowIndexAt(X, Y);
    if row >= 0 then
    begin
      SelectNetwork(TWiFiNetwork(FDisplay[row]));
      inherited MouseDown(Button, Shift, X, Y);
      Exit;
    end;

    net := BarAt(X, Y);
    if net <> nil then
    begin
      SelectNetwork(net);
      inherited MouseDown(Button, Shift, X, Y);
      Exit;
    end;

    if CanFocus then SetFocus;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TWiFiAnalyzerControl.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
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

function TWiFiAnalyzerControl.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  steps: Integer;
begin
  Result := False;
  if (FDisplay.Count > FListVisibleRows) then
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

procedure TWiFiAnalyzerControl.KeyDown(var Key: Word; Shift: TShiftState);
var
  index, target: Integer;
begin
  if (FDisplay.Count > 0) then
  begin
    index := -1;
    target := 0;
    while target < FDisplay.Count do
    begin
      if TWiFiNetwork(FDisplay[target]).BSSID = FSelectedBSSID then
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
      SelectNetwork(TWiFiNetwork(FDisplay[target]));
      Key := 0;
    end;
  end;
  inherited KeyDown(Key, Shift);
end;

{ ---------------------------------------------------------------- drawing }

procedure TWiFiAnalyzerControl.DrawBandChips(g: GpGraphics; dc: HDC);
const
  LABELS: array[0..3] of string = ('All', '2.4 GHz', '5 GHz', '6 GHz');
var
  i, tx, ty, tw, numX: Integer;
  active, hover: Boolean;
  fillColor, borderColor, textColor: TColor;
  countText: string;
  counts: array[0..3] of Integer;
  c24, c5, c6, k: Integer;
  r: TRect;
begin
  c24 := 0; c5 := 0; c6 := 0;
  for k := 0 to FNetworks.Count - 1 do
    case TWiFiNetwork(FNetworks[k]).BandIndex of
      0: Inc(c24);
      1: Inc(c5);
      2: Inc(c6);
    end;
  counts[0] := FNetworks.Count; counts[1] := c24; counts[2] := c5; counts[3] := c6;
  for i := 0 to 3 do
  begin
    r := FChipRects[i];
    active := ((i = 0) and (FSelectedBand = -1)) or
      ((i = 1) and (FSelectedBand = 0)) or
      ((i = 2) and (FSelectedBand = 1)) or
      ((i = 3) and (FSelectedBand = 2));
    hover := FBandHover = i;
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

procedure TWiFiAnalyzerControl.DrawGraphCard(g: GpGraphics; dc: HDC);
var
  i, j, k, band, idx, groupCount, x, barLeft, barWidth, barGap, groupWidth: Integer;
  net, other: TWiFiNetwork;
  row: TWiFiBandRow;
  barHeight, topY: Single;
  barX: Single;
  barColor: TColor;
  alpha: Byte;
  channel, plotW, tickX: Integer;
  tickChannels: array of Integer;
  tickLabels: array of string;
  c24, c5, c6, total: Integer;
  emptyMsg: UnicodeString;
  baseColor: TColor;

  procedure DrawBandLabel(idxBand: Integer; const labelText: string; colorBand: TColor);
  begin
    ThemeDrawText(dc, labelText, pfTiny, colorBand, FGraphCardRect.Left + S(14),
      FBandRows[idxBand].RowTop + (FBandRows[idxBand].RowBottom - FBandRows[idxBand].RowTop - S(14)) div 2,
      S(56), S(14), []);
  end;

begin
  DrawCardBackground(g, FGraphCardRect);
  ThemeDrawText(dc, 'CHANNEL OVERVIEW', pfTiny, Pal.Accent, FGraphCardRect.Left + S(16),
    FGraphCardRect.Top + S(10), S(180), S(14), []);

  { Legend: network counts by band. }
  c24 := 0; c5 := 0; c6 := 0;
  for i := 0 to FNetworks.Count - 1 do
    case TWiFiNetwork(FNetworks[i]).BandIndex of
      0: Inc(c24);
      1: Inc(c5);
      2: Inc(c6);
    end;
  x := FGraphCardRect.Right - S(16);
  total := 0;
  for i := 2 downto 0 do
  begin
    case i of
      0: k := c24;
      1: k := c5;
      else k := c6;
    end;
    if (i = 2) and (k = 0) then Continue;
    baseColor := WiFiBandColor(i);
    ThemeDrawText(dc, IntToStr(k) + '×', pfTinyRegular, Pal.Dim, x - S(24), FGraphCardRect.Top + S(10),
      S(24), S(14), [tsRight]);
    ThemeDrawText(dc, BandDisplayName(i), pfTinyRegular, Pal.TextSoft, x - S(24) - S(58) - S(4),
      FGraphCardRect.Top + S(10), S(58), S(14), [tsRight]);
    GpFillEllipse(g, baseColor, x - S(24) - S(58) - S(4) - S(11), FGraphCardRect.Top + S(14),
      SF(6), SF(6));
    x := x - S(24) - S(58) - S(4) - S(16);
    Inc(total);
  end;

    { Draw rows first so bars and labels layer cleanly. }
    for band := 0 to 2 do
    begin
      row := FBandRows[band];
      GpDrawLine(g, Pal.Border, row.PlotLeft, row.BaselineY, row.PlotRight, row.BaselineY, SF(1));
      GpDrawLine(g, Pal.Border, row.PlotLeft, row.PlotTopY, row.PlotLeft, row.BaselineY, SF(1));

      SetLength(tickChannels, 0);
      SetLength(tickLabels, 0);
      if band = 0 then
      begin
        SetLength(tickChannels, 4); SetLength(tickLabels, 4);
        tickChannels[0] := 1; tickChannels[1] := 6; tickChannels[2] := 11; tickChannels[3] := 14;
        tickLabels[0] := '1'; tickLabels[1] := '6'; tickLabels[2] := '11'; tickLabels[3] := '14';
      end
      else if band = 1 then
      begin
        SetLength(tickChannels, 9); SetLength(tickLabels, 9);
        tickChannels[0] := 36; tickChannels[1] := 48; tickChannels[2] := 64; tickChannels[3] := 100;
        tickChannels[4] := 120; tickChannels[5] := 144; tickChannels[6] := 149; tickChannels[7] := 165;
        tickChannels[8] := 177;
        tickLabels[0] := '36'; tickLabels[1] := '48'; tickLabels[2] := '64'; tickLabels[3] := '100';
        tickLabels[4] := '120'; tickLabels[5] := '144'; tickLabels[6] := '149'; tickLabels[7] := '165';
        tickLabels[8] := '177';
      end
      else
      begin
        SetLength(tickChannels, 9); SetLength(tickLabels, 9);
        tickChannels[0] := 1; tickChannels[1] := 33; tickChannels[2] := 65; tickChannels[3] := 97;
        tickChannels[4] := 129; tickChannels[5] := 161; tickChannels[6] := 193; tickChannels[7] := 225;
        tickChannels[8] := 233;
        tickLabels[0] := '1'; tickLabels[1] := '33'; tickLabels[2] := '65'; tickLabels[3] := '97';
        tickLabels[4] := '129'; tickLabels[5] := '161'; tickLabels[6] := '193'; tickLabels[7] := '225';
        tickLabels[8] := '233';
      end;
      for i := 0 to High(tickChannels) do
      begin
        tickX := row.PlotLeft + Round((tickChannels[i] - row.ChannelMin) /
          Double(row.ChannelMax - row.ChannelMin) * (row.PlotRight - row.PlotLeft));
        if (tickX >= row.PlotLeft) and (tickX <= row.PlotRight) then
          GpDrawLine(g, Pal.Border, tickX, row.PlotTopY, tickX, row.BaselineY, SF(1), 80);
        ThemeDrawText(dc, tickLabels[i], pfTinyRegular, Pal.Muted, tickX - S(16),
          row.BaselineY + S(2), S(32), S(12), [tsCenter, tsEllipsis]);
      end;
      DrawBandLabel(band, BandDisplayName(band), WiFiBandColor(band));
      plotW := row.PlotRight - row.PlotLeft;
      for i := 0 to FDisplay.Count - 1 do
      begin
        net := TWiFiNetwork(FDisplay[i]);
        if (net.BandIndex <> band) or (net.Channel <= 0) then Continue;
        groupCount := 0;
        idx := 0;
        for j := 0 to FDisplay.Count - 1 do
        begin
          other := TWiFiNetwork(FDisplay[j]);
          if (other.BandIndex = net.BandIndex) and (other.Channel = net.Channel) then
          begin
            if j < i then Inc(idx);
            Inc(groupCount);
          end;
        end;
        if groupCount <= 0 then Continue;
        barWidth := S(8);
        barGap := S(2);
        groupWidth := groupCount * barWidth + (groupCount - 1) * barGap;
        channel := net.Channel;
        barX := row.PlotLeft + (channel - row.ChannelMin) /
          Double(row.ChannelMax - row.ChannelMin) * plotW;
        barLeft := Round(barX - groupWidth / 2) + idx * (barWidth + barGap);
        if barLeft + barWidth > row.PlotRight then barLeft := row.PlotRight - groupWidth + idx * (barWidth + barGap);
        if barLeft < row.PlotLeft then barLeft := row.PlotLeft + idx * (barWidth + barGap);
        barHeight := Round(row.MaxBarHeight * Max(0, Min(100, net.Signal)) / 100);
        if barHeight < S(4) then barHeight := S(4);
        topY := row.BaselineY - barHeight;
        barColor := WiFiBandColor(net.BandIndex);
        alpha := 195;
        if net.BSSID = FSelectedBSSID then alpha := 255;
        GpFillRound(g, barColor, barLeft, topY, barWidth, barHeight, Min(SF(4), barHeight / 2), alpha);
        if net.BSSID = FSelectedBSSID then
          GpDrawRound(g, Pal.Text, barLeft, topY, barWidth, barHeight, Min(SF(4), barHeight / 2), SF(1), 190);
        SetLength(FGraphBars, Length(FGraphBars) + 1);
        FGraphBars[High(FGraphBars)].Rect := MakeRect(barLeft, Round(topY), barLeft + barWidth,
          Round(topY) + Round(barHeight));
        FGraphBars[High(FGraphBars)].Network := net;
      end;
    end;

    if FNetworks.Count = 0 then
    begin
      if FScanning then emptyMsg := 'Scanning nearby wireless networks…'
      else if FLastError <> '' then emptyMsg := 'Wi-Fi scan data is unavailable'
      else emptyMsg := 'No networks to display';
      ThemeDrawText(dc, emptyMsg, pfBody, Pal.Dim, FGraphCardRect.Left + S(70),
        FGraphCardRect.Top + S(34), FGraphCardRect.Right - FGraphCardRect.Left - S(100),
        FGraphCardRect.Bottom - FGraphCardRect.Top - S(40), [tsCenter, tsVCenter]);
    end;
end;

procedure TWiFiAnalyzerControl.DrawNetworkRow(g: GpGraphics; dc: HDC; net: TWiFiNetwork;
  const row: TRect; selected, hover: Boolean);
var
  col: TRect;
  x, tx, ty, tw, barsX, barBottom, barW, barGap, count, i, level: Integer;
  ssidText, nameFit: UnicodeString;
  textValue: string;
  bandColor, signalColor, secColor, tagColor: TColor;
  pillW, pillH, pillTop, pillHMax, maxW: Integer;
  radioMain, radioTech: string;
  bssidText: string;
  connectedTag: UnicodeString;
  bssidW: Integer;
  secTextFit: UnicodeString;
  secTxtWidth: Integer;
  heightBar: Integer;
begin
  if selected then
  begin
    GpFillRound(g, Pal.ListSelected, row.Left, row.Top, row.Right - row.Left, row.Bottom - row.Top, S(10));
    GpDrawRound(g, Pal.Accent, row.Left, row.Top, row.Right - row.Left, row.Bottom - row.Top, S(10), SF(1), 95);
    GpFillRound(g, Pal.Accent, row.Left + S(1), row.Top + S(10), S(3), row.Bottom - row.Top - S(20), SF(1.5));
  end
  else if hover then
    GpFillRound(g, Pal.Hover, row.Left, row.Top, row.Right - row.Left, row.Bottom - row.Top, S(10));

  bandColor := WiFiBandColor(net.BandIndex);

  { Network name and BSSID. }
  if FListColShown[wsName] then
  begin
    col := FListColRects[wsName];
    x := col.Left + S(8);
    tw := col.Right - x - S(6);
    ssidText := WiFiDisplaySSID(net);
    nameFit := ThemeFit(ssidText, tw, pfBodyStrong);
    if net.Hidden then
      ThemeDrawText(dc, nameFit, pfBodyStrong, Pal.TextSoft, x, row.Top + S(6), tw, S(20), [tsVCenter])
    else
      ThemeDrawText(dc, nameFit, pfBodyStrong, Pal.Text, x, row.Top + S(6), tw, S(20), [tsVCenter]);

    ty := row.Top + S(27);
    if net.BSSID = '' then bssidText := '—' else bssidText := net.BSSID;
    connectedTag := 'Connected';
    if net.Connected then
    begin
      tagColor := Pal.Green;
      bssidW := ThemeTextWidth(connectedTag, pfSmallStrong) + S(13);
      if tw > bssidW + S(50) then
      begin
        bssidText := ThemeFit(bssidText, tw - bssidW, pfMonoSmall);
        ThemeDrawText(dc, bssidText, pfMonoSmall, Pal.Muted, x, ty, tw - bssidW, S(16), [tsVCenter]);
        tx := x + tw - bssidW;
        GpFillEllipse(g, tagColor, tx, ty + S(5), SF(6), SF(6));
        ThemeDrawText(dc, connectedTag, pfSmallStrong, tagColor, tx + S(11), ty, bssidW, S(16), [tsVCenter]);
      end
      else
        ThemeDrawText(dc, bssidText, pfMonoSmall, Pal.Muted, x, ty, tw, S(16), [tsVCenter]);
    end
    else
      ThemeDrawText(dc, bssidText, pfMonoSmall, Pal.Muted, x, ty, tw, S(16), [tsVCenter]);
  end;

  { Signal bars, percentage and RSSI. }
  if FListColShown[wsSignal] then
  begin
    col := FListColRects[wsSignal];
    barsX := col.Left + S(8);
    barW := S(4);
    barGap := S(2);
    barBottom := row.Top + S(26);
    count := WiFiBarsFor(net.Signal);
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
      if i < count then GpFillRound(g, bandColor, barsX + i * (barW + barGap), level, barW, heightBar, SF(1))
      else GpFillRound(g, Pal.ScrollTrack, barsX + i * (barW + barGap), level, barW, heightBar, SF(1));
    end;
    tx := barsX + 4 * (barW + barGap) + S(4);
    tw := col.Right - tx - S(3);
    ThemeDrawText(dc, IntToStr(net.Signal) + '%', pfBodyStrong, Pal.Text, tx, row.Top + S(7), tw,
      S(20), [tsVCenter, tsEllipsis]);
    ThemeDrawText(dc, IntToStr(net.RSSI) + ' dBm', pfMonoSmall, Pal.Muted, barsX, row.Top + S(28),
      col.Right - barsX - S(2), S(16), [tsVCenter, tsEllipsis]);
  end;

  { Channel and band. }
  if FListColShown[wsChannel] then
  begin
    col := FListColRects[wsChannel];
    tx := col.Left + S(4);
    tw := col.Right - tx - S(2);
    if net.Channel > 0 then textValue := 'Ch ' + IntToStr(net.Channel) else textValue := '—';
    ThemeDrawText(dc, textValue, pfBodyStrong, Pal.Text, tx, row.Top + S(7), tw, S(20), [tsVCenter]);
    if net.BandLabel <> '' then
      ThemeDrawText(dc, net.BandLabel, pfSmall, bandColor, tx, row.Top + S(28), tw, S(16), [tsVCenter])
    else
      ThemeDrawText(dc, 'Unknown', pfSmall, Pal.Muted, tx, row.Top + S(28), tw, S(16), [tsVCenter]);
  end;

  { Security pill and cipher. }
  if FListColShown[wsSecurity] then
  begin
    col := FListColRects[wsSecurity];
    secColor := WiFiSecurityColor(net.Security);
    maxW := col.Right - col.Left - S(12);
    secTextFit := ThemeFit(net.Security, Max(S(20), maxW - S(18)), pfSmallStrong);
    secTxtWidth := ThemeTextWidth(secTextFit, pfSmallStrong);
    pillW := Min(maxW, secTxtWidth + S(18));
    pillH := S(21);
    pillTop := row.Top + S(7);
    GpFillRound(g, secColor, col.Left + S(6), pillTop, pillW, pillH, pillH / 2, 24);
    GpDrawRound(g, secColor, col.Left + S(6), pillTop, pillW, pillH, pillH / 2, SF(1), 85);
    ThemeDrawText(dc, secTextFit, pfSmallStrong, secColor, col.Left + S(6), pillTop, pillW, pillH,
      [tsCenter, tsVCenter]);
    if net.Cipher <> '' then
      ThemeDrawText(dc, net.Cipher, pfSmall, Pal.Muted, col.Left + S(8), row.Top + S(30),
        col.Right - col.Left - S(12), S(16), [tsVCenter, tsEllipsis])
    else
      ThemeDrawText(dc, '', pfSmall, Pal.Muted, col.Left + S(8), row.Top + S(30),
        col.Right - col.Left - S(12), S(16), []);
  end;

  { Radio. }
  if FListColShown[wsRadio] then
  begin
    col := FListColRects[wsRadio];
    WiFiSplitRadio(net.Radio, radioMain, radioTech);
    tx := col.Left + S(4);
    tw := col.Right - tx - S(2);
    if radioMain = '' then radioMain := 'Unknown';
    ThemeDrawText(dc, ThemeFit(radioMain, tw, pfBodyStrong), pfBodyStrong, Pal.TextSoft, tx,
      row.Top + S(7), tw, S(20), [tsVCenter]);
    if radioTech <> '' then
      ThemeDrawText(dc, ThemeFit(radioTech, tw, pfSmall), pfSmall, Pal.Muted, tx, row.Top + S(28),
        tw, S(16), [tsVCenter]);
  end;
end;

procedure TWiFiAnalyzerControl.DrawEmptyBlock(g: GpGraphics; dc: HDC; const area: TRect;
  const glyph: string; const titleMsg, bodyMsg: UnicodeString; scanning: Boolean);
var
  cx, cy, box, tileLeft, tileTop, titleY, textW, titleH, bodyH, iconW, arcSize: Integer;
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
  iconW := ThemeFontHeight(pfIconLarge);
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
  iconW := 0;
end;

procedure TWiFiAnalyzerControl.DrawListCard(g: GpGraphics; dc: HDC);
var
  i, rowY, rowIndex: Integer;
  net: TWiFiNetwork;
  rowRect: TRect;
  col: TWiFiSortColumn;
  labelText: UnicodeString;
  tx, tw, arrowX, arrowY: Integer;
  active: Boolean;
  labelColor: TColor;
  tri: array[0..2] of GpPointF;
  titleText: string;
  titleRight: UnicodeString;
  rightX: Integer;
  colLabels: array[TWiFiSortColumn] of string;
  emptyTitle, emptyMsg: UnicodeString;
  c24, c5, c6, shown: Integer;
  baseColor: TColor;
  emptyIcon: string;
begin
  DrawCardBackground(g, FListCardRect);

  titleText := 'NETWORKS';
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

  for col := Low(TWiFiSortColumn) to High(TWiFiSortColumn) do
  begin
    case col of
      wsName: colLabels[col] := 'NETWORK';
      wsSignal: colLabels[col] := 'SIGNAL';
      wsChannel: colLabels[col] := 'CHANNEL';
      wsSecurity: colLabels[col] := 'SECURITY';
      wsRadio: colLabels[col] := 'RADIO';
    end;
  end;

  for col := Low(TWiFiSortColumn) to High(TWiFiSortColumn) do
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
      emptyIcon := GLYPH_WIFI;
      emptyTitle := 'Scanning for Wi-Fi networks…';
      emptyMsg := 'Asking the wireless adapter for nearby access points. This takes a few seconds.';
    end
    else if FLastError <> '' then
    begin
      emptyIcon := GLYPH_WARNING;
      emptyTitle := 'Wi-Fi scan unavailable';
      emptyMsg := FLastError;
    end
    else if (FNetworks.Count > 0) and (FSelectedBand >= 0) then
    begin
      emptyIcon := GLYPH_WIFI;
      emptyTitle := 'No networks in this band';
      emptyMsg := 'Choose another band above, or select All to see every nearby network.';
    end
    else
    begin
      emptyIcon := GLYPH_WIFI;
      emptyTitle := 'No Wi-Fi networks found';
      emptyMsg := 'Make sure Wi-Fi is enabled and you are within range of an access point, then press Refresh.';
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
      net := TWiFiNetwork(FDisplay[rowIndex]);
      DrawNetworkRow(g, dc, net, rowRect, net.BSSID = FSelectedBSSID, rowIndex = FListHoverRow);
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
  c24 := 0; c5 := 0; c6 := 0; shown := 0;
  baseColor := 0; rightX := 0;
end;

procedure TWiFiAnalyzerControl.DrawDetailsCard(g: GpGraphics; dc: HDC);
var
  net: TWiFiNetwork;
  padX, x, y, cardW, maxY, tagW, tagH, tagX, percentW, meterW, meterH: Integer;
  ssidText, fitted, tagText, percentText, rssiText: UnicodeString;
  signalColor, secColor, bandColor: TColor;
  radioMain, radioTech: string;

  procedure DetailRow(const rowLabel, rowValue: UnicodeString; valueColor: TColor);
  var
    valueToDraw: UnicodeString;
  begin
    if y + S(23) > maxY then Exit;
    ThemeDrawText(dc, rowLabel, pfSmall, Pal.Muted, x, y, S(84), S(22), [tsVCenter]);
    if rowValue = '' then valueToDraw := '—' else valueToDraw := rowValue;
    ThemeDrawText(dc, ThemeFit(valueToDraw, cardW - S(90), pfBody), pfBody, valueColor,
      x + S(90), y, cardW - S(90), S(22), [tsVCenter]);
    Inc(y, S(23));
  end;

begin
  DrawCardBackground(g, FDetailsCardRect);
  net := SelectedNetwork;
  if net = nil then
  begin
    if FScanning and (FNetworks.Count = 0) then
      DrawEmptyBlock(g, dc, FDetailsCardRect, GLYPH_WIFI, 'Waiting for Wi-Fi data',
        'Signal details, radio type and security information will appear as soon as the scan finishes.', True)
    else
      DrawEmptyBlock(g, dc, FDetailsCardRect, GLYPH_WIFI, 'Select a network',
        'Choose a network from the list or channel graph to inspect its signal, radio and security details.', False);
    Exit;
  end;

  padX := S(16);
  x := FDetailsCardRect.Left + padX;
  y := FDetailsCardRect.Top + S(14);
  cardW := FDetailsCardRect.Right - FDetailsCardRect.Left - 2 * padX;
  maxY := FDetailsCardRect.Bottom - S(8);

  { Network name, with a Connected tag in the top-right corner. }
  ssidText := WiFiDisplaySSID(net);
  if net.BSSID = '' then rssiText := '' else rssiText := net.BSSID;
  if net.Connected then
  begin
    tagText := 'Connected';
    tagH := S(22);
    tagW := ThemeTextWidth(tagText, pfSmallStrong) + S(18);
    tagX := FDetailsCardRect.Right - padX - tagW;
    GpFillRound(g, Pal.Green, tagX, FDetailsCardRect.Top + S(13), tagW, tagH, tagH / 2, 24);
    GpDrawRound(g, Pal.Green, tagX, FDetailsCardRect.Top + S(13), tagW, tagH, tagH / 2, SF(1), 85);
    ThemeDrawText(dc, tagText, pfSmallStrong, Pal.Green, tagX, FDetailsCardRect.Top + S(13), tagW, tagH,
      [tsCenter, tsVCenter]);
    fitted := ThemeFit(ssidText, cardW - tagW - S(10), pfH2);
  end
  else
    fitted := ThemeFit(ssidText, cardW, pfH2);
  ThemeDrawText(dc, fitted, pfH2, Pal.Text, x, y, cardW, S(24), [tsVCenter]);
  Inc(y, S(27));
  if rssiText = '' then rssiText := '—';
  ThemeDrawText(dc, ThemeFit(rssiText, cardW, pfMonoSmall), pfMonoSmall, Pal.Muted,
    x, y, cardW, S(16), [tsVCenter]);
  Inc(y, S(21));
  GpDrawLine(g, Pal.Border, x, y, x + cardW, y, SF(1), 120);
  Inc(y, S(10));

  { Signal: large percentage, RSSI and a filled meter. }
  signalColor := WiFiSignalColor(net.Signal);
  percentText := IntToStr(net.Signal) + '%';
  ThemeDrawText(dc, percentText, pfH1, signalColor, x, y, S(96), S(30), [tsVCenter]);
  percentW := ThemeTextWidth(percentText, pfH1);
  ThemeDrawText(dc, 'signal', pfSmall, Pal.Muted, x + percentW + S(8), y + S(9), S(80), S(16), [tsVCenter]);
  if net.RSSI <> 0 then rssiText := Format('%d dBm', [net.RSSI]) else rssiText := '—';
  ThemeDrawText(dc, rssiText, pfMono, Pal.TextSoft, x + cardW - S(110), y, S(110), S(30),
    [tsRight, tsVCenter]);
  Inc(y, S(34));
  meterW := cardW;
  meterH := S(8);
  GpFillRound(g, Pal.ScrollTrack, x, y, meterW, meterH, meterH / 2);
  if net.Signal > 0 then
    GpFillRound(g, signalColor, x, y, Max(SF(8), meterW * net.Signal / 100), meterH, meterH / 2);
  Inc(y, S(18));

  { Detail rows; stop if the card becomes too short for more rows. }
  bandColor := WiFiBandColor(net.BandIndex);
  secColor := WiFiSecurityColor(net.Security);
  DetailRow('Band', net.BandLabel, bandColor);
  if net.Channel > 0 then DetailRow('Channel', 'Ch ' + IntToStr(net.Channel), Pal.Text)
  else DetailRow('Channel', '—', Pal.Text);
  if net.FrequencyMHz > 0 then
    DetailRow('Frequency', Format('%d MHz', [net.FrequencyMHz]), Pal.Text)
  else
    DetailRow('Frequency', '—', Pal.Text);
  WiFiSplitRadio(net.Radio, radioMain, radioTech);
  if radioMain = '' then DetailRow('Radio', '—', Pal.Text)
  else if radioTech <> '' then DetailRow('Radio', radioMain + ' (' + radioTech + ')', Pal.Text)
  else DetailRow('Radio', radioMain, Pal.Text);
  DetailRow('Security', net.Security, secColor);
  if net.Cipher <> '' then DetailRow('Cipher', net.Cipher, Pal.Text)
  else DetailRow('Cipher', '—', Pal.Text);
end;

end.
