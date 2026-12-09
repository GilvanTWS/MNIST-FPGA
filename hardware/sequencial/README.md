# Arquitetura sequencial 

Uma única unidade MAC é reaproveitada para calcular todos os neurônios, um produto por ciclo, sob o controle de uma FSM. Essa versão é a linha de base da comparação com a arquitetura parcialmente paralela.

## Estrutura

| Caminho | Conteúdo |
|---|---|
| `../comum/mac.v` | MAC int8 × int8 com acumulador de 24 bits (compartilhado com a versão paralela) |
| `top_mac_sintese.v` | Topo temporário que registra entradas e saída do MAC para medir recursos e Fmax |
| `quartus/rede_seq.qpf` | Projeto Quartus II 13.0 SP1 (Cyclone II EP2C20F484C7) |
| `quartus/rede_seq.sdc` | Clock de 50 MHz (20 ns) |
| `../../testes/tb_mac.v` | Testbench autoverificável do MAC |
| `../../testes/sim_mac.do` | Script de simulação para o ModelSim |
| `ARQUITETURA_SEQ.md` | Especificação da FSM, pipeline, aritmética e mapa de memória (Bloco B) |
| `../comum/rom.v` | ROM genérica com leitura síncrona, inicializada por `.mem` (pesos, bias e imagens) |
| `../comum/ram_oculta.v` | RAM das 16 ativações ocultas, com a mesma latência das ROMs |
| `top_mem_sintese.v` | Topo temporário para conferir se as memórias viram blocos M4K |
| `../../testes/tb_memorias.v` | Testbench das memórias e do pipeline ROM → MAC → ativação |
| `../../testes/sim_memorias.do` | Script de simulação das memórias para o ModelSim |
| `../../testes/mem_sintetico/` | Pesos e imagens aleatórios (N_IN = 64) usados nos testes |

## Compilar no Quartus

1. File → Open Project → `hardware/sequencial/quartus/rede_seq.qpf`.
2. Processing → Start Compilation (Ctrl+L).
3. Métricas:
   - Fitter → Resource Usage Summary: LEs, registradores e "Embedded Multiplier 9-bit elements".
   - TimeQuest → Slow Model → Fmax Summary.
   - Tools → Netlist Viewers → RTL Viewer: diagrama do circuito.

## Simular no ModelSim

**Opção A, ModelSim direto (mais simples):**
```tcl
cd "C:/caminho/do/repositorio/testes"
do sim_mac.do
```

**Opção B, pelo Quartus:** Tools → Run Simulation Tool → RTL Simulation. O NativeLink já está configurado no `.qsf` com o testbench `tb_mac`.

Resultado esperado no Transcript:
```
Verificacoes: 10210   Erros: 0
RESULTADO: TODOS OS TESTES PASSARAM
```

## Testes do MAC

| # | O que verifica |
|---|---|
| 1 | Reset zera o acumulador |
| 2 | Casos calculados à mão, incluindo os extremos de int8 |
| 3 | `en = 0` mantém o valor; `clr` e `rst` têm prioridade sobre `en` |
| 4 | Pior caso de um neurônio da camada 1: 64 × (−128 × −128) = 1.048.576 e 64 × (−128 × 127) = −1.040.384 |
| 5 | Neurônio realista: 64 pixels (0 a 127) × pesos int8 |
| 6 | 10.000 ciclos aleatórios contra um modelo de referência inteiro de 32 bits |

O testbench foi validado com mutações: ele acusa erro quando o produto é calculado sem sinal, quando `en` é ignorado, quando `clr` perde a prioridade e quando o acumulador tem só 20 bits. Esse último caso só é detectado pelo teste 4.

## Resultados da síntese do MAC

Fmax de 134,81 MHz, 50 elementos lógicos e 1 multiplicador de 9 bits. Detalhes em `../../resultados/mac_sintese.md`.

## Memórias (Bloco C)

Uma única `rom.v` serve para pesos, bias e imagens. A leitura é síncrona: o dado aparece **1 ciclo depois do endereço**, por isso a FSM atrasa o `en` do MAC em 1 ciclo (ver `ARQUITETURA_SEQ.md`, seção 4).

**Simular:** no ModelSim, `cd "<repositório>/testes"` e `do sim_memorias.do`. Resultado esperado:
```
Verificacoes: 4180   Erros: 0
RESULTADO: TODOS OS TESTES PASSARAM
```

| # | O que verifica |
|---|---|
| 1 | Soma de todos os pesos e bias lidos pela ROM igual à soma calculada no Python (pega erro de sinal) |
| 2 | Latência de 1 ciclo em 2.000 endereços aleatórios |
| 3 | RAM oculta: escrita, leitura com atraso e `we = 0` sem escrita |
| 4 | Pipeline ROM → MAC → ativação: 160 ativações (10 imagens × 16 neurônios) iguais às do Python |

O teste 4 foi validado com mutação: ligando o `en` do MAC sem o atraso de 1 ciclo, 67 verificações falham.

**Conferir no Quartus:** trocar o topo para `top_mem_sintese`, compilar e ver em Fitter → Resource Usage Summary se há blocos M4K em uso (esperado: cerca de 6). Depois voltar o topo para `top_mac_sintese`.

**Gerar dados de teste de novo** (na raiz do repositório):
```bash
python modelo/exportar_mem.py --sintetico --n-in 64 --n-img 10 --saida testes/mem_sintetico
```

## Próximos módulos

`ativacao.v`, `argmax.v`, `controle_seq.v` e `top_seq.v`.
