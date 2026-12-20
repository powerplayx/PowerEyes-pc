unit pe_gdiplus;
{ Minimal GDI+ flat-API bindings used for anti-aliased drawing in PowerEyes-Lazarus.
  The Windows build uses the real GDI+ flat API.  The Linux build provides the
  same small surface on top of Cairo, which is the rendering backend of the
  GTK3 widgetset. }

{$mode objfpc}{$H+}

interface

{$IFDEF MSWINDOWS}
uses
  Windows;

type
  GpStatus = Integer;
  GpGraphics = Pointer;
  GpBrush = Pointer;
  GpPen = Pointer;
  GpPath = Pointer;
  ARGB = DWORD;
  PARGB = ^ARGB;

  PGpPointF = ^GpPointF;
  GpPointF = record
    X: Single;
    Y: Single;
  end;

  PGpRectF = ^GpRectF;
  GpRectF = record
    X: Single;
    Y: Single;
    Width: Single;
    Height: Single;
  end;

  PGdiplusStartupInput = ^TGdiplusStartupInput;
  TGdiplusStartupInput = record
    GdiplusVersion: DWORD;
    DebugEventCallback: Pointer;
    SuppressBackgroundThread: BOOL;
    SuppressExternalCodecs: BOOL;
  end;

const
  SmoothingModeDefault = 0;
  SmoothingModeHighSpeed = 1;
  SmoothingModeHighQuality = 2;
  SmoothingModeNone = 3;
  SmoothingModeAntiAlias = 4;
  SmoothingModeAntiAlias8x4 = 4;

  PixelOffsetModeDefault = 0;
  PixelOffsetModeHighSpeed = 1;
  PixelOffsetModeHighQuality = 2;
  PixelOffsetModeNone = 3;
  PixelOffsetModeHalf = 4;

  FillModeAlternate = 0;
  FillModeWinding = 1;

  CombineModeReplace = 0;
  CombineModeIntersect = 1;
  CombineModeUnion = 2;

  LinearGradientModeHorizontal = 0;
  LinearGradientModeVertical = 1;
  LinearGradientModeForwardDiagonal = 2;
  LinearGradientModeBackwardDiagonal = 3;

  WrapModeTile = 0;
  WrapModeTileFlipX = 1;
  WrapModeTileFlipY = 2;
  WrapModeTileFlipXY = 3;
  WrapModeClamp = 4;

  UnitWorld = 0;
  UnitDisplay = 1;
  UnitPixel = 2;
  UnitPoint = 3;
  UnitInch = 4;
  UnitDocument = 5;
  UnitMillimeter = 6;

  LineCapFlat = 0;
  LineCapSquare = 1;
  LineCapRound = 2;
  LineCapTriangle = 3;

  LineJoinMiter = 0;
  LineJoinBevel = 1;
  LineJoinRound = 2;

