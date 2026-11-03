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

Rede `784 -> 16 -> 10` com ativação sigmoid. Nesta etapa o código faz apenas:

1. carrega uma imagem real do MNIST;
2. calcula a saída da rede (forward pass);
3. calcula o custo;
4. faz **uma única atualização** de pesos com backpropagation;
5. calcula o custo novamente para mostrar que ele diminuiu.

Ainda não há laço de treino completo nem treino de várias épocas.

Arquivos:

- `modelo/modelo.py`: classe `Network` (inicialização, forward, custo, backprop e uma atualização).
- `modelo/mnist.py`: download e leitura do MNIST em NumPy.
- `modelo/exemplo.py`: demonstração de uma imagem e de uma atualização de peso.

### Como executar

```bash
pip install -r requirements.txt
python3 modelo/exemplo.py
```

O MNIST é baixado automaticamente na primeira execução e fica em `modelo/dados/`.

### Saída esperada

```
Imagem 0 (rotulo 5)
Predicao antes do ajuste: 1
Custo antes do ajuste: 1.850811
Predicao depois do ajuste: 1
Custo depois do ajuste: 0.871287
```

A predição pode não mudar com uma única atualização, mas o custo diminui, mostrando que o backpropagation está ajustando os pesos na direção correta.

## Licença

MIT. Veja `LICENSE`.
