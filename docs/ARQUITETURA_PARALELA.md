# Arquitetura parcialmente paralela — mudanças, funcionamento e testes

> Documento de apoio para a apresentação da parte paralela (MAC, ROM e integração com o modelo).
> Situação em 09/12/2026. Branch local `paralelo` = `origin/paralelo` (commit `df5df0d`) + `main` (commit `26cf397`) + as mudanças da seção 2.2, ainda sem commit.

---

## 1. Resumo em cinco frases

1. A versão paralela usa **P cópias do mesmo MAC** (`hardware/comum/mac.v`, sem nenhuma alteração), e cada uma calcula um neurônio diferente ao mesmo tempo.
2. Todos os PEs (*processing elements*, ou unidades de processamento) recebem **o mesmo pixel** no mesmo ciclo. O que muda entre eles é o **peso**, que vem de uma ROM "larga": cada endereço guarda os P pesos lado a lado.
3. P é um parâmetro (1, 2, 4, 8 ou 16). Com **P = 1 o circuito é a própria arquitetura sequencial**, o que dá a comparação do artigo de graça.
4. A sigmoide da camada oculta é uma **tabela de 256 posições numa ROM**. A camada de saída não usa sigmoide, porque ela não muda qual saída é a maior.
5. O circuito foi verificado **bit a bit** contra um modelo inteiro em Python, para P = 1, 2, 4, 8 e 16 e latência de ROM 1 e 2, com dados sorteados e com uma rede sigmoide treinada (19 testes, 0 falhas).

| P | Ciclos por imagem | Tempo a 50 MHz | Ganho sobre P = 1 | Multiplicadores | M4K (estimativa) |
|---|---|---|---|---|---|
| 1 | 1.213 | 24,3 µs | 1,0× | 1 | ~8 |
| 2 | 608 | 12,2 µs | 2,0× | 2 | ~10 |
| 4 | 314 | 6,3 µs | 3,9× | 4 | ~13 |
| 8 | 167 | 3,3 µs | 7,3× | 8 | ~21 |
| 16 | 85 | 1,7 µs | 14,3× | 16 | ~34 |

Os ciclos foram **medidos na simulação**. Os multiplicadores são um por PE (a síntese do MAC isolado usou 1). Os M4K são **estimativa** pela regra de configuração dos blocos e precisam ser confirmados no relatório do Quartus. O Fmax ainda não foi medido.

---

## 2. O que mudou

### 2.1 No GitHub (antes de hoje)

| Onde | Quem | O quê |
|---|---|---|
| `main`, 26/11 a 29/11 | Pessoa 1 | O MNIST é reduzido para **8 × 8 (64 entradas)**; laço de treino com mini-batches; acurácia; salvar e carregar `.npz`; `modelo/treinar.py`; slides e apostila. A rede é **64‑16‑10 com sigmoide nas duas camadas**, em ponto flutuante |
| `paralelo`, 09/12 (`df5df0d`) | Dupla da paralela | Toda a arquitetura paralela: `controle_par.v`, `rede_par.v`, `top_par.v`, projeto Quartus, os módulos compartilhados `rom_sinc.v`, `ativacao.v`, `argmax.v` e `hex7seg.v`, as memórias sintéticas, o gerador e dois testbenches |

A branch `paralelo` foi criada a partir de um ponto antigo (outubro), por isso não tinha o modelo 8 × 8 nem o treino. A junção com a `main` foi feita sem nenhum conflito.

### 2.2 Feito agora (na sua pasta, sem commit)

