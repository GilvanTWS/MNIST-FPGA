# Arquitetura sequencial — especificação (Bloco B)

Documento de projeto da versão sequencial, escrito **antes** do código dos blocos C a E.
Tudo é parametrizado por `N_IN` (64 ou 784), então serve para qualquer decisão de topologia.

## 1. Parâmetros

| Parâmetro | Valor | Significado |
|---|---|---|
| `N_IN` | 64 ou 784 | Entradas da camada 1 (pixels por imagem) |
| `N_HID` | 16 | Neurônios ocultos |
| `N_OUT` | 10 | Saídas (dígitos) |
| `W_IN` | 8 | Largura de pixels, ativações e pesos (int8) |
| `W_ACC` | 24 se `N_IN` ≤ 511; **25** se `N_IN` = 784 | Largura do acumulador |
| `SHIFT` | a definir com a Pessoa 1 | Deslocamento à direita na reescala da camada 1 |
| `N_IMG` | a definir com a Pessoa 4 | Imagens de teste guardadas na placa |

## 2. Interface do topo (`top_seq.v`)

| Porta | Direção | Largura | Função |
|---|---|---|---|
| `clk` | entrada | 1 | 50 MHz |
| `rst` | entrada | 1 | Reset síncrono, ativo em 1 |
| `start` | entrada | 1 | Pulso de 1 ciclo que inicia uma classificação |
| `img_sel` | entrada | ⌈log2 `N_IMG`⌉ | Índice da imagem (vem das chaves SW) |
| `done` | saída | 1 | Fica em 1 depois que a classificação termina, até o próximo `start` |
| `digito` | saída | 4 | Dígito previsto (0–9), válido quando `done = 1` |
| `ciclos` | saída | 16 | Ciclos gastos na última classificação (bloco F) |

A placa (botões ativos em 0, display de 7 segmentos) fica num topo separado da Pessoa 4, que instancia `top_seq`.

## 3. Diagrama de blocos

```
                 img_sel
                    │
             ┌──────▼──────┐   pixel (u8)
             │ rom_imagens │──────────────┐
             └──────▲──────┘              │   ┌─────────┐
                    │ addr_img            ├──►│ mux_a   │──a──┐
             ┌──────┴──────┐  ativ (u8)   │   └─────────┘     │   ┌──────┐   acc   ┌───────────┐
             │ ram_oculta  │──────────────┘                   ├──►│ MAC  │────────►│ ativacao  │──► ram_oculta (escrita)
             └──────▲──────┘                    peso (s8)     │   └──────┘         │ (camada 1)│
                    │ addr_h   ┌───────────┐───────────b──────┘       │            └───────────┘
                    │          │ rom_pesos │                          │ acc + bias
                    │          └─────▲─────┘                          ▼
             ┌──────┴──────────────┴────────────────┐            ┌──────────┐
             │ controle_seq (FSM + contadores i,j,k) │──clr/en──►│  argmax  │──► digito
             └──────────────────────┬───────────────┘            │(camada 2)│
                                    │ addr_b                     └──────────┘
                              ┌─────▼────┐
                              │ rom_bias │──► bias (s32 → W_ACC)
                              └──────────┘
```

`mux_a` escolhe a entrada `a` do MAC: pixel na camada 1, ativação oculta na camada 2.

## 4. Latência das memórias e pipeline

As memórias M4K do Cyclone II leem de forma síncrona: **o dado aparece 1 ciclo depois do endereço.** A FSM trata isso com um sinal `emite` (endereço válido neste ciclo) atrasado de 1 ciclo para virar o `en` do MAC.

```
ciclo:        t        t+1        t+2
endereço:    i=k       i=k+1      ...
dado ROM:     –        w[k]       w[k+1]
en do MAC:    0        1          1
acc:          –        –          inclui w[k]·x[k]
```

Para um neurônio com `M` entradas:

| Ciclo | Estado | O que acontece |
|---|---|---|
| 1 | `L1_CLR` / `L2_CLR` | `clr = 1` no MAC; zera o contador de entradas; lê o bias do neurônio |
| M | `L1_MAC` / `L2_MAC` | Emite um endereço por ciclo (entradas 0 a M−1); o MAC acumula com 1 ciclo de atraso |
| 1 | `L1_DRAIN` / `L2_DRAIN` | Último produto entra no acumulador |
| 1 | `L1_ATIVA` / `L2_ARG` | `acc` final disponível: grava a ativação (camada 1) ou atualiza o argmax (camada 2) |

**Custo por neurônio: M + 3 ciclos.**

