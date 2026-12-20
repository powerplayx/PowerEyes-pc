program PowerEyes;

{$mode objfpc}{$H+}
{$codepage utf8}
{$IFDEF MSWINDOWS}
{$R 'resources\PowerEyes.res'}
{$ENDIF}

uses
{$IFDEF UNIX}
  cthreads,
{$ENDIF}
  Interfaces, Forms, SysUtils,
{$IFDEF MSWINDOWS}
  Windows,
{$ENDIF}
  pe_cli, pe_main, pe_theme, pe_types;

var
  MainForm: TMainForm;
{$IFDEF MSWINDOWS}
  dc: HDC;
  dpi: Integer;
{$ENDIF}

begin
  if CliRequested then
    Halt(RunCli);

  Application.Initialize;
  Application.Title := 'PowerEyes';
  Application.MainFormOnTaskbar := True;

{$IFDEF MSWINDOWS}
  dc := GetDC(0);
  if dc <> 0 then
  begin
    dpi := GetDeviceCaps(dc, LOGPIXELSX);
    ReleaseDC(0, dc);
    if dpi > 0 then ThemeSetDpi(dpi / 96.0);
  end;
{$ELSE}
  ThemeSetDpi(1.0);
{$ENDIF}


  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
