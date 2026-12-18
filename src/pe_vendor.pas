unit pe_vendor;
{ Offline MAC vendor lookup backed by the embedded IEEE registry extract. }

{$mode objfpc}{$H+}

interface

function VendorCount: Integer;
function VendorLookup(const mac: string): string;
procedure VendorEnsureLoaded;

implementation

uses
  SysUtils, Classes, Windows;

const
  VENDOR_RESOURCE_ID = 1001;

var
  Vendors: TStringList = nil;
  VendorCountValue: Integer = 0;
  VendorLock: TRTLCriticalSection;

procedure InternalLoad;
var
  hMod, hRes, hData: THandle;
  pData: Pointer;
  size: DWORD;
  raw, line, prefix, org: string;
  i, startPos, tabPos, n: Integer;
  c: Char;
begin
  if Vendors <> nil then Exit;
  Vendors := TStringList.Create;
  Vendors.Sorted := True;
  Vendors.CaseSensitive := False;
  Vendors.Duplicates := dupIgnore;
  Vendors.NameValueSeparator := '=';
  try
    hMod := GetModuleHandleW(nil);
    hRes := FindResourceW(hMod, LPCWSTR(PtrUInt(VENDOR_RESOURCE_ID)), LPCWSTR(PtrUInt(10)));
    if hRes <> 0 then
    begin
      size := SizeofResource(hMod, hRes);
      hData := LoadResource(hMod, hRes);
      pData := LockResource(hData);
      if (pData <> nil) and (size > 0) then
      begin
        SetLength(raw, size);
        Move(pData^, raw[1], size);
        startPos := 1;
        n := Length(raw);
        for i := 1 to n + 1 do
        begin
          if (i > n) or (raw[i] = #10) then
          begin
            line := Copy(raw, startPos, i - startPos);
            if (line <> '') and (line[Length(line)] = #13) then
              SetLength(line, Length(line) - 1);
            tabPos := Pos(#9, line);
            if tabPos > 1 then
            begin
              prefix := UpperCase(Trim(Copy(line, 1, tabPos - 1)));
              org := Trim(Copy(line, tabPos + 1, MaxInt));
              if (prefix <> '') and (org <> '') and (Length(prefix) <= 9) then
                Vendors.Add(prefix + '=' + org);
            end;
            startPos := i + 1;
          end;
        end;
      end;
    end;
  except
    { A missing vendor table only costs the friendly manufacturer name. }
  end;
  VendorCountValue := Vendors.Count;
end;

procedure VendorEnsureLoaded;
begin
  if Vendors <> nil then Exit;
  EnterCriticalSection(VendorLock);
  try
    if Vendors = nil then InternalLoad;
  finally
    LeaveCriticalSection(VendorLock);
  end;
end;

function VendorCount: Integer;
begin
  VendorEnsureLoaded;
  Result := VendorCountValue;
end;

function VendorLookup(const mac: string): string;
var
  hex: string;
  i: Integer;
  ch: Char;
  idx: Integer;
begin
  Result := '';
  if mac = '' then Exit;
  VendorEnsureLoaded;
  hex := '';
  for i := 1 to Length(mac) do
  begin
    ch := UpCase(mac[i]);
    if ch in ['0'..'9', 'A'..'F'] then hex := hex + ch;
  end;
  if Length(hex) < 6 then Exit;
  if Vendors = nil then Exit;
  { Longest prefix wins: MA-S (36 bit), then MA-M (28 bit), then MA-L (24 bit). }
  if Length(hex) >= 9 then
  begin
    idx := Vendors.IndexOfName(Copy(hex, 1, 9));
    if idx >= 0 then Exit(Vendors.ValueFromIndex[idx]);
  end;
  if Length(hex) >= 7 then
  begin
    idx := Vendors.IndexOfName(Copy(hex, 1, 7));
    if idx >= 0 then Exit(Vendors.ValueFromIndex[idx]);
  end;
  idx := Vendors.IndexOfName(Copy(hex, 1, 6));
  if idx >= 0 then Result := Vendors.ValueFromIndex[idx];
end;

initialization
  InitCriticalSection(VendorLock);

finalization
  Vendors.Free;
  DoneCriticalSection(VendorLock);

end.
