unit pe_controls;
{ Custom-drawn Lazarus controls used by the PowerEyes main window. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, LCLType, Windows,
  pe_types, pe_theme, pe_gdiplus;

type
  TButtonStyle = (bsPrimary, bsSecondary, bsDanger, bsGhost);
  TTopTone = (ttGreen, ttAccent, ttAmber, ttRed, ttDim);
  TViewTabEvent = procedure(Sender: TObject; index: Integer) of object;

  TPEButton = class(TCustomControl)
  private
    FButtonStyle: TButtonStyle;
    FGlyph: string;
    FText: string;
    FHover, FPressed: Boolean;
    procedure SetButtonStyle(value: TButtonStyle);
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetLabel(const AText, AGlyph: string);
    property ButtonStyle: TButtonStyle read FButtonStyle write SetButtonStyle;
    property GlyphText: string read FGlyph write FGlyph;
    property CaptionText: string read FText write FText;
  end;

  TPEToggleSwitch = class(TCustomControl)
  private
    FChecked: Boolean;
    FKnob: Single;
    FHover: Boolean;
    FTimer: TTimer;
    FLabel: string;
    procedure SetChecked(value: Boolean);
    procedure StartAnim;
    procedure AnimTick(Sender: TObject);
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure Click; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent; const ALabel: string; AChecked: Boolean);
    property Checked: Boolean read FChecked write SetChecked;
    property LabelText: string read FLabel write FLabel;
  end;

  TPEInputBox = class(TCustomControl)
  private
    FEditor: TEdit;
    FCueText: string;
    FGlyph: string;
    FHover: Boolean;
    FInvalid: Boolean;
    FOnValueChanged: TNotifyEvent;
    FOnEnterPressed: TNotifyEvent;
    FOnEscape: TNotifyEvent;
    procedure EditorChange(Sender: TObject);
    procedure EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditorEnter(Sender: TObject);
    procedure EditorExit(Sender: TObject);
    procedure EditorMouseEnter(Sender: TObject);
    procedure EditorMouseLeave(Sender: TObject);
    procedure LayoutEditor;
    procedure UpdateEditorColors;
    procedure SetCueText(const value: string);
    procedure SetGlyphText(const value: string);
    procedure SetInvalid(value: Boolean);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure SetEnabled(Value: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetEditorFont(const family: string; sizePt: Integer);
    procedure ApplyTheme;
    procedure SelectAll;
    property Editor: TEdit read FEditor;
    function GetValue: string;
    procedure SetValue(const value: string);
    property Value: string read GetValue write SetValue;
    property CueText: string read FCueText write SetCueText;
    property GlyphText: string read FGlyph write SetGlyphText;
    property Invalid: Boolean read FInvalid write SetInvalid;
    property OnValueChanged: TNotifyEvent read FOnValueChanged write FOnValueChanged;
    property OnEnterPressed: TNotifyEvent read FOnEnterPressed write FOnEnterPressed;
    property OnEscape: TNotifyEvent read FOnEscape write FOnEscape;
  end;

  TPopupItem = class
  public
    Text: string;
    Glyph: string;
    Id: Integer;
    Enabled: Boolean;
    IsSeparator: Boolean;
    Accent: Boolean;
    Checked: Boolean;
    constructor Create(const AText, AGlyph: string; AEnabled: Boolean = True;
      AAccent: Boolean = False; AChecked: Boolean = False; AId: Integer = -1);
  end;

  TPopupItemList = class(TList)
  public
    function AddItem(const AText, AGlyph: string; AEnabled: Boolean = True;
      AAccent: Boolean = False; AChecked: Boolean = False; AId: Integer = -1): TPopupItem;
    procedure AddSeparator;
    destructor Destroy; override;
  end;

  TPEPopupMenu = class(TForm)
  private
    FItems: TList;
    FHover: Integer;
    FItemH, FSepH, FPadY, FPadX: Integer;
    FSelectedIndex: Integer;
    FModalDone: Boolean;
    procedure BuildLayout;
    procedure FormPaint(Sender: TObject);
    procedure FormMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure FormMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormDeactivate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    function HitTest(X, Y: Integer): Integer;
  public
    constructor CreatePopup(AOwner: TComponent; AItems: TList; AWidth: Integer; const ScreenPoint: TPoint);
    property SelectedIndex: Integer read FSelectedIndex;
    class function ShowAt(AItems: TList; AWidth: Integer; const ScreenPoint: TPoint): Integer;
  end;

  TPEDropdownBox = class(TCustomControl)
  private
    FItems: TStringList;
    FSelectedIndex: Integer;
    FHover: Boolean;
    FOpen: Boolean;
    FGlyph: string;
    FOnSelect: TNotifyEvent;
    procedure OpenMenu;
    procedure SetGlyphText(const value: string);
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure SetEnabled(Value: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetItems(values: TStrings; index: Integer);
    procedure SetSelectedIndexSilent(index: Integer);
    function SelectedIndex: Integer;
    function SelectedText: string;
    property GlyphText: string read FGlyph write SetGlyphText;
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
  end;

  TPEFilterChips = class(TCustomControl)
  private
    FCounts: array[0..6] of Integer;
    FSelected: Integer;
    FHover: Integer;
    FChipRects: array of TRect;
    FCompact: Boolean;
    FOnChanged: TNotifyEvent;
    procedure BuildLayout;
  protected
    procedure Paint; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetCounts(const counts: array of Integer);
    procedure SetSelectedIndexSilent(index: Integer);
    function SelectedIndex: Integer;
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

  TRadarBlip = record
    Key: string;
    Category: string;
    IsGateway: Boolean;
    IsLocal: Boolean;
  end;

  TPERadar = class(TCustomControl)
  private
    FTimer: TTimer;
    FAngle: Single;
    FPulseTime: Single;
    FScanning: Boolean;
    FPercent: Integer;
    FBlips: array of TRadarBlip;
    FCaption: string;
    FSubCaption: string;
    procedure TimerTick(Sender: TObject);
    procedure PaintCaption(dc: HDC; g: GpGraphics);
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetState(isScanning: Boolean; progress: Integer; const title, sub: string; devices: TList);
    procedure SetCaption(const title, sub: string);
    procedure ApplyTheme;
  end;

  TTopBar = class(TCustomControl)
  private
    FTimer: TTimer;
    FStatusText: string;
    FStatusTone: TTopTone;
    FScanning: Boolean;
    FPulse: Boolean;
    FAboutHover, FThemeHover: Boolean;
    FAboutRect, FThemeRect: TRect;
    FInventoryTabRect, FWifiTabRect, FBluetoothTabRect: TRect;
    FViewIndex, FTabHover: Integer;
    FOnAboutClicked, FOnThemeClicked: TNotifyEvent;
    FOnViewChanged: TViewTabEvent;
    procedure TimerTick(Sender: TObject);
    procedure SetStatusText(const value: string);
    procedure SetStatusTone(value: TTopTone);
  protected
    procedure Paint; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetStatus(const AStatus: string; tone: TTopTone; isScanning: Boolean);
    procedure ApplyTheme;
    procedure SetViewIndex(value: Integer);
    property OnAboutClicked: TNotifyEvent read FOnAboutClicked write FOnAboutClicked;
    property OnThemeClicked: TNotifyEvent read FOnThemeClicked write FOnThemeClicked;
    property OnViewChanged: TViewTabEvent read FOnViewChanged write FOnViewChanged;
    property ViewIndex: Integer read FViewIndex;
  end;

  TSidebarPanel = class(TCustomControl)
  private
    FAdapterBox: TPEDropdownBox;
    FRangeBox: TPEInputBox;
    FScanButton: TPEButton;
    FDeepToggle, FNamesToggle, FUpnpToggle, FLocalToggle: TPEToggleSwitch;
    FRadar: TPERadar;
    FHintText: string;
    FHintIsError: Boolean;
    FYSection, FYAdapterLabel, FYRangeLabel, FYHint, FYDivider, FYOptions, FYFooter: Integer;
    FInitialized: Boolean;
    procedure LayoutChildren;
    procedure SetHintText(const value: string; isError: Boolean);
  protected
    procedure Paint; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure ApplyTheme;
    procedure SetScanningState(scanning, stopping: Boolean);
    procedure SetHint(const value: string; isError: Boolean = False);
    property AdapterBox: TPEDropdownBox read FAdapterBox;
    property RangeBox: TPEInputBox read FRangeBox;
    property ScanButton: TPEButton read FScanButton;
    property DeepToggle: TPEToggleSwitch read FDeepToggle;
    property NamesToggle: TPEToggleSwitch read FNamesToggle;
    property UpnpToggle: TPEToggleSwitch read FUpnpToggle;
    property LocalToggle: TPEToggleSwitch read FLocalToggle;
    property Radar: TPERadar read FRadar;
  end;

procedure ApplyDarkTitleBar(hwnd: HWND; dark: Boolean);

implementation

uses
  Math;

{$IFDEF MSWINDOWS}
function DwmSetWindowAttribute(hwnd: HWND; dwAttribute: DWORD; pvAttribute: Pointer; cbAttribute: DWORD): HRESULT; stdcall; external 'dwmapi.dll' name 'DwmSetWindowAttribute';

procedure ApplyDarkTitleBar(hwnd: HWND; dark: Boolean);
var
  enabled: Integer;
begin
  if hwnd = 0 then Exit;
  try
    if dark then enabled := 1 else enabled := 0;
    if DwmSetWindowAttribute(hwnd, 20, @enabled, SizeOf(enabled)) <> 0 then
      DwmSetWindowAttribute(hwnd, 19, @enabled, SizeOf(enabled));
    SetWindowPos(hwnd, 0, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or
      SWP_NOACTIVATE or SWP_FRAMECHANGED);
  except
    { Title bar theming is cosmetic. }
  end;
end;
{$ELSE}
procedure ApplyDarkTitleBar(hwnd: HWND; dark: Boolean);
begin
  { Window decorations are owned by the desktop environment on Linux. }
end;
{$ENDIF}

function RectsIntersect(const a: TRect; X, Y: Integer): Boolean;
begin
  Result := (X >= a.Left) and (X < a.Right) and (Y >= a.Top) and (Y < a.Bottom);
end;

function MakeRect(l, t, r, b: Integer): TRect;
begin
  Result.Left := l;
  Result.Top := t;
  Result.Right := r;
  Result.Bottom := b;
end;

function ClampInt(v, lo, hi: Integer): Integer;
begin
  if v < lo then Result := lo
  else if v > hi then Result := hi
  else Result := v;
end;

function IfThenBool(cond, a, b: Boolean): Boolean;
begin
  if cond then Result := a else Result := b;
end;

function IfThenByte(cond: Boolean; a, b: Byte): Byte;
begin
  if cond then Result := a else Result := b;
end;

function IfThenInt(cond: Boolean; a, b: Integer): Integer;
begin
  if cond then Result := a else Result := b;
end;

function IfThenFloat(cond: Boolean; a, b: Single): Single;
begin
  if cond then Result := a else Result := b;
end;

{ ------------------------------------------------------------------ TPEButton }

constructor TPEButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csClickEvents];
  DoubleBuffered := True;
  TabStop := True;
  Cursor := crHandPoint;
  FButtonStyle := bsSecondary;
  FText := '';
  FGlyph := '';
  Color := Pal.Bg;
  Height := S(34);
  Width := S(92);
end;

procedure TPEButton.SetButtonStyle(value: TButtonStyle);
begin
  if FButtonStyle = value then Exit;
  FButtonStyle := value;
  Invalidate;
end;

procedure TPEButton.SetLabel(const AText, AGlyph: string);
begin
  FText := AText;
  FGlyph := AGlyph;
  Invalidate;
end;

procedure TPEButton.Paint;
var
  dc: HDC;
  g: GpGraphics;
  x, y, w, h, r: Single;
  c1, c2, textColor: TColor;
  tw, gw, gap, total, tx: Integer;
  fillAlpha: Byte;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Color, 0, 0, Width, Height);
    x := S(1); y := S(1); w := Width - S(2); h := Height - S(2);
    r := Min(S(10), h / 2 - S(1));
    if r < 1 then r := 1;
    textColor := Pal.Text;
    if not Enabled then
    begin
      GpFillRound(g, Pal.DisabledFill, x, y, w, h, r);
      GpDrawRound(g, Pal.DisabledBorder, x, y, w, h, r, SF(1));
      textColor := Pal.DisabledText;
    end
    else if FButtonStyle = bsPrimary then
    begin
      c1 := Pal.AccentFill; c2 := Pal.Accent2;
      if FPressed then
      begin
        c1 := DarkenColor(c1, 0.15); c2 := DarkenColor(c2, 0.15);
      end
      else if FHover then
      begin
        c1 := LightenColor(c1, 0.12); c2 := LightenColor(c2, 0.12);
      end;
      GpFillRoundAngleGrad(g, c1, c2, x, y, w, h, r, 20);
      if FHover and Enabled then
        GpDrawRound(g, clWhite, x, y, w, h, r, SF(1), 60);
      textColor := Pal.AccentInk;
    end
    else if FButtonStyle = bsDanger then
    begin
      if FPressed then fillAlpha := 60
      else if FHover then fillAlpha := 42
      else fillAlpha := 26;
      GpFillRound(g, Pal.Red, x, y, w, h, r, fillAlpha);
      if FHover then GpDrawRound(g, Pal.Red, x, y, w, h, r, SF(1), 190)
      else GpDrawRound(g, Pal.Red, x, y, w, h, r, SF(1), 120);
      textColor := Pal.DangerText;
    end
    else if FButtonStyle = bsGhost then
    begin
      if FPressed then GpFillRound(g, Pal.Selected, x, y, w, h, r)
      else if FHover then GpFillRound(g, Pal.Hover, x, y, w, h, r);
      if FHover then textColor := Pal.Text else textColor := Pal.TextSoft;
    end
    else
    begin
      if FPressed then GpFillRound(g, Pal.SecondaryPressed, x, y, w, h, r)
      else if FHover then GpFillRound(g, Pal.Hover, x, y, w, h, r)
      else GpFillRound(g, Pal.Surface2, x, y, w, h, r);
      if FHover then GpDrawRound(g, Pal.ButtonHoverBorder, x, y, w, h, r, SF(1))
      else GpDrawRound(g, Pal.BorderLight, x, y, w, h, r, SF(1));
      textColor := Pal.Text;
    end;
    if (Focused and Enabled and (FButtonStyle in [bsPrimary, bsSecondary])) then
      GpDrawRound(g, Pal.Accent, x + 2, y + 2, w - 4, h - 4, Max(1, r - 2), SF(1), 150);

    tw := ThemeTextWidth(FText, pfButton);
    if FGlyph <> '' then gw := ThemeTextWidth(FGlyph, pfIcon) else gw := 0;
    if FGlyph <> '' then gap := S(8) else gap := 0;
    total := gw + gap + tw;
    tx := Round((Width - total) / 2);
    if FGlyph <> '' then
    begin
      ThemeDrawText(dc, FGlyph, pfIcon, textColor, tx, 0, gw + S(4), Height, [tsVCenter]);
      tx := tx + gw + gap;
    end;
    ThemeDrawText(dc, FText, pfButton, textColor, tx, 0, tw + S(6), Height, [tsVCenter]);
  finally
    EndGp(g);
  end;
