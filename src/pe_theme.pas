unit pe_theme;
{ Visual language, palette, font cache and GDI+ / GDI drawing helpers for PowerEyes-Lazarus. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Windows, LCLType, Graphics, SysUtils, Math, pe_gdiplus
{$IFNDEF MSWINDOWS}
  , cairo, pango, pangocairo, glib2
{$ENDIF};

type
  TThemePalette = record
    Bg, TopBar, TopBar2, Sidebar, Surface, Surface2, Input, InputDisabled, Hover, Selected,
    Border, BorderLight: TColor;
    Text, TextSoft, Dim, Muted, DisabledText: TColor;
    Accent, AccentFill, Accent2, AccentInk, Green, Amber, Red, DangerText, Violet, Pink,
    Orange, Blue: TColor;
    CardTop, CardBottom, DetailsCard, HeaderBar, ListSelected, ScrollTrack, ScrollThumb,
    ScrollThumbHover, DisabledFill, DisabledBorder, SecondaryPressed, ButtonHoverBorder,
    ToggleOff, ToggleOffDisabled, ToggleKnob, ToggleKnobDisabled, BadgeBg, ChipBg,
    HeroGlow, RadarTop, RadarBottom, RadarBorder, RadarPlateCenter, RadarPlateEdge,
    RadarRing, RadarOuter, EmptyTile: TColor;
  end;

  TThemeFont = (pfBrand, pfH1, pfH2, pfBody, pfBodyStrong, pfButton, pfSmall, pfSmallStrong,
    pfTiny, pfTinyRegular, pfMono, pfMonoSmall, pfMonoBold, pfIcon, pfIconSmall, pfIconLarge);

  TTextStyle = set of (tsCenter, tsRight, tsVCenter, tsEllipsis, tsWordWrap, tsNoPrefix);

const
{$IFDEF MSWINDOWS}
  GLYPH_SEARCH = #$E721;
  GLYPH_DOWNLOAD = #$E896;
  GLYPH_COPY = #$E8C8;
  GLYPH_GLOBE = #$E774;
  GLYPH_PLAY = #$E768;
  GLYPH_STOP = #$E71A;
  GLYPH_REFRESH = #$E72C;
  GLYPH_CHEVRON_DOWN = #$E70D;
  GLYPH_CHEVRON_RIGHT = #$E76C;
  GLYPH_SETTINGS = #$E713;
  GLYPH_INFO = #$E946;
  GLYPH_CLOSE = #$E711;
  GLYPH_CHECK = #$E73E;
  GLYPH_WARNING = #$E7BA;
  GLYPH_ERROR = #$E783;
  GLYPH_LINK = #$E71B;
  GLYPH_LAPTOP = #$E7F8;
  GLYPH_PHONE = #$E8EA;
  GLYPH_MEDIA = #$E7F4;
  GLYPH_NETWORK = #$E968;
  GLYPH_HOME = #$E80F;
  GLYPH_UNKNOWN = #$E9CE;
  GLYPH_WIFI = #$E701;
  GLYPH_BLUETOOTH = #$E702;
  GLYPH_ETHERNET = #$E839;
  GLYPH_SHIELD = #$E83D;
  GLYPH_CLOCK = #$E823;
  GLYPH_RADAR = #$E954;
  GLYPH_LIST = #$E8FD;
  GLYPH_SIGNAL = #$E871;
  GLYPH_BRIGHTNESS = #$E706;
  GLYPH_MOON = #$E708;
{$ELSE}
  { The Segoe MDL2 Assets font is not available on Linux.  These Unicode
    symbols are available in common desktop symbol fonts and keep the same
    meaning in the interface. }
  GLYPH_SEARCH = '🔍';
  GLYPH_DOWNLOAD = '↓';
  GLYPH_COPY = '⧉';
  GLYPH_GLOBE = '⊕';
  GLYPH_PLAY = '▶';
  GLYPH_STOP = '■';
  GLYPH_REFRESH = '⟳';
  GLYPH_CHEVRON_DOWN = '▾';
  GLYPH_CHEVRON_RIGHT = '›';
  GLYPH_SETTINGS = '⚙';
  GLYPH_INFO = 'ℹ';
  GLYPH_CLOSE = '✕';
  GLYPH_CHECK = '✓';
  GLYPH_WARNING = '⚠';
  GLYPH_ERROR = '✕';
  GLYPH_LINK = '↗';
  GLYPH_LAPTOP = '▣';
  GLYPH_PHONE = '▯';
  GLYPH_MEDIA = '▶';
  GLYPH_NETWORK = '⬡';
  GLYPH_HOME = '⌂';
  GLYPH_UNKNOWN = '?';
  GLYPH_WIFI = '≋';
  GLYPH_BLUETOOTH = 'ᛒ';
  GLYPH_ETHERNET = '▤';
  GLYPH_SHIELD = '⛨';
  GLYPH_CLOCK = '◷';
  GLYPH_RADAR = '◎';
  GLYPH_LIST = '≡';
  GLYPH_SIGNAL = '▂';
  GLYPH_BRIGHTNESS = '☀';
  GLYPH_MOON = '☾';
{$ENDIF}
  PE_ROW_HEIGHT = 51;

var
  Pal: TThemePalette;
  ThemeIsDark: Boolean = True;
  ThemeDpi: Single = 1.0;

function S(logical: Single): Integer;
function SF(logical: Single): Single;
function Cl(r, g, b: Byte): TColor;
function ArgbOf(color: TColor; alpha: Byte = 255): ARGB;
function MixColor(a, b: TColor; t: Single): TColor;
function LightenColor(c: TColor; amount: Single): TColor;
function DarkenColor(c: TColor; amount: Single): TColor;
function AlphaColor(c: TColor; alpha: Byte): TColor;

procedure ThemeApply(dark: Boolean);
procedure ThemeSetDpi(value: Single);
function CategoryColor(const category: string): TColor;
function ReportCategoryColor(const category: string): TColor;
function CategoryGlyph(const category: string): string;

function ThemeFont(id: TThemeFont): HFONT;
function ThemeTextWidth(const text: UnicodeString; id: TThemeFont): Integer;
function ThemeTextWidthHdc(hdc: HDC; const text: UnicodeString; id: TThemeFont): Integer;
function ThemeFontHeight(id: TThemeFont): Integer;
function ThemeTextHeight(hdc: HDC; const text: UnicodeString; id: TThemeFont; width: Integer): Integer;
function ThemeDrawText(hdc: HDC; const text: UnicodeString; id: TThemeFont; color: TColor;
  x, y, w, h: Integer; style: TTextStyle): Integer;
function ThemeFit(const text: UnicodeString; maxWidth: Integer; id: TThemeFont): UnicodeString;
function ThemeSpacedText(hdc: HDC; const text: UnicodeString; id: TThemeFont; color: TColor;
  x, y, spacing: Single): Integer;

function RawGp(hdc: HDC): GpGraphics;
procedure EndGp(g: GpGraphics);
function GpSolidBrush(color: ARGB): GpBrush;
function GpPen(color: ARGB; width: Single): GpPen;
function MakeRoundPath(x, y, w, h, radius: Single): GpPath;
function MakeCornersPath(x, y, w, h, tl, tr, br, bl: Single): GpPath;
procedure GpFillRound(g: GpGraphics; color: TColor; x, y, w, h, radius: Single; alpha: Byte = 255);
procedure GpFillCorners(g: GpGraphics; color: TColor; x, y, w, h, tl, tr, br, bl: Single; alpha: Byte = 255);
procedure GpDrawRound(g: GpGraphics; color: TColor; x, y, w, h, radius, width: Single; alpha: Byte = 255);
procedure GpFillRoundVGrad(g: GpGraphics; cTop, cBottom: TColor; x, y, w, h, radius: Single; topAlpha: Byte = 255; bottomAlpha: Byte = 255);
procedure GpFillRoundHGrad(g: GpGraphics; cLeft, cRight: TColor; x, y, w, h, radius: Single);
procedure GpFillRoundAngleGrad(g: GpGraphics; c1, c2: TColor; x, y, w, h, radius, angle: Single);
procedure GpFillRect(g: GpGraphics; color: TColor; x, y, w, h: Single; alpha: Byte = 255);
procedure GpFillEllipse(g: GpGraphics; color: TColor; x, y, w, h: Single; alpha: Byte = 255);
procedure GpDrawEllipse(g: GpGraphics; color: TColor; x, y, w, h, width: Single; alpha: Byte = 255);
procedure GpDrawLine(g: GpGraphics; color: TColor; x1, y1, x2, y2, width: Single; alpha: Byte = 255);
procedure GpFillPie(g: GpGraphics; color: TColor; x, y, w, h, startAngle, sweepAngle: Single; alpha: Byte = 255);
procedure GpDrawArc(g: GpGraphics; color: TColor; x, y, w, h, startAngle, sweepAngle, width: Single; alpha: Byte = 255; roundCaps: Boolean = False);
procedure GpFillPolygon(g: GpGraphics; color: TColor; const pts: array of GpPointF; alpha: Byte = 255);
procedure GpFillEllipseRadial(g: GpGraphics; centerColor, edgeColor: TColor; x, y, w, h, cx, cy: Single; centerAlpha: Byte = 255; edgeAlpha: Byte = 255);
function EyePath(x, y, w, h: Single): GpPath;
procedure DrawLogo(g: GpGraphics; x, y, w, h: Single);
function GlyphTextForCategory(const category: string): string;

implementation

var
  MeasureDC: HDC = 0;
{$IFDEF MSWINDOWS}
  GdiplusToken: PtrUInt = 0;
  FontCache: array[TThemeFont] of HFONT;
  StartupInput: TGdiplusStartupInput;
  FontLoop: TThemeFont;
{$ELSE}
  FontDescCache: array[TThemeFont] of PPangoFontDescription;
  FontHeightCache: array[TThemeFont] of Integer;
  FontLoop: TThemeFont;
  MeasureSurface: Pcairo_surface_t = nil;
  MeasureCr: Pcairo_t = nil;
{$ENDIF}

function S(logical: Single): Integer;
begin
  Result := Round(logical * ThemeDpi);
end;

function SF(logical: Single): Single;
begin
  Result := logical * ThemeDpi;
end;

function Cl(r, g, b: Byte): TColor;
begin
  Result := TColor(r or (g shl 8) or (b shl 16));
end;

function ArgbOf(color: TColor; alpha: Byte): ARGB;
var
  r, g, b: Byte;
begin
  r := Byte(color and $FF);
  g := Byte((color shr 8) and $FF);
  b := Byte((color shr 16) and $FF);
  Result := (ARGB(alpha) shl 24) or (ARGB(r) shl 16) or (ARGB(g) shl 8) or ARGB(b);
end;

function MixColor(a, b: TColor; t: Single): TColor;
var
  r1, g1, b1, r2, g2, b2, r, g, bl: Integer;
begin
  if t < 0 then t := 0;
  if t > 1 then t := 1;
  r1 := a and $FF; g1 := (a shr 8) and $FF; b1 := (a shr 16) and $FF;
  r2 := b and $FF; g2 := (b shr 8) and $FF; b2 := (b shr 16) and $FF;
  r := Round(r1 + (r2 - r1) * t);
  g := Round(g1 + (g2 - g1) * t);
  bl := Round(b1 + (b2 - b1) * t);
  Result := Cl(r, g, bl);
end;

function LightenColor(c: TColor; amount: Single): TColor;
begin
  Result := MixColor(c, clWhite, amount);
end;

function DarkenColor(c: TColor; amount: Single): TColor;
begin
  Result := MixColor(c, clBlack, amount);
end;

function AlphaColor(c: TColor; alpha: Byte): TColor;
begin
  { TColor has no alpha channel; retained for API symmetry. }
  Result := c;
end;

procedure ThemeApply(dark: Boolean);
begin
  ThemeIsDark := dark;
  if dark then
  begin
    Pal.Bg := Cl(8, 13, 21);
    Pal.TopBar := Cl(10, 16, 26);
    Pal.TopBar2 := Cl(11, 20, 32);
    Pal.Sidebar := Cl(11, 18, 29);
    Pal.Surface := Cl(13, 22, 35);
    Pal.Surface2 := Cl(16, 27, 43);
    Pal.Input := Cl(9, 17, 28);
    Pal.InputDisabled := Cl(12, 21, 34);
    Pal.Hover := Cl(19, 33, 52);
    Pal.Selected := Cl(18, 45, 58);
    Pal.Border := Cl(27, 42, 61);
    Pal.BorderLight := Cl(40, 61, 86);

    Pal.Text := Cl(233, 242, 252);
    Pal.TextSoft := Cl(190, 204, 223);
    Pal.Dim := Cl(132, 151, 177);
    Pal.Muted := Cl(93, 112, 138);
    Pal.DisabledText := Cl(95, 114, 140);

    Pal.Accent := Cl(48, 227, 197);
    Pal.AccentFill := Cl(48, 227, 197);
    Pal.Accent2 := Cl(52, 168, 255);
    Pal.AccentInk := Cl(4, 24, 27);
    Pal.Green := Cl(61, 220, 151);
    Pal.Amber := Cl(255, 184, 92);
    Pal.Red := Cl(255, 107, 122);
    Pal.DangerText := Cl(255, 146, 156);
    Pal.Violet := Cl(167, 139, 250);
    Pal.Pink := Cl(244, 114, 182);
    Pal.Orange := Cl(251, 146, 60);
    Pal.Blue := Cl(96, 165, 250);

    Pal.CardTop := Cl(14, 25, 40);
    Pal.CardBottom := Cl(11, 20, 33);
    Pal.DetailsCard := Cl(13, 23, 37);
    Pal.HeaderBar := Cl(10, 18, 30);
    Pal.ListSelected := Cl(18, 44, 58);
    Pal.ScrollTrack := Cl(19, 34, 53);
    Pal.ScrollThumb := Cl(62, 91, 122);
    Pal.ScrollThumbHover := Cl(132, 151, 177);
    Pal.DisabledFill := Cl(22, 35, 53);
    Pal.DisabledBorder := Cl(35, 53, 77);
    Pal.SecondaryPressed := Cl(13, 26, 43);
    Pal.ButtonHoverBorder := Cl(70, 100, 130);
    Pal.ToggleOff := Cl(34, 52, 75);
    Pal.ToggleOffDisabled := Cl(24, 38, 56);
    Pal.ToggleKnob := Cl(247, 252, 255);
    Pal.ToggleKnobDisabled := Cl(120, 138, 160);
    Pal.BadgeBg := Cl(9, 19, 32);
    Pal.ChipBg := Cl(15, 25, 40);
    Pal.HeroGlow := Cl(28, 50, 72);
    Pal.RadarTop := Cl(14, 27, 43);
    Pal.RadarBottom := Cl(9, 18, 30);
    Pal.RadarBorder := Cl(28, 51, 74);
    Pal.RadarPlateCenter := Cl(17, 50, 65);
    Pal.RadarPlateEdge := Cl(7, 17, 29);
    Pal.RadarRing := Cl(35, 67, 88);
    Pal.RadarOuter := Cl(48, 91, 116);
    Pal.EmptyTile := Cl(18, 33, 52);
  end
  else
  begin
    Pal.Bg := Cl(242, 245, 249);
    Pal.TopBar := Cl(255, 255, 255);
    Pal.TopBar2 := Cl(248, 250, 252);
    Pal.Sidebar := Cl(255, 255, 255);
    Pal.Surface := Cl(255, 255, 255);
    Pal.Surface2 := Cl(247, 249, 252);
    Pal.Input := Cl(255, 255, 255);
    Pal.InputDisabled := Cl(243, 246, 250);
    Pal.Hover := Cl(234, 241, 247);
    Pal.Selected := Cl(223, 244, 240);
    Pal.Border := Cl(220, 228, 237);
    Pal.BorderLight := Cl(192, 205, 220);

    Pal.Text := Cl(15, 27, 45);
    Pal.TextSoft := Cl(51, 65, 85);
    Pal.Dim := Cl(90, 107, 129);
    Pal.Muted := Cl(138, 153, 173);
    Pal.DisabledText := Cl(148, 163, 184);

    Pal.Accent := Cl(11, 143, 123);
    Pal.AccentFill := Cl(18, 184, 160);
    Pal.Accent2 := Cl(30, 143, 224);
    Pal.AccentInk := Cl(255, 255, 255);
    Pal.Green := Cl(14, 159, 110);
    Pal.Amber := Cl(183, 110, 0);
    Pal.Red := Cl(209, 67, 91);
    Pal.DangerText := Cl(190, 45, 67);
    Pal.Violet := Cl(109, 79, 216);
    Pal.Pink := Cl(201, 59, 130);
    Pal.Orange := Cl(194, 104, 10);
    Pal.Blue := Cl(37, 99, 235);

    Pal.CardTop := Cl(255, 255, 255);
    Pal.CardBottom := Cl(250, 252, 254);
    Pal.DetailsCard := Cl(255, 255, 255);
    Pal.HeaderBar := Cl(247, 249, 252);
    Pal.ListSelected := Cl(228, 246, 241);
    Pal.ScrollTrack := Cl(238, 242, 246);
    Pal.ScrollThumb := Cl(198, 210, 223);
    Pal.ScrollThumbHover := Cl(143, 161, 181);
    Pal.DisabledFill := Cl(241, 245, 249);
    Pal.DisabledBorder := Cl(224, 232, 240);
    Pal.SecondaryPressed := Cl(221, 232, 240);
    Pal.ButtonHoverBorder := Cl(155, 176, 196);
    Pal.ToggleOff := Cl(203, 213, 225);
    Pal.ToggleOffDisabled := Cl(228, 234, 241);
    Pal.ToggleKnob := Cl(255, 255, 255);
    Pal.ToggleKnobDisabled := Cl(244, 247, 250);
    Pal.BadgeBg := Cl(244, 248, 251);
    Pal.ChipBg := Cl(255, 255, 255);
    Pal.HeroGlow := Cl(223, 244, 240);
    Pal.RadarTop := Cl(255, 255, 255);
    Pal.RadarBottom := Cl(244, 248, 252);
    Pal.RadarBorder := Cl(216, 226, 236);
    Pal.RadarPlateCenter := Cl(226, 246, 242);
    Pal.RadarPlateEdge := Cl(246, 251, 252);
    Pal.RadarRing := Cl(201, 221, 228);
    Pal.RadarOuter := Cl(176, 205, 214);
    Pal.EmptyTile := Cl(232, 242, 249);
  end;
end;

procedure ThemeSetDpi(value: Single);
var
  i: TThemeFont;
begin
  if value < 1.0 then value := 1.0;
  ThemeDpi := value;
{$IFDEF MSWINDOWS}
  for i := Low(TThemeFont) to High(TThemeFont) do
    if FontCache[i] <> 0 then
    begin
      DeleteObject(FontCache[i]);
      FontCache[i] := 0;
    end;
{$ELSE}
  for i := Low(TThemeFont) to High(TThemeFont) do
  begin
    if FontDescCache[i] <> nil then
    begin
      pango_font_description_free(FontDescCache[i]);
      FontDescCache[i] := nil;
    end;
    FontHeightCache[i] := 0;
  end;
{$ENDIF}
end;

function CategoryColor(const category: string): TColor;
begin
  if category = 'Computers' then Result := Pal.Blue
  else if category = 'Mobile' then Result := Pal.Violet
  else if category = 'Media' then Result := Pal.Pink
  else if category = 'Network' then Result := Pal.Accent
  else if category = 'Smart Home' then Result := Pal.Amber
  else Result := Cl(148, 163, 184);
end;

function ReportCategoryColor(const category: string): TColor;
begin
  if category = 'Computers' then Result := Cl(96, 165, 250)
  else if category = 'Mobile' then Result := Cl(167, 139, 250)
  else if category = 'Media' then Result := Cl(244, 114, 182)
  else if category = 'Network' then Result := Cl(48, 227, 197)
  else if category = 'Smart Home' then Result := Cl(255, 184, 92)
  else Result := Cl(148, 163, 184);
end;

function CategoryGlyph(const category: string): string;
begin
  if category = 'Computers' then Result := GLYPH_LAPTOP
  else if category = 'Mobile' then Result := GLYPH_PHONE
  else if category = 'Media' then Result := GLYPH_MEDIA
  else if category = 'Network' then Result := GLYPH_NETWORK
  else if category = 'Smart Home' then Result := GLYPH_HOME
  else Result := GLYPH_UNKNOWN;
end;

function GlyphTextForCategory(const category: string): string;
begin
  Result := CategoryGlyph(category);
end;

{$IFDEF MSWINDOWS}
function ThemeFont(id: TThemeFont): HFONT;
var
  face: string;
  sizePt: Single;
  weight: Integer;
  h: Integer;
  uFace: UnicodeString;
begin
  if FontCache[id] = 0 then
  begin
    face := 'Segoe UI';
    sizePt := 9.25;
    weight := 400;
    case id of
      pfBrand: begin face := 'Segoe UI Semibold'; sizePt := 16.5; weight := 600; end;
      pfH1: begin face := 'Segoe UI Semibold'; sizePt := 14.5; weight := 600; end;
      pfH2: begin face := 'Segoe UI Semibold'; sizePt := 11.5; weight := 600; end;
      pfBody: begin sizePt := 9.25; weight := 400; end;
      pfBodyStrong: begin face := 'Segoe UI Semibold'; sizePt := 9.25; weight := 600; end;
      pfButton: begin face := 'Segoe UI Semibold'; sizePt := 9.75; weight := 600; end;
      pfSmall: begin sizePt := 8.25; weight := 400; end;
      pfSmallStrong: begin face := 'Segoe UI Semibold'; sizePt := 8.25; weight := 600; end;
      pfTiny: begin face := 'Segoe UI Semibold'; sizePt := 7.25; weight := 600; end;
      pfTinyRegular: begin sizePt := 7.25; weight := 400; end;
      pfMono: begin face := 'Consolas'; sizePt := 9; weight := 400; end;
      pfMonoSmall: begin face := 'Consolas'; sizePt := 8; weight := 400; end;
      pfMonoBold: begin face := 'Consolas'; sizePt := 9.25; weight := 700; end;
      pfIcon: begin face := 'Segoe MDL2 Assets'; sizePt := 9; weight := 400; end;
      pfIconSmall: begin face := 'Segoe MDL2 Assets'; sizePt := 8; weight := 400; end;
      pfIconLarge: begin face := 'Segoe MDL2 Assets'; sizePt := 14; weight := 400; end;
    end;
    h := -Round(sizePt * 96 / 72 * ThemeDpi);
    uFace := UTF8Decode(face);
    FontCache[id] := CreateFontW(h, 0, 0, 0, weight, 0, 0, 0, DEFAULT_CHARSET,
      OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, 5 {CLEARTYPE_QUALITY}, 0, PWideChar(uFace));
  end;
  Result := FontCache[id];
end;

function ThemeTextWidthHdc(hdc: HDC; const text: UnicodeString; id: TThemeFont): Integer;
var
  u: UnicodeString;
  sz: TSize;
  old: HFONT;
begin
  Result := 0;
  if text = '' then Exit;
  old := SelectObject(hdc, ThemeFont(id));
  GetTextExtentPoint32W(hdc, PWideChar(text), Length(text), sz);
  SelectObject(hdc, old);
  Result := sz.cx;
end;

function ThemeTextWidth(const text: UnicodeString; id: TThemeFont): Integer;
begin
  Result := ThemeTextWidthHdc(MeasureDC, text, id);
end;

function ThemeFontHeight(id: TThemeFont): Integer;
var
  u: UnicodeString;
  sz: TSize;
  old: HFONT;
begin
  u := 'Ag';
  old := SelectObject(MeasureDC, ThemeFont(id));
  GetTextExtentPoint32W(MeasureDC, PWideChar(u), Length(u), sz);
  SelectObject(MeasureDC, old);
  Result := sz.cy;
end;

function ThemeTextHeight(hdc: HDC; const text: UnicodeString; id: TThemeFont; width: Integer): Integer;
var
  u: UnicodeString;
  r: TRect;
  old: HFONT;
  flags: Cardinal;
begin
  Result := 0;
  if text = '' then Exit;
  r.Left := 0; r.Top := 0; r.Right := Max(1, width); r.Bottom := 0;
  flags := DT_WORDBREAK or DT_NOPREFIX or DT_CALCRECT;
  old := SelectObject(hdc, ThemeFont(id));
  DrawTextW(hdc, PWideChar(text), Length(text), r, flags);
  SelectObject(hdc, old);
  Result := r.Bottom - r.Top;
end;

function ThemeDrawText(hdc: HDC; const text: UnicodeString; id: TThemeFont; color: TColor;
  x, y, w, h: Integer; style: TTextStyle): Integer;
var
  u: UnicodeString;
  r: TRect;
  old: HFONT;
  oldBk: Integer;
  oldColor: TColorRef;
  flags: Cardinal;
begin
  Result := 0;
  if (text = '') or (w <= 0) or (h <= 0) then Exit;
  r.Left := x; r.Top := y; r.Right := x + w; r.Bottom := y + h;
  flags := DT_NOPREFIX;
  if tsCenter in style then flags := flags or DT_CENTER
  else if tsRight in style then flags := flags or DT_RIGHT
  else flags := flags or DT_LEFT;
  if tsWordWrap in style then
    flags := flags or DT_WORDBREAK
  else
    flags := flags or DT_SINGLELINE;
  if tsVCenter in style then flags := flags or DT_VCENTER;
  if (tsEllipsis in style) and not (tsWordWrap in style) then flags := flags or DT_END_ELLIPSIS;
  old := SelectObject(hdc, ThemeFont(id));
  oldBk := SetBkMode(hdc, TRANSPARENT);
  oldColor := SetTextColor(hdc, ColorToRGB(color));
  Result := DrawTextW(hdc, PWideChar(text), Length(text), r, flags);
  SetTextColor(hdc, oldColor);
  SetBkMode(hdc, oldBk);
  SelectObject(hdc, old);
end;

function ThemeFit(const text: UnicodeString; maxWidth: Integer; id: TThemeFont): UnicodeString;
var
  u, t: UnicodeString;
  n: Integer;
begin
  if text = '' then Exit('');
  u := text;
  if ThemeTextWidth(u, id) <= maxWidth then Exit(u);
  n := Length(u);
  while n > 1 do
  begin
    t := Copy(u, 1, n) + '…';
    if ThemeTextWidth(t, id) <= maxWidth then Exit(t);
    Dec(n);
  end;
  Result := '…';
end;

function ThemeSpacedText(hdc: HDC; const text: UnicodeString; id: TThemeFont; color: TColor;
  x, y, spacing: Single): Integer;
var
  u: UnicodeString;
  i, n, cx: Integer;
  old: HFONT;
  oldBk: Integer;
  oldColor: TColorRef;
  sz: TSize;
  ch: UnicodeString;
begin
  u := text;
  old := SelectObject(hdc, ThemeFont(id));
  oldBk := SetBkMode(hdc, TRANSPARENT);
  oldColor := SetTextColor(hdc, ColorToRGB(color));
  cx := Round(x);
  for i := 1 to Length(u) do
  begin
    ch := u[i];
    ExtTextOutW(hdc, cx, Round(y), 0, nil, PWideChar(ch), 1, nil);
    GetTextExtentPoint32W(hdc, PWideChar(ch), 1, sz);
    cx := cx + sz.cx + Round(spacing);
  end;
  SetTextColor(hdc, oldColor);
  SetBkMode(hdc, oldBk);
  SelectObject(hdc, old);
  n := cx;
  Result := n;
end;
{$ELSE}
procedure pango_layout_set_ellipsize(layout: PPangoLayout; ellipsize: TPangoEllipsizeMode); cdecl; external 'libpango-1.0.so.0' name 'pango_layout_set_ellipsize';

function ThemeFontDesc(id: TThemeFont): PPangoFontDescription;
var
  face: string;
  sizePt, sizePx: Single;
  weight: Integer;
begin
  if FontDescCache[id] = nil then
  begin
    face := 'Noto Sans';
    sizePt := 9.25;
    weight := 400;
    case id of
      pfBrand: begin face := 'Noto Sans'; sizePt := 16.5; weight := 600; end;
      pfH1: begin face := 'Noto Sans'; sizePt := 14.5; weight := 600; end;
      pfH2: begin face := 'Noto Sans'; sizePt := 11.5; weight := 600; end;
      pfBody: begin sizePt := 9.25; weight := 400; end;
      pfBodyStrong: begin face := 'Noto Sans'; sizePt := 9.25; weight := 600; end;
      pfButton: begin face := 'Noto Sans'; sizePt := 9.75; weight := 600; end;
      pfSmall: begin sizePt := 8.25; weight := 400; end;
      pfSmallStrong: begin face := 'Noto Sans'; sizePt := 8.25; weight := 600; end;
      pfTiny: begin face := 'Noto Sans'; sizePt := 7.25; weight := 600; end;
      pfTinyRegular: begin sizePt := 7.25; weight := 400; end;
      pfMono: begin face := 'DejaVu Sans Mono'; sizePt := 9; weight := 400; end;
      pfMonoSmall: begin face := 'DejaVu Sans Mono'; sizePt := 8; weight := 400; end;
      pfMonoBold: begin face := 'DejaVu Sans Mono'; sizePt := 9.25; weight := 700; end;
      pfIcon: begin face := 'Noto Sans Symbols 2'; sizePt := 9; weight := 400; end;
      pfIconSmall: begin face := 'Noto Sans Symbols 2'; sizePt := 8; weight := 400; end;
      pfIconLarge: begin face := 'Noto Sans Symbols 2'; sizePt := 14; weight := 400; end;
    end;
    sizePx := sizePt * 96 / 72 * ThemeDpi;
    FontDescCache[id] := pango_font_description_new;
    pango_font_description_set_family(FontDescCache[id], PAnsiChar(face));
    pango_font_description_set_weight(FontDescCache[id], weight);
    pango_font_description_set_absolute_size(FontDescCache[id], sizePx * PANGO_SCALE);
    FontHeightCache[id] := 0;
  end;
  Result := FontDescCache[id];
end;

function ThemeFont(id: TThemeFont): HFONT;
begin
  { Fonts are handled by Pango on Linux; this remains for API compatibility. }
  Result := 0;
end;

function MeasureGraphics: Pcairo_t;
begin
  if MeasureCr = nil then
  begin
    MeasureSurface := cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 1, 1);
    MeasureCr := cairo_create(MeasureSurface);
  end;
  Result := MeasureCr;
