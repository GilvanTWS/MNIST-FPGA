# Arquitetura parcialmente paralela

P unidades MAC (PEs) calculam P neurônios ao mesmo tempo. O mesmo pixel (ou o mesmo valor da camada oculta) vai por um único fio para todos os PEs, e cada PE recebe o peso do seu próprio neurônio. Os neurônios são divididos em rodadas: na rodada `g`, o PE `k` calcula o neurônio `g·P + k`.

O número de PEs é um parâmetro (`P` = 1, 2, 4, 8 ou 16). Com `P = 1`, o circuito funciona como a arquitetura sequencial, com a mesma ROM de pesos do roteiro: 1.184 posições, camada 1 em 0–1023 e camada 2 em 1024–1183.

O circuito **não depende do modelo**. Para usar a rede treinada: `python modelo/treinar.py` e depois `python modelo/exportar_par.py` (seção "Usar a rede treinada"). Ele lê pesos, biases, imagens e a tabela de ativação de arquivos `.hex`. Enquanto o modelo não fica pronto, `hardware/memorias/` tem dados **sintéticos** (sorteados), gerados por `testes/gerar_memorias_teste.py`, que servem para testar o hardware. Quando o modelo ficar pronto, basta gerar os mesmos arquivos no formato descrito abaixo.

## Estrutura

| Caminho | Conteúdo |
|---|---|
| `../comum/mac.v` | MAC int8 × int8, acumulador de 24 bits (o mesmo do sequencial, **sem alteração**) |
| `../comum/rom_sinc.v` | ROM síncrona genérica para os blocos M4K, com `LATENCIA` 1 ou 2 |
| `../comum/ativacao.v` | Ativação por tabela: `h = LUT[satura8(z >>> D_ATIV) + 128]` |
| `../comum/argmax.v` | Índice da maior pontuação (empate: menor índice) |
| `../comum/hex7seg.v` | Decodificador do display de 7 segmentos |
| `controle_par.v` | Máquina de estados: rodadas, endereços, `clr`, captura dos resultados |
| `rede_par.v` | Núcleo: ROMs, P MACs, ativação, buffer oculto, buffer de saída, argmax, contador de ciclos |
| `top_par.v` | Topo da placa DE1: chaves, botão, LEDs e displays |
| `quartus/rede_par.qpf` | Projeto Quartus II 13.0 SP1 (Cyclone II EP2C20F484C7) |
| `../memorias/` | Arquivos `.hex` das ROMs (por enquanto, sintéticos) |
| `../../testes/gerar_memorias_teste.py` | Gera as memórias sintéticas e as respostas esperadas |
| `../../testes/tb_rede_par.v` | Testbench autoverificável do núcleo |
| `../../testes/tb_top_par.v` | Teste do topo (displays e LEDs) |
| `../../testes/sim_rede_par.do` | Script de simulação para o ModelSim |
| `../../testes/sim_unidades_par.do` | ModelSim: testes de unidade (ativação, argmax, ROM) |
| `../../testes/tb_ativacao.v`, `tb_argmax.v`, `tb_rom_equiv.v` | Testes de unidade dos módulos compartilhados |
| `../../testes/verificar_memorias.py` | Confere os `.hex` sem simulador (formato, P, respostas esperadas) |
| `../../testes/rodar_testes_par.py` | Roda todos os testes com o Icarus Verilog |
| `../../testes/teste_exportacao_digits.py` | Testa o caminho modelo → memórias → circuito sem o MNIST |
| `../../modelo/exportar_par.py` | **Converte a rede treinada (`.npz`) nas memórias deste circuito** |

## Memórias (extensão da ROM do sequencial)

A ROM de pesos do sequencial guarda um peso por posição, neurônio por neurônio. Na versão paralela, cada posição guarda **os pesos dos P PEs lado a lado**: o PE `k` lê os bits `[k·8 +: 8]`. Assim, uma única leitura entrega um peso diferente para cada PE no mesmo ciclo.

| ROM | Posições | Largura | Endereço |
|---|---|---|---|
| Pesos | `G1·64 + G2·16` | `8·P` bits | camada 1: `grupo·64 + i`; camada 2: `G1·64 + grupo·16 + i` |
| Biases | `G1 + G2` | `24·P` bits | camada 1: `grupo`; camada 2: `G1 + grupo` |
| Imagens | `N · 64` | 8 bits | `imagem·64 + pixel` (compartilhada por todos os PEs) |
| Ativação (LUT) | 256 | 8 bits | uma cópia por PE |