end;

procedure TPEButton.MouseEnter;
begin
  FHover := True;
  Invalidate;
  inherited MouseEnter;
end;

procedure TPEButton.MouseLeave;
begin
  FHover := False;
  FPressed := False;
  Invalidate;
  inherited MouseLeave;
end;

procedure TPEButton.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if (Button = mbLeft) and Enabled then
  begin
    FPressed := True;
    if CanFocus then SetFocus;
    Invalidate;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TPEButton.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if FPressed then
  begin
    FPressed := False;
    Invalidate;
  end;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TPEButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if Enabled and ((Key = VK_SPACE) or (Key = VK_RETURN)) then
  begin
    Click;
    Key := 0;
  end;
  inherited KeyDown(Key, Shift);
end;

{ ------------------------------------------------------------ TPEToggleSwitch }

constructor TPEToggleSwitch.Create(AOwner: TComponent; const ALabel: string; AChecked: Boolean);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csClickEvents];
  DoubleBuffered := True;
  TabStop := True;
  Cursor := crHandPoint;
  FLabel := ALabel;
  FChecked := AChecked;
  if AChecked then FKnob := 1 else FKnob := 0;
  Color := Pal.Sidebar;
  Width := S(200);
  Height := S(27);
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 15;
  FTimer.Enabled := False;
  FTimer.OnTimer := @AnimTick;
end;

procedure TPEToggleSwitch.SetChecked(value: Boolean);
begin
  if FChecked = value then Exit;
  FChecked := value;
  StartAnim;
  Invalidate;
end;

procedure TPEToggleSwitch.StartAnim;
begin
  if FTimer <> nil then FTimer.Enabled := True;
end;

procedure TPEToggleSwitch.AnimTick(Sender: TObject);
var
  target, diff: Single;
begin
  if FChecked then target := 1 else target := 0;
  diff := target - FKnob;
  if Abs(diff) <= 0.16 then
  begin
    FKnob := target;
    FTimer.Enabled := False;
  end
  else if diff > 0 then FKnob := FKnob + 0.16
  else FKnob := FKnob - 0.16;
  Invalidate;
end;

procedure TPEToggleSwitch.Click;
begin
  if not Enabled then Exit;
  FChecked := not FChecked;
  StartAnim;
  Invalidate;
  inherited Click;
end;

procedure TPEToggleSwitch.Paint;
var
  dc: HDC;
  g: GpGraphics;
  sw, sh, sx, sy, d, kx, ky: Single;
  trackOff, trackOn, track, knobColor: TColor;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Color, 0, 0, Width, Height);
    sw := S(34); sh := S(18);
    sx := 0; sy := (Height - sh) / 2;
    if Enabled then trackOff := Pal.ToggleOff else trackOff := Pal.ToggleOffDisabled;
    if Enabled then trackOn := Pal.AccentFill else trackOn := MixColor(Pal.AccentFill, Pal.Sidebar, 0.7);
    track := MixColor(trackOff, trackOn, FKnob);
    GpFillRound(g, track, sx, sy, sw, sh, sh / 2);
    if FHover and Enabled then
      GpDrawRound(g, Pal.Accent, sx, sy, sw, sh, sh / 2, SF(1), 110);
    d := S(14);
    kx := sx + SF(2) + (sw - SF(4) - d) * FKnob;
    ky := sy + (sh - d) / 2;
    if Enabled then knobColor := Pal.ToggleKnob else knobColor := Pal.ToggleKnobDisabled;
    GpFillEllipse(g, clBlack, kx + SF(1), ky + SF(1.5), d, d, 50);
    GpFillEllipse(g, knobColor, kx, ky, d, d);
    if Enabled then ThemeDrawText(dc, FLabel, pfBody, Pal.Text, S(44), 0, Width - S(44), Height,
      [tsVCenter, tsEllipsis])
    else
      ThemeDrawText(dc, FLabel, pfBody, Pal.Muted, S(44), 0, Width - S(44), Height,
        [tsVCenter, tsEllipsis]);
  finally
    EndGp(g);
  end;
