/* AP2E - rede da Uthernet II (W5100 virtual) para o Apple IIe na DE1 - v1.02
 * Para o ESP-01 (ou qualquer ESP8266), ligado a FPGA so por TX e RX.
 * A memoria e os registradores do W5100 ficam na FPGA (src/uthernet.vhd e src/esp_uart.vhd).
 * Portado do w5100.c v1.03 da MasterEMU Pipico2: TCP, UDP, DNS virtual e MACRAW sobre o lwIP.
 *
 * Ligacao (GPIO_0 da DE1):  RXD <- pino 1    TXD -> pino 2    GPIO0 <- pino 3    RST <- pino 6
 *                           CH_PD em 3,3 V;  VCC em 3,3 V de um regulador proprio;  GND -> pino 12
 * A serial trabalha a 80 MHz / 28 = 2,857 Mbps, a mesma da FPGA (14,2857 MHz / 5).  Por isso o
 * programa nao escreve mensagens nela: o registro aparece na pagina de configuracao.
 * Placa no Arduino: Generic ESP8266 Module, 512K (FS:none), lwIP "v2 Higher Bandwidth". */
#include <ESP8266WiFi.h>
#include <ESP8266WebServer.h>
#include "lwip/tcp.h"
#include "lwip/udp.h"
#include "lwip/dns.h"
#include "lwip/netif.h"
extern "C" void (*phy_capture)(int netif_idx, const char *data, size_t len, int out, int success);

#define VERSAO "1.02"
#define P_LED 2                                        /* so o ESP-01S tem LED aqui */
#define REDE_AP "AP2E-REDE"

enum { W5_OPEN = 1, W5_LISTEN = 2, W5_CONNECT = 4, W5_DISCON = 8, W5_CLOSE = 0x10, W5_SEND = 0x20 };
enum { FECHADO = 0, INIT_ = 0x13, ESCUTA = 0x14, SYN = 0x15, LIGADO = 0x17, FIM_REMOTO = 0x1C, UDP_ = 0x22, MACRAW = 0x42 };
enum { I_CON = 1, I_DISCON = 2, I_RECV = 4, I_TIMEOUT = 8, I_SENDOK = 0x10 };
enum { R_ESTADO = 0x8000, R_ID = 0x8001, R_IR = 0x8004, R_ZERA = 0x8008, R_PONT = 0x8020 };

/* ------------------------------------------------------------ registro, mostrado na pagina */
static char reg_t[1200]; static uint16_t reg_n;
static void regl(const char *f, ...) {
  char l[120]; va_list a; va_start(a, f); int n = snprintf(l, sizeof l, "%lu.%lus ", millis() / 1000, millis() / 100 % 10);
  n += vsnprintf(l + n, sizeof l - n, f, a); va_end(a); if (n >= (int)sizeof l) n = sizeof l - 1;
  while (reg_n + n >= (int)sizeof reg_t) {              /* cheio: esquece a linha mais antiga */
    char *q = (char *)memchr(reg_t, '\n', reg_n); uint16_t c = q ? q - reg_t + 1 : reg_n;
    memmove(reg_t, reg_t + c, reg_n - c); reg_n -= c;
  }
  memcpy(reg_t + reg_n, l, n); reg_n += n; reg_t[reg_n] = 0;
}
/* ------------------------------------------------------------ serial com a FPGA
 * Pacote: 5A A5 n comando endereco(2) dados.  Comando 02 grava, 03 le.  Os pedacos cabem na fila de
 * 128 bytes do proprio chip: nada se perde se o Wi-Fi tomar o processador no meio. */
