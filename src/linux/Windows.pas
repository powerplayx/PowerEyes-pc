unit Windows;
{ Small subset of the Windows API used by PowerEyes, implemented for Linux.
  Only the handful of declarations the application actually references are
  provided; the real Windows unit is used when compiling for Windows. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, LCLType, Unix;

type
  ULONG = LongWord;
  LONG = LongInt;
  LPCWSTR = PWideChar;
  LPWSTR = PWideChar;
  LPCSTR = PAnsiChar;
  LPVOID = Pointer;
  HINSTANCE = PtrUInt;
  HMODULE = PtrUInt;
  HRSRC = PtrUInt;
  HGLOBAL = PtrUInt;
  PULONG = ^ULONG;
  PLONG = ^LONG;

const
  ERROR_SUCCESS = 0;
  ERROR_FILE_NOT_FOUND = 2;
  ERROR_BUFFER_OVERFLOW = 111;
  HKEY_LOCAL_MACHINE = 1;
  HKEY_CURRENT_USER = 2;
  KEY_READ = $20019;
  MB_ICONEXCLAMATION = $00000030;
  MB_OK = 0;
  SW_SHOWNORMAL = 1;
  MAX_COMPUTERNAME_LENGTH = 15;

function RegOpenKeyExW(hKey: HKEY; lpSubKey: PWideChar; ulOptions: DWORD;
  samDesired: DWORD; out phkResult: HKEY): LONG; stdcall;
function RegQueryValueExW(hKey: HKEY; lpValueName: PWideChar;
  lpReserved: Pointer; lpType: PDWORD; lpData: Pointer;
  lpcbData: PDWORD): LONG; stdcall;
function RegCloseKey(hKey: HKEY): LONG; stdcall;
function GetComputerNameW(lpBuffer: PWideChar; var nSize: DWORD): BOOL; stdcall;
function MessageBeep(uType: UINT): BOOL; stdcall;

implementation

function RegOpenKeyExW(hKey: HKEY; lpSubKey: PWideChar; ulOptions: DWORD;
  samDesired: DWORD; out phkResult: HKEY): LONG; stdcall;
begin
  phkResult := 0;
  Result := ERROR_FILE_NOT_FOUND;
end;

function RegQueryValueExW(hKey: HKEY; lpValueName: PWideChar;
  lpReserved: Pointer; lpType: PDWORD; lpData: Pointer;
  lpcbData: PDWORD): LONG; stdcall;
begin
  Result := ERROR_FILE_NOT_FOUND;
end;

function RegCloseKey(hKey: HKEY): LONG; stdcall;
begin
  Result := ERROR_SUCCESS;
end;

function GetComputerNameW(lpBuffer: PWideChar; var nSize: DWORD): BOOL; stdcall;
var
  name: UnicodeString;
begin
  Result := False;
  if (lpBuffer = nil) or (nSize = 0) then Exit;
  try
    name := UTF8Decode(GetHostName);
  except
    name := 'localhost';
  end;
  if Length(name) + 1 > Integer(nSize) then
  begin
    nSize := Length(name) + 1;
    Exit;
  end;
  Move(name[1], lpBuffer^, Length(name) * SizeOf(WideChar));
  lpBuffer[Length(name)] := #0;
  nSize := Length(name);
  Result := True;
end;

function MessageBeep(uType: UINT): BOOL; stdcall;
begin
  { A silent no-op is preferable to linking against a desktop sound service. }
  Result := True;
end;

end.
