# MNIST-FPGA

Reconhecimento de dígitos MNIST com uma rede neural quantizada na FPGA Altera DE1. O projeto compara arquiteturas sequencial e parcialmente paralela em desempenho, uso de recursos e consumo de energia.

## Estrutura

```
modelo/       rede neural em NumPy
hardware/     implementação em Verilog/VHDL (comum, sequencial, paralelo, placa)
testes/       testes do projeto
resultados/   resultados dos experimentos
artigo/       texto do artigo
docs/         documentação
```

## Etapa atual do modelo de IA

Rede `64 -> 16 -> 10` com ativação sigmoid, alinhada à entrada de **64 pixels (`8×8`)** esperada pelo hardware (`hardware/comum/mac.v`). As imagens originais `28×28` do MNIST são reduzidas para `8×8` pela média de blocos `3×3` na região central `24×24` (mantendo `lado=28` como opção para `784` entradas).

Nesta etapa, o modelo já conta com:

1. carregamento e redução `28×28 → 8×8` do MNIST em NumPy;
2. forward pass, cálculo de custo e backpropagation;
3. laço completo de treinamento por épocas com mini-batches;
4. avaliação de acurácia no conjunto de teste (10.000 imagens);
5. salvamento e carregamento dos pesos treinados em `.npz`.

Arquivos:

- `modelo/modelo.py`: classe `Network` (`feedforward`, `cost`, `backprop`, `update_mini_batch`, `predict`, `evaluate`, `treinar`, `salvar`, `carregar`).
- `modelo/mnist.py`: download, leitura do MNIST e redução `28×28 → 8×8` em NumPy.
- `modelo/treinar.py`: script de treinamento completo por épocas, avaliação no teste e salvamento em `modelo/modelo_treinado.npz`.
- `modelo/exemplo.py`: demonstração didática de uma única imagem e uma única atualização de peso.

### Como executar

```bash
pip install -r requirements.txt
python3 modelo/treinar.py
```

Para rodar apenas a demonstração de uma única imagem e atualização:

```bash
python3 modelo/exemplo.py
```

O MNIST é baixado automaticamente na primeira execução e fica em `modelo/dados/`.

### Saída esperada (`treinar.py`)

Com os parâmetros padrão (`--epocas 30 --lote 32 --taxa 3.0 --lado 8`), a rede `[64, 16, 10]` atinge cerca de **93%–94%** de acurácia no conjunto de teste (com `--epocas 20`, atinge **93,66%**) e salva os parâmetros em `modelo/modelo_treinado.npz`.

## Licença

MIT. Veja `LICENSE`.