`G1 = teto(16/P)` e `G2 = teto(10/P)` são os números de rodadas de cada camada.

| P | ROM de pesos | ROM de biases |
|---|---|---|
| 1 | 1.184 × 8 bits | 26 × 24 bits |
| 2 | 592 × 16 bits | 13 × 48 bits |
| 4 | 304 × 32 bits | 7 × 96 bits |
| 8 | 160 × 64 bits | 4 × 192 bits |
| 16 | 80 × 128 bits | 2 × 384 bits |

As ROMs têm leitura síncrona (latência de 1 ciclo, como definido no roteiro). Os pixels, os pesos e os valores do buffer oculto têm a mesma latência, e o sinal de válido da FSM é atrasado pelo mesmo número de ciclos antes de virar o `en` dos MACs.

### Formato dos arquivos (para o script do modelo)

Um valor por linha, em hexadecimal, em complemento de dois; a linha define o endereço (primeira linha = endereço 0).

| Arquivo | Conteúdo de cada linha |
|---|---|
| `pesos_pXX.hex` (XX = 01, 02, 04, 08, 16) | P pesos int8 lado a lado, **PE P−1 à esquerda, PE 0 à direita**. Ex. com P = 4: `F80402EF` → PE 3 = F8 (−8), PE 2 = 04, PE 1 = 02, PE 0 = EF (−17). |
| `bias_pXX.hex` | P biases de 24 bits lado a lado, na mesma ordem. O bias está na escala do acumulador (somado a `acc` antes da ativação). |
| `ativacao.hex` | 256 linhas de 0 a 127. Linha `a` = ativação para `satura8(z >>> D_ATIV) = a − 128`. |
| `imagens_placa.hex` | 10 imagens × 64 pixels (0 a 127), linha por linha da imagem. |
| `rotulos_placa.hex` | Dígito esperado de cada imagem da placa (para o LED de acerto). |

Regras para o script do modelo:

- **O PE `k` da rodada `g` calcula o neurônio `g·P + k`.** Um neurônio que não existe (por exemplo, os PEs 2 e 3 na última rodada da camada 2 com P = 4) tem peso e bias zero; o resultado dele não é gravado.
- **Pixels e ativações** vão de 0 a 127, porque entram na entrada `a` do MAC, que é int8 com sinal.
- **`D_ATIV`** é um parâmetro do circuito (`top_par.v` e o `.qsf`). Ele depende da escala do modelo e precisa ser ajustado junto com a LUT.
- **A camada 2 não passa pela LUT.** As pontuações `z = acc + bias` vão direto para o argmax.

## Funcionamento

Cada rodada dura `N + 1` ciclos (`N` = 64 na camada 1 e 16 na camada 2): `N` ciclos emitindo endereços e 1 ciclo para o último dado sair da ROM. No primeiro ciclo de cada rodada os MACs estão parados; nesse ciclo a FSM zera os acumuladores (`clr`) e, na mesma borda, captura o resultado da rodada anterior:

- **Camada 1:** `z = acc + bias` vai para a LUT de ativação, e o `h` (0 a 127) é gravado no buffer oculto um ciclo depois.
- **Camada 2:** `z = acc + bias` vai direto para o buffer de saída.

Entre as camadas há 2 ciclos de espera (`TROCA`), para o último `h` ser gravado antes de a camada 2 começar a ler o buffer oculto. No fim, o argmax escolhe o dígito.

Ciclos por imagem: `G1·65 + 2 + G2·17 + 1`.

| P | Ciclos | Tempo a 50 MHz |
|---|---|---|
| 1 | 1.213 | 24,26 µs |
| 2 | 608 | 12,16 µs |
| 4 | 314 | 6,28 µs |
| 8 | 167 | 3,34 µs |
| 16 | 85 | 1,70 µs |

## Simular no ModelSim

Primeiro, gere as memórias sintéticas (uma vez), de dentro de `testes/`:

```
python gerar_memorias_teste.py
```