#define VEL 2857143
#define PEDACO 112
static bool mudo; static uint32_t t_mudo, falhas;       /* depois de uma falha, 25 ms calado para a FPGA recomecar */
static inline uint8_t na_fila() { return (USS(0) >> USRXC) & 0xFF; }
static inline void tx(uint8_t v) { while (((USS(0) >> USTXC) & 0xFF) >= 126) {} USF(0) = v; }
static bool pode() {
  if (mudo && millis() - t_mudo > 25) { while (na_fila()) (void)USF(0); mudo = false; }
  return !mudo;
}
static void cab(uint8_t c, uint16_t e, uint8_t n) { tx(0x5A); tx(0xA5); tx(n); tx(c); tx(e >> 8); tx(e & 255); }
static void le(uint16_t e, uint8_t *d, uint16_t n) {
  while (n) {
    uint8_t l = n > PEDACO ? PEDACO : n, k = 0;
    if (pode()) {
      while (na_fila()) (void)USF(0);
      cab(3, e, l);
      uint32_t t = micros();
      while (k < l) {
        if (na_fila()) { d[k++] = USF(0); t = micros(); }
        else if (micros() - t > 2000) { mudo = true; t_mudo = millis(); falhas++; break; }
      }
    }
    while (k < l) d[k++] = 0;
    d += l; e += l; n -= l;
  }
}
static void poe(uint16_t e, const uint8_t *d, uint16_t n) {
  while (n) {
    uint8_t l = n > PEDACO ? PEDACO : n;
    if (pode()) { cab(2, e, l); for (uint8_t k = 0; k < l; k++) tx(d[k]); }
    d += l; e += l; n -= l;
  }
}
static uint8_t le8(uint16_t e) { uint8_t v; le(e, &v, 1); return v; }
static void poe8(uint16_t e, uint8_t v) { poe(e, &v, 1); }
static uint16_t le16(uint16_t e) { uint8_t v[2]; le(e, v, 2); return v[0] << 8 | v[1]; }
static void poe16(uint16_t e, uint16_t v) { uint8_t b[2] = { (uint8_t)(v >> 8), (uint8_t)v }; poe(e, b, 2); }

typedef struct {
  struct tcp_pcb *tcp; struct udp_pcb *udp;
  struct pbuf *fila; uint16_t tirado;                  /* recebido e ainda nao posto na memoria de RX */
  uint16_t rx_wr, tx_rd, rx_tam, tx_tam, rx_base, tx_base;
  uint8_t estado, modo, fim, enviando, resolvendo, desliga, n; uint32_t ger;
} so_t;
static so_t S[4];
static bool rede, fpga;
static uint8_t quadro[1520], mac_apple[6];
static uint32_t q_rx, q_tx, q_perdidos, q_erros, bytes_rx, bytes_tx;
static ESP8266WebServer web(80);

#define SREG(k, r) (uint16_t)(0x400 + 0x100 * (k) + (r))
static void ir(int k, uint8_t b) { poe8(R_IR + k, b); }
static void sr(int k, uint8_t v) { S[k].estado = v; poe8(SREG(k, 3), v); }
static void cr0(int k) { poe8(SREG(k, 1), 0); }
static void ip_reg(int k, ip_addr_t *a) { uint8_t b[4]; le(SREG(k, 12), b, 4); IP_ADDR4(a, b[0], b[1], b[2], b[3]); }
static void poe_ip(int k, const ip_addr_t *a) { uint32_t v = ip4_addr_get_u32(ip_2_ip4(a)); poe(SREG(k, 12), (uint8_t *)&v, 4); }
static void poe_rx_wr(int k, uint16_t v) { S[k].rx_wr = v; poe16(R_PONT + 8 * k, v); }
static void poe_tx_rd(int k, uint16_t v) { S[k].tx_rd = v; poe16(R_PONT + 8 * k + 2, v); poe16(SREG(k, 0x22), v); }
static uint16_t tx_alvo(int k) { return le16(R_PONT + 8 * k + 4); }
static uint16_t rd_ack(int k) { return le16(R_PONT + 8 * k + 6); }

