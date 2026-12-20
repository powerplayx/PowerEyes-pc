program PowerEyesCli;
{ Console entry point for the Linux AppImage.  The graphical LCL widgetset is
  not linked here, so --scan and friends also work without an X11/Wayland
  display (for example over SSH or in scheduled jobs). }

{$mode objfpc}{$H+}
{$codepage utf8}

uses
{$IFDEF UNIX}
  cthreads,
{$ENDIF}
  SysUtils, pe_cli;

begin
  Halt(RunCli);
end.