| Arquivo | Tipo | O que é |
|---|---|---|
| `testes/*` (antes em `hardware/testes/`) | **Correção** | Os testes estavam numa pasta onde nenhum caminho funcionava: o `.do` procurava `../hardware/comum` e o gerador gravava em `hardware/hardware/memorias`. Na pasta `testes/` da raiz, que é a que o README e os scripts esperam, tudo funciona sem mudar uma linha |
| `hardware/paralelo/top_par.v` | Ajuste pequeno | Novo parâmetro `CAMINHO` (padrão `"../../memorias/"`, igual ao de antes), para o teste do topo rodar a partir de `testes/` |
| `modelo/exportar_par.py` | **Novo** | **A peça que faltava:** pega a rede treinada (`.npz`), quantiza para 8 bits, monta a tabela da sigmoide, escolhe o `D_ATIV` e grava todas as memórias do circuito |
| `testes/tb_ativacao.v` | Novo teste | Tabela de ativação: todas as 256 faixas, saturação, números negativos, latência |
| `testes/tb_argmax.v` | Novo teste | Argmax: empates, valores negativos, extremos, 10.000 vetores aleatórios |
| `testes/tb_rom_equiv.v` | Novo teste | Prova que `rom.v` (sequencial) e `rom_sinc.v` (paralela) entregam exatamente os mesmos dados |
| `testes/verificar_memorias.py` | Novo teste | Confere os `.hex` sem simulador e recalcula as respostas esperadas com uma conta independente |
| `testes/teste_exportacao_digits.py` | Novo teste | Treina a mesma rede sigmoide numa base de dígitos 8 × 8 que vem no scikit-learn e testa o caminho completo: modelo → memórias → circuito |
| `testes/rodar_testes_par.py` | Novo | Roda os 19 testes com o Icarus Verilog e mostra o resumo |
| `testes/sim_unidades_par.do` | Novo | Testes de unidade no ModelSim |
| `hardware/paralelo/README.md`, `rede_par.qsf`, `sim_rede_par.do` | Documentação | Como usar a rede treinada e o `D_ATIV` |
| `docs/ARQUITETURA_PARALELA.md` | Novo | Este documento |

Nenhum arquivo do MAC, da FSM ou do núcleo (`rede_par.v`) mudou: o circuito do seu colega passou em todos os testes como estava.

---

## 3. Como a arquitetura paralela funciona

### 3.1 A ideia

Um neurônio é uma soma de produtos: `z = Σ peso[i] × entrada[i] + bias`. No sequencial, **um** MAC faz isso para os 16 neurônios ocultos, um de cada vez, ou seja, 16 × 64 = 1.024 ciclos só na camada 1. Na paralela, **P MACs** trabalham juntos:

```
                         pixel x[i]  (o MESMO fio para todos)
                              │
          ┌───────────────────┼───────────────────┬─────────────┐
          ▼                   ▼                   ▼             ▼
      ┌───────┐           ┌───────┐           ┌───────┐     ┌───────┐
      │ MAC 0 │◄─peso 0   │ MAC 1 │◄─peso 1   │ MAC 2 │ ... │MAC P-1│◄─peso P-1
      └───┬───┘           └───┬───┘           └───┬───┘     └───┬───┘
          │ neurônio g·P+0    │ g·P+1             │ g·P+2       │ g·P+P-1
          ▼                   ▼                   ▼             ▼
                 os P pesos vêm de UMA leitura da ROM larga (8·P bits)
```

Os neurônios são divididos em **rodadas**. Na rodada `g`, o PE `k` calcula o neurônio `g·P + k`. Com P = 4, a camada 1 (16 neurônios) leva 4 rodadas e a camada 2 (10 neurônios) leva 3. Na última rodada da camada 2, os PEs 2 e 3 não têm neurônio: recebem peso e bias zero, e o resultado deles é descartado.

### 3.2 Blocos (arquivo `rede_par.v`)

```
 SW → sel_imagem ─► [ROM imagens 640×8] ─pixel─┐
                                               ├─► MUX x ─► (x para os P MACs)
          [buffer oculto h0..h15] ──h──────────┘
                                                    ┌─► MAC k ─acc─┐
 [FSM controle_par] ─end_peso─► [ROM pesos 8·P bits] ┘              │ + bias_k
                    ─end_bias─► [ROM bias 24·P bits] ───────────────┘
                                                                    │ z_k
                         camada 1: z_k ─► [LUT sigmoide] ─► h ─► buffer oculto
                         camada 2: z_k ────────────────────────► buffer de saída o0..o9 ─► argmax ─► dígito
```

### 3.3 Uma rodada, ciclo a ciclo (LAT = 1)

Uma rodada dura `N + 1` ciclos (N = 64 pixels na camada 1 ou 16 ativações na camada 2):

