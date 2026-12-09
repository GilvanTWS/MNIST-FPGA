# Síntese do MAC isolado — Bloco B

> Medição de **referência inicial**: o MAC está sozinho, com entradas e saída registradas (`top_mac_sintese.v`).
> A Fmax que vai para o artigo é a do circuito completo (`top_seq.v`).
> Relatórios originais do Quartus em `resultados/quartus/`; diagrama RTL em `resultados/figuras/mac_rtl.jpg`.

## Configuração

| Item | Valor |
|---|---|
| Data | 18/11/2026 |
| Base do código | commit `9a53952` (`main`) |
| Ferramenta | Quartus II 64-Bit 13.0.1 Build 232 SP1 Web Edition |
| Dispositivo | Cyclone II EP2C20F484C7 |
| Topo | `top_mac_sintese` |
| Parâmetros do MAC | `W_IN = 8`, `W_ACC = 24` |
| Restrição de clock | 50 MHz (20 ns), `rede_seq.sdc` |
| Resultado da compilação | 0 erros, 8 avisos (nenhum afeta a medição, ver abaixo) |

## Uso de recursos (Fitter → Resource Usage Summary)

| Recurso | Usado | Total | % |
|---|---|---|---|
| Elementos lógicos | 50 | 18.752 | < 1 % |
| — só registrador | 24 | | |
| — lógica com registrador | 26 | | |
| — modo aritmético (cadeia de carry) | 23 | | |
| Registradores dedicados | 50 | 18.752 | < 1 % |
| Multiplicadores (Embedded Multiplier 9-bit elements) | **1** | 52 | 2 % |
| Bits de memória / M4K | 0 | 239.616 / 52 | 0 % |
| Pinos | 44 | 315 | 14 % |

**Leitura dos números:**
- Os 50 registradores são `acc` (24) + `acc_out` (24) + `en_r` + `clr_r`. Os registradores `a_r` e `b_r` (16 bits) **não aparecem** porque o Quartus os colocou dentro do bloco multiplicador, que tem registradores de entrada próprios. O relatório avisa que registradores dentro de blocos DSP não entram na contagem.
- A multiplicação 8 × 8 ocupou **1 elemento multiplicador de 9 bits**, e não lógica comum. É o esperado.
- Os 23 elementos em modo aritmético são o somador de 24 bits do acumulador.

## Tempo (TimeQuest)

| Item | Valor |
|---|---|
| **Fmax (Slow Model)** | **134,81 MHz** |
| Folga (setup slack) a 50 MHz | 12,582 ns |
| Caminhos com violação | 0 (dos 10 piores analisados) |
| Caminho crítico | `b_r[0]` → `mac:u_mac\|acc[23]` |
| Atraso do dado no caminho crítico | 7,247 ns |
| Clock skew no caminho crítico | −0,209 ns |

Conferência: 1000 / (20 − 12,582) = 134,8 MHz, igual ao Fmax Summary.

**Leitura dos números:**
- O caminho crítico sai do registrador do peso, atravessa o multiplicador e a cadeia de carry do somador, e termina no **bit mais alto do acumulador** (`acc[23]`), que é o último a receber o "vai um".
- O MAC suporta cerca de **2,7 vezes** o clock de 50 MHz da DE1. Ele não deve limitar a frequência da versão sequencial; o caminho crítico do circuito completo provavelmente vai estar no controle ou na geração de endereços.
- Com `W_ACC = 25` (caso de 784 entradas), a cadeia de carry cresce 1 bit. O efeito na Fmax deve ser pequeno, mas precisa ser medido de novo.

## Conferência

- [x] O multiplicador 8×8 foi para um bloco embutido (1 elemento de 9 bits).
- [x] Fmax acima de 50 MHz (folga positiva de 12,582 ns).
- [x] O caminho crítico passa pelo multiplicador e pelo somador do acumulador.
- [x] Diagrama do RTL Viewer salvo em `resultados/figuras/mac_rtl.jpg`.

## Avisos da compilação (8)

| Aviso | Efeito nesta medição |
|---|---|
| Critical Warning 169085: pinos sem posição definida (44 de 44) | Nenhum. Os pinos ficam livres de propósito; só vão ser fixados no topo da placa |
| 306006: 24 saídas sem capacitância de carga definida | Nenhum para Fmax (afeta só a análise de tempo dos pinos, que está desligada no `.sdc`) |
| 332153: a família não suporta análise de jitter | Nenhum; limitação do Cyclone II |
| 20028: compilação paralela não licenciada | Nenhum; só deixa a compilação mais lenta |
| 292013: LogicLock exige licença paga | Nenhum |