O script sorteia pesos, biases e 1.000 imagens, calcula com inteiros o que o circuito deve produzir e grava tudo em `hardware/memorias/`. Depois, no ModelSim:

```tcl
cd "C:/caminho/do/repositorio/testes"
do sim_rede_par.do
```

Para outro número de PEs, mude `set P 4` no início do script. Resultado esperado:

```
Imagens: 1000   Imagens com divergencia: 0
RESULTADO: TODOS OS TESTES PASSARAM
```

Para cada imagem, o testbench compara as 10 pontuações (bit a bit), o dígito escolhido e o número de ciclos com a referência.

Verificação feita com o Icarus Verilog: P = 1, 2, 4, 8 e 16, com latência 1 e 2, sem nenhuma divergência. O testbench acusou erro quando o atraso do `en` foi removido, quando o bias foi esquecido, quando o h15 não foi gravado e quando o h de um PE foi gravado no lugar de outro.

## Usar a rede treinada

Da raiz do repositório (precisa de internet na primeira vez, para baixar o MNIST):

```
python modelo/treinar.py          # rede 64-16-10 com sigmoide -> modelo/modelo_treinado.npz
python modelo/exportar_par.py     # quantiza e grava hardware/memorias/*.hex
```

O `exportar_par.py` quantiza a rede para 8 bits, monta a tabela da sigmoide, escolhe o `D_ATIV` pela melhor acurácia num conjunto de calibração (o fim do treino, nunca o teste), imprime a acurácia em ponto flutuante e inteira e grava os mesmos arquivos do gerador sintético, mais `params.txt` com o `D_ATIV`. **Depois, use esse `D_ATIV`** no `rede_par.qsf` (`set_parameter -name D_ATIV ...`) e no `sim_rede_par.do` (`set D_ATIV ...`). O `rodar_testes_par.py` lê o `params.txt` sozinho.

Para voltar aos dados sintéticos: `python testes/gerar_memorias_teste.py`.

## Todos os testes de uma vez (Icarus Verilog)

```
cd testes
python rodar_testes_par.py            # 19 testes, cerca de 1 minuto
python rodar_testes_par.py --rapido   # só P = 4
```

## Compilar e gravar no Quartus

1. File → Open Project → `hardware/paralelo/quartus/rede_par.qpf`.
2. Assignments → Import Assignments → `DE1_pin_assignments.csv` da Terasic (pinos de KEY, SW, LEDR e HEX).
3. Escolher o número de PEs: Assignments → Settings → Default Parameters, parâmetro `P` (ou a linha `set_parameter -name P 4` do `.qsf`).
4. Processing → Start Compilation.
5. Tools → Programmer → gravar `output_files/rede_par.sof`.

Na placa:

| Controle | Função |
|---|---|
| `SW[3:0]` | Imagem (0 a 9). Mudar as chaves recomeça o cálculo. |
| `KEY[0]` | Reset. Ao soltar, calcula a imagem escolhida. |
| `HEX0` | Dígito escolhido pelo argmax |
| `HEX3..HEX1` | Ciclos gastos, em hexadecimal (com P = 4: `13A` = 314) |
| `LEDR[9]` | Pronto |
| `LEDR[8]` | Dígito igual ao esperado (`rotulos_placa.hex`) |
| `LEDR[3:0]` | Dígito esperado, em binário |

Com as memórias sintéticas, as 10 imagens da placa foram escolhidas para que o circuito calcule os dígitos 0 a 9, em ordem: assim todos os padrões do display são testados. Não são dígitos manuscritos de verdade.

## Métricas para o artigo

Os recursos e o Fmax não dependem do conteúdo das ROMs, então já podem ser medidos com as memórias sintéticas. Para cada valor de P, compilar e anotar:

- Fitter → Resource Usage Summary: elementos lógicos, registradores, *Total memory bits* e *Embedded Multiplier 9-bit elements*.
- TimeQuest → Slow Model → Fmax Summary.
- Tempo por imagem = ciclos ÷ Fmax.

Conferir no relatório de síntese que as ROMs aparecem em *memory bits*. Se aparecerem como elementos lógicos, o Quartus não as reconheceu como M4K. Se o Fmax ficar abaixo de 50 MHz e o caminho crítico for ROM → MAC, usar `LAT = 2`.