end;

procedure TPEToggleSwitch.MouseEnter;
begin
  FHover := True;
  Invalidate;
  inherited MouseEnter;
end;

procedure TPEToggleSwitch.MouseLeave;
begin
  FHover := False;
  Invalidate;
  inherited MouseLeave;
end;

procedure TPEToggleSwitch.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if Enabled and (Key = VK_SPACE) then
  begin
    Click;
    Key := 0;
  end;
  inherited KeyDown(Key, Shift);
end;

{ --------------------------------------------------------------- TPEInputBox }

constructor TPEInputBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := False;
  Cursor := crIBeam;
  Color := Pal.Sidebar;
  FCueText := '';
  FGlyph := '';
  Height := S(36);
  Width := S(200);
  FEditor := TEdit.Create(Self);
  FEditor.Parent := Self;
  FEditor.BorderStyle := bsNone;
  FEditor.AutoSize := False;
  FEditor.Font.Name := 'Segoe UI';
  FEditor.Font.Size := 9;
  FEditor.TextHint := '';
  FEditor.OnChange := @EditorChange;
  FEditor.OnKeyDown := @EditorKeyDown;
  FEditor.OnEnter := @EditorEnter;
  FEditor.OnExit := @EditorExit;
  FEditor.OnMouseEnter := @EditorMouseEnter;
  FEditor.OnMouseLeave := @EditorMouseLeave;
  UpdateEditorColors;
  LayoutEditor;
end;

procedure TPEInputBox.UpdateEditorColors;
begin
  if FEditor = nil then Exit;
  if Enabled then
  begin
    FEditor.Color := Pal.Input;
    FEditor.Font.Color := Pal.Text;
  end
  else
  begin
    FEditor.Color := Pal.InputDisabled;
    FEditor.Font.Color := Pal.DisabledText;
  end;
  FEditor.Enabled := Enabled;
end;

procedure TPEInputBox.LayoutEditor;
var
  leftPos, rightPos, editH: Integer;
begin
  if FEditor = nil then Exit;
  if FGlyph = '' then leftPos := S(12) else leftPos := S(33);
  rightPos := S(10);
  editH := S(21);
  FEditor.SetBounds(leftPos, (Height - editH) div 2, Max(S(10), Width - leftPos - rightPos), editH);
end;

procedure TPEInputBox.Resize;
begin
  inherited Resize;
  LayoutEditor;
end;

procedure TPEInputBox.SetEnabled(Value: Boolean);
begin
  inherited SetEnabled(Value);
  UpdateEditorColors;
  Invalidate;
end;

procedure TPEInputBox.SetCueText(const value: string);
begin
  FCueText := value;
  if FEditor <> nil then FEditor.TextHint := value;
end;

procedure TPEInputBox.SetGlyphText(const value: string);
begin
  FGlyph := value;
  LayoutEditor;
  Invalidate;
end;

procedure TPEInputBox.SetInvalid(value: Boolean);
begin
  if FInvalid = value then Exit;
  FInvalid := value;
  Invalidate;
end;

procedure TPEInputBox.SetEditorFont(const family: string; sizePt: Integer);
begin
  FEditor.Font.Name := family;
  FEditor.Font.Size := sizePt;
  LayoutEditor;
end;

function TPEInputBox.GetValue: string;
begin
  Result := FEditor.Text;
end;

procedure TPEInputBox.SetValue(const value: string);
begin
  if FEditor.Text <> value then FEditor.Text := value;
end;

procedure TPEInputBox.SelectAll;
begin
  FEditor.SelectAll;
end;

procedure TPEInputBox.ApplyTheme;
begin
  UpdateEditorColors;
  Invalidate;
end;

procedure TPEInputBox.EditorChange(Sender: TObject);
begin
  if Assigned(FOnValueChanged) then FOnValueChanged(Self);
end;

procedure TPEInputBox.EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    if Assigned(FOnEnterPressed) then
    begin
      FOnEnterPressed(Self);
      Key := 0;
    end;
  end
  else if Key = VK_ESCAPE then
  begin
    if Assigned(FOnEscape) then
    begin
      FOnEscape(Self);
      Key := 0;
    end;
  end;
end;

procedure TPEInputBox.EditorEnter(Sender: TObject);
begin
  Invalidate;
end;

procedure TPEInputBox.EditorExit(Sender: TObject);
begin
  Invalidate;
end;

procedure TPEInputBox.EditorMouseEnter(Sender: TObject);
begin
  FHover := True;
  Invalidate;
end;

procedure TPEInputBox.EditorMouseLeave(Sender: TObject);
begin
  FHover := False;
  Invalidate;
end;

procedure TPEInputBox.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Enabled and (Button = mbLeft) and (FEditor <> nil) then
  begin
    FEditor.SetFocus;
    FEditor.SelStart := Length(FEditor.Text);
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TPEInputBox.MouseEnter;
begin
  FHover := True;
  Invalidate;
  inherited MouseEnter;
end;

procedure TPEInputBox.MouseLeave;
begin
  FHover := False;
  Invalidate;
  inherited MouseLeave;
end;

procedure TPEInputBox.Paint;
var
  dc: HDC;
  g: GpGraphics;
  x, y, w, h, r: Single;
  borderColor, fillColor: TColor;
  glyphW: Integer;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Color, 0, 0, Width, Height);
    x := S(1); y := S(1); w := Width - S(2); h := Height - S(2);
    r := S(10);
    if Enabled then fillColor := Pal.Input else fillColor := Pal.InputDisabled;
    if FInvalid then borderColor := Pal.Red
    else if not Enabled then borderColor := Pal.DisabledBorder
    else if FEditor.Focused then borderColor := Pal.Accent
    else if FHover then borderColor := Pal.BorderLight
    else borderColor := Pal.Border;
    GpFillRound(g, fillColor, x, y, w, h, r);
    GpDrawRound(g, borderColor, x, y, w, h, r, SF(1));
    if FGlyph <> '' then
    begin
      if Enabled then
        ThemeDrawText(dc, FGlyph, pfIcon, Pal.Dim, S(11), 0, S(20), Height, [tsVCenter])
      else
        ThemeDrawText(dc, FGlyph, pfIcon, Pal.Muted, S(11), 0, S(20), Height, [tsVCenter]);
    end;
  finally
    EndGp(g);
  end;
end;

{ ------------------------------------------------------------------ popup }

constructor TPopupItem.Create(const AText, AGlyph: string; AEnabled: Boolean; AAccent, AChecked: Boolean; AId: Integer);
begin
  inherited Create;
  Text := AText;
  Glyph := AGlyph;
  Enabled := AEnabled;
  Accent := AAccent;
  Checked := AChecked;
  Id := AId;
  IsSeparator := False;
end;

function TPopupItemList.AddItem(const AText, AGlyph: string; AEnabled, AAccent, AChecked: Boolean;
  AId: Integer): TPopupItem;
begin
  Result := TPopupItem.Create(AText, AGlyph, AEnabled, AAccent, AChecked, AId);
  Add(Result);
end;

procedure TPopupItemList.AddSeparator;
var
  item: TPopupItem;
begin
  item := TPopupItem.Create('', '');
  item.IsSeparator := True;
  Add(item);
end;

destructor TPopupItemList.Destroy;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do TObject(Items[i]).Free;
  inherited Destroy;
end;

constructor TPEPopupMenu.CreatePopup(AOwner: TComponent; AItems: TList; AWidth: Integer; const ScreenPoint: TPoint);
var
  totalH, i, x, y: Integer;
  area: TRect;
  item: TPopupItem;
begin
  inherited CreateNew(AOwner);
  FItems := AItems;
  FItemH := S(32);
  FSepH := S(9);
  FPadY := S(6);
  FPadX := S(6);
  FHover := -1;
  FSelectedIndex := -1;
  FModalDone := False;
  BorderStyle := bsNone;
  ShowInTaskbar := stNever;
  FormStyle := fsStayOnTop;
  Position := poDesigned;
  Color := Pal.Surface2;
  KeyPreview := True;
  Width := AWidth;
  totalH := FPadY * 2;
  for i := 0 to AItems.Count - 1 do
  begin
    item := TPopupItem(AItems[i]);
    if item.IsSeparator then Inc(totalH, FSepH) else Inc(totalH, FItemH);
  end;
  Height := totalH;
  area := Screen.WorkAreaRect;
  x := ClampInt(ScreenPoint.X, area.Left, Max(area.Left, area.Right - Width));
  y := ClampInt(ScreenPoint.Y, area.Top, Max(area.Top, area.Bottom - Height));
  Left := x;
  Top := y;
  OnPaint := @FormPaint;
  OnMouseMove := @FormMouseMove;
  OnMouseDown := @FormMouseDown;
  OnKeyDown := @FormKeyDown;
  OnDeactivate := @FormDeactivate;
  OnShow := @FormShow;