| Ciclo `c` | FSM emite | ROM entrega | MACs | Também acontece |
|---|---|---|---|---|
| 0 | endereço da entrada 0 | (dado anterior) | **clr**: zera os acumuladores | **captura** o `acc + bias` da rodada anterior |
| 1 | entrada 1 | entrada 0 | acumulam a entrada 0 | — |
| … | … | … | … | — |
| N−1 | entrada N−1 | entrada N−2 | acumulam | — |
| N | nada (`valido = 0`) | entrada N−1 | acumulam a última | — |

O truque está no ciclo 0: os MACs ainda guardam o resultado da rodada anterior, e nesse ciclo eles não acumulam nada. Então, **na mesma borda de clock**, o resultado é copiado (captura) e o acumulador é zerado (clr). Não se gasta nenhum ciclo extra por rodada.

A ROM tem leitura síncrona: o dado chega 1 ciclo depois do endereço. Por isso o sinal `valido` da FSM passa por um registrador de atraso de LAT ciclos antes de virar o `en` dos MACs. Com isso, pixel e peso sempre chegam alinhados.

### 3.4 Máquina de estados (`controle_par.v`)

| Estado | O que faz |
|---|---|
| `OCIOSO` | Espera `iniciar` |
| `RODADA` | Executa as rodadas das duas camadas (`fase` 0 = camada 1, 1 = camada 2) |
| `TROCA` | LAT + 1 ciclos entre as camadas: captura a última rodada da camada 1 e espera o último `h` sair da tabela e ser gravado antes da camada 2 começar a ler |
| `FIM` | Captura a última rodada da camada 2 |
| `PRONTO` | O dígito está pronto; `iniciar` recomeça |

**Ciclos por imagem:** `G1·(64 + LAT) + (LAT + 1) + G2·(16 + LAT) + 1`, com `G1 = ⌈16/P⌉` e `G2 = ⌈10/P⌉`. Exemplo com P = 4 e LAT = 1: 4·65 + 2 + 3·17 + 1 = **314**. É exatamente o número contado pelo testbench.

O ganho não chega a P vezes (com P = 16 é 14,3×) porque cada rodada tem um ciclo fixo de esvaziamento da ROM e porque, com P = 16, a camada 2 desperdiça 6 dos 16 PEs.

---

## 4. MAC (`hardware/comum/mac.v`)

**O que faz:** a cada borda de clock, `acc ← acc + a × b`, em que `a` é o pixel ou a ativação e `b` é o peso, os dois int8 com sinal. `clr` zera o acumulador e tem prioridade sobre `en`. Com `en = 0`, o valor fica parado.

**Não mudou nada para a paralela:**

- A sigmoide acontece **depois** do MAC (na tabela), então o MAC não sabe nem precisa saber qual é a função de ativação.
- Pixels e ativações vão de 0 a 127 e cabem na entrada int8 com sinal. Os pesos são int8.
- **Acumulador de 24 bits:** o pior caso com 64 entradas é 64 × 127 × 128 = 1.040.384 (21 bits mais o sinal). O limite de 24 bits é ±8.388.607, então sobra folga para o bias. A rede treinada de teste chegou a no máximo |z| ≈ 77.000.
- Na paralela, o módulo é **instanciado P vezes** com `generate`. Todas as cópias recebem o mesmo `a` (x), o mesmo `clr` e o mesmo `en`; só o `b` (peso) muda.

**Medido (só o MAC, no Quartus):** Fmax de 134,81 MHz, 50 LEs e 1 multiplicador embutido de 9 bits (`resultados/mac_sintese.md`). Para a paralela, a estimativa é P multiplicadores e cerca de 50·P LEs só nos MACs. A placa tem 52 multiplicadores, então até P = 16 sobra muito.

**Por que o MAC continuar idêntico importa:** a comparação entre sequencial e paralela só é justa se a unidade de cálculo for a mesma. A diferença medida passa a vir só da organização (paralelismo), que é a pergunta do artigo.

---

## 5. ROM (`hardware/comum/rom_sinc.v`)

### 5.1 O módulo