## 5. Máquina de estados

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> L1_CLR: start
    L1_CLR --> L1_MAC
    L1_MAC --> L1_MAC: i < N_IN-1
    L1_MAC --> L1_DRAIN: i = N_IN-1
    L1_DRAIN --> L1_ATIVA
    L1_ATIVA --> L1_CLR: j < N_HID-1 (j++)
    L1_ATIVA --> L2_CLR: j = N_HID-1
    L2_CLR --> L2_MAC
    L2_MAC --> L2_MAC: j < N_HID-1
    L2_MAC --> L2_DRAIN: j = N_HID-1
    L2_DRAIN --> L2_ARG
    L2_ARG --> L2_CLR: k < N_OUT-1 (k++)
    L2_ARG --> FIM: k = N_OUT-1
    FIM --> IDLE: done = 1
```

| Estado | Saídas principais | Transição |
|---|---|---|
| `IDLE` | `done` mantém o valor anterior | `start = 1` → `L1_CLR` (zera `j`, `done = 0`, `ciclos = 0`) |
| `L1_CLR` | `clr = 1`; `addr_b = j` | → `L1_MAC` (`i = 0`) |
| `L1_MAC` | `emite = 1`; `addr_img = img_sel·N_IN + i`; `addr_w = j·N_IN + i`; `sel_a = pixel` | `i = N_IN−1` → `L1_DRAIN`, senão `i++` |
| `L1_DRAIN` | `emite = 0` (o `en` atrasado ainda está em 1) | → `L1_ATIVA` |
| `L1_ATIVA` | `we_h = 1`; `addr_h = j`; `dado_h = ativa(acc + bias)` | `j = N_HID−1` → `L2_CLR` (zera `k`), senão `j++` e → `L1_CLR` |
| `L2_CLR` | `clr = 1`; `addr_b = N_HID + k` | → `L2_MAC` (`j = 0`) |
| `L2_MAC` | `emite = 1`; `addr_h = j`; `addr_w = N_HID·N_IN + k·N_HID + j`; `sel_a = ativ` | `j = N_HID−1` → `L2_DRAIN`, senão `j++` |
| `L2_DRAIN` | `emite = 0` | → `L2_ARG` |
| `L2_ARG` | `z = acc + bias`; se `k = 0` ou `z > max`: `max = z`, `idx = k` | `k = N_OUT−1` → `FIM`, senão `k++` e → `L2_CLR` |
| `FIM` | `digito = idx`; `done = 1` | → `IDLE` |

Os endereços multiplicados (`img_sel·N_IN`, `j·N_IN`, `k·N_HID`) devem ser feitos com **registradores de base somados a cada passo** (`base_w += N_IN` ao trocar de neurônio), e não com multiplicadores. Assim os 52 multiplicadores embutidos ficam livres para a versão paralela.

## 6. Aritmética (precisa ser idêntica no Python)

**Camada 1 — ativação oculta (`ativacao.v`):**
```
z     = acc + bias1[j]                 (W_ACC bits com sinal)
r     = max(z, 0)                      (ReLU)
s     = r >> SHIFT                     (deslocamento, arredonda para baixo)
ativ  = min(s, 127)                    (saturação; resultado 0..127, cabe em int8)
```

**Camada 2 — saída e argmax (`argmax.v`):**
```
z2[k] = acc + bias2[k]                 (sem ReLU, sem reescala)
digito = menor k com z2[k] máximo      (empate: vence o primeiro, igual a numpy.argmax)
```

Equivalente em NumPy (para o modelo de referência):
```python
z1   = W1.astype(np.int64) @ x + b1                      # W1: (16, N_IN), x: (N_IN,)
ativ = np.minimum(np.maximum(z1, 0) >> SHIFT, 127)
z2   = W2.astype(np.int64) @ ativ + b2                   # W2: (10, 16)
digito = int(np.argmax(z2))
```

## 7. Mapa das memórias

| Memória | Largura | Profundidade | Conteúdo / endereço |
|---|---|---|---|
| `rom_pesos` | 8 (com sinal) | 16·N_IN + 160 | `j·N_IN + i` (camada 1), depois `16·N_IN + k·16 + j` (camada 2) |
| `rom_bias` | 32 (com sinal) | 26 | 0–15: bias da camada 1; 16–25: bias da camada 2 |
| `rom_imagens` | 8 (sem sinal, 0–127) | N_IMG·N_IN | Imagem n começa em `n·N_IN` |
| `ram_oculta` | 8 (sem sinal, 0–127) | 16 | Ativação do neurônio j em `j` |

As três ROMs são instâncias do mesmo módulo `hardware/comum/rom.v`, com parâmetros diferentes. Os arquivos que as inicializam estão definidos em `docs/formato_dados.md`.

## 8. Ciclos por classificação 📐

| Etapa | Fórmula | N_IN = 64 | N_IN = 784 |
|---|---|---|---|
| Camada 1 | 16 × (N_IN + 3) | 1.072 | 12.592 |
| Camada 2 | 10 × (16 + 3) | 190 | 190 |
| `IDLE` → início e `FIM` | 2 | 2 | 2 |
| **Total** | | **1.264 (25,3 µs a 50 MHz)** | **12.784 (255,7 µs a 50 MHz)** |

O contador `ciclos` do hardware (bloco F) precisa bater exatamente com esse total na simulação.