end;

procedure SetCairoColor(cr: Pcairo_t; color: TColor);
var
  c: ARGB;
begin
  c := ArgbOf(color);
  cairo_set_source_rgba(cr,
    Byte((c shr 16) and $FF) / 255.0,
    Byte((c shr 8) and $FF) / 255.0,
    Byte(c and $FF) / 255.0,
    Byte((c shr 24) and $FF) / 255.0);
end;

function NewTextLayout(cr: Pcairo_t; const text: UnicodeString; id: TThemeFont): PPangoLayout;
var
  utf8: UTF8String;
begin
  Result := pango_cairo_create_layout(cr);
  pango_layout_set_font_description(Result, ThemeFontDesc(id));
  utf8 := UTF8Encode(text);
  pango_layout_set_text(Result, PAnsiChar(utf8), Length(utf8));
end;

function ThemeTextWidthHdc(hdc: HDC; const text: UnicodeString; id: TThemeFont): Integer;
var
  layout: PPangoLayout;
  w, h: LongInt;
begin
  Result := 0;
  if text = '' then Exit;
  layout := NewTextLayout(MeasureGraphics, text, id);
  try
    pango_layout_get_pixel_size(layout, @w, @h);
    Result := w;
  finally
    g_object_unref(layout);
  end;
end;