end;

procedure TPEPopupMenu.FormShow(Sender: TObject);
begin
  SetFocus;
end;

procedure TPEPopupMenu.FormDeactivate(Sender: TObject);
begin
  if not FModalDone then
  begin
    FModalDone := True;
    Close;
  end;
end;

function TPEPopupMenu.HitTest(X, Y: Integer): Integer;
var
  i, yy, h: Integer;
  item: TPopupItem;
begin
  Result := -1;
  yy := FPadY;
  for i := 0 to FItems.Count - 1 do
  begin
    item := TPopupItem(FItems[i]);
    if item.IsSeparator then h := FSepH else h := FItemH;
    if (Y >= yy) and (Y < yy + h) then
    begin
      if item.IsSeparator or not item.Enabled then Exit(-1);
      Exit(i);
    end;
    Inc(yy, h);
  end;
end;

procedure TPEPopupMenu.BuildLayout;
begin
end;

procedure TPEPopupMenu.FormPaint(Sender: TObject);
var
  dc: HDC;
  g: GpGraphics;
  y, h, i, tx, glyphW, textW: Integer;
  item: TPopupItem;
  itemColor, textColor: TColor;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Pal.Surface2, 0, 0, Width, Height);
    GpDrawRound(g, Pal.BorderLight, 0.5, 0.5, Width - 1, Height - 1, S(9), SF(1));
    y := FPadY;
    for i := 0 to FItems.Count - 1 do
    begin
      item := TPopupItem(FItems[i]);
      if item.IsSeparator then
      begin
        h := FSepH;
        GpDrawLine(g, Pal.Border, FPadX + S(8), y + h / 2, Width - FPadX - S(8), y + h / 2, SF(1));
      end
      else
      begin
        h := FItemH;
        if (i = FHover) and item.Enabled then
          GpFillRound(g, Pal.Hover, FPadX, y, Width - FPadX * 2, h, S(6));
        if not item.Enabled then itemColor := Pal.Muted
        else if item.Accent then itemColor := Pal.Accent
        else if i = FHover then itemColor := Pal.Text
        else itemColor := Pal.TextSoft;
        tx := FPadX + S(10);
        if item.Checked then
        begin
          ThemeDrawText(dc, GLYPH_CHECK, pfIconSmall, Pal.Accent, FPadX + S(8), y, S(18), h, [tsVCenter]);
          tx := FPadX + S(30);
        end;
        if item.Glyph <> '' then
        begin
          glyphW := ThemeTextWidth(item.Glyph, pfIconSmall);
          ThemeDrawText(dc, item.Glyph, pfIconSmall, itemColor, tx, y, glyphW + S(4), h, [tsVCenter]);
          tx := tx + glyphW + S(9);
        end;
        textW := Width - FPadX - tx - S(10);
        textColor := itemColor;
        if item.Accent then
          ThemeDrawText(dc, ThemeFit(item.Text, textW, pfBodyStrong), pfBodyStrong, textColor, tx, y,
            textW, h, [tsVCenter])
        else
          ThemeDrawText(dc, ThemeFit(item.Text, textW, pfBody), pfBody, textColor, tx, y, textW, h,
            [tsVCenter]);
      end;
      Inc(y, h);
    end;
  finally
    EndGp(g);
  end;
end;

procedure TPEPopupMenu.FormMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  hit: Integer;
begin
  hit := HitTest(X, Y);
  if hit <> FHover then
  begin
    FHover := hit;
    Invalidate;
  end;
  if hit >= 0 then Cursor := crHandPoint else Cursor := crDefault;
end;

procedure TPEPopupMenu.FormMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  hit, i: Integer;
begin
  if Button = mbLeft then
  begin
    hit := HitTest(X, Y);
    if hit >= 0 then
    begin
      FSelectedIndex := hit;
      FModalDone := True;
      ModalResult := mrOk;
    end;
  end
  else if Button = mbRight then
  begin
    FModalDone := True;
    ModalResult := mrCancel;
  end;
end;

procedure TPEPopupMenu.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  n, step, nextIdx: Integer;
  item: TPopupItem;
begin
  if Key = VK_ESCAPE then
  begin
    FModalDone := True;
    ModalResult := mrCancel;
    Key := 0;
  end
  else if (Key = VK_DOWN) or (Key = VK_UP) then
  begin
    n := FItems.Count;
    if n > 0 then
    begin
      if Key = VK_DOWN then step := 1 else step := -1;
      nextIdx := FHover;
      repeat
        nextIdx := (nextIdx + step + n) mod n;
        item := TPopupItem(FItems[nextIdx]);
        if (not item.IsSeparator) and item.Enabled then
        begin
          FHover := nextIdx;
          Invalidate;
          Break;
        end;
      until nextIdx = FHover;
    end;
    Key := 0;
  end
  else if Key = VK_RETURN then
  begin
    if (FHover >= 0) and (FHover < FItems.Count) and not TPopupItem(FItems[FHover]).IsSeparator then
    begin
      FSelectedIndex := FHover;
      FModalDone := True;
      ModalResult := mrOk;
    end;
    Key := 0;
  end;
end;

class function TPEPopupMenu.ShowAt(AItems: TList; AWidth: Integer; const ScreenPoint: TPoint): Integer;
var
  f: TPEPopupMenu;
begin
  Result := -1;
  f := TPEPopupMenu.CreatePopup(Application, AItems, AWidth, ScreenPoint);
  try
    if f.ShowModal = mrOk then Result := f.FSelectedIndex else Result := -1;
  finally
    f.Free;
  end;
end;

{ ------------------------------------------------------------ TPEDropdownBox }

constructor TPEDropdownBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := True;
  Cursor := crHandPoint;
  FItems := TStringList.Create;
  FSelectedIndex := -1;
  Color := Pal.Sidebar;
  Height := S(36);
  Width := S(200);
  FGlyph := GLYPH_WIFI;
end;

destructor TPEDropdownBox.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TPEDropdownBox.SetGlyphText(const value: string);
begin
  FGlyph := value;
  Invalidate;
end;

procedure TPEDropdownBox.SetItems(values: TStrings; index: Integer);
begin
  FItems.Assign(values);
  if (index >= 0) and (index < FItems.Count) then FSelectedIndex := index
  else if FItems.Count > 0 then FSelectedIndex := 0
  else FSelectedIndex := -1;
  Invalidate;
end;

procedure TPEDropdownBox.SetSelectedIndexSilent(index: Integer);
begin
  if (index >= 0) and (index < FItems.Count) then
  begin
    FSelectedIndex := index;
    Invalidate;
  end;
end;

function TPEDropdownBox.SelectedIndex: Integer;
begin
  Result := FSelectedIndex;
end;

function TPEDropdownBox.SelectedText: string;
begin
  if (FSelectedIndex >= 0) and (FSelectedIndex < FItems.Count) then Result := FItems[FSelectedIndex]
  else Result := '';
end;

procedure TPEDropdownBox.OpenMenu;
var
  items: TPopupItemList;
  i, picked: Integer;
  pos: TPoint;
  anchor: TPoint;
begin
  if (not Enabled) or (FItems.Count = 0) then Exit;
  items := TPopupItemList.Create;
  try
    for i := 0 to FItems.Count - 1 do
      items.AddItem(FItems[i], '', True, False, i = FSelectedIndex, i);
    anchor.X := 0;
    anchor.Y := Height + S(4);
    pos := ClientToScreen(anchor);
    FOpen := True;
    Invalidate;
    picked := TPEPopupMenu.ShowAt(items, Width, pos);
    FOpen := False;
    Invalidate;
    if (picked >= 0) and (picked < FItems.Count) and (picked <> FSelectedIndex) then
    begin
      FSelectedIndex := picked;
      Invalidate;
      if Assigned(FOnSelect) then FOnSelect(Self);
    end;
  finally
    items.Free;
  end;
end;

procedure TPEDropdownBox.Paint;
var
  dc: HDC;
  g: GpGraphics;
  x, y, w, h, r: Single;
  fillColor, borderColor, textColor, glyphColor: TColor;
  labelText: string;
  textLeft, textW, cs: Integer;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Color, 0, 0, Width, Height);
    x := S(1); y := S(1); w := Width - S(2); h := Height - S(2);
    r := S(10);
    if not Enabled then fillColor := Pal.InputDisabled
    else if FHover or FOpen then fillColor := Pal.Hover
    else fillColor := Pal.Input;
    if not Enabled then borderColor := Pal.DisabledBorder
    else if Focused or FOpen then borderColor := Pal.Accent
    else if FHover then borderColor := Pal.BorderLight
    else borderColor := Pal.Border;
    GpFillRound(g, fillColor, x, y, w, h, r);
    GpDrawRound(g, borderColor, x, y, w, h, r, SF(1));
    textLeft := S(12);
    if FGlyph <> '' then
    begin
      if Enabled then glyphColor := Pal.Accent else glyphColor := Pal.Muted;
      ThemeDrawText(dc, FGlyph, pfIcon, glyphColor, S(11), 0, S(20), Height, [tsVCenter]);
      textLeft := S(36);
    end;
    if (FSelectedIndex >= 0) and (FSelectedIndex < FItems.Count) then
    begin
      labelText := FItems[FSelectedIndex];
      if Enabled then textColor := Pal.Text else textColor := Pal.DisabledText;
    end
    else
    begin
      labelText := 'No items';
      textColor := Pal.Muted;
    end;
    textW := Width - textLeft - S(28);
    ThemeDrawText(dc, ThemeFit(labelText, textW, pfBody), pfBody, textColor, textLeft, 0, textW,
      Height, [tsVCenter]);
    if Enabled then
      ThemeDrawText(dc, GLYPH_CHEVRON_DOWN, pfIconSmall, Pal.Dim, Width - S(24), 0, S(18), Height, [tsVCenter])
    else
      ThemeDrawText(dc, GLYPH_CHEVRON_DOWN, pfIconSmall, Pal.Muted, Width - S(24), 0, S(18), Height, [tsVCenter]);
  finally
    EndGp(g);
  end;
