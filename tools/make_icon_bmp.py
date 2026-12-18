from PIL import Image
import struct, io, os
src = Image.open(r'docs\icon.png').convert('RGBA')
sizes = [16,20,24,32,40,48,64,128]
images=[]
for s in sizes:
    im = src.resize((s,s), Image.LANCZOS)
    # BMP pixel data: bottom-up BGRA
    px = im.load()
    rows=[]
    for y in range(s-1,-1,-1):
        row=bytearray()
        for x in range(s):
            r,g,b,a=px[x,y]
            row += bytes((b,g,r,a))
        rows.append(bytes(row))
    pixel=b''.join(rows)
    # AND mask: all zero, rows padded to 4 bytes
    mask_row = ((s+31)//32)*4
    mask = bytes(mask_row*s)
    hdr = struct.pack('<IiiHHIIiiII', 40, s, s*2, 1, 32, 0, len(pixel)+len(mask), 0, 0, 0, 0)
    data = hdr + pixel + mask
    images.append((s,data))
# ICO file
count=len(images)
out=bytearray()
out += struct.pack('<HHH',0,1,count)
offset = 6 + 16*count
for s,data in images:
    bw = 0 if s>=256 else s
    out += struct.pack('<BBBBHHII', bw, bw, 0, 0, 1, 32, len(data), offset)
    offset += len(data)
for s,data in images:
    out += data
open(r'resources\powereyes.ico','wb').write(out)
print('wrote icon', len(out), 'bytes, sizes', sizes)
