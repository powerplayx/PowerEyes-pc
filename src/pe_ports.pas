unit pe_ports;
{ Curated LAN service port catalog and friendly names. }

{$mode objfpc}{$H+}

interface

const
  QuickPorts: array[0..14] of Integer =
    (22, 53, 80, 139, 443, 445, 554, 631, 3389, 5000, 8008, 8009, 8080, 9100, 62078);
  DeepPorts: array[0..39] of Integer =
    (21, 22, 23, 25, 53, 80, 81, 110, 135, 139, 143, 443, 445, 515, 548, 554, 587, 631, 993, 995,
     1883, 3389, 5000, 5001, 5357, 5555, 5900, 62078, 7676, 8000, 8001, 8008, 8009, 8080, 8081,
     8443, 8883, 8888, 9100, 32400);

function PortHasLineBanner(port: Integer): Boolean;
function PortIsWeb(port: Integer): Boolean;
function PortIsHttps(port: Integer): Boolean;
function PortName(port: Integer): string;

implementation

function PortHasLineBanner(port: Integer): Boolean;
begin
  Result := (port = 21) or (port = 22) or (port = 25) or (port = 110) or (port = 143) or (port = 587);
end;

function PortIsWeb(port: Integer): Boolean;
begin
  case port of
    80, 81, 443, 5000, 5001, 8000, 8001, 8008, 8080, 8081, 8443, 8888, 32400: Result := True;
  else
    Result := False;
  end;
end;

function PortIsHttps(port: Integer): Boolean;
begin
  Result := (port = 443) or (port = 5001) or (port = 8443);
end;

function PortName(port: Integer): string;
begin
  case port of
    21: Result := 'FTP';
    22: Result := 'SSH';
    23: Result := 'Telnet';
    25: Result := 'SMTP';
    53: Result := 'DNS';
    80: Result := 'HTTP';
    81: Result := 'HTTP (alt)';
    110: Result := 'POP3';
    135: Result := 'MS RPC';
    139: Result := 'NetBIOS';
    143: Result := 'IMAP';
    443: Result := 'HTTPS';
    445: Result := 'SMB';
    515: Result := 'LPD printing';
    548: Result := 'AFP';
    554: Result := 'RTSP';
    587: Result := 'SMTP submission';
    631: Result := 'IPP printing';
    993: Result := 'IMAPS';
    995: Result := 'POP3S';
    1883: Result := 'MQTT';
    3389: Result := 'Remote Desktop';
    5000: Result := 'HTTP (UPnP)';
    5001: Result := 'HTTPS (alt)';
    5357: Result := 'WSD';
    5555: Result := 'ADB (Android)';
    5900: Result := 'VNC';
    62078: Result := 'Apple Lockdown';
    7676: Result := 'Samsung UPnP';
    8000: Result := 'HTTP (alt)';
    8001: Result := 'HTTP (alt)';
    8008: Result := 'Chromecast HTTP';
    8009: Result := 'Chromecast';
    8080: Result := 'HTTP (proxy)';
    8081: Result := 'HTTP (alt)';
    8443: Result := 'HTTPS (alt)';
    8883: Result := 'MQTT over TLS';
    8888: Result := 'HTTP (alt)';
    9100: Result := 'RAW printing';
    32400: Result := 'Plex Media Server';
  else
    Result := 'TCP';
  end;
end;

end.