end;

procedure TPEDropdownBox.MouseEnter;
begin
  FHover := True;
  Invalidate;
  inherited MouseEnter;
end;

procedure TPEDropdownBox.MouseLeave;
begin
  FHover := False;
  Invalidate;
  inherited MouseLeave;
end;

procedure TPEDropdownBox.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if (Button = mbLeft) and Enabled then
  begin
    if CanFocus then SetFocus;
    OpenMenu;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TPEDropdownBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if Enabled and ((Key = VK_SPACE) or (Key = VK_DOWN) or (Key = VK_RETURN)) then
  begin
    OpenMenu;
    Key := 0;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TPEDropdownBox.SetEnabled(Value: Boolean);
begin
  inherited SetEnabled(Value);
  FHover := False;
  Invalidate;
end;

{ ------------------------------------------------------------- TPEFilterChips }

constructor TPEFilterChips.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := True;
  Cursor := crDefault;
  Color := Pal.Bg;
  Height := S(27);
  Width := S(600);
  FSelected := 0;
  FHover := -1;
  FillChar(FCounts, SizeOf(FCounts), 0);
end;

function ChipWidth(index: Integer; withCount: Boolean): Integer;
var
  w: Integer;
begin
  w := ThemeTextWidth(PE_CATEGORIES[index], pfSmallStrong) + S(22);
  if withCount then
    w := w + S(7) + ThemeTextWidth(IntToStr(0), pfSmallStrong) + S(0);
  Result := w;
end;

procedure TPEFilterChips.BuildLayout;
var
  i, gap, total, pad, x, w: Integer;
  withCount: Boolean;
  ts: Integer;
begin
  SetLength(FChipRects, 7);
  FCompact := False;
  gap := S(6);
  total := 0;
  for i := 0 to 6 do total := total + ThemeTextWidth(PE_CATEGORIES[i], pfSmallStrong) + S(22) + S(7) +
    ThemeTextWidth(IntToStr(FCounts[i]), pfSmallStrong);
  total := total + gap * 6;
  if total > Width - S(2) then
  begin
    FCompact := True;
    total := 0;
    for i := 0 to 6 do total := total + ThemeTextWidth(PE_CATEGORIES[i], pfSmallStrong) + S(22);
    total := total + gap * 6;
  end;
  pad := S(11);
  if total > Width - S(2) then
  begin
    pad := S(8);
    gap := S(4);
  end;
  x := 0;
  for i := 0 to 6 do
  begin
    ts := ThemeTextWidth(PE_CATEGORIES[i], pfSmallStrong);
    w := ts + pad * 2;
    if not FCompact then w := w + S(7) + ThemeTextWidth(IntToStr(FCounts[i]), pfSmallStrong);
    FChipRects[i] := MakeRect(x, 0, x + w, S(26));
    Inc(x, w + gap);
  end;
end;

procedure TPEFilterChips.SetCounts(const counts: array of Integer);
var
  i: Integer;
begin
  for i := 0 to 6 do
    if i < Length(counts) then FCounts[i] := counts[i] else FCounts[i] := 0;
  Invalidate;
end;

procedure TPEFilterChips.SetSelectedIndexSilent(index: Integer);
begin
  if (index >= 0) and (index <= 6) then
  begin
    FSelected := index;
    Invalidate;
  end;
end;

function TPEFilterChips.SelectedIndex: Integer;
begin
  Result := FSelected;
end;

procedure TPEFilterChips.Paint;
var
  dc: HDC;
  g: GpGraphics;
  i, tx, ty, cw: Integer;
  r: TRect;
  selected, hover: Boolean;
  fillColor, borderColor, textColor, countColor: TColor;
  tw: Integer;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Color, 0, 0, Width, Height);
    BuildLayout;
    for i := 0 to 6 do
    begin
      r := FChipRects[i];
      selected := i = FSelected;
      hover := i = FHover;
      if selected then
      begin
        fillColor := MixColor(Pal.Bg, Pal.Accent, 30 / 255);
        borderColor := MixColor(Pal.Bg, Pal.Accent, 150 / 255);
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
        fillColor := MixColor(Pal.Bg, Pal.Surface, 170 / 255);
        borderColor := Pal.Border;
        textColor := Pal.Dim;
      end;
      GpFillRound(g, fillColor, r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top, S(13));
      GpDrawRound(g, borderColor, r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top, S(13), SF(1));
      tw := ThemeTextWidth(PE_CATEGORIES[i], pfSmallStrong);
      tx := r.Left + S(11);
      ty := r.Top + (r.Bottom - r.Top - S(15)) div 2;
      ThemeDrawText(dc, PE_CATEGORIES[i], pfSmallStrong, textColor, tx, ty, tw + S(2), S(16), []);
      if not FCompact then
      begin
        tx := tx + tw + S(7);
        if selected then countColor := MixColor(Pal.Accent, Pal.Text, 0.15) else countColor := Pal.Muted;
        ThemeDrawText(dc, IntToStr(FCounts[i]), pfSmallStrong, countColor, tx, ty, S(30), S(16), []);
      end;
    end;
  finally
    EndGp(g);
  end;
end;

procedure TPEFilterChips.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  i, found: Integer;
begin
  found := -1;
  for i := 0 to 6 do
    if RectsIntersect(FChipRects[i], X, Y) then
    begin
      found := i;
      Break;
    end;
  if found <> FHover then
  begin
    FHover := found;
    Invalidate;
  end;
  if found >= 0 then Cursor := crHandPoint else Cursor := crDefault;
  inherited MouseMove(Shift, X, Y);
end;

procedure TPEFilterChips.MouseLeave;
begin
  if FHover <> -1 then
  begin
    FHover := -1;
    Invalidate;
  end;
  Cursor := crDefault;
  inherited MouseLeave;
end;

procedure TPEFilterChips.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
begin
  if Button = mbLeft then
  begin
    for i := 0 to 6 do
      if RectsIntersect(FChipRects[i], X, Y) then
      begin
        if CanFocus then SetFocus;
        if FSelected <> i then
        begin
          FSelected := i;
          Invalidate;
          if Assigned(FOnChanged) then FOnChanged(Self);
        end;
        Break;
      end;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TPEFilterChips.KeyDown(var Key: Word; Shift: TShiftState);
var
  next: Integer;
begin
  if (Key = VK_LEFT) or (Key = VK_RIGHT) then
  begin
    next := FSelected;
    if Key = VK_RIGHT then Inc(next) else Dec(next);
    if (next >= 0) and (next <= 6) then
    begin
      FSelected := next;
      Invalidate;
      if Assigned(FOnChanged) then FOnChanged(Self);
    end;
    Key := 0;
  end;
  inherited KeyDown(Key, Shift);
end;

{ ------------------------------------------------------------------ TPERadar }

function Hash01(const text: string; salt: Integer): Single;
var
  h, i: LongWord;
begin
  h := 2166136261;
  for i := 1 to Length(text) do
  begin
    h := h xor Ord(text[i]);
    h := LongWord(h * 16777619);
  end;
  h := h xor (LongWord(salt) * 2654435761);
  h := LongWord(h * 16777619);
  Result := (h and $FFFFFF) / 16777216.0;
end;

constructor TPERadar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  Color := Pal.Sidebar;
  FAngle := 215;
  FPulseTime := 0;
  FScanning := False;
  FPercent := 0;
  FCaption := 'Ready to scan';
  FSubCaption := '';
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 33;
  FTimer.Enabled := True;
  FTimer.OnTimer := @TimerTick;
end;

destructor TPERadar.Destroy;
begin
  FTimer.Enabled := False;
  inherited Destroy;
end;

procedure TPERadar.TimerTick(Sender: TObject);
begin
  if not Visible then Exit;
  if FScanning then FAngle := FAngle + 2.4 else FAngle := FAngle + 0.16;
  if FAngle >= 360 then FAngle := FAngle - 360;
  FPulseTime := FPulseTime + 0.035;
  Invalidate;
end;

procedure TPERadar.SetState(isScanning: Boolean; progress: Integer; const title, sub: string; devices: TList);
var
  i: Integer;
  d: TDeviceInfo;
  count: Integer;