function GdiplusStartup(var token: PtrUInt; input: PGdiplusStartupInput; output: Pointer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdiplusStartup';
procedure GdiplusShutdown(token: PtrUInt); stdcall; external 'gdiplus.dll' name 'GdiplusShutdown';

function GdipCreateFromHDC(hdc: HDC; out graphics: GpGraphics): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipCreateFromHDC';
function GdipDeleteGraphics(graphics: GpGraphics): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipDeleteGraphics';
function GdipSetSmoothingMode(graphics: GpGraphics; smoothingMode: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipSetSmoothingMode';
function GdipSetPixelOffsetMode(graphics: GpGraphics; pixelOffsetMode: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipSetPixelOffsetMode';
function GdipGraphicsClear(graphics: GpGraphics; color: ARGB): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipGraphicsClear';
function GdipSaveGraphics(graphics: GpGraphics; out state: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipSaveGraphics';
function GdipRestoreGraphics(graphics: GpGraphics; state: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipRestoreGraphics';
function GdipSetClipRect(graphics: GpGraphics; x, y, width, height: Single; combineMode: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipSetClipRect';
function GdipSetClipPath(graphics: GpGraphics; path: GpPath; combineMode: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipSetClipPath';
function GdipResetClip(graphics: GpGraphics): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipResetClip';

function GdipCreateSolidFill(color: ARGB; out brush: GpBrush): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipCreateSolidFill';
function GdipCreateLineBrushFromRect(rect: PGpRectF; color1, color2: ARGB; mode: Integer; wrapMode: Integer; out brush: GpBrush): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipCreateLineBrushFromRect';
function GdipCreateLineBrushFromRectWithAngle(rect: PGpRectF; color1, color2: ARGB; angle: Single; isAngleScalable: BOOL; wrapMode: Integer; out brush: GpBrush): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipCreateLineBrushFromRectWithAngle';
function GdipDeleteBrush(brush: GpBrush): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipDeleteBrush';

function GdipCreatePen1(color: ARGB; width: Single; unit_: Integer; out pen: GpPen): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipCreatePen1';
function GdipDeletePen(pen: GpPen): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipDeletePen';
function GdipSetPenStartCap(pen: GpPen; startCap: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipSetPenStartCap';
function GdipSetPenEndCap(pen: GpPen; endCap: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipSetPenEndCap';
function GdipSetPenLineJoin(pen: GpPen; lineJoin: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipSetPenLineJoin';

function GdipCreatePath(brushMode: Integer; out path: GpPath): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipCreatePath';
function GdipDeletePath(path: GpPath): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipDeletePath';
function GdipAddPathArc(path: GpPath; x, y, width, height, startAngle, sweepAngle: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipAddPathArc';
function GdipAddPathLine(path: GpPath; x1, y1, x2, y2: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipAddPathLine';
function GdipAddPathLine2(path: GpPath; points: PGpPointF; count: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipAddPathLine2';
function GdipAddPathBezier(path: GpPath; x1, y1, x2, y2, x3, y3, x4, y4: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipAddPathBezier';
function GdipAddPathEllipse(path: GpPath; x, y, width, height: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipAddPathEllipse';
function GdipAddPathRectangle(path: GpPath; x, y, width, height: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipAddPathRectangle';
function GdipClosePathFigure(path: GpPath): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipClosePathFigure';

function GdipFillPath(graphics: GpGraphics; brush: GpBrush; path: GpPath): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipFillPath';
function GdipDrawPath(graphics: GpGraphics; pen: GpPen; path: GpPath): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipDrawPath';
function GdipFillRectangle(graphics: GpGraphics; brush: GpBrush; x, y, width, height: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipFillRectangle';
function GdipDrawRectangle(graphics: GpGraphics; pen: GpPen; x, y, width, height: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipDrawRectangle';
function GdipFillEllipse(graphics: GpGraphics; brush: GpBrush; x, y, width, height: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipFillEllipse';
function GdipDrawEllipse(graphics: GpGraphics; pen: GpPen; x, y, width, height: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipDrawEllipse';
function GdipFillPie(graphics: GpGraphics; brush: GpBrush; x, y, width, height, startAngle, sweepAngle: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipFillPie';
function GdipDrawArc(graphics: GpGraphics; pen: GpPen; x, y, width, height, startAngle, sweepAngle: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipDrawArc';
function GdipFillPolygon(graphics: GpGraphics; brush: GpBrush; points: PGpPointF; count: Integer; fillMode: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipFillPolygon';
function GdipDrawLine(graphics: GpGraphics; pen: GpPen; x1, y1, x2, y2: Single): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipDrawLine';

function GdipCreatePathGradientFromPath(path: GpPath; out brush: GpBrush): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipCreatePathGradientFromPath';
function GdipSetPathGradientCenterColor(brush: GpBrush; color: ARGB): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipSetPathGradientCenterColor';
function GdipSetPathGradientSurroundColorsWithCount(brush: GpBrush; colors: PARGB; var count: Integer): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipSetPathGradientSurroundColorsWithCount';
function GdipSetPathGradientCenterPoint(brush: GpBrush; point: PGpPointF): GpStatus; stdcall; external 'gdiplus.dll' name 'GdipSetPathGradientCenterPoint';
{$ELSE}

uses
  Windows, LCLType, SysUtils, Math, cairo;

type
  GpStatus = Integer;
  GpGraphics = Pcairo_t;
  GpBrush = Pointer;
  GpPen = Pointer;
  GpPath = Pointer;
  ARGB = DWORD;
  PARGB = ^ARGB;

  PGpPointF = ^GpPointF;
  GpPointF = record
    X: Single;
    Y: Single;
  end;

  PGpRectF = ^GpRectF;
  GpRectF = record
    X: Single;
    Y: Single;
    Width: Single;
    Height: Single;
  end;

  PGdiplusStartupInput = ^TGdiplusStartupInput;
  TGdiplusStartupInput = record
    GdiplusVersion: DWORD;
    DebugEventCallback: Pointer;
    SuppressBackgroundThread: BOOL;
    SuppressExternalCodecs: BOOL;
  end;

const
  SmoothingModeDefault = 0;
  SmoothingModeHighSpeed = 1;
  SmoothingModeHighQuality = 2;
  SmoothingModeNone = 3;
  SmoothingModeAntiAlias = 4;
  SmoothingModeAntiAlias8x4 = 4;
  PixelOffsetModeDefault = 0;
  PixelOffsetModeHighSpeed = 1;
  PixelOffsetModeHighQuality = 2;
  PixelOffsetModeNone = 3;
  PixelOffsetModeHalf = 4;
  FillModeAlternate = 0;
  FillModeWinding = 1;
  CombineModeReplace = 0;
  CombineModeIntersect = 1;
  CombineModeUnion = 2;
  LinearGradientModeHorizontal = 0;
  LinearGradientModeVertical = 1;
  LinearGradientModeForwardDiagonal = 2;
  LinearGradientModeBackwardDiagonal = 3;
  WrapModeTile = 0;
  WrapModeTileFlipX = 1;
  WrapModeTileFlipY = 2;
  WrapModeTileFlipXY = 3;
  WrapModeClamp = 4;
  UnitWorld = 0;
  UnitDisplay = 1;
  UnitPixel = 2;
  UnitPoint = 3;
  UnitInch = 4;
  UnitDocument = 5;
  UnitMillimeter = 6;
  LineCapFlat = 0;
  LineCapSquare = 1;
  LineCapRound = 2;
  LineCapTriangle = 3;
  LineJoinMiter = 0;
  LineJoinBevel = 1;
  LineJoinRound = 2;

function GdiplusStartup(var token: PtrUInt; input: PGdiplusStartupInput; output: Pointer): GpStatus;
procedure GdiplusShutdown(token: PtrUInt);
function GdipCreateFromHDC(hdc: HDC; out graphics: GpGraphics): GpStatus;
function GdipDeleteGraphics(graphics: GpGraphics): GpStatus;
function GdipSetSmoothingMode(graphics: GpGraphics; smoothingMode: Integer): GpStatus;
function GdipSetPixelOffsetMode(graphics: GpGraphics; pixelOffsetMode: Integer): GpStatus;
function GdipGraphicsClear(graphics: GpGraphics; color: ARGB): GpStatus;
function GdipSaveGraphics(graphics: GpGraphics; out state: Integer): GpStatus;
function GdipRestoreGraphics(graphics: GpGraphics; state: Integer): GpStatus;
function GdipSetClipRect(graphics: GpGraphics; x, y, width, height: Single; combineMode: Integer): GpStatus;
function GdipSetClipPath(graphics: GpGraphics; path: GpPath; combineMode: Integer): GpStatus;
function GdipResetClip(graphics: GpGraphics): GpStatus;
function GdipCreateSolidFill(color: ARGB; out brush: GpBrush): GpStatus;
function GdipCreateLineBrushFromRect(rect: PGpRectF; color1, color2: ARGB; mode: Integer; wrapMode: Integer; out brush: GpBrush): GpStatus;
function GdipCreateLineBrushFromRectWithAngle(rect: PGpRectF; color1, color2: ARGB; angle: Single; isAngleScalable: BOOL; wrapMode: Integer; out brush: GpBrush): GpStatus;
function GdipDeleteBrush(brush: GpBrush): GpStatus;
function GdipCreatePen1(color: ARGB; width: Single; unit_: Integer; out pen: GpPen): GpStatus;
function GdipDeletePen(pen: GpPen): GpStatus;
function GdipSetPenStartCap(pen: GpPen; startCap: Integer): GpStatus;
function GdipSetPenEndCap(pen: GpPen; endCap: Integer): GpStatus;
function GdipSetPenLineJoin(pen: GpPen; lineJoin: Integer): GpStatus;
function GdipCreatePath(brushMode: Integer; out path: GpPath): GpStatus;
function GdipDeletePath(path: GpPath): GpStatus;
function GdipAddPathArc(path: GpPath; x, y, width, height, startAngle, sweepAngle: Single): GpStatus;
function GdipAddPathLine(path: GpPath; x1, y1, x2, y2: Single): GpStatus;
function GdipAddPathLine2(path: GpPath; points: PGpPointF; count: Integer): GpStatus;
function GdipAddPathBezier(path: GpPath; x1, y1, x2, y2, x3, y3, x4, y4: Single): GpStatus;
function GdipAddPathEllipse(path: GpPath; x, y, width, height: Single): GpStatus;
function GdipAddPathRectangle(path: GpPath; x, y, width, height: Single): GpStatus;
function GdipClosePathFigure(path: GpPath): GpStatus;
function GdipFillPath(graphics: GpGraphics; brush: GpBrush; path: GpPath): GpStatus;
function GdipDrawPath(graphics: GpGraphics; pen: GpPen; path: GpPath): GpStatus;
function GdipFillRectangle(graphics: GpGraphics; brush: GpBrush; x, y, width, height: Single): GpStatus;
function GdipDrawRectangle(graphics: GpGraphics; pen: GpPen; x, y, width, height: Single): GpStatus;
function GdipFillEllipse(graphics: GpGraphics; brush: GpBrush; x, y, width, height: Single): GpStatus;
function GdipDrawEllipse(graphics: GpGraphics; pen: GpPen; x, y, width, height: Single): GpStatus;
function GdipFillPie(graphics: GpGraphics; brush: GpBrush; x, y, width, height, startAngle, sweepAngle: Single): GpStatus;
function GdipDrawArc(graphics: GpGraphics; pen: GpPen; x, y, width, height, startAngle, sweepAngle: Single): GpStatus;
function GdipFillPolygon(graphics: GpGraphics; brush: GpBrush; points: PGpPointF; count: Integer; fillMode: Integer): GpStatus;
function GdipDrawLine(graphics: GpGraphics; pen: GpPen; x1, y1, x2, y2: Single): GpStatus;
function GdipCreatePathGradientFromPath(path: GpPath; out brush: GpBrush): GpStatus;
function GdipSetPathGradientCenterColor(brush: GpBrush; color: ARGB): GpStatus;
function GdipSetPathGradientSurroundColorsWithCount(brush: GpBrush; colors: PARGB; var count: Integer): GpStatus;
function GdipSetPathGradientCenterPoint(brush: GpBrush; point: PGpPointF): GpStatus;
{$ENDIF}

implementation

{$IFNDEF MSWINDOWS}
uses
  gtk3objects;

type
  TGpBrushKind = (gbSolid, gbLinear, gbRadial);

  TGpBrushObj = class
  public
    Kind: TGpBrushKind;
    Color1: ARGB;
    Color2: ARGB;
    X1, Y1, X2, Y2: Single;
    CX, CY, Radius: Single;
  end;

  TGpPenObj = class
  public
    Color: ARGB;
    Width: Single;
    StartCap: Integer;
    EndCap: Integer;
    LineJoin: Integer;
  end;

  TGpPathVerb = (pvMove, pvLine, pvCurve, pvArc, pvClose);
  TGpPathCommand = record
    Verb: TGpPathVerb;
    X1, Y1, X2, Y2, X3, Y3, X4, Y4: Single;
  end;

  TGpPathObj = class
  public
    Commands: array of TGpPathCommand;
    Bounds: GpRectF;
    HasBounds: Boolean;
    procedure AddCommand(const cmd: TGpPathCommand);
    procedure Include(x, y: Single);
  end;

var
  PathSaveState: Integer = 0;

procedure SetSourceColor(cr: Pcairo_t; color: ARGB);
begin
  cairo_set_source_rgba(cr,
    Byte((color shr 16) and $FF) / 255.0,
    Byte((color shr 8) and $FF) / 255.0,
    Byte(color and $FF) / 255.0,
    Byte((color shr 24) and $FF) / 255.0);
end;

function MakeBrushPattern(b: TGpBrushObj): Pcairo_pattern_t;
begin
  case b.Kind of
    gbLinear:
      begin
        Result := cairo_pattern_create_linear(b.X1, b.Y1, b.X2, b.Y2);
        cairo_pattern_add_color_stop_rgba(Result, 0,
          Byte((b.Color1 shr 16) and $FF) / 255.0, Byte((b.Color1 shr 8) and $FF) / 255.0,
          Byte(b.Color1 and $FF) / 255.0, Byte((b.Color1 shr 24) and $FF) / 255.0);
        cairo_pattern_add_color_stop_rgba(Result, 1,
          Byte((b.Color2 shr 16) and $FF) / 255.0, Byte((b.Color2 shr 8) and $FF) / 255.0,
          Byte(b.Color2 and $FF) / 255.0, Byte((b.Color2 shr 24) and $FF) / 255.0);
      end;
    gbRadial:
      begin
        Result := cairo_pattern_create_radial(b.CX, b.CY, 0, b.CX, b.CY, Max(1.0, b.Radius));
        cairo_pattern_add_color_stop_rgba(Result, 0,
          Byte((b.Color1 shr 16) and $FF) / 255.0, Byte((b.Color1 shr 8) and $FF) / 255.0,
          Byte(b.Color1 and $FF) / 255.0, Byte((b.Color1 shr 24) and $FF) / 255.0);
        cairo_pattern_add_color_stop_rgba(Result, 1,
          Byte((b.Color2 shr 16) and $FF) / 255.0, Byte((b.Color2 shr 8) and $FF) / 255.0,
          Byte(b.Color2 and $FF) / 255.0, Byte((b.Color2 shr 24) and $FF) / 255.0);
      end;
  else
    Result := cairo_pattern_create_rgba(
      Byte((b.Color1 shr 16) and $FF) / 255.0, Byte((b.Color1 shr 8) and $FF) / 255.0,
      Byte(b.Color1 and $FF) / 255.0, Byte((b.Color1 shr 24) and $FF) / 255.0);
  end;
end;

procedure SetBrushSource(cr: Pcairo_t; b: TGpBrushObj);
var
  pattern: Pcairo_pattern_t;
begin
  if b.Kind = gbSolid then
    SetSourceColor(cr, b.Color1)
  else
  begin
    pattern := MakeBrushPattern(b);
    cairo_set_source(cr, pattern);
    cairo_pattern_destroy(pattern);
  end;
end;

procedure TGpPathObj.AddCommand(const cmd: TGpPathCommand);
var
  n: Integer;
begin
  n := Length(Commands);
  SetLength(Commands, n + 1);
  Commands[n] := cmd;
end;

procedure TGpPathObj.Include(x, y: Single);
begin
  if not HasBounds then
  begin
    Bounds.X := x; Bounds.Y := y; Bounds.Width := 0; Bounds.Height := 0;
    HasBounds := True;
  end
  else
  begin
    if x < Bounds.X then Bounds.X := x;
    if y < Bounds.Y then Bounds.Y := y;
    if x > Bounds.X + Bounds.Width then Bounds.Width := x - Bounds.X;
    if y > Bounds.Y + Bounds.Height then Bounds.Height := y - Bounds.Y;
  end;
end;

procedure AddArcPointsToPath(cr: Pcairo_t; cx, cy, rx, ry, startDeg, sweepDeg: Single;
  var hasCurrent: Boolean; var curX, curY: Single);
var
  steps, i: Integer;
  a: Single;
  px, py: Single;
begin
  a := startDeg * Pi / 180;
  px := cx + rx * Cos(a);
  py := cy + ry * Sin(a);
  if not hasCurrent then
    cairo_move_to(cr, px, py)
  else if (Abs(curX - px) > 0.01) or (Abs(curY - py) > 0.01) then
    cairo_line_to(cr, px, py);
  steps := Max(2, Ceil(Abs(sweepDeg) / 2.0));
  for i := 1 to steps do
  begin
    a := (startDeg + sweepDeg * i / steps) * Pi / 180;
    cairo_line_to(cr, cx + rx * Cos(a), cy + ry * Sin(a));
  end;
  a := (startDeg + sweepDeg) * Pi / 180;
  curX := cx + rx * Cos(a);
  curY := cy + ry * Sin(a);
  hasCurrent := True;
end;

procedure ReplayPath(cr: Pcairo_t; p: TGpPathObj);
var
  i: Integer;
  cmd: TGpPathCommand;
  hasCurrent: Boolean;
  curX, curY: Single;
  cx, cy, rx, ry: Single;
  a, px, py: Single;
begin
  cairo_new_path(cr);
  hasCurrent := False;
  curX := 0; curY := 0;
  if p = nil then Exit;
  for i := 0 to High(p.Commands) do
  begin
    cmd := p.Commands[i];
    case cmd.Verb of
      pvMove:
        begin
          cairo_move_to(cr, cmd.X1, cmd.Y1);
          curX := cmd.X1; curY := cmd.Y1; hasCurrent := True;
        end;
      pvLine:
        begin
          if not hasCurrent then cairo_move_to(cr, cmd.X1, cmd.Y1)
          else cairo_line_to(cr, cmd.X1, cmd.Y1);
          curX := cmd.X1; curY := cmd.Y1; hasCurrent := True;
        end;
      pvCurve:
        begin
          if not hasCurrent then
            cairo_move_to(cr, cmd.X1, cmd.Y1)
          else if (Abs(curX - cmd.X1) > 0.01) or (Abs(curY - cmd.Y1) > 0.01) then
            cairo_line_to(cr, cmd.X1, cmd.Y1);
          cairo_curve_to(cr, cmd.X2, cmd.Y2, cmd.X3, cmd.Y3, cmd.X4, cmd.Y4);
          curX := cmd.X4; curY := cmd.Y4; hasCurrent := True;
        end;
      pvArc:
        begin
          cx := cmd.X1 + cmd.X2 / 2;
          cy := cmd.Y1 + cmd.Y3 / 2;
          rx := cmd.X2 / 2;
          ry := cmd.Y3 / 2;
          AddArcPointsToPath(cr, cx, cy, rx, ry, cmd.X4, cmd.Y4, hasCurrent, curX, curY);
        end;
      pvClose:
        begin
          cairo_close_path(cr);
          hasCurrent := False;
        end;
    end;
  end;
end;

function CToCairoCap(cap: Integer): cairo_line_cap_t;
begin
  case cap of
    LineCapRound: Result := CAIRO_LINE_CAP_ROUND;
    LineCapSquare: Result := CAIRO_LINE_CAP_SQUARE;
  else
    Result := CAIRO_LINE_CAP_BUTT;
  end;
end;

function CToCairoJoin(join: Integer): cairo_line_join_t;
begin
  case join of
    LineJoinRound: Result := CAIRO_LINE_JOIN_ROUND;
    LineJoinBevel: Result := CAIRO_LINE_JOIN_BEVEL;
  else
    Result := CAIRO_LINE_JOIN_MITER;
  end;
end;

procedure SetPen(cr: Pcairo_t; p: TGpPenObj);
begin
  SetSourceColor(cr, p.Color);
  cairo_set_line_width(cr, Max(0.5, p.Width));
  cairo_set_line_cap(cr, CToCairoCap(p.StartCap));
  cairo_set_line_join(cr, CToCairoJoin(p.LineJoin));
end;

function GdiplusStartup(var token: PtrUInt; input: PGdiplusStartupInput; output: Pointer): GpStatus;
begin
  token := 0;
  Result := 0;
end;

procedure GdiplusShutdown(token: PtrUInt);
begin
end;

function GdipCreateFromHDC(hdc: HDC; out graphics: GpGraphics): GpStatus;
begin
  Result := -1;
  graphics := nil;
  if hdc = 0 then Exit;
  try
    graphics := Pcairo_t(TGtk3DeviceContext(PtrUInt(hdc)).pcr);
  except
    graphics := nil;
  end;
  if graphics = nil then Exit;
  cairo_set_antialias(graphics, CAIRO_ANTIALIAS_BEST);
  Result := 0;
end;

function GdipDeleteGraphics(graphics: GpGraphics): GpStatus;
begin
  Result := 0;  { The Cairo context belongs to the LCL canvas. }
end;

function GdipSetSmoothingMode(graphics: GpGraphics; smoothingMode: Integer): GpStatus;
begin
  Result := 0;
  if graphics = nil then Exit;
  if smoothingMode = SmoothingModeNone then
    cairo_set_antialias(graphics, CAIRO_ANTIALIAS_NONE)
  else
    cairo_set_antialias(graphics, CAIRO_ANTIALIAS_BEST);
end;

function GdipSetPixelOffsetMode(graphics: GpGraphics; pixelOffsetMode: Integer): GpStatus;
begin
  Result := 0;
end;

function GdipGraphicsClear(graphics: GpGraphics; color: ARGB): GpStatus;
begin
  Result := 0;
  if graphics = nil then Exit;
  cairo_save(graphics);
  cairo_set_operator(graphics, CAIRO_OPERATOR_SOURCE);
  SetSourceColor(graphics, color);
  cairo_paint(graphics);
  cairo_restore(graphics);
end;

function GdipSaveGraphics(graphics: GpGraphics; out state: Integer): GpStatus;
begin
  state := 0;
  if graphics = nil then Exit(-1);
  cairo_save(graphics);
  Inc(PathSaveState);
  state := PathSaveState;
  Result := 0;
end;

function GdipRestoreGraphics(graphics: GpGraphics; state: Integer): GpStatus;
begin
  Result := 0;
  if graphics = nil then Exit(-1);
  cairo_restore(graphics);
end;

function GdipSetClipRect(graphics: GpGraphics; x, y, width, height: Single; combineMode: Integer): GpStatus;
begin
  Result := 0;
  if graphics = nil then Exit;
  if combineMode = CombineModeReplace then cairo_reset_clip(graphics);
  cairo_rectangle(graphics, x, y, width, height);
  cairo_clip(graphics);
end;

function GdipSetClipPath(graphics: GpGraphics; path: GpPath; combineMode: Integer): GpStatus;
begin
  Result := 0;
  if graphics = nil then Exit;
  if combineMode = CombineModeReplace then cairo_reset_clip(graphics);
  ReplayPath(graphics, TGpPathObj(path));
  cairo_clip(graphics);
end;

function GdipResetClip(graphics: GpGraphics): GpStatus;
begin
  Result := 0;
  if graphics <> nil then cairo_reset_clip(graphics);
end;

function GdipCreateSolidFill(color: ARGB; out brush: GpBrush): GpStatus;
var
  b: TGpBrushObj;
begin
  b := TGpBrushObj.Create;
  b.Kind := gbSolid;
  b.Color1 := color;
  b.Color2 := color;
  brush := b;
  Result := 0;
end;

function GdipCreateLineBrushFromRect(rect: PGpRectF; color1, color2: ARGB;
  mode: Integer; wrapMode: Integer; out brush: GpBrush): GpStatus;
var
  b: TGpBrushObj;
  x, y, w, h: Single;
begin
  b := TGpBrushObj.Create;
  b.Kind := gbLinear;
  b.Color1 := color1;
  b.Color2 := color2;
  x := rect^.X; y := rect^.Y; w := rect^.Width; h := rect^.Height;
  case mode of
    LinearGradientModeHorizontal:
      begin b.X1 := x; b.Y1 := y + h / 2; b.X2 := x + w; b.Y2 := y + h / 2; end;
    LinearGradientModeForwardDiagonal:
      begin b.X1 := x; b.Y1 := y; b.X2 := x + w; b.Y2 := y + h; end;
    LinearGradientModeBackwardDiagonal:
      begin b.X1 := x + w; b.Y1 := y; b.X2 := x; b.Y2 := y + h; end;
  else
    begin b.X1 := x + w / 2; b.Y1 := y; b.X2 := x + w / 2; b.Y2 := y + h; end;
  end;
  brush := b;
  Result := 0;
end;

function GdipCreateLineBrushFromRectWithAngle(rect: PGpRectF; color1, color2: ARGB;
  angle: Single; isAngleScalable: BOOL; wrapMode: Integer; out brush: GpBrush): GpStatus;
var
  b: TGpBrushObj;
  rad, len: Single;
begin
  b := TGpBrushObj.Create;
  b.Kind := gbLinear;
  b.Color1 := color1;
  b.Color2 := color2;
  rad := angle * Pi / 180.0;
  len := Max(rect^.Width, rect^.Height) / 2;
  if len < 1 then len := 1;
  b.CX := rect^.X + rect^.Width / 2;
  b.CY := rect^.Y + rect^.Height / 2;
  b.X1 := b.CX - Cos(rad) * len;
  b.Y1 := b.CY - Sin(rad) * len;
  b.X2 := b.CX + Cos(rad) * len;
  b.Y2 := b.CY + Sin(rad) * len;
  brush := b;
  Result := 0;
end;

function GdipDeleteBrush(brush: GpBrush): GpStatus;
begin
  Result := 0;
  if brush <> nil then TGpBrushObj(brush).Free;
end;

function GdipCreatePen1(color: ARGB; width: Single; unit_: Integer; out pen: GpPen): GpStatus;
var
  p: TGpPenObj;
begin
  p := TGpPenObj.Create;
  p.Color := color;
  p.Width := width;
  p.StartCap := LineCapFlat;
  p.EndCap := LineCapFlat;
  p.LineJoin := LineJoinMiter;
  pen := p;
  Result := 0;
end;

function GdipDeletePen(pen: GpPen): GpStatus;
begin
  Result := 0;
  if pen <> nil then TGpPenObj(pen).Free;
end;

function GdipSetPenStartCap(pen: GpPen; startCap: Integer): GpStatus;
begin
  Result := 0;
  if pen <> nil then TGpPenObj(pen).StartCap := startCap;
end;

function GdipSetPenEndCap(pen: GpPen; endCap: Integer): GpStatus;
begin
  Result := 0;
  if pen <> nil then TGpPenObj(pen).EndCap := endCap;
end;

function GdipSetPenLineJoin(pen: GpPen; lineJoin: Integer): GpStatus;
begin
  Result := 0;
  if pen <> nil then TGpPenObj(pen).LineJoin := lineJoin;
end;

function GdipCreatePath(brushMode: Integer; out path: GpPath): GpStatus;
begin
  path := TGpPathObj.Create;
  Result := 0;
end;

function GdipDeletePath(path: GpPath): GpStatus;
begin
  Result := 0;
  if path <> nil then TGpPathObj(path).Free;
end;

function GdipAddPathArc(path: GpPath; x, y, width, height, startAngle, sweepAngle: Single): GpStatus;
var
  p: TGpPathObj;
  cmd: TGpPathCommand;
begin
  Result := 0;
  if path = nil then Exit;
  p := TGpPathObj(path);
  FillChar(cmd, SizeOf(cmd), 0);
  cmd.Verb := pvArc;
  cmd.X1 := x; cmd.Y1 := y; cmd.X2 := width; cmd.Y3 := height;
  cmd.X4 := startAngle; cmd.Y4 := sweepAngle;
  p.AddCommand(cmd);
  p.Include(x, y);
  p.Include(x + width, y + height);
end;

function GdipAddPathLine(path: GpPath; x1, y1, x2, y2: Single): GpStatus;
var
  p: TGpPathObj;
  cmd: TGpPathCommand;
begin
  Result := 0;
  if path = nil then Exit;
  p := TGpPathObj(path);
  FillChar(cmd, SizeOf(cmd), 0);
  cmd.Verb := pvLine;
  cmd.X1 := x1; cmd.Y1 := y1; cmd.X2 := x2; cmd.Y2 := y2;
  p.AddCommand(cmd);
  p.Include(x1, y1); p.Include(x2, y2);
end;

function GdipAddPathLine2(path: GpPath; points: PGpPointF; count: Integer): GpStatus;
var
  i: Integer;
begin
  Result := 0;
  if (path = nil) or (points = nil) then Exit;
  for i := 0 to count - 1 do
    GdipAddPathLine(path, points[i].X, points[i].Y, points[i].X, points[i].Y);
end;

function GdipAddPathBezier(path: GpPath; x1, y1, x2, y2, x3, y3, x4, y4: Single): GpStatus;
var
  p: TGpPathObj;
  cmd: TGpPathCommand;
begin
  Result := 0;
  if path = nil then Exit;
  p := TGpPathObj(path);
  FillChar(cmd, SizeOf(cmd), 0);
  cmd.Verb := pvCurve;
  cmd.X1 := x1; cmd.Y1 := y1; cmd.X2 := x2; cmd.Y2 := y2;
  cmd.X3 := x3; cmd.Y3 := y3; cmd.X4 := x4; cmd.Y4 := y4;
  p.AddCommand(cmd);
  p.Include(x1, y1); p.Include(x4, y4);
  p.Include(x2, y2); p.Include(x3, y3);
end;

function GdipAddPathEllipse(path: GpPath; x, y, width, height: Single): GpStatus;
var
  p: TGpPathObj;
  cmd: TGpPathCommand;
begin
  Result := 0;
  if path = nil then Exit;
  p := TGpPathObj(path);
  FillChar(cmd, SizeOf(cmd), 0);
  cmd.Verb := pvArc;
  cmd.X1 := x; cmd.Y1 := y; cmd.X2 := width; cmd.Y3 := height;
  cmd.X4 := 0; cmd.Y4 := 360;
  p.AddCommand(cmd);
  p.Include(x, y); p.Include(x + width, y + height);
end;

function GdipAddPathRectangle(path: GpPath; x, y, width, height: Single): GpStatus;
var
  p: TGpPathObj;
  cmd: TGpPathCommand;
begin
  Result := 0;
  if path = nil then Exit;
  p := TGpPathObj(path);
  FillChar(cmd, SizeOf(cmd), 0);
  cmd.Verb := pvMove; cmd.X1 := x; cmd.Y1 := y; p.AddCommand(cmd);
  FillChar(cmd, SizeOf(cmd), 0);
  cmd.Verb := pvLine; cmd.X1 := x + width; cmd.Y1 := y; p.AddCommand(cmd);
  FillChar(cmd, SizeOf(cmd), 0);
  cmd.Verb := pvLine; cmd.X1 := x + width; cmd.Y1 := y + height; p.AddCommand(cmd);
  FillChar(cmd, SizeOf(cmd), 0);
  cmd.Verb := pvLine; cmd.X1 := x; cmd.Y1 := y + height; p.AddCommand(cmd);
  FillChar(cmd, SizeOf(cmd), 0);
  cmd.Verb := pvClose; p.AddCommand(cmd);
  p.Include(x, y); p.Include(x + width, y + height);
end;

function GdipClosePathFigure(path: GpPath): GpStatus;
var
  p: TGpPathObj;
  cmd: TGpPathCommand;
begin
  Result := 0;
  if path = nil then Exit;
  p := TGpPathObj(path);
  FillChar(cmd, SizeOf(cmd), 0);
  cmd.Verb := pvClose;
  p.AddCommand(cmd);
end;

function GdipFillPath(graphics: GpGraphics; brush: GpBrush; path: GpPath): GpStatus;
begin
  Result := -1;
  if (graphics = nil) or (brush = nil) or (path = nil) then Exit;
  cairo_save(graphics);
  try
    ReplayPath(graphics, TGpPathObj(path));
    SetBrushSource(graphics, TGpBrushObj(brush));
    cairo_fill(graphics);
    Result := 0;
  finally
    cairo_restore(graphics);
  end;
end;

function GdipDrawPath(graphics: GpGraphics; pen: GpPen; path: GpPath): GpStatus;
begin
  Result := -1;
  if (graphics = nil) or (pen = nil) or (path = nil) then Exit;
  cairo_save(graphics);
  try
    ReplayPath(graphics, TGpPathObj(path));
    SetPen(graphics, TGpPenObj(pen));
    cairo_stroke(graphics);
    Result := 0;
  finally
    cairo_restore(graphics);
  end;
end;

function GdipFillRectangle(graphics: GpGraphics; brush: GpBrush; x, y, width, height: Single): GpStatus;
begin
  Result := -1;
  if (graphics = nil) or (brush = nil) then Exit;
  cairo_save(graphics);
  try
    cairo_rectangle(graphics, x, y, width, height);
    SetBrushSource(graphics, TGpBrushObj(brush));
    cairo_fill(graphics);
    Result := 0;
  finally
    cairo_restore(graphics);
  end;
end;

function GdipDrawRectangle(graphics: GpGraphics; pen: GpPen; x, y, width, height: Single): GpStatus;
begin
  Result := -1;
  if (graphics = nil) or (pen = nil) then Exit;
  cairo_save(graphics);
  try
    cairo_rectangle(graphics, x, y, width, height);
    SetPen(graphics, TGpPenObj(pen));
    cairo_stroke(graphics);
    Result := 0;
  finally
    cairo_restore(graphics);
  end;
end;

procedure AddEllipsePath(cr: Pcairo_t; x, y, w, h: Single);
const
  K = 0.5522847498307936;
var
  cx, cy, rx, ry: Single;
begin
  cx := x + w / 2;
  cy := y + h / 2;
  rx := w / 2;
  ry := h / 2;
  cairo_move_to(cr, cx + rx, cy);
  cairo_curve_to(cr, cx + rx, cy - K * ry, cx + K * rx, cy - ry, cx, cy - ry);
  cairo_curve_to(cr, cx - K * rx, cy - ry, cx - rx, cy - K * ry, cx - rx, cy);
  cairo_curve_to(cr, cx - rx, cy + K * ry, cx - K * rx, cy + ry, cx, cy + ry);
  cairo_curve_to(cr, cx + K * rx, cy + ry, cx + rx, cy + K * ry, cx + rx, cy);
  cairo_close_path(cr);
end;

procedure AddArcPath(cr: Pcairo_t; x, y, w, h, startAngle, sweepAngle: Single; pie: Boolean);
var
  cx, cy, rx, ry, a: Single;
  steps, i: Integer;
begin
  cx := x + w / 2;
  cy := y + h / 2;
  rx := w / 2;
  ry := h / 2;
  steps := Max(2, Ceil(Abs(sweepAngle) / 2.0));
  a := startAngle * Pi / 180.0;
  if pie then
    cairo_move_to(cr, cx, cy)
  else
    cairo_move_to(cr, cx + rx * Cos(a), cy + ry * Sin(a));
  for i := 0 to steps do
  begin
    a := (startAngle + sweepAngle * i / steps) * Pi / 180.0;
    cairo_line_to(cr, cx + rx * Cos(a), cy + ry * Sin(a));
  end;
  if pie then cairo_close_path(cr);
end;

function GdipFillEllipse(graphics: GpGraphics; brush: GpBrush; x, y, width, height: Single): GpStatus;
begin
  Result := -1;
  if (graphics = nil) or (brush = nil) then Exit;
  cairo_save(graphics);
  try
    cairo_new_path(graphics);
    AddEllipsePath(graphics, x, y, width, height);
    SetBrushSource(graphics, TGpBrushObj(brush));
    cairo_fill(graphics);
    Result := 0;
  finally
    cairo_restore(graphics);
  end;
end;

function GdipDrawEllipse(graphics: GpGraphics; pen: GpPen; x, y, width, height: Single): GpStatus;
begin
  Result := -1;
  if (graphics = nil) or (pen = nil) then Exit;
  cairo_save(graphics);
  try
    cairo_new_path(graphics);
    AddEllipsePath(graphics, x, y, width, height);
    SetPen(graphics, TGpPenObj(pen));
    cairo_stroke(graphics);
    Result := 0;
  finally
    cairo_restore(graphics);
  end;
end;

function GdipFillPie(graphics: GpGraphics; brush: GpBrush; x, y, width, height, startAngle, sweepAngle: Single): GpStatus;
begin
  Result := -1;
  if (graphics = nil) or (brush = nil) then Exit;
  cairo_save(graphics);
  try
    cairo_new_path(graphics);
    AddArcPath(graphics, x, y, width, height, startAngle, sweepAngle, True);
    SetBrushSource(graphics, TGpBrushObj(brush));
    cairo_fill(graphics);
    Result := 0;
  finally
    cairo_restore(graphics);
  end;
end;

function GdipDrawArc(graphics: GpGraphics; pen: GpPen; x, y, width, height, startAngle, sweepAngle: Single): GpStatus;
begin
  Result := -1;
  if (graphics = nil) or (pen = nil) then Exit;
  cairo_save(graphics);
  try
    cairo_new_path(graphics);
    AddArcPath(graphics, x, y, width, height, startAngle, sweepAngle, False);
    SetPen(graphics, TGpPenObj(pen));
    cairo_stroke(graphics);
    Result := 0;
  finally
    cairo_restore(graphics);
  end;
end;

function GdipFillPolygon(graphics: GpGraphics; brush: GpBrush; points: PGpPointF; count: Integer; fillMode: Integer): GpStatus;
var
  i: Integer;
begin
  Result := -1;
  if (graphics = nil) or (brush = nil) or (points = nil) or (count < 3) then Exit;
  cairo_save(graphics);
  try
    cairo_new_path(graphics);
    cairo_move_to(graphics, points[0].X, points[0].Y);
    for i := 1 to count - 1 do
      cairo_line_to(graphics, points[i].X, points[i].Y);
    cairo_close_path(graphics);
    SetBrushSource(graphics, TGpBrushObj(brush));
    cairo_fill(graphics);
    Result := 0;
  finally
    cairo_restore(graphics);
  end;
end;

function GdipDrawLine(graphics: GpGraphics; pen: GpPen; x1, y1, x2, y2: Single): GpStatus;
begin
  Result := -1;
  if (graphics = nil) or (pen = nil) then Exit;
  cairo_save(graphics);
  try
    cairo_new_path(graphics);
    cairo_move_to(graphics, x1, y1);
    cairo_line_to(graphics, x2, y2);
    SetPen(graphics, TGpPenObj(pen));
    cairo_stroke(graphics);
    Result := 0;
  finally
    cairo_restore(graphics);
  end;
end;

function GdipCreatePathGradientFromPath(path: GpPath; out brush: GpBrush): GpStatus;
var
  b: TGpBrushObj;
  p: TGpPathObj;
begin
  Result := -1;
  if path = nil then Exit;
  p := TGpPathObj(path);
  b := TGpBrushObj.Create;
  b.Kind := gbRadial;
  b.Color1 := 0;
  b.Color2 := 0;
  if p.HasBounds then
  begin
    b.CX := p.Bounds.X + p.Bounds.Width / 2;
    b.CY := p.Bounds.Y + p.Bounds.Height / 2;
    b.Radius := Max(1.0, Max(p.Bounds.Width, p.Bounds.Height) / 2);
  end
  else
  begin
    b.CX := 0; b.CY := 0; b.Radius := 1;
  end;
  brush := b;
  Result := 0;
end;

function GdipSetPathGradientCenterColor(brush: GpBrush; color: ARGB): GpStatus;
begin
  Result := 0;
  if brush <> nil then TGpBrushObj(brush).Color1 := color;
end;

function GdipSetPathGradientSurroundColorsWithCount(brush: GpBrush; colors: PARGB; var count: Integer): GpStatus;
begin
  Result := 0;
  if (brush <> nil) and (colors <> nil) and (count > 0) then
    TGpBrushObj(brush).Color2 := colors^;
end;

function GdipSetPathGradientCenterPoint(brush: GpBrush; point: PGpPointF): GpStatus;
begin
  Result := 0;
  if (brush <> nil) and (point <> nil) then
  begin
    TGpBrushObj(brush).CX := point^.X;
    TGpBrushObj(brush).CY := point^.Y;
  end;
end;

{$ENDIF}

end.