static void solta(int k) {                             /* larga o que houver no lwIP */
  so_t *s = &S[k];
  s->ger++; s->resolvendo = 0; s->enviando = 0; s->fim = 0; s->desliga = 0;
  if (s->fila) { pbuf_free(s->fila); s->fila = 0; s->tirado = 0; }
  if (s->tcp) {
    struct tcp_pcb *p = s->tcp; s->tcp = 0; tcp_arg(p, 0);
    if (p->state == LISTEN) { tcp_accept(p, 0); tcp_close(p); }
    else { tcp_recv(p, 0); tcp_err(p, 0); if (tcp_close(p) != ERR_OK) tcp_abort(p); }
  }
  if (s->udp) { udp_remove(s->udp); s->udp = 0; }
}
static void tamanhos() {
  uint8_t ms[2]; le(0x1A, ms, 2);                      /* RMSR, TMSR */
  for (int t = 0; t < 2; t++) {
    uint32_t b = t ? 0x4000 : 0x6000, fim = b + 0x2000; uint8_t v = ms[t];
    for (int k = 0; k < 4; k++, v >>= 2) {
      uint32_t n = 1024u << (v & 3); if (b + n > fim) n = fim - b;
      if (t) { S[k].tx_base = b; S[k].tx_tam = n; } else { S[k].rx_base = b; S[k].rx_tam = n; }
      b += n;
    }
  }
}
/* ------------------------------------------------------------ recepcao */
static uint16_t livre(int k) { uint16_t u = S[k].rx_wr - rd_ack(k); return S[k].rx_tam > u + 1 ? S[k].rx_tam - u - 1 : 0; }
static void poe_rx(int k, uint16_t *p, const uint8_t *d, uint16_t n) {
  while (n) {
    uint16_t i = *p & (S[k].rx_tam - 1), l = S[k].rx_tam - i; if (l > n) l = n;
    poe(S[k].rx_base + i, d, l); d += l; n -= l; *p += l; bytes_rx += l;
  }
}
static void rx_tcp(int k) {
  so_t *s = &S[k]; uint16_t l = s->fila ? livre(k) : 0, p = s->rx_wr, feito = 0;
  while (s->fila && l) {
    struct pbuf *b = s->fila; uint16_t n = b->len - s->tirado; if (n > l) n = l;
    poe_rx(k, &p, (uint8_t *)b->payload + s->tirado, n);
    l -= n; feito += n; s->tirado += n;
    if (s->tirado == b->len) { s->fila = b->next; if (b->next) pbuf_ref(b->next); pbuf_free(b); s->tirado = 0; }
  }
  if (feito) { poe_rx_wr(k, p); ir(k, I_RECV); if (s->tcp) tcp_recved(s->tcp, feito); }
  if (s->fim && !s->fila && s->estado == LIGADO) { sr(k, FIM_REMOTO); ir(k, I_DISCON); }     /* so depois de entregar tudo */
}
static err_t cb_recv(void *a, struct tcp_pcb *p, struct pbuf *b, err_t) {
  so_t *s = (so_t *)a;
  if (!s) { if (b) { tcp_recved(p, b->tot_len); pbuf_free(b); } return ERR_OK; }
  if (!b) s->fim = 1; else if (s->fila) pbuf_cat(s->fila, b); else { s->fila = b; s->tirado = 0; }
  return ERR_OK;
}
static void cb_err(void *a, err_t e) {                 /* o lwIP ja liberou o pcb */
  so_t *s = (so_t *)a; if (!s) return;
  int k = s->n; s->tcp = 0; uint8_t antes = s->estado;
  regl("socket %d: conexao %s (lwIP %d)\n", k, antes == SYN ? "recusada ou sem resposta" : "caiu", e);
  solta(k); sr(k, FECHADO); ir(k, antes == SYN ? I_TIMEOUT : I_DISCON);
}
static err_t cb_ligou(void *a, struct tcp_pcb *, err_t) {
  so_t *s = (so_t *)a; if (!s) return ERR_OK;
  ir(s->n, I_CON); sr(s->n, LIGADO); regl("socket %d: conectado\n", s->n); return ERR_OK;
}
static err_t cb_aceita(void *a, struct tcp_pcb *p, err_t e) {
  so_t *s = (so_t *)a; if (!s || e != ERR_OK || !p) return ERR_VAL;
  int k = s->n; struct tcp_pcb *l = s->tcp;
  s->tcp = p; tcp_arg(p, s); tcp_recv(p, cb_recv); tcp_err(p, cb_err);
  if (l) { tcp_arg(l, 0); tcp_accept(l, 0); tcp_close(l); }              /* o W5100 atende uma conexao por socket */
  poe_ip(k, &p->remote_ip); poe16(SREG(k, 0x10), p->remote_port);
  ir(k, I_CON); sr(k, LIGADO); regl("socket %d: conexao recebida de %s\n", k, ipaddr_ntoa(&p->remote_ip)); return ERR_OK;
}
static void cb_udp(void *a, struct udp_pcb *, struct pbuf *b, const ip_addr_t *ip, u16_t porta) {
  so_t *s = (so_t *)a; int k = s->n;
  if (b->tot_len + 8 <= livre(k)) {
    uint8_t c[8]; uint32_t v = ip4_addr_get_u32(ip_2_ip4(ip)); memcpy(c, &v, 4);
    c[4] = porta >> 8; c[5] = porta; c[6] = b->tot_len >> 8; c[7] = b->tot_len;
    uint16_t p = s->rx_wr; poe_rx(k, &p, c, 8);
    for (struct pbuf *q = b; q; q = q->next) poe_rx(k, &p, (uint8_t *)q->payload, q->len);
    poe_rx_wr(k, p); ir(k, I_RECV);
  }
  pbuf_free(b);
}
/* ------------------------------------------------------------ comandos */
static void pronto(int k) { sr(k, (S[k].modo & 7) == 2 ? UDP_ : INIT_); cr0(k); }
static void cb_dns(const char *nome, const ip_addr_t *ip, void *a) {
  uint32_t v = (uint32_t)a; int k = v & 3; so_t *s = &S[k];
  if (!s->resolvendo || (s->ger & 0x3FFFFFFF) != v >> 2) return;
  s->resolvendo = 0;
  if (ip) { poe_ip(k, ip); regl("socket %d: %s = %s\n", k, nome, ipaddr_ntoa(ip)); }
  else { uint8_t z[4] = { 0, 0, 0, 0 }; poe(SREG(k, 12), z, 4); regl("socket %d: DNS nao achou %s\n", k, nome); }
  pronto(k);
}
static void abre(int k) {
  so_t *s = &S[k]; uint8_t m = le8(SREG(k, 0)), prot = m & 7, z[8] = { 0 };
  solta(k); tamanhos(); s->modo = m; s->rx_wr = s->tx_rd = 0;
  poe8(R_ZERA + k, 0); poe(SREG(k, 0x22), z, 4); poe(SREG(k, 0x28), z, 2);
  if (prot == 2) {
    s->udp = udp_new(); if (!s->udp) { sr(k, FECHADO); cr0(k); return; }
    udp_recv(s->udp, cb_udp, s);
    if (udp_bind(s->udp, IP_ANY_TYPE, le16(SREG(k, 4))) != ERR_OK) udp_bind(s->udp, IP_ANY_TYPE, 0);
  } else if (prot == 4 && !(m & 8)) {
    if (k) { sr(k, FECHADO); cr0(k); return; }                           /* MACRAW so no socket 0 */
    memset(mac_apple, 0, 6); q_rx = q_tx = q_perdidos = q_erros = 0;
    regl("socket 0: modo de pacotes (MACRAW)\n"); sr(k, MACRAW); cr0(k); return;
  } else if (prot != 1) { regl("socket %d: modo %02x desconhecido\n", k, m); sr(k, FECHADO); cr0(k); return; }
  if (m & 8) {                                         /* DNS virtual: tamanho em $2A, nome em $2B */
    static char nome[214]; uint8_t n = le8(SREG(k, 0x2A)); if (n > 212) n = 212;
    le(SREG(k, 0x2B), (uint8_t *)nome, n); nome[n] = 0;
    ip_addr_t ip; s->resolvendo = 1;
    void *a = (void *)((s->ger & 0x3FFFFFFF) << 2 | (uint32_t)k);
    err_t r = rede && n ? dns_gethostbyname(nome, &ip, cb_dns, a) : ERR_VAL;
    if (r != ERR_INPROGRESS) cb_dns(nome, r == ERR_OK ? &ip : 0, a);
    return;
  }
  pronto(k);
}
static void falhou(int k) { solta(k); sr(k, FECHADO); ir(k, I_TIMEOUT); }
static void comando(int k, uint8_t c) {
  so_t *s = &S[k]; uint8_t e = s->estado; ip_addr_t ip;
  if (c == W5_OPEN) { abre(k); return; }               /* CR volta a 0 quando o socket estiver pronto */
  if (c == W5_CONNECT && e == INIT_) {
    ip_reg(k, &ip); uint16_t porta = le16(SREG(k, 0x10));
    regl("socket %d: conectando a %s porta %u\n", k, ipaddr_ntoa(&ip), porta);
    struct tcp_pcb *p = rede && !ip_addr_isany(&ip) ? tcp_new() : 0;
    if (!p) falhou(k);
    else {
      s->tcp = p; tcp_arg(p, s); tcp_recv(p, cb_recv); tcp_err(p, cb_err); tcp_nagle_disable(p);
      if (tcp_bind(p, IP_ANY_TYPE, le16(SREG(k, 4))) != ERR_OK) tcp_bind(p, IP_ANY_TYPE, 0);
      sr(k, SYN); if (tcp_connect(p, &ip, porta, cb_ligou) != ERR_OK) falhou(k);
    }
  } else if (c == W5_LISTEN && e == INIT_) {
    struct tcp_pcb *p = tcp_new(), *l = 0; uint16_t porta = le16(SREG(k, 4));
    if (p && tcp_bind(p, IP_ANY_TYPE, porta) == ERR_OK) l = tcp_listen_with_backlog(p, 1);
    if (!l) { if (p) tcp_abort(p); regl("socket %d: nao pude escutar na porta %u\n", k, porta); falhou(k); }
    else { s->tcp = l; tcp_arg(l, s); tcp_accept(l, cb_aceita); sr(k, ESCUTA); regl("socket %d: escutando na porta %u\n", k, porta); }
  } else if (c == W5_DISCON && s->enviando && s->tcp) { s->desliga = 1;  /* termina de mandar antes */
  } else if (c == W5_DISCON || c == W5_CLOSE) {
    solta(k); sr(k, FECHADO); if (c == W5_DISCON && e >= SYN && e <= FIM_REMOTO) ir(k, I_DISCON);
  } else if (c == W5_SEND) {
    if (e == LIGADO || e == FIM_REMOTO || e == UDP_ || e == MACRAW) s->enviando = 1; else poe_tx_rd(k, tx_alvo(k));
  }
  cr0(k);
}
/* ------------------------------------------------------------ MACRAW
 * O Wi-Fi so transmite com o MAC do ESP: troca na ida (Ethernet e ARP) e destroca na volta.  Quem separa o ESP do
 * Apple e o IP: cada um tem o seu, com o mesmo MAC.  Os quadros chegam pela escuta do lwIP e ficam numa fila. */
