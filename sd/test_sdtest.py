# Roda sdtest.bin no py65 com um cartao SD simulado (SDHC ou SDSC) - v1.05
import sys, struct
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

def run(hc, partitioned=True):
    disk = {}
    mbr = bytearray(512); mbr[510:512] = b'\x55\xAA'
    vbr = bytearray(512); vbr[0:3] = b'\xEB\x58\x90'; vbr[3:11] = b'MSDOS5.0'
    vbr[0x52:0x5A] = b'FAT32   '; vbr[510:512] = b'\x55\xAA'
    if partitioned:
        mbr[0x1BE+4] = 0x0B; mbr[0x1BE+8:0x1BE+12] = struct.pack('<I', 8192)
        disk[0], disk[8192] = mbr, vbr
    else:
        disk[0] = vbr
    st = dict(cmd=bytearray(), out=bytearray(), rx=0xFF, cs=0, app=False, n41=0)
    def byte(b):
        if not st['cs']: return 0xFF
        if st['cmd'] or (b & 0xC0) == 0x40:
            st['cmd'].append(b)
            if len(st['cmd']) < 6: return 0xFF
            c, arg = st['cmd'][0] & 0x3F, int.from_bytes(st['cmd'][1:5], 'big')
            st['cmd'] = bytearray()
            o = [0xFF]
            if c == 0: o += [1]
            elif c == 8: o += [1, 0, 0, 1, 0xAA]
            elif c == 55: o += [1]; st['app'] = True
            elif c == 41: st['n41'] += 1; o += [0 if st['n41'] > 3 else 1]
            elif c == 58: o += [0, 0xC0 if hc else 0x80, 0xFF, 0x80, 0]
            elif c == 16: o += [0]
            elif c == 17:
                lba = arg if hc else arg // 512
                assert hc or arg % 512 == 0
                o += [0, 0xFF, 0xFF, 0xFE] + list(disk[lba]) + [0, 0]
            st['out'] = bytearray(o)
            return 0xFF
        return st['out'].pop(0) if st['out'] else 0xFF
    mem = ObservableMemory()
    mem.subscribe_to_write([0xC0F0], lambda a, v: st.__setitem__('rx', byte(v)))
    mem.subscribe_to_write([0xC0F1], lambda a, v: st.__setitem__('cs', v & 1))
    mem.subscribe_to_read([0xC0F0], lambda a: st['rx'])
    mem.subscribe_to_read([0xC0F1], lambda a: 0)
    code = open(sys.argv[1], 'rb').read()
    for i, v in enumerate(code): mem[0x4000+i] = v
    cpu = MPU(memory=mem, pc=0x4000); cpu.sp = 0xFD
    mem[0x1FE], mem[0x1FF] = 0xFF, 0x02          # RTS volta para $0300
    for _ in range(3_000_000):
        if cpu.pc == 0x0300: break
        cpu.step()
    r = [mem[0x1F00+i] for i in range(8)]
    ok = r[0] == 0 and r[7] == 0xA5 and r[2] == (3 if hc else 2) and cpu.sp == 0xFF
    if partitioned: ok = ok and bytes(mem[0x2200+i] for i in range(512)) == bytes(vbr)
    print('SDHC' if hc else 'SDSC', 'MBR' if partitioned else 'sem MBR', r, 'OK' if ok else 'FALHOU')

for hc in (True, False):
    for p in (True, False): run(hc, p)
