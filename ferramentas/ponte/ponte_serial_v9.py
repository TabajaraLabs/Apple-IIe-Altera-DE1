# ponte_serial_v8.py - v8 (21/12/2026): (4) desliga o "modo de edicao rapida" do console do Windows (um clique na janela congelava a ponte); (3) --apple: texto do Apple II (bit 7 ligado, so CR no fim da linha) vira ASCII com quebra de linha; (1) arquivo .uf2 em envio\\ grava o Raspberry Pi Pico sozinho: a ponte abre a porta a 1200 bps (o "toque" do SDK que poe o Pico em BOOTSEL), espera o drive RP2350/RP2040 (INFO_UF2.TXT), copia o .uf2 e reabre a porta; (2) se a porta sumir (Pico resetado/regravado, cabo), a ponte a reabre sozinha. Base v7 (28/11/2026): --stopbits 1|2 e diretiva #atpg (modo #raw) que entrega a porta ao tools/atpg_host.py do projeto AppleTree Pro Gold (boot, upload, run, keys, snap, all); a saida vai para o serial.log e cada captura de tela para <projeto>\\telas\\. Base v6 (20/11/2026): #recvbin ARQUIVO NBYTES recebe um binario da placa (manda $06 e grava os bytes crus, sem passar pelo filtro ESC); #sendbin informa a soma de 16 bits; o ACK $06 deixou de contar como lixo em alta velocidade e a verificacao de lixo fica desligada durante o #recvbin. Base v5 (13/11/2026): #sendbin ARQUIVO [bloco] envia um binario em blocos esperando o ACK ($06) da placa (usado pelo gravador de flash). Base v4 (13/11/2026): modo #raw com #chardelay (pausa entre caracteres; padrao 0,05 s). Base v3 (13/11/2026): acrescenta modo #raw (conversa com CP/M, BASIC e outros programas sem o prompt do monitor). Base: v2 (13/11/2026): vive em Claude\pontes e atende qualquer projeto (--dir ou projeto_atual.txt). Funcao igual a paragon_bridge.py v1.
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
PONTE SERIAL - PARAGON 50
=========================
Roda no Windows. Faz tres coisas ao mesmo tempo:
  1. Mostra na tela tudo o que a placa envia (como um terminal) e tudo o que
     voce digitar vai para a placa.
  2. Grava tudo em  <pasta>\\serial.log  (com hora), para o Claude poder ler.
  3. Serve os discos do CP/M-68K (disco\\A.dsk e disco\\B.dsk) quando a placa pedir.
  4. Observa a pasta  <pasta>\\envio\\ :
        arquivo .s19 / .srec -> carrega na placa (comando L) e depois executa
                                se o nome terminar em _run  (ex.: teste_run.s19)
        arquivo .txt         -> cada linha e enviada como comando ao monitor;
                                a ponte espera o prompt "> " entre as linhas.
                                Diretivas:  #wait 60   (segundos de espera por
                                comando, valido para as linhas seguintes)
     Depois de processado, o arquivo vai para  envio\\enviados\\  com a hora.