- Um vetor `mem` carregado de um arquivo hexadecimal com `$readmemh`, um valor por linha (a linha define o endereço).
- **Leitura síncrona:** `q1 <= mem[endereco]` na borda do clock. Esse registrador é obrigatório para o Quartus colocar a memória nos blocos **M4K** do Cyclone II; uma leitura sem clock viraria lógica comum.
- **`LATENCIA`** (1 ou 2): a 2 acrescenta um registrador de saída. Serve para o caso de o TimeQuest mostrar que o caminho ROM → multiplicador → acumulador não cabe em 20 ns.

**Relação com o `rom.v` do sequencial:** são o mesmo circuito. O teste `tb_rom_equiv.v` lê o mesmo arquivo com os dois módulos e confirma que `rom_sinc` com `LATENCIA = 1` entrega exatamente o que o `rom.v` entrega, ciclo a ciclo (3.302 verificações, 0 erros). O `rom_sinc` é o `rom.v` com a opção de latência 2 e nomes em português. **A equipe deveria ficar com um só** (ver seção 8).

### 5.2 A ROM "larga": como P PEs leem P pesos no mesmo ciclo

Um bloco M4K tem no máximo 2 portas. Não dá para fazer 16 leituras diferentes no mesmo ciclo. A solução é guardar, **em cada endereço, os pesos de todos os PEs lado a lado**: uma única leitura entrega um peso diferente para cada PE.

Exemplo com P = 4 (linha `F80402EF` do `pesos_p04.hex`):

```
bits:   31..24   23..16   15..8    7..0
         F8       04       02       EF
        PE 3     PE 2     PE 1     PE 0
        (−8)     (+4)     (+2)     (−17)
```

O PE `k` lê os bits `[k·8 +: 8]`. O Quartus monta essa palavra larga juntando vários M4K em paralelo, sem nenhuma configuração.

| ROM | Palavras | Largura | Endereço |
|---|---|---|---|
| Pesos | `G1·64 + G2·16` | 8·P | camada 1: `g·64 + i`; camada 2: `G1·64 + g·16 + i` |
| Bias | `G1 + G2` | 24·P | camada 1: `g`; camada 2: `G1 + g` |
| Imagens | 10 × 64 | 8 | `imagem·64 + pixel` (uma só, compartilhada) |
| Tabela da sigmoide | 256 | 8 | uma cópia por PE |

Com P = 1, a ROM de pesos tem exatamente o layout do sequencial (1.184 posições, neurônio por neurônio).

### 5.3 Memória por P (estimativa)

| P | Pesos | Bias | Tabelas (P cópias) | Imagens | Rótulos | **Total M4K** (de 52) |
|---|---|---|---|---|---|---|
| 1 | 3 | 1 | 1 | 2 | 1 | ~8 |
| 4 | 3 | 3 | 4 | 2 | 1 | ~13 |
| 16 | 4 | 11 | 16 | 2 | 1 | ~34 |

Calculado pela configuração mais econômica de cada bloco (128×36, 256×18, 512×9 …). O Quartus pode colocar as memórias muito pequenas em lógica. **Confirmar no relatório de síntese.**

**Achado para o artigo:** com P = 16, quem consome memória **não são os pesos** (4 M4K), e sim as **16 cópias da tabela** (16 M4K) e a **ROM de bias de 384 bits de largura** (11 M4K para só 2 palavras). O custo do paralelismo aparece onde não se esperava. Duas otimizações possíveis, se for preciso: bias em registradores (`(* ramstyle = "logic" *)`) e uma tabela compartilhada por 2 PEs, já que o M4K tem 2 portas.

---

## 6. Sigmoide e quantização (`modelo/exportar_par.py`)

O modelo da Pessoa 1 usa sigmoide em ponto flutuante. O hardware usa inteiros. O `exportar_par.py` faz a ponte:

| Grandeza | Conversão |
|---|---|
| Pixel (0 a 1) | `x_q = round(127·x)`, de 0 a 127 |
| Pesos de cada camada | `W_q = round(W / s_w)`, com `s_w = max|W| / 127` (ou um percentil, se cortar os extremos ajudar) |
| Bias | `b_q = round(b / (s_w · s_x))`, na escala do acumulador |
| Sigmoide da camada 1 | `h = LUT[satura8(z1 >>> D_ATIV) + 128]`, com resultado de 0 a 127 = 127·sigmoide |
| Camada 2 | `z2 = W2_q · h + b2_q` e `argmax(z2)`, sem sigmoide (ela não muda a ordem) |

**Tabela:** a posição `i` (de −128 a 127) cobre os acumuladores de `i·2^D` a `(i+1)·2^D − 1` e guarda `round(127·sigmoide(z real do meio do intervalo))`. Fora da tabela, a saturação usa a primeira ou a última posição, onde a sigmoide já vale 0 ou 1.

**`D_ATIV`** define a "resolução" da tabela. O script testa várias combinações de `D_ATIV` e corte dos pesos e fica com a de maior acurácia inteira num conjunto de **calibração** (o fim do treino, nunca o teste). Depois grava o valor em `hardware/memorias/params.txt`. **Esse valor precisa ir para o `.qsf` e o `.do`.**

**Por que isso não mexe no MAC nem nas ROMs:** a quantização muda o **conteúdo** dos arquivos `.hex` e um parâmetro (`D_ATIV`). A estrutura (8 bits, 24 bits, profundidade) continua igual.

**Resultado com a base digits do scikit-learn** (dígitos manuscritos 8 × 8; **não é o MNIST**, foi usada só porque o download do MNIST estava bloqueado aqui):

| | Acurácia (500 imagens de teste) |
|---|---|
| Ponto flutuante | 96,20% |
| Inteira (igual ao circuito) | 96,60% |
| Mesma resposta que o ponto flutuante | 98,2% das imagens |

A quantização não custou acurácia, e o circuito reproduziu as 10 pontuações de todas as 500 imagens bit a bit, em todos os P. **O número do artigo precisa vir do MNIST:** rode `treinar.py` e `exportar_par.py` no seu PC.

---

## 7. Testes

Todos são autoverificáveis: comparam com uma referência e terminam com `RESULTADO: TODOS OS TESTES PASSARAM` ou listam os erros.

| Teste | O que prova | Resultado (Icarus Verilog) |
|---|---|---|
| `verificar_memorias.py` | Formato dos `.hex`; os 5 arquivos de pesos (P = 1…16) contêm **a mesma rede**; neurônios inexistentes zerados; faixas; recalcula `esperado_teste.hex` com conta própria | ✅ |
| `tb_mac.v` | MAC: extremos int8, `clr`/`en`/`rst`, pior caso, 10.000 aleatórios | ✅ 10.210 verificações |
| `tb_rom_equiv.v` | `rom.v` == `rom_sinc.v` (LAT 1) e LAT 2 com 1 ciclo a mais | ✅ 3.302 verificações |
| `tb_ativacao.v` | As 256 faixas da tabela nas duas bordas, saturação, negativos, latência | ✅ 5.529 verificações, LAT 1 e 2 |
| `tb_argmax.v` | Máximo em cada posição, empates (vence o menor), negativos, extremos | ✅ 10.077 verificações |
| `tb_rede_par.v` | Rede inteira: 10 pontuações bit a bit, dígito e ciclos, para cada imagem | ✅ 10 combinações (P × LAT), 1.000 imagens |
| `tb_top_par.v` | Placa: chaves, reset, HEX0 com o padrão de 7 segmentos certo, LEDs | ✅ P = 1, 4, 16 |
| `teste_exportacao_digits.py` | Rede sigmoide treinada → quantização → memórias → circuito | ✅ e todos os testes acima repetidos com essas memórias |

**Os testes pegam erros de verdade?** Defeitos injetados de propósito:

| Defeito | Teste que pegou |
|---|---|
| Deslocamento lógico (`>>`) no lugar do aritmético (`>>>`) na ativação | `tb_ativacao`: 2.732 erros |
| Sem saturação no topo da tabela | `tb_ativacao`: 338 erros |
| Argmax com `>=` (empate vence o maior índice) | `tb_argmax`: 554 erros |
| Argmax comparando sem sinal | `tb_argmax`: 10.029 erros |
| (Seu colega) `en` sem atraso, bias esquecido, h15 não gravado, h de um PE no lugar de outro | `tb_rede_par` |