function ThemeTextWidth(const text: UnicodeString; id: TThemeFont): Integer;
begin
  Result := ThemeTextWidthHdc(0, text, id);
end;

function ThemeFontHeight(id: TThemeFont): Integer;
var
  layout: PPangoLayout;
  w, h: LongInt;
begin
  if FontHeightCache[id] > 0 then Exit(FontHeightCache[id]);
  layout := NewTextLayout(MeasureGraphics, 'Ag', id);
  try
    pango_layout_get_pixel_size(layout, @w, @h);
    FontHeightCache[id] := h;
    Result := h;
  finally
    g_object_unref(layout);
  end;
end;

function ThemeTextHeight(hdc: HDC; const text: UnicodeString; id: TThemeFont; width: Integer): Integer;
var
  layout: PPangoLayout;
  w, h: LongInt;
begin
  Result := 0;
  if text = '' then Exit;
  layout := NewTextLayout(MeasureGraphics, text, id);
  try
    pango_layout_set_width(layout, Max(1, width) * PANGO_SCALE);
    pango_layout_set_wrap(layout, PANGO_WRAP_WORD_CHAR);
    pango_layout_get_pixel_size(layout, @w, @h);
    Result := h;
  finally
    g_object_unref(layout);
  end;
end;

function ThemeDrawText(hdc: HDC; const text: UnicodeString; id: TThemeFont; color: TColor;
  x, y, w, h: Integer; style: TTextStyle): Integer;