Uso:   py -3 ferramentas\\paragon_bridge.py --port COM9
Requer:  pip install pyserial        (feche o RealTerm antes: a porta so abre uma vez)
Sair:  Ctrl+C
"""
import argparse, os, sys, time, threading, shutil, datetime, re, hashlib

try:
    import serial
except ImportError:
    serial = None
try:
    import msvcrt
except ImportError:
    msvcrt = None

SECSZ = 128
class DiskServer:
    def __init__(self, paths, nsec=128 * 32, log=None):
        self.paths = paths            # dict drive -> caminho do arquivo .dsk
        self.nsec = nsec
        self.data = {}
        self.dirty = set()
        self.state = 0
        self.held = bytearray()
        self.pkt = bytearray()
        self.need = 0
        self.log = log or (lambda s: None)
        self.stats = {'R': 0, 'W': 0, 'err': 0}
        self.on_baud = None           # callback(codigo) para ESC 01 'B' codigo
        for d, p in paths.items(): self._load(d)

    def _load(self, d):
        p = self.paths[d]
        if os.path.exists(p):
            b = bytearray(open(p, 'rb').read())
        else:
            b = bytearray(b'\xE5' * (self.nsec * SECSZ))
            open(p, 'wb').write(b)
        if len(b) < self.nsec * SECSZ: b += b'\xE5' * (self.nsec * SECSZ - len(b))
        self.data[d] = b

    def flush(self):
        for d in list(self.dirty):
            open(self.paths[d], 'wb').write(self.data[d])
        self.dirty.clear()

    def feed(self, byte):
        """processa um byte vindo da placa; devolve (bytes_para_mostrar, bytes_resposta)"""
        out = b''; reply = b''
        if self.state == 0:
            if byte == 0x1B: self.state = 1; self.held = bytearray([byte])
            else: out = bytes([byte])
        elif self.state == 1:
            if byte == 0x01: self.state = 2; self.held.append(byte)
            else: out = bytes(self.held) + bytes([byte]); self.state = 0
        elif self.state == 2:
            if byte == ord('D'): self.state = 3; self.pkt = bytearray(); self.need = 5
            elif byte == ord('B'): self.state = 5
            else: out = bytes(self.held) + bytes([byte]); self.state = 0
        elif self.state == 5:
            self.state = 0
            if self.on_baud: self.on_baud(chr(byte))
        else:
            self.pkt.append(byte)
            if len(self.pkt) == 1:
                self.need = 5 + (SECSZ if byte == ord('W') else 0) + 1
            if len(self.pkt) == self.need:
                reply = self._handle(); self.state = 0
        return out, reply

    def _handle(self):
        p = bytes(self.pkt)
        if sum(p) & 0xFF != 0:
            self.stats['err'] += 1; self.log('checksum ruim do pedido'); return b''   # a placa faz timeout e repete
        cmd = chr(p[0]); drv = p[1]; lba = (p[2] << 16) | (p[3] << 8) | p[4]
        st = 0; data = b''
        if drv not in self.data or lba >= self.nsec: st = 1
        elif cmd == 'R':
            data = bytes(self.data[drv][lba * SECSZ:(lba + 1) * SECSZ]); self.stats['R'] += 1
        elif cmd == 'W':
            self.data[drv][lba * SECSZ:(lba + 1) * SECSZ] = p[5:5 + SECSZ]; self.dirty.add(drv); self.stats['W'] += 1
            if self.stats['W'] % 8 == 0: self.flush()
        else: st = 2
        body = bytes([st]) + (data if cmd == 'R' and st == 0 else b'')
        return bytes([0xA5]) + body + bytes([(-sum(body)) & 0xFF])


def ts():
    return datetime.datetime.now().strftime("%H:%M:%S.%f")[:-3]

class Bridge:
    def __init__(self, ser, base, log_path):
        self.ser = ser; self.base = base
        self.envio = os.path.join(base, "envio"); self.done = os.path.join(self.envio, "enviados")
        os.makedirs(self.done, exist_ok=True)
        self.log = open(log_path, "a", encoding="utf-8", errors="replace", buffering=1)
        self.rxbuf = ""; self.lock = threading.Lock(); self.linebuf = ""; self.last_rx = time.time()
        self.busy = False; self.running = True
        # servidor de disco do CP/M-68K: disco\\A.dsk e disco\\B.dsk (512 KB cada, criados se nao existirem)
        ddir = os.path.join(base, "disco"); os.makedirs(ddir, exist_ok=True)
        self.ds = DiskServer({0: os.path.join(ddir, "A.dsk"), 1: os.path.join(ddir, "B.dsk")},
                             log=lambda s: self.event("disco: " + s))
        self.last_flush = time.time()
        self.base_baud = getattr(ser, "baudrate", 9600) or 9600
        self.rates = {"0": self.base_baud, "1": 19200, "2": 38400, "3": 57600, "4": 115200, "5": 230400, "6": 460800}   # v9: 230400 e 460800 (Apple IIe na DE1)
        self.probation = None; self.speed_t0 = time.time(); self.speed_n0 = 0
        self.paused = False; self.rx_idle = False          # v7: #atpg
        self.apple = False                                  # v8: --apple
        self.cap = None; self.cap_need = 0; self.cap_hdr = False; self.cap_done = threading.Event()   # v6: #recvbin
        self.ds.on_baud = self.on_baud
        # estatistica de tempo por velocidade: periodo entre pedidos e tempo gasto pela ponte em cada resposta
        self.tm = {"t": [], "h": []}
        _orig = self.ds._handle
        def _timed():
            t0 = time.time(); r = _orig(); t1 = time.time()
            self.tm["t"].append(t0); self.tm["h"].append(t1 - t0); return r
        self.ds._handle = _timed
        self.event("ponte iniciada, porta %s" % getattr(ser, "port", "?"))

    # ---- troca de velocidade pedida pela placa (ESC 01 'B' codigo) -----------
    def set_baud(self, rate, why):
        n = self.ds.stats["R"] + self.ds.stats["W"]
        t, h = self.tm["t"], self.tm["h"]
        if len(t) >= 3:
            per = [t[i + 1] - t[i] for i in range(len(t) - 1)]
            per.sort()
            self.event("a %d bps: %d setores; periodo entre pedidos: mediana %.0f ms, minimo %.0f ms; tempo da ponte por resposta: %.1f ms" % (
                self.ser.baudrate, len(t), per[len(per) // 2] * 1000, per[0] * 1000, sum(h) / len(h) * 1000))
        self.tm["t"] = []; self.tm["h"] = []
        try:
            self.ser.flush(); time.sleep(0.05); self.ser.baudrate = rate
        except Exception as e:
            self.event("nao consegui mudar para %d bps: %s" % (rate, e)); return
        self.speed_t0 = time.time(); self.speed_n0 = n
        self.event("velocidade da ponte: %d bps (%s)" % (rate, why))

    def on_baud(self, code):
        if code == "K":                       # placa confirma que a nova velocidade funciona
            self.probation = None; self.event("velocidade confirmada pela placa"); return
        if code in self.rates:
            self.set_baud(self.rates[code], "pedido da placa")
            self.probation = None if code == "0" else time.time() + 8.0

    def check_probation(self):
        if self.probation and time.time() > self.probation:
            self.probation = None; self.set_baud(self.base_baud, "sem confirmacao em 8 s: voltando")

    # placa resetada/religada enquanto a ponte esta rapida: o monitor volta a 9600 bps e a ponte
    # (ainda a 57600) recebe lixo. Muitos bytes nao imprimiveis em sequencia => volta para a velocidade base.
    def check_garbage(self, data):
        if self.ser.baudrate == self.base_baud or self.cap is not None: self.bad = []; return
        now = time.time()
        ok = set(b"\r\n\t\b\a\x1b\x0c\x06") | set(range(32, 127))    # v6: $06 (ACK do #sendbin) nao e lixo
        self.bad = [t for t in getattr(self, "bad", []) if now - t < 1.0] + [now for c in data if c not in ok]
        if len(self.bad) >= 6:
            self.bad = []; self.probation = None
            self.set_baud(self.base_baud, "lixo na linha (placa resetada?): voltando a velocidade inicial")
            self.event("tecle Enter (ou resete a placa de novo) para ver o menu a %d bps" % self.base_baud)

    # ---- log -----------------------------------------------------------
    def event(self, msg):
        line = "[%s] [ponte] %s" % (ts(), msg)
        self.log.write(line + "\n")
        sys.stdout.write("\n" + line + "\n"); sys.stdout.flush()

    def _log_rx(self, text):
        for ch in text:
            if ch == "\n":
                self.log.write("[%s] %s\n" % (ts(), self.linebuf.rstrip("\r"))); self.linebuf = ""
            else:
                self.linebuf += ch

    # ---- recepcao ------------------------------------------------------
    def rx_loop(self):
        while self.running:
            if self.paused:                                   # v7: porta emprestada ao atpg_host
                self.rx_idle = True; time.sleep(0.01); continue
            self.rx_idle = False
            try:
                n = self.ser.in_waiting
                data = self.ser.read(n if n else 1)
            except Exception as e:
                self.event("erro de leitura: %s" % e); self.reabre(); continue
            if data:
                if self.cap is not None and not self.cap_done.is_set():          # v6: #recvbin (bytes crus)
                    self.last_rx = time.time()
                    while data and not self.cap_done.is_set():
                        if self.cap_hdr:                                        # 2 bytes: numero de blocos
                            take = data[:2 - len(self.cap)]; self.cap += take; data = data[len(take):]
                            if len(self.cap) == 2:
                                self.cap_need = (self.cap[0] | (self.cap[1] << 8)) * 512
                                self.cap_hdr = False; self.cap = bytearray()
                                if self.cap_need == 0: self.cap_done.set()
                            continue
                        take = data[:self.cap_need - len(self.cap)]; self.cap += take; data = data[len(take):]
                        if len(self.cap) >= self.cap_need: self.cap_done.set()
                    if not data: continue
                shown = bytearray(); 
                for byte in data:
                    o, r = self.ds.feed(byte)
                    shown += o
                    if r:
                        try: self.ser.write(r); self.ser.flush()
                        except Exception as e: self.event("erro ao responder disco: %s" % e)
                data = bytes(shown)
                if not data: continue
                if self.apple:                                  # v8: Apple II manda $8D, $C1... (bit 7) e so CR
                    data = bytes(b & 0x7F for b in data).replace(b"\r", b"\r\n")
                self.check_garbage(data)
                text = data.decode("latin-1")
                sys.stdout.write(text.replace("\r\n", "\n").replace("\r", "\n") if False else text)
                sys.stdout.flush()
                with self.lock:
                    self.rxbuf += text; self.last_rx = time.time()
                    self._log_rx(text)
            else:
                self.check_probation()
                if self.ds.dirty and time.time() - self.last_rx > 2: self.ds.flush()
                if self.linebuf and time.time() - self.last_rx > 0.4:
                    with self.lock:
                        self.log.write("[%s] %s\n" % (ts(), self.linebuf)); self.linebuf = ""

    # ---- v8: reabrir a porta e gravar o Pico --------------------------------
    def reabre(self, limite=None):
        """Fecha a porta e tenta reabri-la a cada 0,5 s (ate 'limite' s, ou para sempre). Devolve True se reabriu."""
        try: self.ser.close()
        except Exception: pass
        t0 = time.time()
        while self.running and (limite is None or time.time() - t0 < limite):
            time.sleep(0.5)
            try:
                self.ser = self.abre(); self.event("porta %s reaberta" % self.porta); return True
            except Exception:
                pass
        return False

    def acha_drive_uf2(self):
        for L in "DEFGHIJKLMNOPQRSTUVWXYZ":
            p = L + ":\\INFO_UF2.TXT"
            try:
                if os.path.exists(p):
                    info = open(p, errors="replace").read()
                    if "RP2350" in info or "RP2040" in info: return L + ":\\", info
            except Exception:
                pass
        return None, None

    def do_uf2(self, path):
        nome = os.path.basename(path)
        self.event("gravando %s no Pico: pedindo BOOTSEL (porta a 1200 bps)" % nome)
        self.paused = True
        t0 = time.time()
        while not self.rx_idle and time.time() - t0 < 2: time.sleep(0.01)
        drv, info = self.acha_drive_uf2()
        if drv is None:
            try:
                self.ser.baudrate = 1200; time.sleep(0.2)
            except Exception as e:
                self.event("aviso ao mudar para 1200 bps: %s" % e)
            try: self.ser.close()
            except Exception: pass
            t0 = time.time()
            while time.time() - t0 < 45:
                drv, info = self.acha_drive_uf2()
                if drv: break
                if time.time() - t0 > 12 and int(time.time() - t0) % 10 == 0:
                    self.event("o Pico nao entrou em BOOTSEL sozinho: segure o botao BOOTSEL e ligue/reset o Pico")
                    time.sleep(1)
                time.sleep(0.3)
        if drv is None:
            self.event("ERRO: drive do Pico nao apareceu em 45 s; gravacao cancelada")
        else:
            self.event("drive %s encontrado (%s); copiando %s" % (drv, info.splitlines()[1].strip() if len(info.splitlines()) > 1 else "?", nome))
            try:
                shutil.copyfile(path, os.path.join(drv, nome)); self.event("copia concluida; o Pico reinicia sozinho")
            except Exception as e:
                self.event("ERRO na copia: %s" % e)
        ok = self.reabre(limite=30)
        if not ok: self.event("porta nao voltou em 30 s; continuo tentando"); self.reabre()
        self.paused = False
        self.event("gravacao de %s terminada" % nome)

    def send(self, text, delay=0.0):
        for ch in text:
            self.ser.write(ch.encode("latin-1")); self.ser.flush()
            if delay: time.sleep(delay)

    def clear_rx(self):
        with self.lock: self.rxbuf = ""

    def wait_for(self, patterns, timeout, poll=0.05):
        """espera ate que rxbuf contenha algum dos padroes (regex); devolve o texto ou None"""
        t0 = time.time()
        while time.time() - t0 < timeout:
            with self.lock: buf = self.rxbuf
            for p in patterns:
                if re.search(p, buf): return buf
            time.sleep(poll)
        return None

    def wait_prompt(self, timeout):
        return self.wait_for([r"> $"], timeout)

    def sync(self):
        """garante que o monitor esta no prompt"""
        for _ in range(3):
            self.clear_rx(); self.send("\r")
            if self.wait_prompt(1.5) is not None: return True
        return False

    # ---- processamento da pasta envio -----------------------------------
    def stable(self, path):
        try:
            s1 = os.path.getsize(path); time.sleep(0.5); return s1 == os.path.getsize(path) and s1 > 0
        except OSError:
            return False

    def archive(self, path):
        dest = os.path.join(self.done, datetime.datetime.now().strftime("%Y%m%d_%H%M%S_") + os.path.basename(path))
        shutil.move(path, dest)

    def do_srec(self, path):
        name = os.path.basename(path); run = os.path.splitext(name)[0].lower().endswith("_run")
        self.event("carregando %s%s" % (name, " (e executa)" if run else ""))
        if not self.sync(): self.event("monitor nao respondeu com prompt; abortado"); return
        self.clear_rx(); self.send("L\r")
        if self.wait_for([r"Envie"], 3) is None: self.event("sem resposta ao comando L"); return
        with open(path, "r", errors="replace") as f: lines = [l.strip() for l in f if l.strip()]
        self.clear_rx()
        for l in lines:
            self.send(l + "\r"); time.sleep(0.03)
        res = self.wait_for([r"OK registros=\w+ entrada=\w+", r"ERRO"], 15)
        if res is None: self.event("sem confirmacao do carregamento"); return
        m = re.search(r"OK registros=\w+ entrada=\w+", res)
        if not m: self.event("falha no carregamento (ver log)"); return
        self.event("carga concluida: " + m.group(0))
        self.wait_prompt(3)
        if run:
            self.clear_rx(); self.send("G\r"); self.wait_prompt(10)
            self.event("G executado")

    def do_txt(self, path):
        self.event("executando comandos de %s" % os.path.basename(path))
        with open(path, "r", errors="replace") as f: lines = [l.rstrip("\r\n") for l in f]
        first = next((l for l in lines if l.strip()), "")
        if first.lower().startswith("#raw"):
            return self.do_raw(path, lines)
        if not self.sync(): self.event("monitor nao respondeu com prompt; abortado"); return
        wait = 10.0
        for l in lines:
            if not l.strip(): continue
            if l.startswith("#"):
                m = re.match(r"#wait\s+([\d.]+)", l)
                if m: wait = float(m.group(1))
                continue
            self.clear_rx(); self.event("envio: " + l); self.send(l + "\r")
            if self.wait_prompt(wait) is None: self.event("sem prompt apos '%s' em %.0f s" % (l, wait))
        self.event("fim de %s" % os.path.basename(path))

    def sendbin(self, rel, blk, first_timeout=90.0, ack_timeout=8.0):
        """envia um arquivo binario em blocos de 'blk' bytes; antes de cada bloco espera o byte ACK ($06) da placa"""
        fp = rel if os.path.isabs(rel) else os.path.join(self.base, rel)
        data = open(fp, "rb").read(); n = len(data); sent = 0; nb = (n + blk - 1) // blk
        self.event("sendbin: %s (%d bytes, %d blocos de %d)" % (os.path.basename(fp), n, nb, blk))
        t0 = time.time(); ok = False
        for i in range(nb):
            if self.wait_for([r"\x06"], first_timeout if i == 0 else ack_timeout, poll=0.002) is None:   # v6: 2 ms
                self.event("sendbin: sem ACK antes do bloco %d/%d; abortado" % (i, nb)); return False
            self.clear_rx()
            self.ser.write(data[i * blk:(i + 1) * blk]); self.ser.flush(); sent += min(blk, n - i * blk)
            if i % 64 == 63: self.event("sendbin: %d/%d blocos" % (i + 1, nb))
        self.event("sendbin: %d bytes enviados em %.1f s (%.1f KB/s), soma %04X" % (sent, time.time() - t0,
                   sent / 1024.0 / max(time.time() - t0, 0.001), sum(data[:sent]) & 0xFFFF)); return True

    def recvbin(self, rel, n=0, idle_to=12.0):
        """v6: recebe dados crus da placa e grava em 'rel' (relativo a pasta do projeto). Manda $06 (pode mandar).
        n = 0: os 2 primeiros bytes recebidos sao o numero de blocos de 512 (protocolo do serimg); n > 0: n bytes.
        Para se ficar idle_to s sem dados. Grava o que chegou e informa a soma de 16 bits."""
        fp = rel if os.path.isabs(rel) else os.path.join(self.base, rel)
        os.makedirs(os.path.dirname(fp) or ".", exist_ok=True)
        self.cap_done.clear(); self.cap_hdr = (n == 0); self.cap_need = n; self.cap = bytearray()
        self.event("recvbin: esperando %s para %s" % ("o cabecalho" if n == 0 else "%d bytes" % n, os.path.basename(fp)))
        self.ser.write(b"\x06"); self.ser.flush()
        t0 = time.time(); last_n = -1; last_t = t0; prox = 65536; anunciado = False
        while not self.cap_done.is_set():
            time.sleep(0.1)
            if not self.cap_hdr and not anunciado:
                anunciado = True; self.event("recvbin: %d blocos (%d bytes)" % (self.cap_need // 512, self.cap_need))
            k = len(self.cap) if not self.cap_hdr else -1
            if k != last_n: last_n = k; last_t = time.time()
            elif time.time() - last_t > idle_to: break
            if k >= prox: self.event("recvbin: %d/%d bytes" % (k, self.cap_need)); prox += 65536
        data = bytes(self.cap); need = self.cap_need; self.cap = None; self.cap_hdr = False
        open(fp, "wb").write(data)
        dt = max(time.time() - t0, 0.001)
        self.event("recvbin: %d de %d bytes gravados em %s em %.1f s (%.1f KB/s), soma %04X%s" % (
            len(data), need, os.path.basename(fp), dt, len(data) / 1024.0 / dt, sum(data) & 0xFFFF,
            "" if (len(data) == need and need) else "  INCOMPLETO"))
        return len(data) == need and need > 0

    def atpg(self, arg):
        """v7: #atpg boot | upload ARQ | run | snap | keys TECLAS | all ARQ [TECLAS]
        Usa as funcoes de <projeto>\\tools\\atpg_host.py com a recepcao da ponte pausada."""
        import importlib.util, io, contextlib
        pr = arg.split(None, 1); cmd = pr[0].lower(); rest = pr[1] if len(pr) > 1 else ""
        fp = os.path.join(self.base, "tools", "atpg_host.py")
        spec = importlib.util.spec_from_file_location("atpg_host", fp); h = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(h)
        path = lambda r: r if os.path.isabs(r) else os.path.join(self.base, r)
        self.event("atpg: " + arg)
        self.paused = True; t0 = time.time()
        while not self.rx_idle and time.time() - t0 < 1: time.sleep(0.01)
        out = io.StringIO(); s = self.ser; old_to = s.timeout
        try:
            with contextlib.redirect_stdout(out):
                if cmd == "boot": h.boot(s)
                elif cmd == "upload": h.upload(s, path(rest.strip()))
                elif cmd == "run": h.run(s)
                elif cmd == "snap": h.snap(s)
                elif cmd == "keys": h.keys(s, rest.strip())
                elif cmd == "all":
                    p2 = rest.split(None, 1)
                    if h.boot(s) and h.upload(s, path(p2[0])):
                        h.run(s); time.sleep(4)
                        h.keys(s, (p2[1].strip() if len(p2) > 1 else "") + "{SNAP}")
                else: print("comando #atpg desconhecido: " + cmd)
        except Exception as e:
            print("erro no atpg_host: %s" % e)
        finally:
            s.timeout = old_to; self.paused = False
        txt = out.getvalue().replace("\r", "\n")
        with self.lock:
            for ln in txt.split("\n"):
                if ln.strip(): self.log.write("[%s] %s\n" % (ts(), ln))
            self.log.flush()
        sys.stdout.write(txt); sys.stdout.flush()
        if "+" + "-" * 80 + "+" in txt:                        # houve captura de tela
            d = os.path.join(self.base, "telas"); os.makedirs(d, exist_ok=True)
            fn = os.path.join(d, datetime.datetime.now().strftime("tela_%Y%m%d_%H%M%S.txt"))
            with open(fn, "w", encoding="utf-8") as f: f.write(txt)
            self.event("atpg: tela gravada em telas\\" + os.path.basename(fn))
        self.event("atpg: fim de " + cmd)

    def do_raw(self, path, lines):
        """Modo #raw: nao exige o prompt do monitor. Envia cada linha e espera a placa ficar em silencio
        (idle) por 'idle' s, no maximo 'wait' s. Diretivas: #raw, #idle N (padrao 1.5), #wait N (padrao 10),
        #pause N (espera N s sem enviar), #ctrl X (envia Ctrl+X, ex.: #ctrl C), #nocr (a proxima linha vai sem CR)."""
        wait, idle, nocr, cdel = 10.0, 1.5, False, 0.05
        for l in lines:
            if not l.strip(): continue
            if l.startswith("#"):
                m = re.match(r"#(\w+)\s*(\S*)", l); k, v = m.group(1).lower(), m.group(2)
                if k == "atpg" and v:                     # v7
                    self.atpg(l.split(None, 1)[1]); continue
                if k == "sendbin" and v:
                    pr = l.split(); self.sendbin(pr[1], int(pr[2]) if len(pr) > 2 else 256); continue
                if k == "recvbin" and v:
                    pr = l.split(); self.recvbin(pr[1], int(pr[2]) if len(pr) > 2 else 0); continue
                if k == "wait" and v: wait = float(v)
                elif k == "idle" and v: idle = float(v)
                elif k == "chardelay" and v: cdel = float(v)
                elif k == "pause" and v: time.sleep(float(v))
                elif k == "nocr": nocr = True
                elif k == "ctrl" and v:
                    self.event("envio: Ctrl+" + v.upper()); self.send(chr(ord(v.upper()) - 64))
                continue
            self.clear_rx(); self.event("envio: " + l); self.send(l + ("" if nocr else "\r"), cdel); nocr = False
            t0 = time.time(); self.last_rx = time.time()
            while time.time() - t0 < wait:
                time.sleep(0.05)
                if time.time() - self.last_rx > idle: break
        self.event("fim de %s (modo raw)" % os.path.basename(path))

    def scan(self):
        for fn in sorted(os.listdir(self.envio)):
            p = os.path.join(self.envio, fn)
            if not os.path.isfile(p) or fn.startswith("_"): continue
            ext = os.path.splitext(fn)[1].lower()
            if ext not in (".s19", ".srec", ".s28", ".s37", ".txt", ".uf2"): continue
            if not self.stable(p): continue
            self.busy = True
            try:
                if ext == ".uf2": self.do_uf2(p)
                elif ext == ".txt": self.do_txt(p)
                else: self.do_srec(p)
            except Exception as e:
                self.event("erro: %s" % e)
            finally:
                self.busy = False
            self.archive(p)

    # ---- teclado ---------------------------------------------------------
    def kbd_loop(self):
        if msvcrt is None: return
        while self.running:
            if msvcrt.kbhit():
                ch = msvcrt.getwch()
                if ch in ("\x00", "\xe0"): msvcrt.getwch(); continue
                if ch == "\r": out = "\r"
                elif ch == "\x08": out = "\x08"
                elif ch == "\x03": self.running = False; break
                elif ch == "\x12": self.set_baud(self.base_baud, "Ctrl+R: voltando a velocidade inicial"); continue
                else: out = ch
                if not self.busy:
                    try: self.ser.write(out.encode("latin-1", "replace"))
                    except Exception: pass
            else:
                time.sleep(0.02)

    def run(self):
        threading.Thread(target=self.rx_loop, daemon=True).start()
        threading.Thread(target=self.kbd_loop, daemon=True).start()
        print("Ponte ativa. Digite para falar com a placa; arquivos em %s sao enviados sozinhos. Ctrl+C sai." % self.envio)
        try:
            while self.running:
                self.check_probation(); self.scan(); time.sleep(0.5)
        except KeyboardInterrupt:
            pass
        self.running = False; self.ds.flush(); self.event("ponte encerrada (discos gravados)"); self.log.close()

