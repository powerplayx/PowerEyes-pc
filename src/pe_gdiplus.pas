unit pe_gdiplus;
{ Minimal GDI+ flat-API bindings used for anti-aliased drawing in PowerEyes-Lazarus. }

{$mode objfpc}{$H+}

interface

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

implementation

end.