**Como rodar:**

```
cd testes
python rodar_testes_par.py              # tudo (~1 min) com as memórias de hardware/memorias
python rodar_testes_par.py --rapido     # só P = 4
python teste_exportacao_digits.py       # opcional: precisa de pip install scikit-learn
python rodar_testes_par.py --memorias saida_digits
```

No ModelSim: `do sim_rede_par.do` (rede completa) e `do sim_unidades_par.do` (unidades).

---

## 8. O que ainda falta

| # | Tarefa | Quem | Por quê |
|---|---|---|---|
| 1 | Rodar `python modelo/treinar.py` e `python modelo/exportar_par.py` **com o MNIST** e colocar o `D_ATIV` impresso no `.qsf` e no `.do` | Você ou a Pessoa 1 | É o que gera a acurácia do artigo. Aqui o download do MNIST estava bloqueado |
| 2 | **Compilar no Quartus para P = 1, 2, 4, 8 e 16** e anotar LEs, registradores, bits de memória, M4K, multiplicadores e Fmax | Dupla da paralela | Recursos e Fmax só saem da síntese real; os números de M4K deste documento são estimativa |
| 3 | Gravar na placa e conferir HEX0, ciclos e LEDR[8] | Pessoa 4 | Validação de nível 5 |
| 4 | Decidir **uma ROM só** (`rom.v` ou `rom_sinc.v`) e **um formato só** (`.mem` do sequencial ou `.hex` da paralela) | Pessoas 2 e 3 | Hoje há dois módulos e dois formatos para a mesma coisa. O `tb_rom_equiv` prova que são iguais; ficar com o `rom_sinc` (que tem LATENCIA) é o caminho mais curto |
| 5 | Commit e pull request da branch `paralelo` para a `main` | Você | Tudo desta seção 2.2 está só no seu PC |
| 6 | Atualizar o artigo: rede 64‑16‑10, tabela da sigmoide e a tabela da seção 1 | Equipe | O `artigo.tex` ainda descreve 784‑16‑10 |
| 7 | (Opcional) Bias em registradores e tabela compartilhada entre 2 PEs | Dupla da paralela | Só se a memória com P = 16 apertar |

---

## 9. Perguntas prováveis na apresentação

**Por que o MAC não mudou?** Porque ele só multiplica e acumula. Sigmoide, bias e escolha do neurônio ficam fora dele. Manter o mesmo MAC é o que torna a comparação com o sequencial válida.

**Como 16 MACs leem 16 pesos ao mesmo tempo, se a memória tem só 2 portas?** Cada endereço da ROM guarda os 16 pesos lado a lado (128 bits). É uma leitura só, e cada MAC pega a sua fatia de 8 bits.

**Por que os MACs recebem o mesmo pixel?** Porque, na camada 1, todos os neurônios olham para a mesma imagem. Paralelizar por neurônio faz o pixel ser lido uma vez e usado P vezes.

**Por que P = 16 não é 16 vezes mais rápido?** Cada rodada tem 1 ciclo fixo de espera da ROM, há 2 ciclos de troca de camada e, na camada 2, 6 dos 16 PEs ficam sem neurônio (são 10 saídas). Resultado: 14,3×.

**Como a sigmoide vira hardware?** Uma tabela de 256 valores numa ROM. O acumulador é deslocado `D_ATIV` bits para a direita, limitado a 8 bits e usado como endereço. Qualquer função de ativação serve, mudando só o arquivo.

**Como vocês sabem que está certo?** Para cada imagem, o testbench compara as 10 pontuações bit a bit com um modelo inteiro em Python que faz a mesma conta. Também colocamos erros de propósito, e os testes pegaram todos.

**E a quantização?** Pesos em 8 bits por camada, pixels e ativações de 0 a 127, bias na escala do acumulador. Com a rede de teste, a acurácia inteira ficou igual à de ponto flutuante. O número com o MNIST é o próximo passo.