var
  g: GpGraphics;
  layout: PPangoLayout;
  tw, th, drawX, drawY: LongInt;
  hasWidth: Boolean;
begin
  Result := 0;
  if (text = '') or (w <= 0) or (h <= 0) then Exit;
  g := nil;
  if GdipCreateFromHDC(hdc, g) <> 0 then Exit;
  cairo_save(g);
  try
    cairo_rectangle(g, x, y, w, h);
    cairo_clip(g);
    layout := NewTextLayout(g, text, id);
    try
      hasWidth := False;
      if tsWordWrap in style then
      begin
        pango_layout_set_width(layout, w * PANGO_SCALE);
        pango_layout_set_wrap(layout, PANGO_WRAP_WORD_CHAR);
        hasWidth := True;
      end
      else if tsEllipsis in style then
      begin
        pango_layout_set_width(layout, w * PANGO_SCALE);
        pango_layout_set_ellipsize(layout, PANGO_ELLIPSIZE_END);
        pango_layout_set_single_paragraph_mode(layout, True);
        hasWidth := True;
      end;
      if hasWidth then
      begin
        if tsCenter in style then pango_layout_set_alignment(layout, PANGO_ALIGN_CENTER)
        else if tsRight in style then pango_layout_set_alignment(layout, PANGO_ALIGN_RIGHT)
        else pango_layout_set_alignment(layout, PANGO_ALIGN_LEFT);
      end;
      pango_layout_get_pixel_size(layout, @tw, @th);
      drawX := x;
      if not hasWidth then
      begin
        if tsCenter in style then drawX := x + (w - tw) div 2
        else if tsRight in style then drawX := x + w - tw;
      end;
      if tsVCenter in style then drawY := y + (h - th) div 2 else drawY := y;
      cairo_move_to(g, drawX, drawY);
      SetCairoColor(g, color);
      pango_cairo_show_layout(g, layout);
      Result := th;
    finally
      g_object_unref(layout);
    end;
  finally
    cairo_restore(g);
  end;