#define NQ 8
static struct { uint8_t *d; uint16_t n; } fq[NQ];
static volatile uint8_t fq_e, fq_s;
static bool cru() { return S[0].estado == MACRAW; }
static void escuta(int idx, const char *data, size_t len, int out, int) {
  if (out || idx != STATION_IF || !cru() || len < 34 || len > 1514) return;
  uint8_t p = (fq_e + 1) % NQ; if (p == fq_s) { q_perdidos++; return; }
  uint8_t *d = (uint8_t *)malloc(len); if (!d) { q_perdidos++; return; }
  memcpy(d, data, len); fq[fq_e].d = d; fq[fq_e].n = len; fq_e = p;
}
static void chegou(uint8_t *q, uint16_t n) {
  uint8_t mac[6]; WiFi.macAddress(mac); uint32_t ip = WiFi.localIP();
  uint16_t tipo = q[12] << 8 | q[13];
  if (!memcmp(q, mac, 6)) {                            /* unicast: para o ESP ou para o Apple? */
    const uint8_t *alvo = tipo == 0x0800 ? q + 30 : tipo == 0x0806 && n >= 42 ? q + 38 : 0;
    if (!alvo || !memcmp(alvo, &ip, 4)) return;
    uint8_t m[6]; memcpy(m, mac_apple, 6);
    if (!(m[0] | m[1] | m[2] | m[3] | m[4] | m[5])) le(9, m, 6);
    memcpy(q, m, 6);
    if (tipo == 0x0806 && !memcmp(q + 32, mac, 6)) memcpy(q + 32, m, 6);
  } else if (memcmp(q, "\xFF\xFF\xFF\xFF\xFF\xFF", 6) && (!(q[0] & 1) || (S[0].modo & 0x40))) return;
  if (n + 2 > livre(0)) { q_perdidos++; return; }
  uint8_t c[2] = { (uint8_t)((n + 2) >> 8), (uint8_t)(n + 2) }; uint16_t p = S[0].rx_wr;
  poe_rx(0, &p, c, 2); poe_rx(0, &p, q, n); poe_rx_wr(0, p); ir(0, I_RECV); q_rx++;
}
static void manda_cru(uint16_t n) {                    /* quadro[] ja preenchido */
  uint8_t mac[6]; WiFi.macAddress(mac);
  if (n < 34 || !rede) { q_erros++; return; }
  memcpy(mac_apple, quadro + 6, 6); memcpy(quadro + 6, mac, 6);
  uint16_t tipo = quadro[12] << 8 | quadro[13];
  if (tipo == 0x0806 && n >= 42) memcpy(quadro + 22, mac, 6);
  else if (tipo == 0x0800 && quadro[23] == 17) {
    uint16_t u = 14 + (quadro[14] & 15) * 4;
    if (n >= u + 20 && quadro[u + 2] == 0 && quadro[u + 3] == 67) {      /* DHCP: resposta por broadcast */
      quadro[u + 18] |= 0x80; quadro[u + 6] = quadro[u + 7] = 0;
    }
  }
  struct netif *f = netif_list; while (f && f->num != STATION_IF) f = f->next;
  struct pbuf *b = f ? pbuf_alloc(PBUF_RAW, n, PBUF_RAM) : 0;
  if (!b) { q_erros++; return; }
  memcpy(b->payload, quadro, n);
  if (f->linkoutput(f, b) == ERR_OK) q_tx++; else q_erros++;
  pbuf_free(b);
}
/* ------------------------------------------------------------ transmissao */
static void le_tx(int k, uint16_t p, uint8_t *d, uint16_t n) {
  while (n) {
    uint16_t i = p & (S[k].tx_tam - 1), l = S[k].tx_tam - i; if (l > n) l = n;
    le(S[k].tx_base + i, d, l); d += l; n -= l; p += l; bytes_tx += l;
  }
}
static void envia(int k) {
  so_t *s = &S[k]; uint16_t alvo = tx_alvo(k), rd = s->tx_rd, n = alvo - rd;
  if (n > s->tx_tam) { rd = alvo - s->tx_tam; n = s->tx_tam; }
  if (cru() && !k) {
    if (n > 1514) n = 1514;
    le_tx(k, rd, quadro, n); manda_cru(n); rd = alvo;
  } else if (s->udp) {
    struct pbuf *b = n ? pbuf_alloc(PBUF_TRANSPORT, n > 1472 ? 1472 : n, PBUF_RAM) : 0; ip_addr_t ip; ip_reg(k, &ip);
    if (b) { le_tx(k, rd, (uint8_t *)b->payload, b->len); udp_sendto(s->udp, b, &ip, le16(SREG(k, 0x10))); pbuf_free(b); }
    rd = alvo;
  } else if (s->tcp) {
    while (n) {
      uint16_t p = n, l = tcp_sndbuf(s->tcp);
      if (p > l) p = l;
      if (p > TCP_MSS) p = TCP_MSS; if (p > sizeof quadro) p = sizeof quadro;
      if (!p || tcp_sndqueuelen(s->tcp) >= TCP_SND_QUEUELEN - 2) break;
      le_tx(k, rd, quadro, p);
      if (tcp_write(s->tcp, quadro, p, TCP_WRITE_FLAG_COPY) != ERR_OK) break;                /* tenta de novo depois */
      rd += p; n -= p;
    }
    tcp_output(s->tcp);
  } else rd = alvo;
  if (rd != s->tx_rd) poe_tx_rd(k, rd);
  if (rd == alvo) { s->enviando = 0; ir(k, I_SENDOK); if (s->desliga) { solta(k); sr(k, FECHADO); ir(k, I_DISCON); } }
}
static void atende() {
  static uint32_t t_olha;
  if (micros() - t_olha >= 100) {                      /* pergunta a FPGA se o Apple pediu algo */
    t_olha = micros();
    uint8_t v[2]; le(R_ESTADO, v, 2);
    if (v[1] != 0xA5) return;                          /* FPGA ausente ou sendo regravada */
    if (v[0] & 0x80) return;                           /* limpando a memoria: volta depois */
    if (v[0] & 0x10) {
      for (int k = 0; k < 4; k++) { solta(k); S[k].estado = FECHADO; poe8(R_ZERA + k, 0); S[k].rx_wr = S[k].tx_rd = 0; }
      while (fq_s != fq_e) { free(fq[fq_s].d); fq_s = (fq_s + 1) % NQ; }
      poe8(R_ESTADO, 0x10); regl("reset da Uthernet\n");
    }
    for (int k = 0; k < 4; k++) if (v[0] & 1 << k) {
      uint8_t c = le8(SREG(k, 1)); poe8(R_ESTADO, 1 << k); if (c) comando(k, c);
    }
  }
  while (fq_s != fq_e) { uint8_t i = fq_s; if (cru()) chegou(fq[i].d, fq[i].n); free(fq[i].d); fq_s = (i + 1) % NQ; }
  for (int k = 0; k < 4; k++) { if (S[k].fila || S[k].fim) rx_tcp(k); if (S[k].enviando) envia(k); }
}
/* ------------------------------------------------------------ pagina de configuracao */
static String limpa(String s) { s.replace("&", "&amp;"); s.replace("<", "&lt;"); s.replace("\"", "&quot;"); return s; }
static void pagina() {
  int n = WiFi.scanNetworks(); String o;
  for (int i = 0; i < n; i++) o += "<option value=\"" + limpa(WiFi.SSID(i)) + "\">" + limpa(WiFi.SSID(i)) + " (" + WiFi.RSSI(i) + " dBm)</option>";
  WiFi.scanDelete();
  String p = F("<!DOCTYPE html><meta charset=utf-8><meta name=viewport content='width=device-width'><title>AP2E</title>"
               "<body style='font:18px sans-serif;max-width:480px;margin:1em auto;padding:0 1em'><h2>AP2E - rede do Apple IIe</h2><p>");
  p += rede ? "Ligado a <b>" + limpa(WiFi.SSID()) + "</b>, IP " + WiFi.localIP().toString() : String("Sem rede.");
  p += fpga ? "<br>FPGA: respondendo" : "<br>FPGA: <b>sem resposta</b> (confira os fios)";
  p += "<br>Recebidos " + String(bytes_rx) + " bytes, enviados " + String(bytes_tx) + ", falhas na serial " + String(falhas) + "</p>"
       "<form method=post action=/salva><p>Rede<br><select name=s style='font-size:1em;width:100%'>" + o + "</select></p>"
       "<p>Senha<br><input name=p type=password style='font-size:1em;width:100%'></p><p><button style='font-size:1em'>Gravar</button></p></form><h3>Registro</h3><pre style='font-size:13px;white-space:pre-wrap'>" + limpa(String(reg_t)) + "</pre><small>v" VERSAO ", flash de " + String(ESP.getFlashChipRealSize() / 1024) + " KB</small>";
  web.send(200, "text/html", p);
}
static void salva() {
  if (!web.arg("s").length()) { web.send(400, "text/plain", "falta a rede"); return; }
  web.send(200, "text/html", F("<meta charset=utf-8><p style='font:18px sans-serif'>Gravado. Se der certo, a rede AP2E-REDE some em alguns segundos."));
  delay(300); WiFi.begin(web.arg("s"), web.arg("p"));
}
static uint32_t t_rede, t_fpga;
static void cuida_da_rede() {
  bool ok = WiFi.status() == WL_CONNECTED;
  if (ok != rede) {
    rede = ok; t_rede = millis(); digitalWrite(P_LED, ok ? LOW : HIGH);
    if (ok) { WiFi.mode(WIFI_STA); regl("rede: %s, IP %s\n", WiFi.SSID().c_str(), WiFi.localIP().toString().c_str()); }
    else regl("rede: caiu\n");
  }
  if (!ok && millis() - t_rede > 20000 && WiFi.getMode() == WIFI_STA) {
    WiFi.mode(WIFI_AP_STA); WiFi.softAP(REDE_AP);
    regl("sem rede: entre na rede %s e abra http://%s\n", REDE_AP, WiFi.softAPIP().toString().c_str());
  }
  if (millis() - t_fpga > (fpga ? 2000 : 200)) {
    t_fpga = millis(); bool f = le8(R_ID) == 0xA5;
    if (f != fpga) { fpga = f; regl("%s\n", f ? "FPGA: ok" : "FPGA: sem resposta"); }
  }
}
void setup() {
  Serial.setDebugOutput(false); system_set_os_print(0);
  Serial.begin(VEL); ETS_UART_INTR_DISABLE();          /* daqui em diante leio a fila do chip direto */
  mudo = true; t_mudo = millis(); regl("AP2E rede v" VERSAO "\n");
  pinMode(P_LED, OUTPUT); digitalWrite(P_LED, HIGH);
  for (int k = 0; k < 4; k++) S[k].n = k;
  WiFi.persistent(true); WiFi.mode(WIFI_STA); WiFi.setSleepMode(WIFI_NONE_SLEEP); WiFi.hostname("ap2e"); WiFi.setAutoReconnect(true); WiFi.begin();
  phy_capture = escuta;
  web.on("/", pagina); web.on("/salva", HTTP_POST, salva); web.begin();
  t_rede = millis();
}
void loop() { cuida_da_rede(); if (fpga) atende(); web.handleClient(); yield(); }
