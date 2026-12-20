unit pe_views;
{ Device list, inspector panel and About dialog for PowerEyes-Lazarus. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Graphics, Controls, Forms, ExtCtrls, LCLType, Windows,
  pe_types, pe_theme, pe_gdiplus, pe_controls;

type
  TDeviceSortColumn = (dsName, dsIP, dsMac, dsType, dsOS, dsServices);
  TListColumnKind = (lcDevice, lcIP, lcMac, lcType, lcOS, lcServices);

  TDeviceMenuEvent = procedure(Sender: TObject; device: TDeviceInfo; const screenPoint: TPoint) of object;
  TUrlEvent = procedure(Sender: TObject; const url: string) of object;

  TDeviceListControl = class(TCustomControl)
  private
    type
      TListColumn = record
        Kind: TListColumnKind;
        Rect: TRect;
        Sort: TDeviceSortColumn;
      end;
  private
    FItems: TList;
    FSource: TList;
    FColumns: array of TListColumn;
    FSortColumn: TDeviceSortColumn;
    FSortAscending: Boolean;
    FSelectedIP: string;
    FScrollOffset: Integer;
    FHoverIndex: Integer;
    FHoverHeader: Integer;
    FDraggingThumb: Boolean;
    FDragStartY, FDragStartScroll: Integer;
    FTrackRect, FThumbRect: TRect;
    FScrollVisible: Boolean;
    FContentHeight, FVisibleRows, FHeaderH, FFooterH, FRowH: Integer;
    FFooterLeft, FFooterRight: string;
    FEmptyTitle, FEmptyMessage: string;
    FEmptyScanning: Boolean;
    FEmptyTimer: TTimer;
    FEmptyAngle: Single;
    FOnSelectionChanged, FOnDeviceActivated: TNotifyEvent;
    FOnContextRequested: TDeviceMenuEvent;
    procedure RebuildView(preserveScroll: Boolean);
    procedure RecalcGeometry;
    procedure ClampScroll;
    procedure SetScroll(value: Integer);
    procedure EnsureVisible;
    function BodyHeight: Integer;
    function CompareDevices(a, b: TDeviceInfo): Integer;
    function RowIndexAt(X, Y: Integer): Integer;
    function HeaderIndexAt(X: Integer): Integer;
    function ColumnIndex(kind: TListColumnKind): Integer;
    function SelectedDevice: TDeviceInfo;
    procedure SelectIp(const ip: string);
    procedure SelectFirst;
    procedure ClearSelection;
    procedure RaiseSelectionChanged;
    procedure UpdateEmptyTimer;
    procedure EmptyTimerTick(Sender: TObject);
    procedure DrawHeader(g: GpGraphics; dc: HDC);
    procedure DrawFooter(g: GpGraphics; dc: HDC);
    procedure DrawRow(g: GpGraphics; dc: HDC; d: TDeviceInfo; const row: TRect; selected, hover: Boolean);
    procedure DrawEmptyState(g: GpGraphics; dc: HDC);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure DblClick; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ApplyTheme;
    procedure SetItems(values: TList);
    procedure SetFooter(const leftText, rightText: string);
    procedure SetEmptyState(const title, message: string; scanning: Boolean);
    procedure SelectFirstIfNone;
    function ItemCount: Integer;
    property DeviceSelected: TDeviceInfo read SelectedDevice;
    property OnSelectionChanged: TNotifyEvent read FOnSelectionChanged write FOnSelectionChanged;
    property OnDeviceActivated: TNotifyEvent read FOnDeviceActivated write FOnDeviceActivated;
    property OnContextRequested: TDeviceMenuEvent read FOnContextRequested write FOnContextRequested;
  end;

  TDetailBlockKind = (dbSection, dbRow, dbService, dbNote);

  TDetailBlock = class
  public
    Kind: TDetailBlockKind;
    LabelText: string;
    Text: string;
    ValueFont: TThemeFont;
    ValueColor: TColor;
    Service: TPEServiceInfo;
    First: Boolean;
    Y: Integer;
    Height: Integer;
  end;

  TDetailsPanel = class(TCustomControl)
  private
    FDevice: TDeviceInfo;
    FBlocks: TList;
    FScrollOffset: Integer;
    FContentHeight: Integer;
    FTrackRect, FThumbRect: TRect;
    FScrollVisible: Boolean;
    FDraggingThumb: Boolean;
    FDragStartY, FDragStartScroll: Integer;
    FHoverService: TPEServiceInfo;
    FPad, FHeaderHeight, FActionHeight, FLabelWidth: Integer;
    FWebButton, FCopyButton: TPEButton;
    FOnOpenUrl: TUrlEvent;
    FOnCopyRequested: TNotifyEvent;
    function ContentTop: Integer;
    function ViewHeight: Integer;
    procedure RebuildBlocks;
    procedure UpdateScrollGeometry;
    procedure ClampScroll;
    procedure SetScroll(value: Integer);
    procedure LayoutChildren;
    function ServiceAt(X, Y: Integer): TPEServiceInfo;
    procedure DrawHeader(g: GpGraphics; dc: HDC);
    procedure DrawBlocks(g: GpGraphics; dc: HDC);
    procedure DrawServiceBlock(g: GpGraphics; dc: HDC; b: TDetailBlock; relY, p, contentW: Integer);
    procedure DrawEmpty(g: GpGraphics; dc: HDC);
    procedure WebButtonClick(Sender: TObject);
    procedure CopyButtonClick(Sender: TObject);
    procedure AddRow(const labelText, value: string; valueFont: TThemeFont; valueColor: TColor);
    procedure AddNote(const noteText: string);
    procedure AddSection(const title: string; first: Boolean);
    procedure AddService(svc: TPEServiceInfo);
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
    procedure SetDevice(value: TDeviceInfo);
    procedure RefreshDevice(value: TDeviceInfo);
    property Device: TDeviceInfo read FDevice;
    property OnOpenUrl: TUrlEvent read FOnOpenUrl write FOnOpenUrl;
    property OnCopyRequested: TNotifyEvent read FOnCopyRequested write FOnCopyRequested;
  end;

  TAboutForm = class(TForm)
  private
    FCloseButton: TPEButton;
    procedure FormPaint(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure CloseClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
  end;

implementation

uses
  Math, pe_vendor, pe_mdns, pe_export;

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

function FillPathColor(g: GpGraphics; color: TColor; path: GpPath; alpha: Byte = 255): Boolean;
var
  brush: GpBrush;
begin
  Result := False;
  if (g = nil) or (path = nil) then Exit;
  brush := GpSolidBrush(ArgbOf(color, alpha));
  if brush <> nil then
  begin
    GdipFillPath(g, brush, path);
    GdipDeleteBrush(brush);
    Result := True;
  end;
end;

function IfThenSection(first: Boolean): Integer;
begin
  if first then Result := S(2) else Result := S(18);
end;

{ ----------------------------------------------------------- TDeviceListControl }

constructor TDeviceListControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := True;
  Color := Pal.Bg;
  FItems := TList.Create;
  FSource := TList.Create;
  FSortColumn := dsIP;
  FSortAscending := True;
  FSelectedIP := '';
  FScrollOffset := 0;
  FHoverIndex := -1;
  FHoverHeader := -1;
  FEmptyTitle := 'Ready when you are';
  FEmptyMessage := 'Choose your network and press Start scan to discover every device on your LAN.';
  FEmptyScanning := False;
  FEmptyAngle := 0;
  FFooterLeft := 'No scan yet';
  FFooterRight := 'Ready';
  Height := S(500);
  Width := S(800);
  FEmptyTimer := TTimer.Create(Self);
  FEmptyTimer.Interval := 40;
  FEmptyTimer.Enabled := False;
  FEmptyTimer.OnTimer := @EmptyTimerTick;
end;

destructor TDeviceListControl.Destroy;
begin
  FEmptyTimer.Enabled := False;
  FItems.Free;
  FSource.Free;
  inherited Destroy;
end;

function TDeviceListControl.BodyHeight: Integer;
begin
  Result := Max(0, Height - FHeaderH - FFooterH);
end;

function TDeviceListControl.ItemCount: Integer;
begin
  Result := FItems.Count;
end;

procedure TDeviceListControl.ApplyTheme;
begin
  Color := Pal.Bg;
  Invalidate;
end;

procedure TDeviceListControl.SetItems(values: TList);
begin
  FSource.Clear;
  if values <> nil then FSource.Assign(values);
  RebuildView(True);
end;

procedure TDeviceListControl.SetFooter(const leftText, rightText: string);
begin
  FFooterLeft := leftText;
  FFooterRight := rightText;
  Invalidate;
end;

procedure TDeviceListControl.SetEmptyState(const title, message: string; scanning: Boolean);
var
  stateChanged: Boolean;
begin
  FEmptyTitle := title;
  FEmptyMessage := message;
  stateChanged := FEmptyScanning <> scanning;
  FEmptyScanning := scanning;
  UpdateEmptyTimer;
  if stateChanged or (FItems.Count = 0) then Invalidate;
end;

procedure TDeviceListControl.UpdateEmptyTimer;
begin
  if FEmptyScanning and (FItems.Count = 0) then FEmptyTimer.Enabled := True
  else FEmptyTimer.Enabled := False;
end;

procedure TDeviceListControl.EmptyTimerTick(Sender: TObject);
begin
  if FEmptyScanning and (FItems.Count = 0) then
  begin
    FEmptyAngle := FEmptyAngle + 4.5;
    if FEmptyAngle >= 360 then FEmptyAngle := FEmptyAngle - 360;
    Invalidate;
  end
  else
    FEmptyTimer.Enabled := False;
end;

function TDeviceListControl.CompareDevices(a, b: TDeviceInfo): Integer;
var
  c: Integer;
begin
  Result := 0;
  case FSortColumn of
    dsName: c := CompareText(a.Name, b.Name);
    dsMac: c := CompareText(a.MAC, b.MAC);
    dsType:
      begin
        c := CompareText(a.Category, b.Category);
        if c = 0 then c := CompareText(a.DeviceType, b.DeviceType);
      end;
    dsOS: c := CompareText(a.OS, b.OS);
    dsServices:
      begin
        if a.Services.Count < b.Services.Count then c := -1
        else if a.Services.Count > b.Services.Count then c := 1
        else c := 0;
      end;
  else
    c := CompareValue(IPToUInt(a.IP), IPToUInt(b.IP));
  end;
  if c <> 0 then
  begin
    if FSortAscending then Result := c else Result := -c;
    Exit;
  end;
  Result := CompareValue(IPToUInt(a.IP), IPToUInt(b.IP));
end;

procedure TDeviceListControl.RebuildView(preserveScroll: Boolean);
var
  i, j, count: Integer;
  d, item: TDeviceInfo;
  found: Boolean;
begin
  FItems.Clear;
  count := FSource.Count;
  for i := 0 to count - 1 do
  begin
    item := TDeviceInfo(FSource[i]);
    j := 0;
    while (j < FItems.Count) and (CompareDevices(TDeviceInfo(FItems[j]), item) <= 0) do Inc(j);
    FItems.Insert(j, item);
  end;
  if FSelectedIP <> '' then
  begin
    found := False;
    for i := 0 to FItems.Count - 1 do
      if SameText(TDeviceInfo(FItems[i]).IP, FSelectedIP) then
      begin
        found := True;
        Break;
      end;
    if not found then FSelectedIP := '';
  end;
  if not preserveScroll then FScrollOffset := 0;
  RecalcGeometry;
  ClampScroll;
  UpdateEmptyTimer;
  FHoverIndex := -1;
  Invalidate;
end;

function TDeviceListControl.ColumnIndex(kind: TListColumnKind): Integer;
var
  i: Integer;
begin
  for i := 0 to High(FColumns) do
    if FColumns[i].Kind = kind then Exit(i);
  Result := -1;
end;

procedure TDeviceListControl.RecalcGeometry;
var
  kinds: array of TListColumnKind;
  fixedW: array[TListColumnKind] of Integer;
  i, k, available, fixedSum, flex, leftX, gutter, bodyH, thumbH, maxScroll, thumbY, colW: Integer;
  lastKind: TListColumnKind;
  useCount: Boolean;
  procedure AddKind(kind: TListColumnKind);
  begin
    SetLength(kinds, Length(kinds) + 1);
    kinds[High(kinds)] := kind;
  end;
  procedure RemoveLast;
  begin
    lastKind := kinds[High(kinds)];
    SetLength(kinds, Length(kinds) - 1);
    Dec(fixedSum, fixedW[lastKind]);
    flex := available - fixedSum;
  end;
begin
  FHeaderH := S(34);
  FFooterH := S(30);
  FRowH := S(PE_ROW_HEIGHT);
  FContentHeight := FItems.Count * FRowH;
  bodyH := Max(0, Height - FHeaderH - FFooterH);
  if FRowH > 0 then FVisibleRows := bodyH div FRowH else FVisibleRows := 0;
  FScrollVisible := (FItems.Count > FVisibleRows) and (FVisibleRows > 0);

  FillChar(fixedW, SizeOf(fixedW), 0);
  fixedW[lcIP] := S(132);
  fixedW[lcMac] := S(146);
  fixedW[lcType] := S(136);
  fixedW[lcOS] := S(112);
  fixedW[lcServices] := S(128);

  SetLength(kinds, 0);
  if Width >= S(960) then
  begin
    AddKind(lcDevice); AddKind(lcIP); AddKind(lcMac); AddKind(lcType); AddKind(lcOS); AddKind(lcServices);
  end
  else if Width >= S(760) then
  begin
    AddKind(lcDevice); AddKind(lcIP); AddKind(lcMac); AddKind(lcType); AddKind(lcServices);
  end
  else if Width >= S(640) then
  begin
    AddKind(lcDevice); AddKind(lcIP); AddKind(lcType); AddKind(lcServices);
  end
  else
  begin
    AddKind(lcDevice); AddKind(lcIP); AddKind(lcType);
  end;

  leftX := S(10);
  if FScrollVisible then gutter := S(11) else gutter := 0;
  available := Max(100, Width - leftX - S(12) - gutter);
  fixedSum := 0;
  for i := 0 to High(kinds) do
    if kinds[i] <> lcDevice then Inc(fixedSum, fixedW[kinds[i]]);
  flex := available - fixedSum;
  while (Length(kinds) > 2) and (flex < S(120)) do
  begin
    lastKind := kinds[High(kinds)];
    if lastKind = lcDevice then Break;
    RemoveLast;
  end;

  SetLength(FColumns, Length(kinds));
  leftX := S(10);
  for i := 0 to High(kinds) do
  begin
    k := Ord(kinds[i]);
    if kinds[i] = lcDevice then
    begin
      colW := Max(S(90), available - fixedSum);
      FColumns[i].Kind := kinds[i];
      FColumns[i].Rect := MakeRect(leftX, 0, leftX + colW, FHeaderH);
      FColumns[i].Sort := dsName;
    end
    else
    begin
      colW := fixedW[kinds[i]];
      FColumns[i].Kind := kinds[i];
      FColumns[i].Rect := MakeRect(leftX, 0, leftX + colW, FHeaderH);
      case kinds[i] of
        lcIP: FColumns[i].Sort := dsIP;
        lcMac: FColumns[i].Sort := dsMac;
        lcType: FColumns[i].Sort := dsType;
        lcOS: FColumns[i].Sort := dsOS;
        lcServices: FColumns[i].Sort := dsServices;
      else
        FColumns[i].Sort := dsName;
      end;
    end;
    Inc(leftX, colW);
  end;

  FTrackRect := MakeRect(Width - S(11), FHeaderH + S(6), Width - S(6), FHeaderH + S(6) + Max(0, bodyH - S(12)));
  if FScrollVisible and (bodyH > 0) and (FContentHeight > 0) then
  begin
    thumbH := Max(S(28), Round((FTrackRect.Bottom - FTrackRect.Top) * (FVisibleRows / Double(FItems.Count))));
    if thumbH > FTrackRect.Bottom - FTrackRect.Top then thumbH := FTrackRect.Bottom - FTrackRect.Top;
    maxScroll := Max(1, (FItems.Count - FVisibleRows) * FRowH);
    thumbY := FTrackRect.Top + Round((FTrackRect.Bottom - FTrackRect.Top - thumbH) * (FScrollOffset / Double(maxScroll)));
    FThumbRect := MakeRect(FTrackRect.Left, thumbY, FTrackRect.Right, thumbY + thumbH);
  end
  else
    FThumbRect := MakeRect(0, 0, 0, 0);
  useCount := False;
end;

procedure TDeviceListControl.ClampScroll;
var
  maxScroll: Integer;
begin
  maxScroll := Max(0, (FItems.Count - FVisibleRows) * FRowH);
  if FScrollOffset > maxScroll then FScrollOffset := maxScroll;
  if FScrollOffset < 0 then FScrollOffset := 0;
  if FRowH > 0 then FScrollOffset := (FScrollOffset div FRowH) * FRowH;
end;

procedure TDeviceListControl.SetScroll(value: Integer);
var
  before: Integer;
begin
  before := FScrollOffset;
  FScrollOffset := value;
  ClampScroll;
  if before <> FScrollOffset then
  begin
    RecalcGeometry;
    Invalidate;
  end;
end;

procedure TDeviceListControl.EnsureVisible;
var
  i, index, capacity, first: Integer;
begin
  if FSelectedIP = '' then Exit;
  index := -1;
  for i := 0 to FItems.Count - 1 do
    if SameText(TDeviceInfo(FItems[i]).IP, FSelectedIP) then
    begin
      index := i;
      Break;
    end;
  if index < 0 then Exit;
  capacity := Max(1, FVisibleRows);
  if FRowH <= 0 then Exit;
  first := FScrollOffset div FRowH;
  if index < first then SetScroll(index * FRowH)
  else if index >= first + capacity then SetScroll((index - capacity + 1) * FRowH);
end;

function TDeviceListControl.RowIndexAt(X, Y: Integer): Integer;
var
  slot, index: Integer;
begin
  Result := -1;
  if (Y < FHeaderH) or (Y >= Height - FFooterH) then Exit;
  slot := (Y - FHeaderH) div Max(1, FRowH);
  if (slot < 0) or (slot >= FVisibleRows) then Exit;
  index := FScrollOffset div Max(1, FRowH) + slot;
  if (index < 0) or (index >= FItems.Count) then Exit;
  Result := index;
end;

function TDeviceListControl.HeaderIndexAt(X: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(FColumns) do
    if (X >= FColumns[i].Rect.Left) and (X < FColumns[i].Rect.Right) then Exit(i);
end;

function TDeviceListControl.SelectedDevice: TDeviceInfo;
var
  i: Integer;
begin
  Result := nil;
  if FSelectedIP = '' then Exit;
  for i := 0 to FItems.Count - 1 do
    if SameText(TDeviceInfo(FItems[i]).IP, FSelectedIP) then Exit(TDeviceInfo(FItems[i]));
end;

procedure TDeviceListControl.RaiseSelectionChanged;
begin
  if Assigned(FOnSelectionChanged) then FOnSelectionChanged(Self);
end;

procedure TDeviceListControl.SelectIp(const ip: string);
begin
  if SameText(FSelectedIP, ip) then Exit;
  FSelectedIP := ip;
  EnsureVisible;
  Invalidate;
  RaiseSelectionChanged;
end;

procedure TDeviceListControl.SelectFirst;
begin
  if FItems.Count = 0 then Exit;
  if (FSelectedIP <> '') and (SelectedDevice <> nil) then Exit;
  SelectIp(TDeviceInfo(FItems[0]).IP);
end;

procedure TDeviceListControl.SelectFirstIfNone;
begin
  if (SelectedDevice = nil) and (FItems.Count > 0) then SelectFirst;
end;

procedure TDeviceListControl.ClearSelection;
begin
  if FSelectedIP = '' then Exit;
  FSelectedIP := '';
  Invalidate;
  RaiseSelectionChanged;
end;

procedure TDeviceListControl.Paint;
var
  dc: HDC;
  g: GpGraphics;
  i, first, capacity, rowTop: Integer;
  row: TRect;
  d: TDeviceInfo;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Color, 0, 0, Width, Height);
    RecalcGeometry;
    ClampScroll;
    GpFillRoundVGrad(g, Pal.CardTop, Pal.CardBottom, 0.5, 0.5, Width - 1, Height - 1, S(14));
    DrawHeader(g, dc);
    DrawFooter(g, dc);
    if FItems.Count = 0 then
      DrawEmptyState(g, dc)
    else
    begin
      first := Max(0, FScrollOffset div Max(1, FRowH));
      capacity := Max(0, FVisibleRows);
      for i := first to FItems.Count - 1 do
      begin
        if i >= first + capacity then Break;
        rowTop := FHeaderH + (i - first) * FRowH;
        row := MakeRect(S(6), rowTop + S(2), Width - S(6), rowTop + FRowH - S(2));
        d := TDeviceInfo(FItems[i]);
        DrawRow(g, dc, d, row, SameText(d.IP, FSelectedIP), i = FHoverIndex);
      end;
      if FScrollVisible and (FThumbRect.Right > FThumbRect.Left) then
      begin
        GpFillRound(g, Pal.ScrollTrack, FTrackRect.Left, FTrackRect.Top,
          FTrackRect.Right - FTrackRect.Left, FTrackRect.Bottom - FTrackRect.Top,
          (FTrackRect.Right - FTrackRect.Left) / 2);
        if FDraggingThumb then
          GpFillRound(g, Pal.ScrollThumbHover, FThumbRect.Left, FThumbRect.Top,
            FThumbRect.Right - FThumbRect.Left, FThumbRect.Bottom - FThumbRect.Top,
            (FThumbRect.Right - FThumbRect.Left) / 2)
        else
          GpFillRound(g, Pal.ScrollThumb, FThumbRect.Left, FThumbRect.Top,
            FThumbRect.Right - FThumbRect.Left, FThumbRect.Bottom - FThumbRect.Top,
            (FThumbRect.Right - FThumbRect.Left) / 2);
      end;
    end;
    GpDrawRound(g, Pal.BorderLight, 0.5, 0.5, Width - 1, Height - 1, S(14), SF(1), 200);
  finally
    EndGp(g);
  end;
end;

procedure TDeviceListControl.DrawHeader(g: GpGraphics; dc: HDC);
var
  i, tx, headerH, arrowX, arrowY: Integer;
  col: TListColumn;
  labelText: string;
  active: Boolean;
  labelColor, aColor: TColor;
  tri: array[0..2] of GpPointF;
begin
  GpFillCorners(g, Pal.HeaderBar, 0.5, 0.5, Width - 1, FHeaderH, S(14), S(14), 0, 0);
  GpDrawLine(g, Pal.Border, 0, FHeaderH - 1, Width, FHeaderH - 1, SF(1));
  for i := 0 to High(FColumns) do
  begin
    col := FColumns[i];
    case col.Kind of
      lcDevice: labelText := 'DEVICE';
      lcIP: labelText := 'IP ADDRESS';
      lcMac: labelText := 'MAC ADDRESS';
      lcType: labelText := 'TYPE';
      lcOS: labelText := 'SYSTEM';
    else
      labelText := 'SERVICES';
    end;
    active := FSortColumn = col.Sort;
    if active then labelColor := Pal.TextSoft
    else if FHoverHeader = i then labelColor := Pal.Text
    else labelColor := Pal.Muted;
    if col.Kind = lcDevice then tx := col.Rect.Left + S(16) else tx := col.Rect.Left + S(8);
    headerH := FHeaderH;
    ThemeDrawText(dc, labelText, pfTiny, labelColor, tx, 0, col.Rect.Right - tx, headerH, [tsVCenter]);
    if active then
    begin
      arrowX := tx + ThemeTextWidth(labelText, pfTiny) + S(5);
      arrowY := headerH div 2;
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
      aColor := Pal.Accent;
      GpFillPolygon(g, aColor, tri);
    end;
  end;
end;

procedure TDeviceListControl.DrawFooter(g: GpGraphics; dc: HDC);
var
  y, ty: Integer;
begin
  y := Height - FFooterH;
  GpFillCorners(g, Pal.HeaderBar, 0.5, y, Width - 1, FFooterH - 0.5, 0, 0, S(14), S(14));
  GpDrawLine(g, Pal.Border, 0, y, Width, y, SF(1));
  ty := y + (FFooterH - ThemeFontHeight(pfSmall)) div 2;
  ThemeDrawText(dc, FFooterLeft, pfSmall, Pal.Dim, S(14), ty, Width div 2 - S(14), FFooterH,
    [tsEllipsis]);
  ThemeDrawText(dc, FFooterRight, pfSmall, Pal.Muted, Width div 2, ty, Width div 2 - S(14),
    FFooterH, [tsRight, tsEllipsis]);
end;

procedure TDeviceListControl.DrawRow(g: GpGraphics; dc: HDC; d: TDeviceInfo; const row: TRect;
  selected, hover: Boolean);
var
  devCol, ipCol, macCol, typeCol, osCol, svcCol: Integer;
  line1, line2, devX, devRight, ipX, ipRight, mx, pillX, pillMaxW, pillW, pillH, ox, ow, vx, vw: Integer;
  statusColor, cat, tagColor, pillColor, typeColor, macColor, osColor: TColor;
  dot, dotX, dotY, glowR: Single;
  displayName, tagText, vendor, rest, fittedType, typeText, osText, latText, preview, countText: string;
  ports: array of Integer;
  i, j, nPorts, showCount, tmp, pillLeft, pillTop: Integer;
  svc: TPEServiceInfo;
  ftW: Integer;
  pillRect: TRect;
begin
  devCol := ColumnIndex(lcDevice);
  ipCol := ColumnIndex(lcIP);
  macCol := ColumnIndex(lcMac);
  typeCol := ColumnIndex(lcType);
  osCol := ColumnIndex(lcOS);
  svcCol := ColumnIndex(lcServices);
  if (devCol < 0) or (ipCol < 0) or (typeCol < 0) then Exit;

  if selected then
  begin
    GpFillRound(g, Pal.ListSelected, row.Left, row.Top, row.Right - row.Left, row.Bottom - row.Top, S(10));
    GpDrawRound(g, Pal.Accent, row.Left, row.Top, row.Right - row.Left, row.Bottom - row.Top, S(10), SF(1), 95);
    GpFillRound(g, Pal.Accent, row.Left + S(1), row.Top + S(10), S(3), row.Bottom - row.Top - S(20), SF(1.5));
  end
  else if hover then
    GpFillRound(g, Pal.Hover, row.Left, row.Top, row.Right - row.Left, row.Bottom - row.Top, S(10));

  line1 := row.Top + S(9);
  line2 := row.Top + S(28);

  statusColor := Pal.Green;
  if d.IsGateway then statusColor := Pal.Accent;
  dot := SF(7.5);
  dotX := FColumns[devCol].Rect.Left + S(15);
  dotY := row.Top + (row.Bottom - row.Top - dot) / 2;
  glowR := SF(4);
  if selected then GpFillEllipse(g, statusColor, dotX - glowR, dotY - glowR, dot + SF(8), dot + SF(8), 55)
  else GpFillEllipse(g, statusColor, dotX - glowR, dotY - glowR, dot + SF(8), dot + SF(8), 32);
  GpFillEllipse(g, statusColor, dotX, dotY, dot, dot);

  devX := FColumns[devCol].Rect.Left + S(30);
  devRight := FColumns[devCol].Rect.Right - S(8);
  if d.Name = '' then displayName := d.IP else displayName := d.Name;
  displayName := ThemeFit(displayName, Max(10, devRight - devX), pfBodyStrong);
  ThemeDrawText(dc, displayName, pfBodyStrong, Pal.Text, devX, line1, devRight - devX, S(19), [tsVCenter]);

  if d.IsLocal then tagText := 'This PC'
  else if d.IsGateway then tagText := 'Gateway'
  else tagText := '';
  if d.Vendor <> '' then vendor := d.Vendor
  else if d.RandomizedMac then vendor := 'Private MAC'
  else if d.UpnpManufacturer <> '' then vendor := d.UpnpManufacturer
  else vendor := 'Unknown vendor';
  i := devX;
  if tagText <> '' then
  begin
    if d.IsLocal then tagColor := Pal.Green else tagColor := Pal.Accent;
    ThemeDrawText(dc, tagText, pfSmallStrong, tagColor, i, line2, devRight - i, S(16), [tsVCenter]);
    i := i + ThemeTextWidth(tagText, pfSmallStrong) + S(5);
    ThemeDrawText(dc, '·', pfSmallStrong, Pal.Muted, i, line2, S(10), S(16), [tsVCenter]);
    i := i + S(9);
  end;
  if i < devRight - S(20) then
  begin
    rest := ThemeFit(vendor, Max(10, devRight - i), pfSmall);
    ThemeDrawText(dc, rest, pfSmall, Pal.Dim, i, line2, devRight - i, S(16), [tsVCenter]);
  end;

  ipX := FColumns[ipCol].Rect.Left + S(8);
  ipRight := FColumns[ipCol].Rect.Right - S(4);
  ThemeDrawText(dc, d.IP, pfMono, Pal.Text, ipX, line1, ipRight - ipX, S(19), [tsVCenter]);
  if macCol < 0 then
  begin
    if d.MAC = '' then rest := 'No MAC' else rest := d.MAC;
    rest := ThemeFit(rest, Max(10, ipRight - ipX), pfMonoSmall);
    ThemeDrawText(dc, rest, pfMonoSmall, Pal.Muted, ipX, line2 + S(1), ipRight - ipX, S(16), [tsVCenter]);
  end
  else
  begin
    if d.LatencyMs >= 0 then latText := IntToStr(d.LatencyMs) + ' ms' else latText := 'ARP reply';
    ThemeDrawText(dc, latText, pfSmall, Pal.Muted, ipX, line2, ipRight - ipX, S(16), [tsVCenter]);
  end;

  if macCol >= 0 then
  begin
    mx := FColumns[macCol].Rect.Left + S(8);
    if d.MAC = '' then rest := '—' else rest := d.MAC;
    ThemeDrawText(dc, rest, pfMono, Pal.TextSoft, mx, row.Top, FColumns[macCol].Rect.Right - mx - S(4),
      row.Bottom - row.Top, [tsVCenter, tsEllipsis]);
  end;

  if typeCol >= 0 then
  begin
    pillColor := CategoryColor(d.Category);
    typeText := d.DeviceType;
    if typeText = '' then typeText := 'Unknown Device';
    pillX := FColumns[typeCol].Rect.Left + S(8);
    pillMaxW := Max(S(30), FColumns[typeCol].Rect.Right - FColumns[typeCol].Rect.Left - S(12));
    fittedType := ThemeFit(typeText, Max(10, pillMaxW - S(20)), pfSmallStrong);
    ftW := ThemeTextWidth(fittedType, pfSmallStrong);
    pillW := Min(pillMaxW, ftW + S(20));
    pillH := S(23);
    pillLeft := pillX;
    pillTop := row.Top + (row.Bottom - row.Top - pillH) div 2;
    pillRect := MakeRect(pillLeft, pillTop, pillLeft + pillW, pillTop + pillH);
    GpFillRound(g, pillColor, pillRect.Left, pillRect.Top, pillRect.Right - pillRect.Left,
      pillRect.Bottom - pillRect.Top, pillH / 2, 24);
    GpDrawRound(g, pillColor, pillRect.Left, pillRect.Top, pillRect.Right - pillRect.Left,
      pillRect.Bottom - pillRect.Top, pillH / 2, SF(1), 85);
    ThemeDrawText(dc, fittedType, pfSmallStrong, pillColor, pillRect.Left, pillRect.Top,
      pillRect.Right - pillRect.Left, pillRect.Bottom - pillRect.Top, [tsCenter, tsVCenter]);
  end;

  if osCol >= 0 then
  begin
    ox := FColumns[osCol].Rect.Left + S(8);
    ow := FColumns[osCol].Rect.Right - ox - S(4);
    if d.OS = '' then osText := 'Not identified' else osText := d.OS;
    osText := ThemeFit(osText, ow, pfBody);
    if d.OS = '' then osColor := Pal.Muted else osColor := Pal.TextSoft;
    ThemeDrawText(dc, osText, pfBody, osColor, ox, row.Top, ow, row.Bottom - row.Top, [tsVCenter]);
  end;

  if svcCol >= 0 then
  begin
    vx := FColumns[svcCol].Rect.Left + S(8);
    vw := FColumns[svcCol].Rect.Right - vx - S(4);
    if d.Services.Count = 0 then
      ThemeDrawText(dc, 'None detected', pfSmall, Pal.Muted, vx, row.Top, vw, row.Bottom - row.Top,
        [tsVCenter, tsEllipsis])
    else
    begin
      countText := IntToStr(d.Services.Count) + ' services';
      if d.Services.Count = 1 then countText := '1 service';
      ThemeDrawText(dc, countText, pfBodyStrong, Pal.Text, vx, line1, vw, S(19), [tsVCenter]);
      SetLength(ports, d.Services.Count);
      nPorts := 0;
      for i := 0 to d.Services.Count - 1 do
      begin
        svc := TPEServiceInfo(d.Services[i]);
        if (nPorts = 0) or (ports[nPorts - 1] <> svc.Port) then
        begin
          ports[nPorts] := svc.Port;
          Inc(nPorts);
        end;
      end;
      { Sort the port preview ascending (services are normally already sorted). }
      for i := 0 to nPorts - 2 do
        for j := i + 1 to nPorts - 1 do
          if ports[j] < ports[i] then
          begin
            tmp := ports[i]; ports[i] := ports[j]; ports[j] := tmp;
          end;
      showCount := Min(3, nPorts);
      preview := '';
      for i := 0 to showCount - 1 do
      begin
        if preview <> '' then preview := preview + ', ';
        preview := preview + IntToStr(ports[i]);
      end;
      if nPorts > showCount then preview := preview + '  +' + IntToStr(nPorts - showCount);
      preview := ThemeFit(preview, vw, pfMonoSmall);
      ThemeDrawText(dc, preview, pfMonoSmall, Pal.Dim, vx, line2 + S(1), vw, S(16), [tsVCenter]);
    end;
  end;
end;

procedure TDeviceListControl.DrawEmptyState(g: GpGraphics; dc: HDC);
var
  cx, cy, box, textW, titleY, titleH, msgH: Integer;
  tile: TRect;
  eye: GpPath;
  irisR, irisY, pupilR: Single;
  title, msg: string;
  titleStyle, msgStyle: TTextStyle;
begin
  cx := Width div 2;
  box := S(66);
  cy := FHeaderH + Max(S(24), BodyHeight div 2 - S(96));
  tile := MakeRect(cx - box div 2, cy, cx - box div 2 + box, cy + box);
  GpFillRoundVGrad(g, Pal.EmptyTile, Pal.CardBottom, tile.Left, tile.Top, box, box, S(18));
  GpDrawRound(g, Pal.BorderLight, tile.Left, tile.Top, box, box, S(18), SF(1));
  if FEmptyScanning then
  begin
    if box / 2 + S(8) > 0 then
    begin
      GpDrawArc(g, Pal.Accent, cx - box / 2 - S(8), tile.Top + box / 2 - box / 2 - S(8),
        box + S(16), box + S(16), FEmptyAngle, 100, Max(SF(2), SF(1.5)), 190, True);
      GpDrawArc(g, Pal.Accent, cx - box / 2 - S(8), tile.Top + box / 2 - box / 2 - S(8),
        box + S(16), box + S(16), FEmptyAngle + 180, 55, Max(SF(2), SF(1.5)), 190, True);
    end;
  end;
  eye := EyePath(tile.Left + box * 0.18, tile.Top + box * 0.30, box * 0.64, box * 0.40);
  FillPathColor(g, Pal.Accent, eye);
  GdipDeletePath(eye);
  irisR := box * 0.105;
  irisY := cy + box / 2;
  GpFillEllipse(g, Cl(7, 21, 34), cx - irisR, irisY - irisR, irisR * 2, irisR * 2);
  pupilR := irisR * 0.48;
  GpFillEllipse(g, clWhite, cx - pupilR - irisR * 0.22, irisY - pupilR - irisR * 0.24,
    pupilR * 0.9, pupilR * 0.9, 220);

  textW := Max(S(220), Min(Width - S(80), S(430)));
  title := FEmptyTitle;
  msg := FEmptyMessage;
  titleH := ThemeFontHeight(pfH2) + S(4);
  titleY := tile.Bottom + S(24);
  ThemeDrawText(dc, ThemeFit(title, textW, pfH2), pfH2, Pal.Text, cx - textW div 2, titleY,
    textW, titleH, [tsCenter, tsEllipsis]);
  msgH := ThemeTextHeight(dc, msg, pfBody, textW) + S(8);
  ThemeDrawText(dc, msg, pfBody, Pal.Dim, cx - textW div 2, titleY + titleH + S(10), textW, msgH,
    [tsCenter, tsWordWrap]);
end;

procedure TDeviceListControl.Resize;
begin
  inherited Resize;
  RecalcGeometry;
  ClampScroll;
  Invalidate;
end;

procedure TDeviceListControl.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  row, header, rangeV, maxScroll, delta: Integer;
begin
  if FDraggingThumb then
  begin
    rangeV := (FTrackRect.Bottom - FTrackRect.Top) - (FThumbRect.Bottom - FThumbRect.Top);
    if rangeV > 0 then
    begin
      maxScroll := Max(0, (FItems.Count - FVisibleRows) * FRowH);
      delta := Round((Y - FDragStartY) * (maxScroll / Double(rangeV)));
      SetScroll(FDragStartScroll + delta);
    end;
    inherited MouseMove(Shift, X, Y);
    Exit;
  end;
  row := RowIndexAt(X, Y);
  header := -1;
  if (Y >= 0) and (Y < FHeaderH) then header := HeaderIndexAt(X);
  if (row <> FHoverIndex) or (header <> FHoverHeader) then
  begin
    FHoverIndex := row;
    FHoverHeader := header;
    Invalidate;
  end;
  if (header >= 0) or PointInRect(FThumbRect, X, Y) then Cursor := crHandPoint
  else Cursor := crDefault;
  inherited MouseMove(Shift, X, Y);
end;

procedure TDeviceListControl.MouseLeave;
begin
  if (FHoverIndex <> -1) or (FHoverHeader <> -1) then
  begin
    FHoverIndex := -1;
    FHoverHeader := -1;
    Invalidate;
  end;
  Cursor := crDefault;
  inherited MouseLeave;
end;

procedure TDeviceListControl.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  row, header, page, colIdx: Integer;
  colSort: TDeviceSortColumn;
  ip: string;
  screenPoint: TPoint;
begin
  if Button = mbLeft then
  begin
    if FDraggingThumb then Exit;
    if FScrollVisible and PointInRect(FThumbRect, X, Y) then
    begin
      FDraggingThumb := True;
      FDragStartY := Y;
      FDragStartScroll := FScrollOffset;
      MouseCapture := True;
      Cursor := crSizeNS;
      inherited MouseDown(Button, Shift, X, Y);
      Exit;
    end;
    if FScrollVisible and PointInRect(FTrackRect, X, Y) then
    begin
      page := Max(FRowH, (Max(1, FVisibleRows) - 1) * FRowH);
      if Y < FThumbRect.Top then SetScroll(FScrollOffset - page)
      else if Y > FThumbRect.Bottom then SetScroll(FScrollOffset + page);
      inherited MouseDown(Button, Shift, X, Y);
      Exit;
    end;
    if (Y >= 0) and (Y < FHeaderH) then
    begin
      header := HeaderIndexAt(X);
      if header >= 0 then
      begin
        if CanFocus then SetFocus;
        colIdx := header;
        colSort := FColumns[colIdx].Sort;
        if FSortColumn = colSort then FSortAscending := not FSortAscending
        else
        begin
          FSortColumn := colSort;
          FSortAscending := colSort <> dsServices;
        end;
        RebuildView(False);
        inherited MouseDown(Button, Shift, X, Y);
        Exit;
      end;
    end;
    if CanFocus then SetFocus;
    row := RowIndexAt(X, Y);
    if row >= 0 then
    begin
      ip := TDeviceInfo(FItems[row]).IP;
      if not SameText(ip, FSelectedIP) then SelectIp(ip);
    end
    else
      ClearSelection;
  end
  else if Button = mbRight then
  begin
    row := RowIndexAt(X, Y);
    if row >= 0 then
    begin
      if CanFocus then SetFocus;
      ip := TDeviceInfo(FItems[row]).IP;
      if not SameText(ip, FSelectedIP) then SelectIp(ip);
      if Assigned(FOnContextRequested) then
      begin
        screenPoint.X := X;
        screenPoint.Y := Y;
        screenPoint := ClientToScreen(screenPoint);
        FOnContextRequested(Self, TDeviceInfo(FItems[row]), screenPoint);
      end;
    end;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TDeviceListControl.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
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

procedure TDeviceListControl.DblClick;
var
  p: TPoint;
  row: Integer;
begin
  p.X := Mouse.CursorPos.X;
  p.Y := Mouse.CursorPos.Y;
  p := ScreenToClient(p);
  row := RowIndexAt(p.X, p.Y);
  if row >= 0 then
  begin
    if Assigned(FOnDeviceActivated) then FOnDeviceActivated(Self);
  end;
  inherited DblClick;
end;

function TDeviceListControl.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  steps: Integer;
begin
  Result := False;
  if FItems.Count > 0 then
  begin
    steps := WheelDelta div 120;
    if steps = 0 then
    begin
      if WheelDelta > 0 then steps := 1 else steps := -1;
    end;
    SetScroll(FScrollOffset - steps * FRowH);
    Result := True;
  end;
  if not Result then Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
end;

procedure TDeviceListControl.KeyDown(var Key: Word; Shift: TShiftState);
var
  index, visibleCount, target: Integer;
begin
  if FItems.Count > 0 then
  begin
    index := -1;
    for target := 0 to FItems.Count - 1 do
      if SameText(TDeviceInfo(FItems[target]).IP, FSelectedIP) then
      begin
        index := target;
        Break;
      end;
    visibleCount := Max(1, FVisibleRows);
    target := index;
    if Key = VK_DOWN then
    begin
      if index < 0 then target := 0 else target := Min(FItems.Count - 1, index + 1);
    end
    else if Key = VK_UP then
    begin
      if index < 0 then target := 0 else target := Max(0, index - 1);
    end
    else if Key = VK_NEXT then
    begin
      if index < 0 then target := 0 else target := Min(FItems.Count - 1, index + visibleCount - 1);
    end
    else if Key = VK_PRIOR then
    begin
      if index < 0 then target := 0 else target := Max(0, index - visibleCount + 1);
    end
    else if Key = VK_HOME then target := 0
    else if Key = VK_END then target := FItems.Count - 1
    else if Key = VK_RETURN then
    begin
      if Assigned(FOnDeviceActivated) then FOnDeviceActivated(Self);
      Key := 0;
      inherited KeyDown(Key, Shift);
      Exit;
    end;
    if (target <> index) and (target >= 0) then
    begin
      FSelectedIP := TDeviceInfo(FItems[target]).IP;
      EnsureVisible;
      Invalidate;
      RaiseSelectionChanged;
      Key := 0;
    end;
  end;
  inherited KeyDown(Key, Shift);
end;

{ --------------------------------------------------------------- TDetailsPanel }

constructor TDetailsPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := True;
  Color := Pal.Bg;
  FPad := 16;
  FHeaderHeight := 52;
  FActionHeight := 64;
  FLabelWidth := 88;
  FBlocks := TList.Create;
  FScrollOffset := 0;
  FDevice := nil;
  Height := S(500);
  Width := S(326);
  FWebButton := TPEButton.Create(Self);
  FWebButton.Parent := Self;
  FWebButton.ButtonStyle := bsPrimary;
  FWebButton.Color := Pal.DetailsCard;
  FWebButton.SetLabel('Open Web UI', GLYPH_GLOBE);
  FWebButton.Visible := False;
  FWebButton.OnClick := @WebButtonClick;
  FCopyButton := TPEButton.Create(Self);
  FCopyButton.Parent := Self;
  FCopyButton.ButtonStyle := bsSecondary;
  FCopyButton.Color := Pal.DetailsCard;
  FCopyButton.SetLabel('Copy info', GLYPH_COPY);
  FCopyButton.Visible := False;
  FCopyButton.OnClick := @CopyButtonClick;
end;

destructor TDetailsPanel.Destroy;
var
  i: Integer;
begin
  for i := 0 to FBlocks.Count - 1 do TObject(FBlocks[i]).Free;
  FBlocks.Free;
  inherited Destroy;
end;

procedure TDetailsPanel.ApplyTheme;
begin
  Color := Pal.Bg;
  FWebButton.Color := Pal.DetailsCard;
  FCopyButton.Color := Pal.DetailsCard;
  RebuildBlocks;
  Invalidate;
end;

function TDetailsPanel.ContentTop: Integer;
begin
  Result := S(FPad) + S(FHeaderHeight) + S(6);
end;

function TDetailsPanel.ViewHeight: Integer;
var
  topY, bottomY: Integer;
begin
  topY := ContentTop;
  bottomY := Height - S(FActionHeight);
  Result := Max(0, bottomY - topY);
end;

procedure TDetailsPanel.AddRow(const labelText, value: string; valueFont: TThemeFont; valueColor: TColor);
var
  b: TDetailBlock;
begin
  b := TDetailBlock.Create;
  b.Kind := dbRow;
  b.LabelText := labelText;
  if value = '' then b.Text := '—' else b.Text := value;
  b.ValueFont := valueFont;
  b.ValueColor := valueColor;
  FBlocks.Add(b);
end;

procedure TDetailsPanel.AddNote(const noteText: string);
var
  b: TDetailBlock;
begin
  b := TDetailBlock.Create;
  b.Kind := dbNote;
  b.Text := noteText;
  FBlocks.Add(b);
end;

procedure TDetailsPanel.AddSection(const title: string; first: Boolean);
var
  b: TDetailBlock;
begin
  b := TDetailBlock.Create;
  b.Kind := dbSection;
  b.LabelText := title;
  b.First := first;
  FBlocks.Add(b);
end;

procedure TDetailsPanel.AddService(svc: TPEServiceInfo);
var
  b: TDetailBlock;
begin
  b := TDetailBlock.Create;
  b.Kind := dbService;
  b.Service := svc;
  FBlocks.Add(b);
end;

function NamesSummary(d: TDeviceInfo): string;
  procedure AddName(const n: string; var acc: string; var names: TStringList);
  begin
    if (n = '') or (names.IndexOf(n) >= 0) then Exit;
    names.Add(n);
    if acc <> '' then acc := acc + '  ·  ';
    acc := acc + n;
  end;
var
  names: TStringList;
begin
  Result := '';
  names := TStringList.Create;
  try
    names.CaseSensitive := False;
    AddName(d.BestHostName, Result, names);
    AddName(d.UpnpFriendlyName, Result, names);
    AddName(d.MdnsFriendlyName, Result, names);
    AddName(d.Hostname, Result, names);
    AddName(d.NetBiosName, Result, names);
    AddName(d.MdnsName, Result, names);
  finally
    names.Free;
  end;
end;

function FirstNonEmpty(const values: array of string): string;
var
  i: Integer;
begin
  for i := 0 to High(values) do
    if values[i] <> '' then Exit(values[i]);
  Result := '';
end;

procedure TDetailsPanel.RebuildBlocks;
var
  i: Integer;
  d: TDeviceInfo;
  b: TDetailBlock;
  contentW, labelW, valueW, yy, at: Integer;
  names, friendlyList: string;
  model: string;
  serviceCount, f, k, sep: Integer;
  friendly: TStringList;
  t: string;
  valueWrapped: Integer;
  hasUpnp, hasMdns: Boolean;
  webCount: Integer;
begin
  for i := 0 to FBlocks.Count - 1 do TObject(FBlocks[i]).Free;
  FBlocks.Clear;
  FContentHeight := 0;
  if FDevice = nil then Exit;
  d := FDevice;

  AddSection('OVERVIEW', True);
  AddRow('IP address', d.IP, pfMono, Pal.Text);
  if d.MAC = '' then names := 'Not available' else names := d.MAC;
  AddRow('MAC address', names, pfMono, Pal.TextSoft);
  if d.Vendor <> '' then names := d.Vendor
  else if d.RandomizedMac then names := 'Private / locally administered MAC'
  else if d.UpnpManufacturer <> '' then names := d.UpnpManufacturer + ' (UPnP)'
  else names := 'Unknown';
  AddRow('Vendor', names, pfBody, Pal.Text);
  AddRow('Device type', d.DeviceType, pfBody, Pal.Text);
  if d.OS = '' then names := 'Not identified' else names := d.OS;
  AddRow('System', names, pfBody, Pal.TextSoft);
  names := NamesSummary(d);
  if d.IsLocal then AddRow('Name', d.Name, pfBody, Pal.Text)
  else AddRow('Known names', names, pfBody, Pal.TextSoft);
  if d.LatencyMs >= 0 then
  begin
    names := IntToStr(d.LatencyMs) + ' ms';
    if d.TTL > 0 then names := names + '  ·  TTL ' + IntToStr(d.TTL);
  end
  else
    names := 'ARP reply  ·  no ICMP response';
  AddRow('Response', names, pfBody, Pal.TextSoft);
  names := '';
  for i := 0 to d.Sources.Count - 1 do
  begin
    if names <> '' then names := names + '  +  ';
    names := names + d.Sources[i];
  end;
  AddRow('Discovery', names, pfBody, Pal.TextSoft);

  hasUpnp := (d.UpnpFriendlyName <> '') or (d.UpnpManufacturer <> '') or (d.UpnpModel <> '') or
    (d.UpnpModelNumber <> '') or (d.UpnpDeviceType <> '') or (d.UpnpServer <> '');
  if hasUpnp then
  begin
    AddSection('UPnP DESCRIPTION', False);
    if d.UpnpFriendlyName <> '' then AddRow('Friendly name', d.UpnpFriendlyName, pfBody, Pal.Text);
    if d.UpnpManufacturer <> '' then AddRow('Manufacturer', d.UpnpManufacturer, pfBody, Pal.TextSoft);
    model := Trim(d.UpnpModel);
    if d.UpnpModelNumber <> '' then model := model + '  (' + d.UpnpModelNumber + ')';
    if model <> '' then AddRow('Model', model, pfBody, Pal.Text);
    t := ShortDeviceType(d.UpnpDeviceType);
    if t <> '' then AddRow('Device class', t, pfBody, Pal.TextSoft);
    if d.UpnpServer <> '' then AddRow('Server', d.UpnpServer, pfSmall, Pal.Dim);
  end;

  hasMdns := (d.MdnsName <> '') or (d.MdnsFriendlyName <> '') or (d.MdnsModel <> '') or
    (d.MdnsServiceTypes.Count > 0);
  if hasMdns then
  begin
    AddSection('mDNS / BONJOUR', False);
    if d.MdnsName <> '' then AddRow('Host name', d.MdnsName + '.local', pfBody, Pal.TextSoft);
    if d.MdnsFriendlyName <> '' then AddRow('Friendly name', d.MdnsFriendlyName, pfBody, Pal.Text);
    if d.MdnsModel <> '' then AddRow('Model', d.MdnsModel, pfBody, Pal.TextSoft);
    if d.MdnsServiceTypes.Count > 0 then
    begin
      friendly := TStringList.Create;
      try
        friendly.CaseSensitive := False;
        for i := 0 to d.MdnsServiceTypes.Count - 1 do
        begin
          if d.MdnsServiceTypes[i] = '_services._dns-sd._udp.local' then Continue;
          t := FriendlyMdnsServiceName(d.MdnsServiceTypes[i]);
          if friendly.IndexOf(t) < 0 then friendly.Add(t);
        end;
        friendlyList := '';
        for i := 0 to friendly.Count - 1 do
        begin
          if friendlyList <> '' then friendlyList := friendlyList + '  ·  ';
          friendlyList := friendlyList + friendly[i];
        end;
        if friendlyList <> '' then AddRow('Advertising', friendlyList, pfBody, Pal.TextSoft);
      finally
        friendly.Free;
      end;
    end;
  end;

  serviceCount := d.Services.Count;
  if serviceCount > 0 then t := 'OPEN SERVICES  ·  ' + IntToStr(serviceCount)
  else t := 'OPEN SERVICES';
  AddSection(t, False);
  if serviceCount = 0 then AddNote('No open services were detected on this device.');
  for i := 0 to serviceCount - 1 do AddService(TPEServiceInfo(d.Services[i]));

  contentW := Max(60, Width - S(FPad) * 2 - S(12));
  labelW := S(FLabelWidth);
  valueW := Max(S(60), contentW - labelW - S(10));
  yy := 0;
  for i := 0 to FBlocks.Count - 1 do
  begin
    b := TDetailBlock(FBlocks[i]);
    b.Y := yy;
    if b.Kind = dbSection then
    begin
      if b.First then b.Height := S(24) else b.Height := S(40);
    end
    else if b.Kind = dbRow then
    begin
      valueWrapped := ThemeTextHeight(Canvas.Handle, b.Text, b.ValueFont, valueW);
      b.Height := Max(S(24), valueWrapped + S(7));
    end
    else if b.Kind = dbNote then
      b.Height := S(26)
    else
    begin
      if (b.Service <> nil) and ((b.Service.Title <> '') or (b.Service.Banner <> '')) then
        b.Height := S(43)
      else
        b.Height := S(30);
    end;
    Inc(yy, b.Height);
  end;
  FContentHeight := yy + S(6);
  webCount := 0;
  if d.HasWebInterface then webCount := 1;
  if webCount = 1 then ;
  sep := 0;
end;

procedure TDetailsPanel.UpdateScrollGeometry;
var
  viewH, trackX, trackY, thumbH, maxScroll, thumbY: Integer;
begin
  viewH := ViewHeight;
  trackX := Width - S(13);
  trackY := S(2);
  FTrackRect := MakeRect(trackX, trackY, trackX + S(5), trackY + Max(0, viewH - S(4)));
  FScrollVisible := (FContentHeight > viewH) and (viewH > 0);
  if FScrollVisible then
  begin
    thumbH := Max(S(26), Round((FTrackRect.Bottom - FTrackRect.Top) * (viewH / Double(FContentHeight))));
    if thumbH > FTrackRect.Bottom - FTrackRect.Top then thumbH := FTrackRect.Bottom - FTrackRect.Top;
    maxScroll := Max(1, FContentHeight - viewH);
    thumbY := FTrackRect.Top + Round((FTrackRect.Bottom - FTrackRect.Top - thumbH) * (FScrollOffset / Double(maxScroll)));
    FThumbRect := MakeRect(FTrackRect.Left, thumbY, FTrackRect.Right, thumbY + thumbH);
  end
  else
    FThumbRect := MakeRect(0, 0, 0, 0);
end;

procedure TDetailsPanel.ClampScroll;
var
  maxScroll: Integer;
begin
  maxScroll := Max(0, FContentHeight - ViewHeight);
  if FScrollOffset > maxScroll then FScrollOffset := maxScroll;
  if FScrollOffset < 0 then FScrollOffset := 0;
end;

procedure TDetailsPanel.SetScroll(value: Integer);
var
  before: Integer;
begin
  before := FScrollOffset;
  FScrollOffset := value;
  ClampScroll;
  if before <> FScrollOffset then Invalidate;
end;

procedure TDetailsPanel.LayoutChildren;
var
  p, buttonH, buttonY, copyW, gap, innerW: Integer;
begin
  if (FWebButton = nil) or (FCopyButton = nil) then Exit;
  p := S(FPad);
  buttonH := S(38);
  buttonY := Height - S(14) - buttonH;
  copyW := S(108);
  gap := S(8);
  innerW := Max(40, Width - p * 2);
  FCopyButton.SetBounds(Width - p - copyW, buttonY, copyW, buttonH);
  FWebButton.SetBounds(p, buttonY, Max(40, innerW - copyW - gap), buttonH);
end;

procedure TDetailsPanel.SetDevice(value: TDeviceInfo);
begin
  FDevice := value;
  FScrollOffset := 0;
  FHoverService := nil;
  FWebButton.Visible := value <> nil;
  FCopyButton.Visible := value <> nil;
  if value <> nil then
  begin
    FWebButton.Enabled := value.HasWebInterface;
    FCopyButton.Enabled := True;
  end;
  LayoutChildren;
  RebuildBlocks;
  Invalidate;
end;

procedure TDetailsPanel.RefreshDevice(value: TDeviceInfo);
begin
  if value = nil then
  begin
    SetDevice(nil);
    Exit;
  end;
  FDevice := value;
  FWebButton.Visible := True;
  FCopyButton.Visible := True;
  FWebButton.Enabled := value.HasWebInterface;
  FCopyButton.Enabled := True;
  RebuildBlocks;
  Invalidate;
end;

procedure TDetailsPanel.Resize;
begin
  inherited Resize;
  LayoutChildren;
  RebuildBlocks;
  ClampScroll;
  Invalidate;
end;

procedure TDetailsPanel.WebButtonClick(Sender: TObject);
var
  svc: TPEServiceInfo;
begin
  if (FDevice = nil) or not Assigned(FOnOpenUrl) then Exit;
  svc := FDevice.PrimaryWebService;
  if svc <> nil then FOnOpenUrl(Self, svc.Url(FDevice.IP));
end;

procedure TDetailsPanel.CopyButtonClick(Sender: TObject);
begin
  if Assigned(FOnCopyRequested) then FOnCopyRequested(Self);
end;

function TDetailsPanel.ServiceAt(X, Y: Integer): TPEServiceInfo;
var
  i: Integer;
  b: TDetailBlock;
  relY: Integer;
begin
  Result := nil;
  if FDevice = nil then Exit;
  relY := Y - ContentTop + FScrollOffset;
  if (Y < ContentTop) or (Y >= ContentTop + ViewHeight) then Exit;
  for i := 0 to FBlocks.Count - 1 do
  begin
    b := TDetailBlock(FBlocks[i]);
    if b.Kind <> dbService then Continue;
    if (relY >= b.Y) and (relY < b.Y + b.Height) then Exit(b.Service);
  end;
end;

procedure TDetailsPanel.Paint;
var
  dc: HDC;
  g: GpGraphics;
  cardW, cardH, actionTop, p, savedDC: Integer;
  rgn: HRGN;
  clipTop, clipH, hdcState: Integer;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  savedDC := 0;
  try
    GpFillRect(g, Color, 0, 0, Width, Height);
    cardW := Width - 1;
    cardH := Height - 1;
    GpFillRound(g, Pal.DetailsCard, 0.5, 0.5, cardW, cardH, S(14));
    if FDevice = nil then
    begin
      DrawEmpty(g, dc);
      GpDrawRound(g, Pal.BorderLight, 0.5, 0.5, cardW, cardH, S(14), SF(1), 200);
      Exit;
    end;
    DrawHeader(g, dc);
    clipTop := ContentTop;
    clipH := ViewHeight;
    if clipH > 0 then
    begin
      GdipSaveGraphics(g, savedDC);
      GdipSetClipRect(g, 1, clipTop, Width - 2, clipH, CombineModeIntersect);
{$IFDEF MSWINDOWS}
      hdcState := SaveDC(dc);
      IntersectClipRect(dc, 0, clipTop, Width, clipTop + clipH);
{$ENDIF}
      savedDC := 1;
      DrawBlocks(g, dc);
      if FScrollVisible and (FThumbRect.Right > FThumbRect.Left) then
      begin
        GpFillRound(g, Pal.ScrollTrack, FTrackRect.Left, clipTop + FTrackRect.Top,
          FTrackRect.Right - FTrackRect.Left, FTrackRect.Bottom - FTrackRect.Top,
          (FTrackRect.Right - FTrackRect.Left) / 2);
        if FDraggingThumb then
          GpFillRound(g, Pal.ScrollThumbHover, FThumbRect.Left, clipTop + FThumbRect.Top,
            FThumbRect.Right - FThumbRect.Left, FThumbRect.Bottom - FThumbRect.Top,
            (FThumbRect.Right - FThumbRect.Left) / 2)
        else
          GpFillRound(g, Pal.ScrollThumb, FThumbRect.Left, clipTop + FThumbRect.Top,
            FThumbRect.Right - FThumbRect.Left, FThumbRect.Bottom - FThumbRect.Top,
            (FThumbRect.Right - FThumbRect.Left) / 2);
      end;
      GdipResetClip(g);
      GdipRestoreGraphics(g, savedDC);
{$IFDEF MSWINDOWS}
      RestoreDC(dc, hdcState);
{$ENDIF}
      savedDC := 0;
    end;
    p := S(FPad);
    actionTop := Height - S(FActionHeight);
    GpDrawLine(g, Pal.Border, p, actionTop, Width - p, actionTop, SF(1));
    GpDrawRound(g, Pal.BorderLight, 0.5, 0.5, cardW, cardH, S(14), SF(1), 200);
    rgn := 0;
  finally
    if savedDC <> 0 then GdipRestoreGraphics(g, savedDC);
    EndGp(g);
  end;
end;

procedure TDetailsPanel.DrawHeader(g: GpGraphics; dc: HDC);
var
  p, right, tile, glyphW, titleX, titleRight, nameW, onlineW, pillW, pillH, pillLeft, pillTop, metaY: Integer;
  tileRect: TRect;
  cat, glyph: string;
  catColor, pillColor: TColor;
  nameText, onlineText, meta: string;
  gw: Integer;
begin
  if FDevice = nil then Exit;
  p := S(FPad);
  right := Width - p;
  catColor := CategoryColor(FDevice.Category);
  tile := S(44);
  tileRect := MakeRect(p, S(FPad), p + tile, S(FPad) + tile);
  GpFillRound(g, catColor, tileRect.Left, tileRect.Top, tile, tile, S(12), 28);
  GpDrawRound(g, catColor, tileRect.Left, tileRect.Top, tile, tile, S(12), SF(1), 80);
  glyph := CategoryGlyph(FDevice.Category);
  glyphW := ThemeTextWidth(glyph, pfIconLarge);
  ThemeDrawText(dc, glyph, pfIconLarge, catColor, tileRect.Left, tileRect.Top, tile, tile,
    [tsCenter, tsVCenter]);

  if FDevice.IsOnline then onlineText := 'Online' else onlineText := 'Offline';
  onlineW := ThemeTextWidth(onlineText, pfTiny);
  pillW := S(14) + S(7) + S(6) + onlineW + S(10);
  pillH := S(22);
  pillLeft := right - pillW;
  pillTop := S(FPad) + S(2);
  if FDevice.IsOnline then pillColor := Pal.Green else pillColor := Pal.Muted;
  GpFillRound(g, pillColor, pillLeft, pillTop, pillW, pillH, pillH / 2, 24);
  GpDrawRound(g, pillColor, pillLeft, pillTop, pillW, pillH, pillH / 2, SF(1), 80);
  GpFillEllipse(g, pillColor, pillLeft + S(9), pillTop + (pillH - S(6)) / 2, SF(6), SF(6));
  ThemeDrawText(dc, onlineText, pfTiny, pillColor, pillLeft + S(20), pillTop, onlineW + S(2), pillH,
    [tsVCenter]);

  titleX := p + tile + S(12);
  titleRight := pillLeft - S(8);
  if FDevice.Name = '' then nameText := FDevice.IP else nameText := FDevice.Name;
  nameW := Max(S(40), titleRight - titleX);
  nameText := ThemeFit(nameText, nameW, pfH2);
  ThemeDrawText(dc, nameText, pfH2, Pal.Text, titleX, S(FPad) + S(2), nameW, S(22), [tsVCenter]);
  meta := FDevice.IP + '  ·  ' + FDevice.DeviceType;
  if FDevice.IsGateway then meta := meta + '  ·  Gateway'
  else if FDevice.IsLocal then meta := meta + '  ·  This PC';
  metaY := S(FPad) + S(26);
  meta := ThemeFit(meta, Max(S(40), right - titleX), pfSmall);
  ThemeDrawText(dc, meta, pfSmall, Pal.Dim, titleX, metaY, Max(S(40), right - titleX), S(18), [tsVCenter]);
  gw := 0;
end;

procedure TDetailsPanel.DrawBlocks(g: GpGraphics; dc: HDC);
var
  p, contentW, labelW, valueX, valueW, i, relY: Integer;
  b: TDetailBlock;
  sLabel, sText: string;
begin
  if FDevice = nil then Exit;
  p := S(FPad);
  contentW := Max(60, Width - p * 2 - S(12));
  labelW := S(FLabelWidth);
  valueX := p + labelW;
  valueW := Max(S(50), contentW - labelW - S(6));
  for i := 0 to FBlocks.Count - 1 do
  begin
    b := TDetailBlock(FBlocks[i]);
    relY := b.Y - FScrollOffset;
    if (relY + b.Height <= 0) or (relY >= ViewHeight) then Continue;
    if b.Kind = dbSection then
    begin
      if b.First then sLabel := b.LabelText; { section text drawn below }
      ThemeDrawText(dc, b.LabelText, pfTiny, Pal.Accent, p, ContentTop + relY + IfThenSection(b.First),
        ThemeTextWidth(b.LabelText, pfTiny) + S(2), S(16), []);
      sText := '';
      if b.First then
        GpDrawLine(g, Pal.Border, p + ThemeTextWidth(b.LabelText, pfTiny) + S(9),
          ContentTop + relY + S(2) + S(8), Width - p, ContentTop + relY + S(2) + S(8), SF(1))
      else
        GpDrawLine(g, Pal.Border, p + ThemeTextWidth(b.LabelText, pfTiny) + S(9),
          ContentTop + relY + S(18) + S(8), Width - p, ContentTop + relY + S(18) + S(8), SF(1));
    end
    else if b.Kind = dbRow then
    begin
      ThemeDrawText(dc, b.LabelText, pfSmall, Pal.Dim, p, ContentTop + relY + S(3), labelW - S(4), S(18),
        [tsEllipsis]);
      ThemeDrawText(dc, b.Text, b.ValueFont, b.ValueColor, valueX, ContentTop + relY + S(2), valueW,
        b.Height - S(2), [tsWordWrap]);
    end
    else if b.Kind = dbNote then
    begin
      ThemeDrawText(dc, b.Text, pfSmall, Pal.Muted, p, ContentTop + relY + S(2), contentW,
        b.Height - S(2), [tsVCenter, tsEllipsis]);
    end
    else if (b.Kind = dbService) and (b.Service <> nil) then
    begin
      DrawServiceBlock(g, dc, b, relY, p, contentW);
    end;
  end;
  sLabel := '';
  sLabel := sText;
end;

procedure TDetailsPanel.DrawServiceBlock(g: GpGraphics; dc: HDC; b: TDetailBlock; relY, p, contentW: Integer);
  function SvcProto(s: TPEServiceInfo): string;
  begin
    if s.Protocol = 'mdns' then Result := 'mdns'
    else if s.Protocol = 'upnp' then Result := 'upnp'
    else Result := 'tcp';
  end;
var
  y, badgeW, badgeH, sx, sRight, iconW, nameW, ftW, glW: Integer;
  svc: TPEServiceInfo;
  hover: Boolean;
  proto, badgeText, detail, fittedName, fittedDetail: string;
  badgeColor, nameColor: TColor;
  rowRect: TRect;
  linkColor: TColor;
begin
  svc := b.Service;
  y := ContentTop + relY;
  hover := (svc = FHoverService) and svc.IsWeb;
  if hover then
  begin
    rowRect := MakeRect(p, y, p + contentW, y + b.Height - S(2));
    GpFillRound(g, Pal.Hover, rowRect.Left, rowRect.Top, rowRect.Right - rowRect.Left,
      rowRect.Bottom - rowRect.Top, S(8));
  end;
  proto := SvcProto(svc);
  badgeText := IntToStr(svc.Port) + '/' + proto;
  badgeW := S(68);
  badgeH := S(21);
  if svc.IsWeb then badgeColor := Pal.Accent else badgeColor := Pal.TextSoft;
  GpFillRound(g, Pal.BadgeBg, p + S(2), y + S(3), badgeW, badgeH, S(6));
  if svc.IsWeb then
    GpDrawRound(g, Pal.Accent, p + S(2), y + S(3), badgeW, badgeH, S(6), SF(1), 80)
  else
    GpDrawRound(g, Pal.BorderLight, p + S(2), y + S(3), badgeW, badgeH, S(6), SF(1), 180);
  ThemeDrawText(dc, badgeText, pfMonoSmall, badgeColor, p + S(2), y + S(3), badgeW, badgeH,
    [tsCenter, tsVCenter, tsEllipsis]);

  sx := p + S(80);
  sRight := Width - p - S(4);
  detail := FirstNonEmpty([svc.Title, svc.Banner]);
  if svc.IsWeb then iconW := S(18) else iconW := 0;
  ftW := S(30);
  if sRight - sx - iconW > ftW then nameW := sRight - sx - iconW
  else nameW := ftW;
  fittedName := ThemeFit(svc.Name, nameW, pfBodyStrong);
  if svc.IsWeb then nameColor := Pal.Text else nameColor := Pal.TextSoft;
  ThemeDrawText(dc, fittedName, pfBodyStrong, nameColor, sx, y + S(2), nameW, S(19), [tsVCenter]);
  if svc.IsWeb then
  begin
    glW := ThemeTextWidth(GLYPH_LINK, pfIconSmall);
    if hover then linkColor := Pal.Accent else linkColor := Pal.Muted;
    ThemeDrawText(dc, GLYPH_LINK, pfIconSmall, linkColor, sRight - glW, y + S(2) + (S(19) - ThemeFontHeight(pfIconSmall)) div 2,
      glW + S(2), ThemeFontHeight(pfIconSmall) + S(2), []);
  end;
  if detail <> '' then
  begin
    fittedDetail := ThemeFit(detail, sRight - sx, pfSmall);
    ThemeDrawText(dc, fittedDetail, pfSmall, Pal.Dim, sx, y + S(21), sRight - sx, S(18), [tsVCenter]);
  end;
end;

procedure TDetailsPanel.DrawEmpty(g: GpGraphics; dc: HDC);
var
  cx, cy, box, tileLeft, tileTop, titleY, textW, tsH, msgH: Integer;
  glyphW: Integer;
  title, msg: string;
begin
  cx := Width div 2;
  cy := Height div 2 - S(50);
  box := S(62);
  tileLeft := cx - box div 2;
  tileTop := cy;
  GpFillRound(g, Pal.EmptyTile, tileLeft, tileTop, box, box, S(18));
  GpDrawRound(g, Pal.BorderLight, tileLeft, tileTop, box, box, S(18), SF(1));
  glyphW := ThemeTextWidth(GLYPH_SEARCH, pfIconLarge);
  ThemeDrawText(dc, GLYPH_SEARCH, pfIconLarge, Pal.Accent, tileLeft, tileTop, box, box,
    [tsCenter, tsVCenter]);
  title := 'Select a device';
  msg := 'Pick a device from the inventory to inspect its addresses, services and discovery fingerprint.';
  textW := Max(S(180), Width - S(64));
  tsH := ThemeFontHeight(pfH2) + S(4);
  titleY := tileTop + box + S(22);
  ThemeDrawText(dc, title, pfH2, Pal.Text, cx - textW div 2, titleY, textW, tsH, [tsCenter]);
  msgH := ThemeTextHeight(dc, msg, pfBody, textW) + S(8);
  ThemeDrawText(dc, msg, pfBody, Pal.Dim, cx - textW div 2, titleY + tsH + S(10), textW, msgH,
    [tsCenter, tsWordWrap]);
end;

procedure TDetailsPanel.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  svc: TPEServiceInfo;
begin
  if FDraggingThumb then
  begin
    if (FThumbRect.Bottom - FThumbRect.Top) > 0 then
      SetScroll(FDragStartScroll + Round((Y - FDragStartY) * ((FContentHeight - ViewHeight) /
        Double((FTrackRect.Bottom - FTrackRect.Top) - (FThumbRect.Bottom - FThumbRect.Top)))));
    inherited MouseMove(Shift, X, Y);
    Exit;
  end;
  svc := ServiceAt(X, Y);
  if (svc = nil) or (not svc.IsWeb) then svc := nil;
  if svc <> FHoverService then
  begin
    FHoverService := svc;
    Invalidate;
  end;
  if (FHoverService <> nil) or PointInRect(FThumbRect, X, Y - ContentTop) then Cursor := crHandPoint
  else Cursor := crDefault;
  inherited MouseMove(Shift, X, Y);
end;

procedure TDetailsPanel.MouseLeave;
begin
  if FHoverService <> nil then
  begin
    FHoverService := nil;
    Invalidate;
  end;
  Cursor := crDefault;
  inherited MouseLeave;
end;

procedure TDetailsPanel.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  svc: TPEServiceInfo;
  relY, page: Integer;
begin
  if (Button = mbLeft) and (FDevice <> nil) then
  begin
    if CanFocus then SetFocus;
    relY := Y - ContentTop;
    if FScrollVisible and PointInRect(FThumbRect, X, relY) then
    begin
      FDraggingThumb := True;
      FDragStartY := Y;
      FDragStartScroll := FScrollOffset;
      MouseCapture := True;
      inherited MouseDown(Button, Shift, X, Y);
      Exit;
    end;
    if FScrollVisible and PointInRect(FTrackRect, X, relY) then
    begin
      page := Max(S(40), ViewHeight - S(40));
      if relY < FThumbRect.Top then SetScroll(FScrollOffset - page)
      else if relY > FThumbRect.Bottom then SetScroll(FScrollOffset + page);
      inherited MouseDown(Button, Shift, X, Y);
      Exit;
    end;
    svc := ServiceAt(X, Y);
    if (svc <> nil) and svc.IsWeb and Assigned(FOnOpenUrl) then
      FOnOpenUrl(Self, svc.Url(FDevice.IP));
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TDetailsPanel.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if FDraggingThumb then
  begin
    FDraggingThumb := False;
    MouseCapture := False;
    Invalidate;
  end;
  inherited MouseUp(Button, Shift, X, Y);
end;

function TDetailsPanel.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  steps: Integer;
begin
  Result := False;
  if FDevice <> nil then
  begin
    steps := WheelDelta div 120;
    if steps = 0 then
    begin
      if WheelDelta > 0 then steps := 1 else steps := -1;
    end;
    SetScroll(FScrollOffset - steps * S(52));
    Result := True;
  end;
  if not Result then Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
end;

procedure TDetailsPanel.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if FDevice <> nil then
  begin
    if Key = VK_DOWN then begin SetScroll(FScrollOffset + S(28)); Key := 0; end
    else if Key = VK_UP then begin SetScroll(FScrollOffset - S(28)); Key := 0; end
    else if Key = VK_NEXT then begin SetScroll(FScrollOffset + Max(S(40), ViewHeight - S(30))); Key := 0; end
    else if Key = VK_PRIOR then begin SetScroll(FScrollOffset - Max(S(40), ViewHeight - S(30))); Key := 0; end;
  end;
  inherited KeyDown(Key, Shift);
end;

{ ------------------------------------------------------------------ TAboutForm }

constructor TAboutForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Caption := 'About PowerEyes';
  BorderStyle := bsDialog;
  Position := poMainFormCenter;
  ClientWidth := S(560);
  ClientHeight := S(664);
  Color := Pal.Bg;
  KeyPreview := True;
  OnPaint := @FormPaint;
  OnShow := @FormShow;
  OnKeyDown := @FormKeyDown;
  FCloseButton := TPEButton.Create(Self);
  FCloseButton.Parent := Self;
  FCloseButton.ButtonStyle := bsPrimary;
  FCloseButton.Color := Pal.Bg;
  FCloseButton.SetLabel('Close', '');
  FCloseButton.OnClick := @CloseClick;
  FormResize(Self);
end;

procedure TAboutForm.FormShow(Sender: TObject);
begin
  ApplyDarkTitleBar(Handle, ThemeIsDark);
end;

procedure TAboutForm.CloseClick(Sender: TObject);
begin
  Close;
end;

procedure TAboutForm.FormResize(Sender: TObject);
begin
  if FCloseButton <> nil then
    FCloseButton.SetBounds(ClientWidth - S(32) - S(116), ClientHeight - S(22) - S(38), S(116), S(38));
end;

procedure TAboutForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) or (Key = VK_RETURN) then
  begin
    Close;
    Key := 0;
  end;
end;

procedure TAboutForm.FormPaint(Sender: TObject);
var
  dc: HDC;
  g: GpGraphics;
  p, w, y, contentW, psH, creditH, tx, verW, vsH, yStart, vendorN: Integer;
  paragraph, ver, credit: string;
  logoSize, vsW, pillW, pillH: Integer;
  function Bullet(const text: string; by: Integer): Integer;
  begin
    GpFillEllipse(g, Pal.Accent, p, by + S(8), S(5), S(5));
    ThemeDrawText(dc, text, pfBody, Pal.TextSoft, p + S(15), by, contentW - S(15), S(23),
      [tsVCenter, tsEllipsis]);
    Result := by + S(25);
  end;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    w := ClientWidth;
    GpFillRect(g, Pal.Bg, 0, 0, w, ClientHeight);
    GpFillRoundVGrad(g, Pal.HeroGlow, Pal.Bg, 0, 0, w, S(170), 0);
    p := S(34);
    logoSize := S(60);
    DrawLogo(g, p, S(26), logoSize, logoSize);
    tx := p + logoSize + S(18);
    ThemeDrawText(dc, 'PowerEyes', pfBrand, Pal.Text, tx, S(26), w - tx - p, S(30), []);
    ThemeDrawText(dc, 'LAN discovery, Wi-Fi & Bluetooth analysis for Windows and Linux', pfBody, Pal.Dim, tx, S(58),
      w - tx - p, S(22), [tsEllipsis]);
    ver := 'Version ' + PE_APP_VERSION + '  ·  build ' + IntToStr(PE_BUILD_NUMBER);
    vsW := ThemeTextWidth(ver, pfSmallStrong);
    pillW := vsW + S(20);
    pillH := S(24);
    GpFillRound(g, Pal.Accent, p, S(102), pillW, pillH, S(12), 28);
    ThemeDrawText(dc, ver, pfSmallStrong, Pal.Accent, p + S(10), S(102), vsW + S(2), pillH, [tsVCenter]);
    ThemeDrawText(dc, 'by PowerEyes', pfSmall, Pal.Muted, p + S(30) + vsW,
      S(102) + (pillH - ThemeFontHeight(pfSmall)) div 2, S(140), S(22), []);

    y := S(146);
    contentW := w - p * 2;
    paragraph := 'See every device on your local network. PowerEyes combines ARP and ICMP discovery with DNS, NetBIOS, mDNS and UPnP fingerprinting to reveal what is connected, who made it and which services it exposes. The built-in Wi-Fi Analyzer surveys nearby access points, and the Bluetooth Analyzer lists classic and Bluetooth LE devices with signal, type and advertisement details.';
    psH := ThemeTextHeight(dc, paragraph, pfBody, contentW);
    ThemeDrawText(dc, paragraph, pfBody, Pal.TextSoft, p, y, contentW, psH + S(8), [tsWordWrap]);
    Inc(y, psH + S(22));
    ThemeDrawText(dc, 'WHAT''S INSIDE', pfTiny, Pal.Accent, p, y, S(200), S(16), [tsVCenter]);
    Inc(y, S(23));
    vendorN := VendorCount;
    y := Bullet('Live ARP + ICMP discovery on any IPv4 range up to 4,096 addresses', y);
    y := Bullet('Offline MAC vendor lookup — ' + FormatFloat('#,##0', vendorN) + ' IEEE OUI prefixes built in', y);
    y := Bullet('Hostnames, OS guesses and device types from 20+ network signals', y);
    y := Bullet('Port scan with banners, web titles and one-click web interfaces', y);
    y := Bullet('Wi-Fi Analyzer — nearby access points, channel graph, security and radio details', y);
    y := Bullet('Bluetooth Analyzer — classic and Bluetooth LE devices, RSSI graph, filters and details', y);
    y := Bullet('CSV, JSON and HTML reports — fully local, no cloud dependency', y);
    Inc(y, S(3));
    ThemeDrawText(dc, 'SHORTCUTS', pfTiny, Pal.Dim, p, y, S(200), S(16), [tsVCenter]);
    Inc(y, S(21));
    ThemeDrawText(dc, 'F5 Scan/refresh   F6 Next view   Esc Stop   Ctrl+F Search   Ctrl+E Export   Ctrl+T Theme',
      pfSmall, Pal.TextSoft, p, y, contentW, S(20), [tsVCenter, tsEllipsis]);
    Inc(y, S(30));
    GpDrawLine(g, Pal.Border, p, y, w - p, y, SF(1));
    Inc(y, S(10));
    credit := 'Vendor data: IEEE Registration Authority public MAC registries (MA-L, MA-M, MA-S). Built with Free Pascal and Lazarus. LAN, Wi-Fi and Bluetooth scanning are read-only and stay on your machine.';
    creditH := ThemeTextHeight(dc, credit, pfSmall, contentW);
    ThemeDrawText(dc, credit, pfSmall, Pal.Muted, p, y, contentW, creditH + S(4), [tsWordWrap]);
    yStart := y;
    vsH := ThemeFontHeight(pfSmall);
  finally
    EndGp(g);
  end;
end;

end.