end;

function ThemeFit(const text: UnicodeString; maxWidth: Integer; id: TThemeFont): UnicodeString;
var
  u, t: UnicodeString;
  n: Integer;
begin
  if text = '' then Exit('');
  u := text;
  if ThemeTextWidth(u, id) <= maxWidth then Exit(u);
  n := Length(u);
  while n > 1 do
  begin
    t := Copy(u, 1, n) + '…';
    if ThemeTextWidth(t, id) <= maxWidth then Exit(t);
    Dec(n);
  end;
  Result := '…';
end;

function ThemeSpacedText(hdc: HDC; const text: UnicodeString; id: TThemeFont; color: TColor;
  x, y, spacing: Single): Integer;
var
  g: GpGraphics;
  layout: PPangoLayout;
  u, ch: UnicodeString;
  i, cx, tw, th: LongInt;
begin
  Result := Round(x);
  if text = '' then Exit;
  g := nil;
  if GdipCreateFromHDC(hdc, g) <> 0 then Exit;
  cairo_save(g);
  try
    SetCairoColor(g, color);
    u := text;
    cx := Round(x);
    for i := 1 to Length(u) do
    begin
      ch := u[i];
      layout := NewTextLayout(g, ch, id);
      try
        pango_layout_get_pixel_size(layout, @tw, @th);
        cairo_move_to(g, cx, y);
        pango_cairo_show_layout(g, layout);
        cx := cx + tw + Round(spacing);
      finally
        g_object_unref(layout);
      end;
    end;
    Result := cx;
  finally
    cairo_restore(g);
  end;