def sem_edicao_rapida():
    """v8: no Windows, um clique na janela entra em modo de selecao e congela qualquer escrita no console
    (a ponte parava no meio de um envio). Desliga ENABLE_QUICK_EDIT_MODE no console de entrada."""
    if os.name != "nt": return
    try:
        import ctypes
        k = ctypes.windll.kernel32; h = k.GetStdHandle(-10); m = ctypes.c_uint32()
        if k.GetConsoleMode(h, ctypes.byref(m)):
            k.SetConsoleMode(h, (m.value & ~0x0040) | 0x0080)   # tira QUICK_EDIT, liga EXTENDED_FLAGS
    except Exception:
        pass

def main():
    sem_edicao_rapida()
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", default="COM9"); ap.add_argument("--baud", type=int, default=57600)
    ap.add_argument("--stopbits", type=int, default=1, choices=(1, 2), help="v7: 2 para a Super Serial Card (AppleTree)")
    ap.add_argument("--apple", action="store_true", help="v8: limpa o bit 7 e quebra a linha no CR (console do Apple II)")
    ap.add_argument("--dir", default=None, help="pasta do projeto (serial.log, envio\\, disco\\). Padrao: o projeto indicado em projeto_atual.txt")
    a = ap.parse_args()
    if a.dir is None:
        try: nome = open(os.path.join(here, "projeto_atual.txt"), encoding="utf-8").read().strip()
        except OSError: nome = "Paragon50"
        a.dir = os.path.join(os.path.dirname(here), nome)
    a.dir = os.path.abspath(a.dir); os.makedirs(a.dir, exist_ok=True)
    print("Projeto:", a.dir)
    if serial is None:
        print("Falta o pyserial. Instale com:  py -3 -m pip install pyserial"); sys.exit(1)
    abre = lambda: serial.Serial(a.port, a.baud, bytesize=8, parity="N", stopbits=a.stopbits, timeout=0.05, rtscts=False, xonxoff=False)
    ser = None
    while ser is None:                                  # v8: espera a porta aparecer (Pico ainda em BOOTSEL, cabo solto)
        try: ser = abre()
        except Exception as e: print("porta %s indisponivel (%s); tentando de novo..." % (a.port, e)); time.sleep(2)
    b = Bridge(ser, a.dir, os.path.join(a.dir, "serial.log")); b.abre = abre; b.porta = a.port; b.apple = a.apple; b.run()

if __name__ == "__main__":
    main()
