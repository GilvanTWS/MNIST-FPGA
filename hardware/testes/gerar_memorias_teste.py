"""
gerar_memorias_teste.py - Memorias SINTETICAS para testar o circuito paralelo.

O modelo ainda nao esta pronto. Para verificar o hardware nao e preciso uma rede
treinada: basta qualquer conteudo de ROM no formato certo e uma conta de
referencia independente. Este script sorteia pesos, biases e imagens, calcula
com inteiros o que o circuito deve produzir e grava tudo em hardware/memorias/.

Quando o modelo ficar pronto, o script do modelo gera os mesmos arquivos, no
mesmo formato (descrito em hardware/paralelo/README.md), e substitui estes.

Uso (de dentro de testes/):
    python gerar_memorias_teste.py
    python gerar_memorias_teste.py --imagens 2000 --semente 7 --d 9

Conta de referencia (a mesma do circuito):
    z1 = W1 . x + b1                          (x: 64 pixels, 0..127)
    h  = LUT[ satura8(z1 >> D) + 128 ]        (0..127)
    z2 = W2 . h + b2                          (10 pontuacoes, 24 bits)
    digito = argmax(z2)                       (empate: menor indice)
"""
import argparse
import os

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
PADRAO_SAIDA = os.path.join(AQUI, "..", "hardware", "memorias")
LISTA_P = [1, 2, 4, 8, 16]
W_ACC = 24


def hexa(valor, bits):
    return f"{int(valor) & ((1 << bits) - 1):0{bits // 4}X}"


def escrever(caminho, linhas):
    with open(caminho, "w") as f:
        f.write("\n".join(linhas) + "\n")


def referencia(W1, b1, W2, b2, lut, D, x):
    z1 = x @ W1.T + b1
    h = lut[np.clip(z1 >> D, -128, 127) + 128]
    z2 = h @ W2.T + b2
    return z1, h, z2


def roms_para_p(W1, b1, W2, b2, P):
    """Pesos dos P PEs lado a lado: PE P-1 nos bits altos, PE 0 nos bits baixos."""
    W, B, N, M = {1: W1, 2: W2}, {1: b1, 2: b2}, {1: 64, 2: 16}, {1: 16, 2: 10}
    pesos, bias = [], []
    for c in (1, 2):
        for g in range((M[c] + P - 1) // P):
            neur = [g * P + k for k in range(P)]        # PE k -> neuronio g*P + k
            bias.append("".join(hexa(B[c][n] if n < M[c] else 0, 24) for n in reversed(neur)))
            for i in range(N[c]):
                pesos.append("".join(hexa(W[c][n, i] if n < M[c] else 0, 8) for n in reversed(neur)))
    return pesos, bias


def main():
    ap = argparse.ArgumentParser(description="Gera memorias sinteticas para o testbench.")
    ap.add_argument("--imagens", type=int, default=1000, help="imagens de teste (padrao 1000)")
    ap.add_argument("--semente", type=int, default=2026)
    ap.add_argument("--d", type=int, default=9, help="D_ATIV (o mesmo do testbench e do topo)")
    ap.add_argument("--saida", default=PADRAO_SAIDA)
    a = ap.parse_args()
    rng = np.random.default_rng(a.semente)
    os.makedirs(a.saida, exist_ok=True)

    # Pesos int8 em toda a faixa (inclui -128 e 127), biases pequenos perto das somas
    # Cada linha tem media ~0: como pixels e h sao sempre positivos, linhas com
    # media alta venceriam sempre, e o teste veria um digito so.
    W1 = rng.integers(-128, 128, (16, 64))
    W2 = rng.integers(-128, 128, (10, 16))
    W1 = np.clip(W1 - np.round(W1.mean(axis=1, keepdims=True)), -128, 127).astype(np.int64)
    W2 = np.clip(W2 - np.round(W2.mean(axis=1, keepdims=True)), -128, 127).astype(np.int64)
    W1[0, 0], W1[0, 1], W2[0, 0], W2[0, 1] = -128, 127, -128, 127
    b1 = rng.integers(-2**14, 2**14, 16)
    b2 = rng.integers(-2**11, 2**11, 10)

    # Imagens: a 0 toda apagada, a 1 toda acesa (127); as outras com ~50% de pixels zero
    x = rng.integers(0, 128, (a.imagens, 64)) * (rng.random((a.imagens, 64)) < 0.5)
    x[0], x[1] = 0, 127

    # LUT provisoria com formato de sigmoide (0..127); o modelo trara a sua
    idx = np.arange(-128, 128)
    lut = np.clip(np.round(127 / (1 + np.exp(-(idx + 0.5) / 24))), 0, 127).astype(np.int64)

    z1, h, z2 = referencia(W1, b1, W2, b2, lut, a.d, x)
    lim = 2 ** (W_ACC - 1)
    assert np.abs(z1).max() < lim and np.abs(z2).max() < lim, "z nao cabe em 24 bits"
    pred = z2.argmax(axis=1)

    for P in LISTA_P:
        pesos, bias = roms_para_p(W1, b1, W2, b2, P)
        escrever(os.path.join(a.saida, f"pesos_p{P:02d}.hex"), pesos)
        escrever(os.path.join(a.saida, f"bias_p{P:02d}.hex"), bias)
    escrever(os.path.join(a.saida, "ativacao.hex"), [hexa(v, 8) for v in lut])
    escrever(os.path.join(a.saida, "imagens_teste.hex"), [hexa(p, 8) for p in x.ravel()])
    escrever(os.path.join(a.saida, "esperado_teste.hex"), [hexa(v, 24) for v in z2.ravel()])

    # Placa: 10 imagens cujo digito calculado e 0, 1, ..., 9 (para ver todos no display)
    placa = []
    for d in range(10):
        achou = np.flatnonzero(pred == d)
        placa.append(int(achou[0]) if achou.size else d)
    escrever(os.path.join(a.saida, "imagens_placa.hex"), [hexa(p, 8) for i in placa for p in x[i]])
    escrever(os.path.join(a.saida, "rotulos_placa.hex"), [hexa(pred[i], 4) for i in placa])

    with open(os.path.join(a.saida, "LEIA-ME.txt"), "w") as f:
        f.write("Conteudo SINTETICO, gerado por testes/gerar_memorias_teste.py\n"
                f"(semente {a.semente}, {a.imagens} imagens, D_ATIV = {a.d}).\n"
                "Serve para testar o circuito; nao e uma rede treinada.\n"
                "O script do modelo vai substituir estes arquivos, no mesmo formato.\n")

    print(f"Memorias sinteticas em {os.path.abspath(a.saida)}")
    print(f"  {a.imagens} imagens de teste, D_ATIV = {a.d}, semente {a.semente}")
    print(f"  z1 em [{z1.min()}, {z1.max()}], z2 em [{z2.min()}, {z2.max()}]")
    print(f"  digitos calculados: {np.bincount(pred, minlength=10).tolist()}")
    print(f"  imagens da placa (indices): {placa}")


if __name__ == "__main__":
    main()