end;
{$ENDIF}

{ ------------------------------------------------------------------- GDI+ }

function RawGp(hdc: HDC): GpGraphics;
begin
  Result := nil;
  if GdipCreateFromHDC(hdc, Result) <> 0 then Result := nil;
  if Result <> nil then
  begin
    GdipSetSmoothingMode(Result, SmoothingModeAntiAlias);
    GdipSetPixelOffsetMode(Result, PixelOffsetModeHighQuality);
  end;
end;

procedure EndGp(g: GpGraphics);
begin
  if g <> nil then GdipDeleteGraphics(g);
end;

function GpSolidBrush(color: ARGB): GpBrush;
begin
  Result := nil;
  GdipCreateSolidFill(color, Result);
end;

function GpPen(color: ARGB; width: Single): GpPen;
begin
  Result := nil;
  if width < 0.5 then width := 0.5;
  GdipCreatePen1(color, width, UnitWorld, Result);
end;

function MakeRoundPath(x, y, w, h, radius: Single): GpPath;
var
  r: Single;
begin
  Result := nil;
  GdipCreatePath(FillModeAlternate, Result);
  if Result = nil then Exit;
  r := radius;
  if r > w / 2 then r := w / 2;
  if r > h / 2 then r := h / 2;
  if r <= 0.01 then
  begin
    GdipAddPathRectangle(Result, x, y, w, h);
    Exit;
  end;
  GdipAddPathArc(Result, x, y, r * 2, r * 2, 180, 90);
  GdipAddPathArc(Result, x + w - r * 2, y, r * 2, r * 2, 270, 90);
  GdipAddPathArc(Result, x + w - r * 2, y + h - r * 2, r * 2, r * 2, 0, 90);
  GdipAddPathArc(Result, x, y + h - r * 2, r * 2, r * 2, 90, 90);
  GdipClosePathFigure(Result);
end;

function MakeCornersPath(x, y, w, h, tl, tr, br, bl: Single): GpPath;
var
  p: Single;