begin
  FScanning := isScanning;
  if progress < 0 then FPercent := 0
  else if progress > 100 then FPercent := 100
  else FPercent := progress;
  FCaption := title;
  FSubCaption := sub;
  if devices <> nil then
  begin
    count := Min(devices.Count, 40);
    SetLength(FBlips, count);
    for i := 0 to count - 1 do
    begin
      d := TDeviceInfo(devices[i]);
      if d.MAC <> '' then FBlips[i].Key := d.MAC else FBlips[i].Key := d.IP;
      FBlips[i].Category := d.Category;
      FBlips[i].IsGateway := d.IsGateway;
      FBlips[i].IsLocal := d.IsLocal;
    end;
  end
  else
    SetLength(FBlips, 0);
  Invalidate;
end;

procedure TPERadar.SetCaption(const title, sub: string);
begin
  FCaption := title;
  FSubCaption := sub;
  Invalidate;
end;

procedure TPERadar.ApplyTheme;
begin
  Color := Pal.Sidebar;
  Invalidate;
end;

procedure TPERadar.PaintCaption(dc: HDC; g: GpGraphics);
var
  captionH, titleY: Integer;
begin
  captionH := S(46);
  titleY := Height - captionH + S(3);
  if FCaption <> '' then
    ThemeDrawText(dc, ThemeFit(FCaption, Width - S(28), pfBodyStrong), pfBodyStrong, Pal.Text,
      S(14), titleY, Width - S(28), S(21), [tsVCenter]);
  if FSubCaption <> '' then
    ThemeDrawText(dc, ThemeFit(FSubCaption, Width - S(28), pfSmall), pfSmall, Pal.Dim,
      S(14), Height - captionH + S(23), Width - S(28), S(18), [tsVCenter]);
end;

procedure TPERadar.Paint;
var
  dc: HDC;
  g: GpGraphics;
  captionH, areaH, diameter, radius, areaTop, areaBottom: Single;
  cx, cy, rr, sweep, a0, a1, ang, rad, bx, by, br, rf, theta, glow, dot, pulse: Single;
  i, steps, alpha: Integer;
  circlePath: GpPath;
  baseColor: TColor;
  blipColor: TColor;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Color, 0, 0, Width, Height);
    GpFillRoundVGrad(g, Pal.RadarTop, Pal.RadarBottom, S(1), S(1), Width - S(2), Height - S(2),
      S(14));
    GpDrawRound(g, Pal.RadarBorder, S(1), S(1), Width - S(2), Height - S(2), S(14), SF(1));
    captionH := S(46);
    areaTop := S(8);
    areaBottom := Height - captionH - S(4);
    areaH := Max(10, areaBottom - areaTop);
    diameter := Min(Width - S(44), areaH - S(4));
    if diameter < S(36) then
    begin
      PaintCaption(dc, g);
      Exit;
    end;
    radius := diameter / 2;
    cx := Width / 2;
    cy := areaTop + areaH / 2;
    { Radar plate (radial gradient approximation). }
    GpFillEllipseRadial(g, Pal.RadarPlateCenter, Pal.RadarPlateEdge, cx - radius, cy - radius,
      diameter, diameter, cx - radius * 0.25, cy - radius * 0.25);
    for i := 1 to 3 do
    begin
      rr := radius * i / 3;
      GpDrawEllipse(g, Pal.RadarRing, cx - rr, cy - rr, rr * 2, rr * 2, SF(1));
    end;
    GpDrawLine(g, Pal.RadarRing, cx - radius, cy, cx + radius, cy, SF(1));
    GpDrawLine(g, Pal.RadarRing, cx, cy - radius, cx, cy + radius, SF(1));
    GpDrawEllipse(g, Pal.RadarOuter, cx - radius, cy - radius, diameter, diameter, SF(1.2));

    if radius > 10 then
    begin
      if FScanning then sweep := 82 else sweep := 58;
      steps := 26;
      for i := 0 to steps - 1 do
      begin
        a0 := FAngle - sweep * (i + 1) / steps;
        a1 := FAngle - sweep * i / steps;
        alpha := Round(IfThenInt(FScanning, 56, 30) * Power(1.0 - i / steps, 1.6));
        if FScanning then blipColor := Pal.Accent else blipColor := Pal.Accent2;
        GpFillPie(g, blipColor, cx - radius, cy - radius, diameter, diameter, a0 - 90,
          a1 - a0 + 0.6, alpha);
      end;
      rad := (FAngle - 90) * Pi / 180;
      GpDrawLine(g, Pal.Accent, cx, cy, cx + Cos(rad) * radius, cy + Sin(rad) * radius,
        SF(1.4), IfThenInt(FScanning, 230, 120));
    end;

    if (FPercent > 0) and (radius > 16) then
      GpDrawArc(g, Pal.Accent, cx - radius, cy - radius, diameter, diameter, -90,
        360 * FPercent / 100, SF(2), 255, True);

    for i := 0 to High(FBlips) do
    begin
      ang := Hash01(FBlips[i].Key, 1) * 360;
      rf := 0.22 + Hash01(FBlips[i].Key, 2) * 0.70;
      br := radius * rf;
      theta := (ang - 90) * Pi / 180;
      bx := cx + Cos(theta) * br;
      by := cy + Sin(theta) * br;
      if FBlips[i].IsGateway then baseColor := Pal.Accent
      else if FBlips[i].IsLocal then baseColor := Pal.Green
      else baseColor := CategoryColor(FBlips[i].Category);
      pulse := 0.75 + 0.25 * Sin(FPulseTime * 1.8 + i * 1.7);
      glow := SF(10) * pulse;
      if FScanning then alpha := Round(70 * pulse) else alpha := 45;
      GpFillEllipse(g, baseColor, bx - glow / 2, by - glow / 2, glow, glow, alpha);
      dot := Max(SF(3.2), radius * 0.045);
      GpFillEllipse(g, baseColor, bx - dot / 2, by - dot / 2, dot, dot, 235);
      if ThemeIsDark then blipColor := clWhite else blipColor := Pal.Text;
      GpDrawEllipse(g, blipColor, bx - dot / 2, by - dot / 2, dot, dot, SF(0.9), 110);
    end;
    GpFillEllipse(g, Pal.Accent, cx - SF(2.2), cy - SF(2.2), SF(4.4), SF(4.4));
    PaintCaption(dc, g);
    circlePath := nil;
  finally
    EndGp(g);
  end;
end;

{ -------------------------------------------------------------------- TTopBar }

constructor TTopBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  Color := Pal.TopBar;
  Height := S(56);
  FStatusText := 'Ready';
  FStatusTone := ttGreen;
  FScanning := False;
  FPulse := False;
  FAboutHover := False;
  FThemeHover := False;
  FViewIndex := 0;
  FTabHover := -1;
  FInventoryTabRect := MakeRect(0, 0, 0, 0);
  FWifiTabRect := MakeRect(0, 0, 0, 0);
  FBluetoothTabRect := MakeRect(0, 0, 0, 0);
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 520;
  FTimer.Enabled := False;
  FTimer.OnTimer := @TimerTick;
end;

destructor TTopBar.Destroy;
begin
  FTimer.Enabled := False;
  inherited Destroy;
end;

procedure TTopBar.TimerTick(Sender: TObject);
begin
  FPulse := not FPulse;
  if FScanning then Invalidate;
end;

procedure TTopBar.SetStatusText(const value: string);
begin
  FStatusText := value;
end;

procedure TTopBar.SetStatusTone(value: TTopTone);
begin
  FStatusTone := value;
end;

procedure TTopBar.SetStatus(const AStatus: string; tone: TTopTone; isScanning: Boolean);
begin
  FStatusText := AStatus;
  FStatusTone := tone;
  FScanning := isScanning;
  if FScanning then FTimer.Enabled := True
  else
  begin
    FTimer.Enabled := False;
    FPulse := False;
  end;
  Invalidate;
end;

procedure TTopBar.ApplyTheme;
begin
  Color := Pal.TopBar;
  Invalidate;
end;

procedure TTopBar.SetViewIndex(value: Integer);
begin
  if value < 0 then value := 0;
  if value > 2 then value := 2;
  if FViewIndex = value then Exit;
  FViewIndex := value;
  Invalidate;
end;

