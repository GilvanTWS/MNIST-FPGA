# Formato dos arquivos entre o modelo (Python) e o hardware (Verilog)

Contrato entre a **Pessoa 1** (modelo) e as **Pessoas 2 e 3** (hardware). Se um lado mudar algo, o outro precisa saber.
Os arquivos são gerados por `modelo/exportar_mem.py` e lidos no Verilog com `$readmemh`.

## Regras gerais

- Extensão **`.mem`**. Não use `.hex`: no Quartus, `.hex` é o formato Intel HEX, que é outro.
- Texto puro, **um valor por linha**, em hexadecimal maiúsculo, sem prefixo `0x` e sem comentários.
- Negativos em **complemento de 2** na largura indicada (int8: −1 → `FF`, −128 → `80`).
- Número de dígitos fixo por arquivo: 8 bits → 2 dígitos, 32 bits → 8 dígitos.
- Pasta: `hardware/comum/mem/`. No Verilog, o caminho entra como parâmetro `INIT_FILE` da ROM.

## Arquivos

| Arquivo | Tipo | Linhas | Ordem |
|---|---|---|---|
| `pesos.mem` | int8 com sinal | 16·N_IN + 160 | Camada 1: neurônio por neurônio (`j·N_IN + i`). Depois camada 2: saída por saída (`16·N_IN + k·16 + j`) |
| `bias.mem` | int32 com sinal | 26 | 16 biases da camada 1, depois 10 da camada 2 |
| `imagens.mem` | 0 a 127 | N_IMG·N_IN | Imagem por imagem; dentro da imagem, pixels linha por linha (ordem do `reshape` do NumPy) |
| `ativ_ocultas.mem` | 0 a 127 | N_IMG·16 | Para cada imagem, as 16 ativações esperadas da camada 1 |
| `z2.mem` | int32 com sinal | N_IMG·10 | Para cada imagem, as 10 saídas esperadas (`acc + bias`, antes do argmax) |
| `classes.mem` | 0 a 9 | N_IMG | Dígito previsto pelo **modelo inteiro** (não o rótulo verdadeiro) |
| `rotulos.mem` | 0 a 9 | N_IMG | Rótulo verdadeiro do MNIST, para calcular a acurácia |
| `params.vh` | include Verilog | — | `N_IN`, `N_IMG`, `SHIFT`, `W_ACC` e somas de conferência, usados pelos testbenches |

Os três arquivos de resultados esperados (`ativ_ocultas`, `z2`, `classes`) são o que permite achar um erro de hardware na camada certa.

## Convenções numéricas (iguais às do hardware)

- Matriz da camada 1 no NumPy: `W1` com formato `(16, N_IN)`, igual a `rede.weights[0]` em `modelo/modelo.py`. `W1.flatten()` já sai na ordem `j·N_IN + i`.
- Matriz da camada 2: `W2` com formato `(10, 16)`. `W2.flatten()` sai na ordem `k·16 + j`.
- Pixels: o MNIST vem em 0–255. Antes de exportar, converta para 0–127 (por exemplo, `pixel >> 1`).
- O bias fica na **mesma escala do acumulador** (escala do peso × escala da entrada). Precisa caber em `W_ACC` bits; o script confere isso.
- Ativação da camada 1: `min(max(acc + bias, 0) >> SHIFT, 127)`.
- Saída: `argmax(acc + bias)`; em caso de empate, vence o menor índice.

## Exemplo de uso

```python
from exportar_mem import exportar_rede, modelo_inteiro

resultado = exportar_rede(
    "hardware/comum/mem",
    W1_q, b1_q, W2_q, b2_q,      # já quantizados (inteiros)
    imagens_q,                   # (N_IMG, N_IN), valores 0..127
    rotulos,                     # (N_IMG,)
    shift=SHIFT, w_acc=25,
)
print(resultado)                 # resumo: tamanhos e acurácia do modelo inteiro
```

Para testar só o caminho do hardware, sem esperar o treino:
```bash
python3 modelo/exportar_mem.py --sintetico --n-in 64 --n-img 10 --saida hardware/comum/mem
```