begin
  Result := nil;
  GdipCreatePath(FillModeAlternate, Result);
  if Result = nil then Exit;
  p := x + tl;
  GdipAddPathLine(Result, p, y, x + w - tr, y);
  if tr > 0 then GdipAddPathArc(Result, x + w - 2 * tr, y, 2 * tr, 2 * tr, 270, 90);
  GdipAddPathLine(Result, x + w, y + tr, x + w, y + h - br);
  if br > 0 then GdipAddPathArc(Result, x + w - 2 * br, y + h - 2 * br, 2 * br, 2 * br, 0, 90);
  GdipAddPathLine(Result, x + w - br, y + h, x + bl, y + h);
  if bl > 0 then GdipAddPathArc(Result, x, y + h - 2 * bl, 2 * bl, 2 * bl, 90, 90);
  GdipAddPathLine(Result, x, y + h - bl, x, y + tl);
  if tl > 0 then GdipAddPathArc(Result, x, y, 2 * tl, 2 * tl, 180, 90);
  GdipClosePathFigure(Result);
end;

procedure GpFillRound(g: GpGraphics; color: TColor; x, y, w, h, radius: Single; alpha: Byte);
var
  path: GpPath;
  brush: GpBrush;
begin
  if (g = nil) or (w <= 0) or (h <= 0) then Exit;
  path := MakeRoundPath(x, y, w, h, radius);
  brush := GpSolidBrush(ArgbOf(color, alpha));
  GdipFillPath(g, brush, path);
  GdipDeleteBrush(brush);
  GdipDeletePath(path);
end;

procedure GpFillCorners(g: GpGraphics; color: TColor; x, y, w, h, tl, tr, br, bl: Single; alpha: Byte);
var
  path: GpPath;
  brush: GpBrush;
begin
  if (g = nil) or (w <= 0) or (h <= 0) then Exit;
  path := MakeCornersPath(x, y, w, h, tl, tr, br, bl);
  brush := GpSolidBrush(ArgbOf(color, alpha));
  GdipFillPath(g, brush, path);
  GdipDeleteBrush(brush);
  GdipDeletePath(path);
end;

procedure GpDrawRound(g: GpGraphics; color: TColor; x, y, w, h, radius, width: Single; alpha: Byte);
var
  path: GpPath;
  pen: GpPen;
begin
  if (g = nil) or (w <= 0) or (h <= 0) then Exit;
  path := MakeRoundPath(x, y, w, h, radius);
  pen := GpPen(ArgbOf(color, alpha), width);
  GdipDrawPath(g, pen, path);
  GdipDeletePen(pen);
  GdipDeletePath(path);
end;

procedure GpFillRoundVGrad(g: GpGraphics; cTop, cBottom: TColor; x, y, w, h, radius: Single; topAlpha: Byte; bottomAlpha: Byte);
var
  path: GpPath;
  brush: GpBrush;
  rect: GpRectF;
begin
  if (g = nil) or (w <= 0) or (h <= 0) then Exit;
  path := MakeRoundPath(x, y, w, h, radius);
  rect.X := x; rect.Y := y; rect.Width := w; rect.Height := h;
  GdipCreateLineBrushFromRect(@rect, ArgbOf(cTop, topAlpha), ArgbOf(cBottom, bottomAlpha),
    LinearGradientModeVertical, WrapModeTile, brush);
  GdipFillPath(g, brush, path);
  GdipDeleteBrush(brush);
  GdipDeletePath(path);
end;

procedure GpFillRoundHGrad(g: GpGraphics; cLeft, cRight: TColor; x, y, w, h, radius: Single);
var
  path: GpPath;
  brush: GpBrush;
  rect: GpRectF;
begin
  if (g = nil) or (w <= 0) or (h <= 0) then Exit;
  path := MakeRoundPath(x, y, w, h, radius);
  rect.X := x; rect.Y := y; rect.Width := w; rect.Height := h;
  GdipCreateLineBrushFromRect(@rect, ArgbOf(cLeft), ArgbOf(cRight),
    LinearGradientModeHorizontal, WrapModeTile, brush);
  GdipFillPath(g, brush, path);
  GdipDeleteBrush(brush);
  GdipDeletePath(path);
end;

procedure GpFillRoundAngleGrad(g: GpGraphics; c1, c2: TColor; x, y, w, h, radius, angle: Single);
var
  path: GpPath;
  brush: GpBrush;
  rect: GpRectF;
begin
  if (g = nil) or (w <= 0) or (h <= 0) then Exit;
  path := MakeRoundPath(x, y, w, h, radius);
  rect.X := x; rect.Y := y; rect.Width := w; rect.Height := h;
  GdipCreateLineBrushFromRectWithAngle(@rect, ArgbOf(c1), ArgbOf(c2), angle, True, WrapModeTile, brush);
  GdipFillPath(g, brush, path);
  GdipDeleteBrush(brush);
  GdipDeletePath(path);
end;

procedure GpFillRect(g: GpGraphics; color: TColor; x, y, w, h: Single; alpha: Byte);
var
  brush: GpBrush;
begin
  if (g = nil) or (w <= 0) or (h <= 0) then Exit;
  brush := GpSolidBrush(ArgbOf(color, alpha));
  GdipFillRectangle(g, brush, x, y, w, h);
  GdipDeleteBrush(brush);
end;

procedure GpFillEllipse(g: GpGraphics; color: TColor; x, y, w, h: Single; alpha: Byte);
var
  brush: GpBrush;
begin
  if (g = nil) or (w <= 0) or (h <= 0) then Exit;
  brush := GpSolidBrush(ArgbOf(color, alpha));
  GdipFillEllipse(g, brush, x, y, w, h);
  GdipDeleteBrush(brush);
end;

procedure GpDrawEllipse(g: GpGraphics; color: TColor; x, y, w, h, width: Single; alpha: Byte);
var
  pen: GpPen;
begin
  if (g = nil) or (w <= 0) or (h <= 0) then Exit;
  pen := GpPen(ArgbOf(color, alpha), width);
  GdipDrawEllipse(g, pen, x, y, w, h);
  GdipDeletePen(pen);
end;

procedure GpDrawLine(g: GpGraphics; color: TColor; x1, y1, x2, y2, width: Single; alpha: Byte);
var
  pen: GpPen;
begin
  if g = nil then Exit;
  pen := GpPen(ArgbOf(color, alpha), width);
  GdipDrawLine(g, pen, x1, y1, x2, y2);
  GdipDeletePen(pen);
end;

procedure GpFillPie(g: GpGraphics; color: TColor; x, y, w, h, startAngle, sweepAngle: Single; alpha: Byte);
var
  brush: GpBrush;