procedure TTopBar.Paint;
var
  dc: HDC;
  g: GpGraphics;
  logoSize, textX, aboutW, aboutH, themeSize, chipRight, chipMinLeft, chipW, dotX, dotY: Integer;
  st, iw, aw, tw, chipLeft, chipTop, chipH: Integer;
  tabH, tabTop, tabX, tabW1, tabW2, tabW3, tabInnerX, glyphW, textW: Integer;
  toneColor, iconColor: TColor;
  glowR, dotSize: Single;
  themeGlyph: string;
  tabActive: Boolean;
  tabTextColor: TColor;

  procedure DrawViewTab(const rect: TRect; index: Integer; const glyph, labelText: string);
  var
    active, hover: Boolean;
    tx, gw, tWidth: Integer;
    textColor, colorIcon: TColor;
  begin
    active := FViewIndex = index;
    hover := FTabHover = index;
    if active then
    begin
      GpFillRound(g, MixColor(Pal.TopBar, Pal.Accent, 0.10), rect.Left, rect.Top,
        rect.Right - rect.Left, rect.Bottom - rect.Top, S(15));
      GpDrawRound(g, Pal.Accent, rect.Left, rect.Top, rect.Right - rect.Left,
        rect.Bottom - rect.Top, S(15), SF(1), 100);
    end
    else if hover then
    begin
      GpFillRound(g, Pal.Hover, rect.Left, rect.Top, rect.Right - rect.Left,
        rect.Bottom - rect.Top, S(15));
      GpDrawRound(g, Pal.BorderLight, rect.Left, rect.Top, rect.Right - rect.Left,
        rect.Bottom - rect.Top, S(15), SF(1));
    end;
    if active then colorIcon := Pal.Accent
    else if hover then colorIcon := Pal.Text
    else colorIcon := Pal.Dim;
    tx := rect.Left + S(11);
    gw := ThemeTextWidth(glyph, pfIconSmall);
    ThemeDrawText(dc, glyph, pfIconSmall, colorIcon, tx, rect.Top, gw + S(4),
      rect.Bottom - rect.Top, [tsVCenter]);
    tx := tx + gw + S(7);
    if active then textColor := Pal.Accent
    else if hover then textColor := Pal.Text
    else textColor := Pal.TextSoft;
    tWidth := rect.Right - tx - S(4);
    ThemeDrawText(dc, ThemeFit(labelText, tWidth, pfSmallStrong), pfSmallStrong, textColor,
      tx, rect.Top, tWidth, rect.Bottom - rect.Top, [tsVCenter]);
    tabTextColor := textColor;
  end;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRoundHGrad(g, Pal.TopBar, Pal.TopBar2, 0, 0, Width, Height + 1, 0);
    GpDrawLine(g, Pal.Border, 0, Height - 1, Width, Height - 1, SF(1));
    logoSize := S(32);
    DrawLogo(g, S(18), (Height - logoSize) / 2, logoSize, logoSize);
    textX := S(60);
    ThemeDrawText(dc, 'PowerEyes', pfBrand, Pal.Text, textX, S(8), S(260), S(24), []);
    ThemeSpacedText(dc, 'LAN DISCOVERY SUITE', pfTiny, MixColor(Pal.Accent, Pal.TopBar, 40 / 255),
      textX + 1, S(32), SF(0.9));

    { View tabs: Inventory, Wi-Fi Analyzer and Bluetooth Analyzer. }
    tabH := S(30);
    tabTop := (Height - tabH) div 2;
    tabX := S(232);
    tabW1 := S(11) + ThemeTextWidth(GLYPH_LIST, pfIconSmall) + S(7) +
      ThemeTextWidth('Inventory', pfSmallStrong) + S(13);
    tabW2 := S(11) + ThemeTextWidth(GLYPH_WIFI, pfIconSmall) + S(7) +
      ThemeTextWidth('Wi-Fi Analyzer', pfSmallStrong) + S(14);
    tabW3 := S(11) + ThemeTextWidth(GLYPH_BLUETOOTH, pfIconSmall) + S(7) +
      ThemeTextWidth('Bluetooth Analyzer', pfSmallStrong) + S(14);
    FInventoryTabRect := MakeRect(tabX, tabTop, tabX + tabW1, tabTop + tabH);
    FWifiTabRect := MakeRect(FInventoryTabRect.Right + S(6), tabTop,
      FInventoryTabRect.Right + S(6) + tabW2, tabTop + tabH);
    FBluetoothTabRect := MakeRect(FWifiTabRect.Right + S(6), tabTop,
      FWifiTabRect.Right + S(6) + tabW3, tabTop + tabH);
    DrawViewTab(FInventoryTabRect, 0, GLYPH_LIST, 'Inventory');
    DrawViewTab(FWifiTabRect, 1, GLYPH_WIFI, 'Wi-Fi Analyzer');
    DrawViewTab(FBluetoothTabRect, 2, GLYPH_BLUETOOTH, 'Bluetooth Analyzer');

    aboutW := S(72); aboutH := S(30);
    FAboutRect := MakeRect(Width - S(18) - aboutW, (Height - aboutH) div 2, Width - S(18),
      (Height - aboutH) div 2 + aboutH);
    themeSize := S(30);
    FThemeRect := MakeRect(FAboutRect.Left - S(8) - themeSize, (Height - themeSize) div 2,
      FAboutRect.Left - S(8), (Height - themeSize) div 2 + themeSize);

    if FThemeHover then GpFillRound(g, Pal.Hover, FThemeRect.Left, FThemeRect.Top, themeSize, themeSize, S(15))
    else GpFillRound(g, Pal.ChipBg, FThemeRect.Left, FThemeRect.Top, themeSize, themeSize, S(15));
    if FThemeHover then GpDrawRound(g, Pal.BorderLight, FThemeRect.Left, FThemeRect.Top, themeSize, themeSize, S(15), SF(1))
    else GpDrawRound(g, Pal.Border, FThemeRect.Left, FThemeRect.Top, themeSize, themeSize, S(15), SF(1));
    if ThemeIsDark then themeGlyph := GLYPH_BRIGHTNESS else themeGlyph := GLYPH_MOON;
    if FThemeHover then iconColor := Pal.Text else iconColor := Pal.TextSoft;
    ThemeDrawText(dc, themeGlyph, pfIcon, iconColor, FThemeRect.Left, FThemeRect.Top, themeSize, themeSize, [tsCenter, tsVCenter]);

    if FAboutHover then GpFillRound(g, Pal.Hover, FAboutRect.Left, FAboutRect.Top, aboutW, aboutH, S(15))
    else GpFillRound(g, Pal.ChipBg, FAboutRect.Left, FAboutRect.Top, aboutW, aboutH, S(15));
    if FAboutHover then GpDrawRound(g, Pal.BorderLight, FAboutRect.Left, FAboutRect.Top, aboutW, aboutH, S(15), SF(1))
    else GpDrawRound(g, Pal.Border, FAboutRect.Left, FAboutRect.Top, aboutW, aboutH, S(15), SF(1));
    if FAboutHover then iconColor := Pal.Text else iconColor := Pal.Dim;
    iw := ThemeTextWidth(GLYPH_INFO, pfIconSmall);
    ThemeDrawText(dc, GLYPH_INFO, pfIconSmall, iconColor, FAboutRect.Left + S(12), FAboutRect.Top,
      iw + S(2), aboutH, [tsVCenter]);
    aw := ThemeTextWidth('About', pfSmallStrong);
    if FAboutHover then iconColor := Pal.Text else iconColor := Pal.TextSoft;
    ThemeDrawText(dc, 'About', pfSmallStrong, iconColor, FAboutRect.Left + S(12) + iw + S(6),
      FAboutRect.Top, aw + S(2), aboutH, [tsVCenter]);

    { Status pill belongs to the Inventory view; the analyzer has its own header. }
    if FViewIndex = 0 then
    begin
      case FStatusTone of
        ttGreen: toneColor := Pal.Green;
        ttAccent: toneColor := Pal.Accent;
        ttAmber: toneColor := Pal.Amber;
        ttRed: toneColor := Pal.Red;
      else
        toneColor := Pal.Dim;
      end;
      st := ThemeTextWidth(FStatusText, pfSmallStrong);
      chipRight := FThemeRect.Left - S(9);
      chipMinLeft := S(215);
      chipW := Min(st + S(46), Max(S(90), chipRight - chipMinLeft));
      if chipW < S(84) then chipW := S(84);
      chipLeft := chipRight - chipW;
      chipTop := (Height - S(30)) div 2;
      chipH := S(30);
      GpFillRound(g, Pal.ChipBg, chipLeft, chipTop, chipW, chipH, S(15));
      GpDrawRound(g, Pal.Border, chipLeft, chipTop, chipW, chipH, S(15), SF(1));
      dotSize := SF(7);
      dotX := chipLeft + S(13);
      dotY := chipTop + (chipH - Round(dotSize)) div 2;
      if FScanning then
      begin
        if FPulse then glowR := SF(12) else glowR := SF(9);
        GpFillEllipse(g, toneColor, dotX + dotSize / 2 - glowR / 2, dotY + dotSize / 2 - glowR / 2,
          glowR, glowR, IfThenByte(FPulse, 70, 35));
      end;
      if FScanning then
        GpFillEllipse(g, MixColor(toneColor, Pal.Text, IfThenFloat(FPulse, 0.35, 0)), dotX, dotY,
          dotSize, dotSize)
      else
        GpFillEllipse(g, toneColor, dotX, dotY, dotSize, dotSize);
      tw := chipW - S(35);
      ThemeDrawText(dc, ThemeFit(FStatusText, tw, pfSmallStrong), pfSmallStrong, Pal.TextSoft,
        chipLeft + S(25), chipTop, tw, chipH, [tsVCenter]);
    end;
  finally
    EndGp(g);
  end;
end;

procedure TTopBar.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  insideAbout, insideTheme, stateChanged: Boolean;
  insideInventory, insideWifi, insideBluetooth, insideTab: Boolean;
  tabIndex: Integer;
begin
  insideAbout := RectsIntersect(FAboutRect, X, Y);
  insideTheme := RectsIntersect(FThemeRect, X, Y);
  insideInventory := RectsIntersect(FInventoryTabRect, X, Y);
  insideWifi := RectsIntersect(FWifiTabRect, X, Y);
  insideBluetooth := RectsIntersect(FBluetoothTabRect, X, Y);
  insideTab := insideInventory or insideWifi or insideBluetooth;
  if insideInventory then tabIndex := 0
  else if insideWifi then tabIndex := 1
  else if insideBluetooth then tabIndex := 2
  else tabIndex := -1;
  stateChanged := (insideAbout <> FAboutHover) or (insideTheme <> FThemeHover) or
    (tabIndex <> FTabHover);
  if stateChanged then
  begin
    FAboutHover := insideAbout;
    FThemeHover := insideTheme;
    FTabHover := tabIndex;
    Invalidate;
  end;
  if insideAbout or insideTheme or insideTab then Cursor := crHandPoint else Cursor := crDefault;
  inherited MouseMove(Shift, X, Y);
