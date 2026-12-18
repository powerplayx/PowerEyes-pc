program PowerEyes;

{$mode objfpc}{$H+}
{$codepage utf8}
{$R 'resources\PowerEyes.res'}

uses
  Interfaces, Forms, SysUtils, Windows, pe_cli, pe_main, pe_theme, pe_types;

var
  MainForm: TMainForm;
  dc: HDC;
  dpi: Integer;

begin
  if CliRequested then
    Halt(RunCli);

  Application.Initialize;
  Application.Title := 'PowerEyes';
  Application.MainFormOnTaskbar := True;

  dc := GetDC(0);
  if dc <> 0 then
  begin
    dpi := GetDeviceCaps(dc, LOGPIXELSX);
    ReleaseDC(0, dc);
    if dpi > 0 then ThemeSetDpi(dpi / 96.0);
  end;

  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