begin
  if g = nil then Exit;
  brush := GpSolidBrush(ArgbOf(color, alpha));
  GdipFillPie(g, brush, x, y, w, h, startAngle, sweepAngle);
  GdipDeleteBrush(brush);
end;

procedure GpDrawArc(g: GpGraphics; color: TColor; x, y, w, h, startAngle, sweepAngle, width: Single; alpha: Byte; roundCaps: Boolean);
var
  pen: GpPen;
begin
  if g = nil then Exit;
  pen := GpPen(ArgbOf(color, alpha), width);
  if roundCaps then
  begin
    GdipSetPenStartCap(pen, LineCapRound);
    GdipSetPenEndCap(pen, LineCapRound);
  end;
  GdipDrawArc(g, pen, x, y, w, h, startAngle, sweepAngle);
  GdipDeletePen(pen);
end;

procedure GpFillPolygon(g: GpGraphics; color: TColor; const pts: array of GpPointF; alpha: Byte);
var
  brush: GpBrush;
begin
  if (g = nil) or (Length(pts) < 3) then Exit;
  brush := GpSolidBrush(ArgbOf(color, alpha));
  GdipFillPolygon(g, brush, @pts[0], Length(pts), FillModeAlternate);
  GdipDeleteBrush(brush);
end;

procedure GpFillEllipseRadial(g: GpGraphics; centerColor, edgeColor: TColor; x, y, w, h, cx, cy: Single; centerAlpha: Byte; edgeAlpha: Byte);
var
  path: GpPath;
  brush: GpBrush;
  col: ARGB;
  cnt: Integer;
  pt: GpPointF;
begin
  if (g = nil) or (w <= 0) or (h <= 0) then Exit;
  path := nil;
  GdipCreatePath(FillModeAlternate, path);
  GdipAddPathEllipse(path, x, y, w, h);
  brush := nil;
  if GdipCreatePathGradientFromPath(path, brush) = 0 then
  begin
    GdipSetPathGradientCenterColor(brush, ArgbOf(centerColor, centerAlpha));
    col := ArgbOf(edgeColor, edgeAlpha);
    cnt := 1;
    GdipSetPathGradientSurroundColorsWithCount(brush, @col, cnt);
    pt.X := cx; pt.Y := cy;
    GdipSetPathGradientCenterPoint(brush, @pt);
    GdipFillPath(g, brush, path);
    GdipDeleteBrush(brush);
  end;
  GdipDeletePath(path);
end;

function EyePath(x, y, w, h: Single): GpPath;
var
  cx, cy: Single;
begin
  Result := nil;
  GdipCreatePath(FillModeAlternate, Result);
  cx := x + w / 2;
  cy := y + h / 2;
  GdipAddPathBezier(Result, x, cy, x + w * 0.20, y + h * 0.04, x + w * 0.38, y, cx, y);
  GdipAddPathBezier(Result, cx, y, x + w * 0.62, y, x + w * 0.80, y + h * 0.04, x + w, cy);
  GdipAddPathBezier(Result, x + w, cy, x + w * 0.80, y + h * 0.96, x + w * 0.62, y + h, cx, y + h);
  GdipAddPathBezier(Result, cx, y + h, x + w * 0.38, y + h, x + w * 0.20, y + h * 0.96, x, cy);
  GdipClosePathFigure(Result);
end;

procedure DrawLogo(g: GpGraphics; x, y, w, h: Single);
var
  eye: GpPath;
  brush: GpBrush;
  pen: GpPen;
  cx, cy, irisR, pupilR: Single;
begin
  if (g = nil) or (w <= 0) or (h <= 0) then Exit;
  GpFillRoundAngleGrad(g, Pal.Accent, Pal.Accent2, x, y, w, h, w * 0.28, 35);
  eye := EyePath(x + w * 0.15, y + h * 0.27, w * 0.70, h * 0.46);
  brush := GpSolidBrush(ArgbOf(Cl(6, 25, 34)));
  GdipFillPath(g, brush, eye);
  GdipDeleteBrush(brush);
  GdipDeletePath(eye);
  cx := x + w / 2;
  cy := y + h / 2;
  irisR := w * 0.145;
  GpFillEllipse(g, clWhite, cx - irisR, cy - irisR, irisR * 2, irisR * 2, 235);
  pupilR := irisR * 0.50;
  GpFillEllipse(g, Cl(7, 27, 44), cx - pupilR, cy - pupilR, pupilR * 2, pupilR * 2);
  GpFillEllipse(g, clWhite, cx - irisR * 0.55, cy - irisR * 0.62, irisR * 0.42, irisR * 0.42, 210);
  { subtle tile highlight border }
  pen := GpPen(ArgbOf(clWhite, 24), 1.0);
  GdipDrawEllipse(g, pen, cx - irisR, cy - irisR, irisR * 2, irisR * 2);
  GdipDeletePen(pen);
end;

initialization
{$IFDEF MSWINDOWS}
  FillChar(FontCache, SizeOf(FontCache), 0);
  MeasureDC := CreateCompatibleDC(0);
  ThemeDpi := 1.0;
  ThemeApply(True);
  StartupInput.GdiplusVersion := 1;
  StartupInput.DebugEventCallback := nil;
  StartupInput.SuppressBackgroundThread := False;
  StartupInput.SuppressExternalCodecs := False;
  if GdiplusStartup(GdiplusToken, @StartupInput, nil) <> 0 then
    GdiplusToken := 0;
{$ELSE}
  FillChar(FontDescCache, SizeOf(FontDescCache), 0);
  FillChar(FontHeightCache, SizeOf(FontHeightCache), 0);
  ThemeDpi := 1.0;
  ThemeApply(True);
{$ENDIF}

finalization
{$IFDEF MSWINDOWS}
  if MeasureDC <> 0 then DeleteDC(MeasureDC);
  for FontLoop := Low(TThemeFont) to High(TThemeFont) do
    if FontCache[FontLoop] <> 0 then DeleteObject(FontCache[FontLoop]);
  if GdiplusToken <> 0 then GdiplusShutdown(GdiplusToken);
{$ELSE}
  for FontLoop := Low(TThemeFont) to High(TThemeFont) do
    if FontDescCache[FontLoop] <> nil then
    begin
      pango_font_description_free(FontDescCache[FontLoop]);
      FontDescCache[FontLoop] := nil;
    end;
  if MeasureCr <> nil then cairo_destroy(MeasureCr);
  if MeasureSurface <> nil then cairo_surface_destroy(MeasureSurface);
{$ENDIF}

end.