end;

procedure TTopBar.MouseLeave;
begin
  if FAboutHover or FThemeHover or (FTabHover >= 0) then
  begin
    FAboutHover := False;
    FThemeHover := False;
    FTabHover := -1;
    Invalidate;
  end;
  Cursor := crDefault;
  inherited MouseLeave;
end;

procedure TTopBar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  pickedTab: Integer;
begin
  if Button = mbLeft then
  begin
    pickedTab := -1;
    if RectsIntersect(FInventoryTabRect, X, Y) then pickedTab := 0
    else if RectsIntersect(FWifiTabRect, X, Y) then pickedTab := 1
    else if RectsIntersect(FBluetoothTabRect, X, Y) then pickedTab := 2;
    if pickedTab >= 0 then
    begin
      FViewIndex := pickedTab;
      Invalidate;
      if Assigned(FOnViewChanged) then FOnViewChanged(Self, pickedTab);
    end
    else if RectsIntersect(FAboutRect, X, Y) then
    begin
      if Assigned(FOnAboutClicked) then FOnAboutClicked(Self);
    end
    else if RectsIntersect(FThemeRect, X, Y) then
    begin
      if Assigned(FOnThemeClicked) then FOnThemeClicked(Self);
    end;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

{ --------------------------------------------------------------- TSidebarPanel }

constructor TSidebarPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  Color := Pal.Sidebar;
  FHintText := '';
  FHintIsError := False;

  FAdapterBox := TPEDropdownBox.Create(Self);
  FAdapterBox.Parent := Self;
  FAdapterBox.Color := Pal.Sidebar;
  FAdapterBox.GlyphText := GLYPH_WIFI;

  FRangeBox := TPEInputBox.Create(Self);
  FRangeBox.Parent := Self;
  FRangeBox.Color := Pal.Sidebar;
  FRangeBox.CueText := '192.168.1.0/24 or 192.168.1.1-254';
  FRangeBox.SetEditorFont('Consolas', 9);

  FScanButton := TPEButton.Create(Self);
  FScanButton.Parent := Self;
  FScanButton.Color := Pal.Sidebar;
  FScanButton.ButtonStyle := bsPrimary;
  FScanButton.SetLabel('Start scan', GLYPH_PLAY);

  FDeepToggle := TPEToggleSwitch.Create(Self, 'Deep scan', True);
  FDeepToggle.Parent := Self;
  FNamesToggle := TPEToggleSwitch.Create(Self, 'Resolve names', True);
  FNamesToggle.Parent := Self;
  FUpnpToggle := TPEToggleSwitch.Create(Self, 'UPnP / SSDP', True);
  FUpnpToggle.Parent := Self;
  FLocalToggle := TPEToggleSwitch.Create(Self, 'Include this PC', True);
  FLocalToggle.Parent := Self;

  FRadar := TPERadar.Create(Self);
  FRadar.Parent := Self;
  FRadar.Color := Pal.Sidebar;

  FInitialized := True;
  LayoutChildren;
end;

procedure TSidebarPanel.Resize;
begin
  inherited Resize;
  if FInitialized then LayoutChildren;
end;

procedure TSidebarPanel.LayoutChildren;
var
  pad, contentW, y, toggleH, radarTop, radarBottom, radarH, footerH: Integer;
begin
  if (not FInitialized) or (FAdapterBox = nil) then Exit;
  pad := S(18);
  contentW := Max(S(40), Width - pad * 2);
  y := S(14);
  FYSection := y;
  Inc(y, S(18));
  FYAdapterLabel := y;
  Inc(y, S(17));
  FAdapterBox.SetBounds(pad, y, contentW, S(36));
  Inc(y, S(36) + S(8));
  FYRangeLabel := y;
  Inc(y, S(17));
  FRangeBox.SetBounds(pad, y, contentW, S(36));
  Inc(y, S(36) + S(4));
  FYHint := y;
  Inc(y, S(20));
  FScanButton.SetBounds(pad, y, contentW, S(42));
  Inc(y, S(42) + S(12));
  FYDivider := y;
  Inc(y, S(11));
  FYOptions := y;
  Inc(y, S(17));
  toggleH := S(27);
  FDeepToggle.SetBounds(pad, y, contentW, toggleH); Inc(y, toggleH);
  FNamesToggle.SetBounds(pad, y, contentW, toggleH); Inc(y, toggleH);
  FUpnpToggle.SetBounds(pad, y, contentW, toggleH); Inc(y, toggleH);
  FLocalToggle.SetBounds(pad, y, contentW, toggleH); Inc(y, toggleH);
  Inc(y, S(8));
  radarTop := y;
  footerH := S(22);
  radarBottom := Height - S(26);
  radarH := Max(S(112), radarBottom - radarTop);
  FRadar.SetBounds(pad, radarTop, contentW, radarH);
  FYFooter := Height - footerH;
  Invalidate;
end;

procedure TSidebarPanel.SetHintText(const value: string; isError: Boolean);
begin
  FHintText := value;
  FHintIsError := isError;
  Invalidate;
end;

procedure TSidebarPanel.SetHint(const value: string; isError: Boolean);
begin
  SetHintText(value, isError);
end;

procedure TSidebarPanel.ApplyTheme;
begin
  Color := Pal.Sidebar;
  FAdapterBox.Color := Pal.Sidebar;
  FRangeBox.Color := Pal.Sidebar;
  FScanButton.Color := Pal.Sidebar;
  FDeepToggle.Color := Pal.Sidebar;
  FNamesToggle.Color := Pal.Sidebar;
  FUpnpToggle.Color := Pal.Sidebar;
  FLocalToggle.Color := Pal.Sidebar;
  FRadar.Color := Pal.Sidebar;
  FRangeBox.ApplyTheme;
  FRadar.ApplyTheme;
  Invalidate;
end;

procedure TSidebarPanel.SetScanningState(scanning, stopping: Boolean);
begin
  FAdapterBox.Enabled := not scanning;
  FRangeBox.Enabled := not scanning;
  FDeepToggle.Enabled := not scanning;
  FNamesToggle.Enabled := not scanning;
  FUpnpToggle.Enabled := not scanning;
  FLocalToggle.Enabled := not scanning;
  FScanButton.Enabled := not stopping;
  if not scanning then
  begin
    FScanButton.ButtonStyle := bsPrimary;
    FScanButton.SetLabel('Start scan', GLYPH_PLAY);
    FScanButton.Color := Pal.Sidebar;
  end
  else if stopping then
  begin
    FScanButton.ButtonStyle := bsSecondary;
    FScanButton.SetLabel('Stopping…', '');
  end
  else
  begin
    FScanButton.ButtonStyle := bsDanger;
    FScanButton.SetLabel('Stop scan', GLYPH_STOP);
  end;
  Invalidate;
end;

procedure TSidebarPanel.Paint;
var
  dc: HDC;
  g: GpGraphics;
  pad, hintColor, dot, tx, ty: Integer;
  hintW: Integer;
begin
  dc := Canvas.Handle;
  g := RawGp(dc);
  if g = nil then Exit;
  try
    GpFillRect(g, Color, 0, 0, Width, Height);
    GpDrawLine(g, Pal.Border, Width - 1, 0, Width - 1, Height, SF(1));
    pad := S(18);
    ThemeDrawText(dc, 'SCAN TARGET', pfTiny, Pal.Accent, pad, FYSection, Width - pad * 2, S(14),
      [tsVCenter]);
    ThemeDrawText(dc, 'Network adapter', pfSmall, Pal.Dim, pad, FYAdapterLabel, Width - pad * 2,
      S(16), [tsVCenter]);
    ThemeDrawText(dc, 'IP range', pfSmall, Pal.Dim, pad, FYRangeLabel, Width - pad * 2, S(16),
      [tsVCenter]);
    if FHintText <> '' then
    begin
      if FHintIsError then hintColor := Pal.Red else hintColor := Pal.Dim;
      dot := S(5);
      GpFillEllipse(g, hintColor, pad + 1, FYHint + S(7), dot, dot);
      hintW := Width - pad * 2 - S(11);
      ThemeDrawText(dc, FHintText, pfSmall, hintColor, pad + S(11), FYHint, hintW, S(19),
        [tsVCenter, tsEllipsis]);
    end;
    GpDrawLine(g, Pal.Border, pad, FYDivider, Width - pad, FYDivider, SF(1));
    ThemeDrawText(dc, 'SCAN OPTIONS', pfTiny, Pal.Dim, pad, FYOptions, Width - pad * 2, S(14),
      [tsVCenter]);
    ThemeDrawText(dc, 'PowerEyes ' + PE_APP_VERSION, pfTinyRegular, Pal.Muted, pad, FYFooter,
      S(120), S(16), [tsVCenter]);
    ThemeDrawText(dc, 'IEEE OUI registry', pfTinyRegular, Pal.Muted, Width - pad - S(130),
      FYFooter, S(130), S(16), [tsRight, tsVCenter]);
  finally
    EndGp(g);
  end;
end;

end.
