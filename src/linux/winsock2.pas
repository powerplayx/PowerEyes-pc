unit winsock2;
{ WinSock-compatible socket API used by PowerEyes, mapped onto the Linux
  socket library.  The surface deliberately mirrors the parts of WinSock that
  the scanner uses, including its fd_set record layout, so the networking
  code can remain shared between the Windows and Linux builds. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, BaseUnix;

type
  TSocket = LongInt;
  u_long = LongWord;

  TInAddr = record
    case Integer of
      0: (S_addr: LongWord);
      1: (S_bytes: array[0..3] of Byte);
  end;

  TSockAddrIn = record
    sin_family: Word;
    sin_port: Word;
    sin_addr: TInAddr;
    sin_zero: array[0..7] of Byte;
  end;
  PSockAddrIn = ^TSockAddrIn;
  TSockAddr = TSockAddrIn;
  PSockAddr = ^TSockAddr;

  TFDSet = record
    fd_count: DWORD;
    fd_array: array[0..255] of TSocket;
  end;
  PFDSet = ^TFDSet;

  TTimeVal = record
    tv_sec: CLong;
    tv_usec: CLong;
  end;
  PTimeVal = ^TTimeVal;

  TWSAData = record
    wVersion: Word;
  end;

const
  AF_INET = 2;
  SOCK_STREAM = 1;
  SOCK_DGRAM = 2;
  SOCK_RAW = 3;
  IPPROTO_IP = 0;
  IPPROTO_ICMP = 1;
  IPPROTO_TCP = 6;
  IPPROTO_UDP = 17;
  SOL_SOCKET = 1;
  SO_REUSEADDR = 2;
  SO_ERROR = 4;
  SO_BROADCAST = 6;
  SO_KEEPALIVE = 9;
  SO_RCVTIMEO = 20;
  SO_SNDTIMEO = 21;
  IP_MULTICAST_IF = 32;
  IP_MULTICAST_TTL = 33;
  IP_ADD_MEMBERSHIP = 35;
  FIONBIO = $5421;
  INADDR_ANY = LongWord(0);
  INADDR_NONE = LongWord($FFFFFFFF);
  FD_SETSIZE = 256;
  INVALID_SOCKET = TSocket(-1);
  SOCKET_ERROR = -1;
  WSAEWOULDBLOCK = 10035;
  WSAEINPROGRESS = 10036;
  WSAETIMEDOUT = 10060;
  WSAECONNREFUSED = 10061;
  WSAECONNRESET = 10054;
  WSAEINTR = 10004;

function WSAStartup(wVersionRequired: Word; out lpWSAData: TWSAData): Integer;
function WSACleanup: Integer;
function WSAGetLastError: Integer;
function socket(domain, xtype, protocol: Integer): TSocket;
function closesocket(s: TSocket): Integer;
function connect(s: TSocket; name: PSockAddr; namelen: Integer): Integer;
function bind(s: TSocket; name: PSockAddr; namelen: Integer): Integer;
function send(s: TSocket; buf: Pointer; len: Integer; flags: Integer): Integer;
function recv(s: TSocket; buf: Pointer; len: Integer; flags: Integer): Integer;
function sendto(s: TSocket; buf: Pointer; len: Integer; flags: Integer;
  toaddr: PSockAddr; tolen: Integer): Integer;
function recvfrom(s: TSocket; buf: Pointer; len: Integer; flags: Integer;
  fromaddr: PSockAddr; fromlen: PInteger): Integer;
function setsockopt(s: TSocket; level, optname: Integer; const optval;
  optlen: Integer): Integer;
function getsockopt(s: TSocket; level, optname: Integer; var optval;
  var optlen: Integer): Integer;
function ioctlsocket(s: TSocket; cmd: LongInt; var argp: u_long): Integer;
function select(nfds: Integer; readfds, writefds, exceptfds: PFDSet;
  timeout: PTimeVal): Integer;
function htons(host: Word): Word;
function ntohs(net: Word): Word;
function inet_addr(cp: PAnsiChar): LongWord;
function inet_ntoa(inaddr: TInAddr): PAnsiChar;

implementation

threadvar
  LastWsaError: Integer;

type
  TLinuxFdSet = array[0..15] of QWord;

function c_socket(domain, xtype, protocol: cint): cint; cdecl; external 'c' name 'socket';
function c_close(fd: cint): cint; cdecl; external 'c' name 'close';
function c_connect(fd: cint; addr: Pointer; addrlen: Cardinal): cint; cdecl; external 'c' name 'connect';
function c_bind(fd: cint; addr: Pointer; addrlen: Cardinal): cint; cdecl; external 'c' name 'bind';
function c_send(fd: cint; buf: Pointer; len: PtrUInt; flags: cint): PtrInt; cdecl; external 'c' name 'send';
function c_recv(fd: cint; buf: Pointer; len: PtrUInt; flags: cint): PtrInt; cdecl; external 'c' name 'recv';
function c_sendto(fd: cint; buf: Pointer; len: PtrUInt; flags: cint; addr: Pointer; addrlen: Cardinal): PtrInt; cdecl; external 'c' name 'sendto';
function c_recvfrom(fd: cint; buf: Pointer; len: PtrUInt; flags: cint; addr: Pointer; addrlen: PInteger): PtrInt; cdecl; external 'c' name 'recvfrom';
function c_setsockopt(fd, level, optname: cint; optval: Pointer; optlen: Cardinal): cint; cdecl; external 'c' name 'setsockopt';
function c_getsockopt(fd, level, optname: cint; optval: Pointer; var optlen: Cardinal): cint; cdecl; external 'c' name 'getsockopt';
function c_ioctl(fd: cint; request: QWord; arg: Pointer): cint; cdecl; external 'c' name 'ioctl';
function c_select(nfds: cint; rfds, wfds, efds: Pointer; timeout: PTimeVal): cint; cdecl; external 'c' name 'select';
function c_inet_addr(cp: PAnsiChar): LongWord; cdecl; external 'c' name 'inet_addr';
function c_inet_ntoa(inaddr: TInAddr): PAnsiChar; cdecl; external 'c' name 'inet_ntoa';

procedure SetLastErrorFromErrno;
var
  e: Integer;
begin
  e := fpGetErrno;
  case e of
    11, 115: LastWsaError := WSAEWOULDBLOCK;  { EAGAIN / EWOULDBLOCK, EINPROGRESS }
    4: LastWsaError := WSAEINTR;
    110: LastWsaError := WSAETIMEDOUT;
    111: LastWsaError := WSAECONNREFUSED;
    104: LastWsaError := WSAECONNRESET;
    13, 1: LastWsaError := 10013;
    22: LastWsaError := 10022;
    101: LastWsaError := 10051;
    113: LastWsaError := 10065;
    32: LastWsaError := 10038;
  else
    if e = 114 then LastWsaError := WSAEINPROGRESS
    else LastWsaError := 10004;
  end;
end;

function WSAStartup(wVersionRequired: Word; out lpWSAData: TWSAData): Integer;
begin
  FillChar(lpWSAData, SizeOf(lpWSAData), 0);
  lpWSAData.wVersion := wVersionRequired;
  LastWsaError := 0;
  Result := 0;
end;

function WSACleanup: Integer;
begin
  Result := 0;
end;

function WSAGetLastError: Integer;
begin
  Result := LastWsaError;
end;

function socket(domain, xtype, protocol: Integer): TSocket;
begin
  Result := TSocket(c_socket(domain, xtype, protocol));
  if Result < 0 then
  begin
    Result := INVALID_SOCKET;
    SetLastErrorFromErrno;
  end
  else LastWsaError := 0;
end;

function closesocket(s: TSocket): Integer;
begin
  Result := c_close(s);
  if Result <> 0 then SetLastErrorFromErrno;
end;

function connect(s: TSocket; name: PSockAddr; namelen: Integer): Integer;
begin
  Result := c_connect(s, name, namelen);
  if Result <> 0 then SetLastErrorFromErrno else LastWsaError := 0;
end;

function bind(s: TSocket; name: PSockAddr; namelen: Integer): Integer;
begin
  Result := c_bind(s, name, namelen);
  if Result <> 0 then SetLastErrorFromErrno else LastWsaError := 0;
end;

function send(s: TSocket; buf: Pointer; len: Integer; flags: Integer): Integer;
begin
  Result := Integer(c_send(s, buf, len, flags));
  if Result < 0 then SetLastErrorFromErrno;
end;

function recv(s: TSocket; buf: Pointer; len: Integer; flags: Integer): Integer;
begin
  Result := Integer(c_recv(s, buf, len, flags));
  if Result < 0 then SetLastErrorFromErrno;
end;

function sendto(s: TSocket; buf: Pointer; len: Integer; flags: Integer;
  toaddr: PSockAddr; tolen: Integer): Integer;
begin
  Result := Integer(c_sendto(s, buf, len, flags, toaddr, tolen));
  if Result < 0 then SetLastErrorFromErrno else LastWsaError := 0;
end;

function recvfrom(s: TSocket; buf: Pointer; len: Integer; flags: Integer;
  fromaddr: PSockAddr; fromlen: PInteger): Integer;
begin
  Result := Integer(c_recvfrom(s, buf, len, flags, fromaddr, fromlen));
  if Result < 0 then SetLastErrorFromErrno;
end;

function setsockopt(s: TSocket; level, optname: Integer; const optval;
  optlen: Integer): Integer;
var
  tv: TTimeVal;
  ms: DWORD;
  res: cint;
begin
  if ((optname = SO_RCVTIMEO) or (optname = SO_SNDTIMEO)) and (optlen >= SizeOf(DWORD)) then
  begin
    ms := PDWORD(@optval)^;
    tv.tv_sec := ms div 1000;
    tv.tv_usec := (ms mod 1000) * 1000;
    res := c_setsockopt(s, level, optname, @tv, SizeOf(tv));
  end
  else
    res := c_setsockopt(s, level, optname, @optval, optlen);
  Result := res;
  if res <> 0 then SetLastErrorFromErrno else LastWsaError := 0;
end;

function getsockopt(s: TSocket; level, optname: Integer; var optval;
  var optlen: Integer): Integer;
var
  len: Cardinal;
  res: cint;
begin
  { Linux reports SO_ERROR as an int, just like WinSock. }
  len := optlen;
  if (level = SOL_SOCKET) and (optname = SO_ERROR) and (len >= SizeOf(Integer)) then
  begin
    res := c_getsockopt(s, level, optname, @optval, len);
    optlen := len;
  end
  else
  begin
    res := c_getsockopt(s, level, optname, @optval, len);
    optlen := len;
  end;
  Result := res;
  if res <> 0 then SetLastErrorFromErrno else LastWsaError := 0;
end;

function ioctlsocket(s: TSocket; cmd: LongInt; var argp: u_long): Integer;
var
  arg: cint;
begin
  arg := Integer(argp);
  Result := c_ioctl(s, QWord(cmd), @arg);
  argp := u_long(arg);
  if Result <> 0 then SetLastErrorFromErrno else LastWsaError := 0;
end;

function select(nfds: Integer; readfds, writefds, exceptfds: PFDSet;
  timeout: PTimeVal): Integer;
var
  rset, wset, eset: TLinuxFdSet;
  i, maxfd, n, count: Integer;
  rp, wp, ep: Pointer;
  fd: TSocket;
  res: cint;

  procedure AddSet(src: PFDSet; var dst: TLinuxFdSet);
  var
    j: Integer;
    f: TSocket;
  begin
    if src = nil then Exit;
    for j := 0 to Integer(src^.fd_count) - 1 do
    begin
      f := src^.fd_array[j];
      if (f >= 0) and (f < 1024) then
      begin
        dst[f shr 6] := dst[f shr 6] or (QWord(1) shl (f and 63));
        if f + 1 > maxfd then maxfd := f + 1;
      end;
    end;
  end;

  function HasBit(const s: TLinuxFdSet; f: TSocket): Boolean;
  begin
    Result := (s[f shr 6] and (QWord(1) shl (f and 63))) <> 0;
  end;

  procedure FilterSet(src: PFDSet; const s: TLinuxFdSet);
  var
    j, k: Integer;
    f: TSocket;
  begin
    if src = nil then Exit;
    k := 0;
    for j := 0 to Integer(src^.fd_count) - 1 do
    begin
      f := src^.fd_array[j];
      if (f >= 0) and (f < 1024) and HasBit(s, f) then
      begin
        src^.fd_array[k] := f;
        Inc(k);
      end;
    end;
    src^.fd_count := k;
  end;

begin
  FillChar(rset, SizeOf(rset), 0);
  FillChar(wset, SizeOf(wset), 0);
  FillChar(eset, SizeOf(eset), 0);
  maxfd := 0;
  AddSet(readfds, rset);
  AddSet(writefds, wset);
  AddSet(exceptfds, eset);
  { Older WinSock callers pass 0 as the first argument.  On POSIX the first
    argument must be one more than the highest descriptor. }
  n := maxfd;
  if n < nfds then n := nfds;
  rp := nil; wp := nil; ep := nil;
  if readfds <> nil then rp := @rset;
  if writefds <> nil then wp := @wset;
  if exceptfds <> nil then ep := @eset;
  res := c_select(n, rp, wp, ep, timeout);
  if res < 0 then
  begin
    SetLastErrorFromErrno;
    Exit(-1);
  end;
  if res > 0 then
  begin
    FilterSet(readfds, rset);
    FilterSet(writefds, wset);
    FilterSet(exceptfds, eset);
  end
  else
  begin
    if readfds <> nil then readfds^.fd_count := 0;
    if writefds <> nil then writefds^.fd_count := 0;
    if exceptfds <> nil then exceptfds^.fd_count := 0;
  end;
  Result := res;
  LastWsaError := 0;
end;

function htons(host: Word): Word;
begin
  Result := (host shr 8) or (host shl 8);
end;

function ntohs(net: Word): Word;
begin
  Result := htons(net);
end;

function inet_addr(cp: PAnsiChar): LongWord;
begin
  Result := c_inet_addr(cp);
end;

function inet_ntoa(inaddr: TInAddr): PAnsiChar;
begin
  Result := c_inet_ntoa(inaddr);
end;

end.
