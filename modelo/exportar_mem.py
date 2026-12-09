"""Exporta a rede quantizada para arquivos .mem lidos pelo hardware ($readmemh).

O formato e as convencoes estao em docs/formato_dados.md.
O mesmo arquivo traz o modelo inteiro de referencia, que calcula exatamente
o que o hardware deve calcular (mesma ordem, mesmas larguras, mesma saturacao).

Uso rapido, com pesos aleatorios (testa o hardware sem esperar o treino):
    python3 modelo/exportar_mem.py --sintetico --n-in 64 --n-img 10 --saida hardware/comum/mem
"""

import argparse
import os

import numpy as np

N_HID = 16
N_OUT = 10


# --------------------------------------------------------------------- formato
def para_hex(valor, bits):
    """Inteiro com sinal -> hexadecimal em complemento de 2 com largura fixa."""
    valor = int(valor)
    minimo, maximo = -(1 << (bits - 1)), (1 << (bits - 1)) - 1
    if not minimo <= valor <= maximo:
        raise ValueError(f"{valor} nao cabe em {bits} bits com sinal")
    digitos = (bits + 3) // 4
    return format(valor & ((1 << bits) - 1), f"0{digitos}X")


def escrever_mem(caminho, valores, bits):
    valores = np.asarray(valores).ravel()
    with open(caminho, "w", newline="\n") as arquivo:
        for v in valores:
            arquivo.write(para_hex(v, bits) + "\n")
    return len(valores)


def ler_mem(caminho, bits):
    """Le um .mem de volta (com sinal). Serve para conferir a exportacao."""
    with open(caminho) as arquivo:
        brutos = [int(linha, 16) for linha in arquivo if linha.strip()]
    meio = 1 << (bits - 1)
    return np.array([v - (1 << bits) if v >= meio else v for v in brutos], dtype=np.int64)


# ------------------------------------------------------------ modelo inteiro
def modelo_inteiro(W1, b1, W2, b2, imagens, shift):
    """Inferencia bit a bit igual ao hardware.

    W1: (16, N_IN) int8   b1: (16,)   W2: (10, 16) int8   b2: (10,)
    imagens: (N_IMG, N_IN) com valores 0..127
    Retorna z1, ativacoes, z2 e classes previstas.
    """
    X = np.asarray(imagens, dtype=np.int64)
    z1 = X @ np.asarray(W1, dtype=np.int64).T + np.asarray(b1, dtype=np.int64)
    ativ = np.minimum(np.maximum(z1, 0) >> shift, 127)
    z2 = ativ @ np.asarray(W2, dtype=np.int64).T + np.asarray(b2, dtype=np.int64)
    classes = np.argmax(z2, axis=1)  # empate: menor indice, igual ao hardware
    return z1, ativ, z2, classes


def _confere_faixa(nome, valores, bits):
    minimo, maximo = -(1 << (bits - 1)), (1 << (bits - 1)) - 1
    v = np.asarray(valores)
    if v.size and (v.min() < minimo or v.max() > maximo):
        raise ValueError(
            f"{nome}: faixa [{v.min()}, {v.max()}] nao cabe em {bits} bits com sinal"
        )


def _confere_acumulador(W1, W2, imagens, ativ, w_acc):
    """Confere as somas parciais do MAC (o que o acumulador ve a cada ciclo)."""
    X = np.asarray(imagens, dtype=np.int64)
    parciais1 = np.cumsum(X[:, None, :] * np.asarray(W1, dtype=np.int64)[None], axis=2)
    _confere_faixa("acumulador camada 1", parciais1, w_acc)
    parciais2 = np.cumsum(ativ[:, None, :] * np.asarray(W2, dtype=np.int64)[None], axis=2)
    _confere_faixa("acumulador camada 2", parciais2, w_acc)


def escrever_params(caminho, n_in, n_img, shift, w_acc, W1, W2, b1, b2, z1):
    """Gera um include Verilog com os parametros e somas de conferencia.

    As somas sao calculadas aqui, de forma independente do $readmemh, para que
    o testbench confira se o Verilog interpretou os arquivos com o sinal certo.
    """
    soma_pesos = int(np.sum(W1)) + int(np.sum(W2))
    soma_bias = int(np.sum(b1)) + int(np.sum(b2))
    linhas = [
        "// Gerado por modelo/exportar_mem.py - nao editar a mao",
        f"`define N_IN       {n_in}",
        f"`define N_IMG      {n_img}",
        f"`define SHIFT      {shift}",
        f"`define W_ACC      {w_acc}",
        f"`define SOMA_PESOS {soma_pesos}",
        f"`define SOMA_BIAS  {soma_bias}",
        f"`define Z1_IMG0_N0 {int(z1[0, 0])}",
    ]
    with open(caminho, "w", newline="\n") as arquivo:
        arquivo.write("\n".join(linhas) + "\n")


# ---------------------------------------------------------------- exportacao
def exportar_rede(pasta, W1, b1, W2, b2, imagens, rotulos, shift, w_acc=24):
    W1, W2 = np.asarray(W1), np.asarray(W2)
    imagens = np.asarray(imagens)
    n_img, n_in = imagens.shape

    if W1.shape != (N_HID, n_in) or W2.shape != (N_OUT, N_HID):
        raise ValueError(f"formatos inesperados: W1 {W1.shape}, W2 {W2.shape}")
    _confere_faixa("pesos", np.concatenate([W1.ravel(), W2.ravel()]), 8)
    if imagens.min() < 0 or imagens.max() > 127:
        raise ValueError("pixels precisam estar em 0..127")

    z1, ativ, z2, classes = modelo_inteiro(W1, b1, W2, b2, imagens, shift)
    _confere_faixa("bias", np.concatenate([b1, b2]), w_acc)
    _confere_faixa("z1 (acc + bias, camada 1)", z1, w_acc)
    _confere_faixa("z2 (acc + bias, camada 2)", z2, w_acc)
    _confere_acumulador(W1, W2, imagens, ativ, w_acc)

    os.makedirs(pasta, exist_ok=True)
    caminho = lambda nome: os.path.join(pasta, nome)
    escrever_mem(caminho("pesos.mem"), np.concatenate([W1.ravel(), W2.ravel()]), 8)
    escrever_mem(caminho("bias.mem"), np.concatenate([b1, b2]), 32)
    escrever_mem(caminho("imagens.mem"), imagens, 8)
    escrever_mem(caminho("ativ_ocultas.mem"), ativ, 8)
    escrever_mem(caminho("z2.mem"), z2, 32)
    escrever_mem(caminho("classes.mem"), classes, 8)
    escrever_mem(caminho("rotulos.mem"), rotulos, 8)

    escrever_params(caminho("params.vh"), n_in, n_img, shift, w_acc, W1, W2, b1, b2, z1)

    # Le de volta para garantir que o arquivo representa os mesmos numeros
    assert np.array_equal(ler_mem(caminho("pesos.mem"), 8),
                          np.concatenate([W1.ravel(), W2.ravel()]))
    assert np.array_equal(ler_mem(caminho("bias.mem"), 32), np.concatenate([b1, b2]))

    acertos = int(np.sum(classes == np.asarray(rotulos)))
    return {
        "n_in": n_in,
        "n_img": n_img,
        "shift": shift,
        "w_acc": w_acc,
        "linhas_pesos": W1.size + W2.size,
        "ativacoes_saturadas_%": round(100 * float(np.mean(ativ == 127)), 1),
        "ativacoes_zeradas_%": round(100 * float(np.mean(ativ == 0)), 1),
        "acuracia_modelo_inteiro": f"{acertos}/{n_img}",
    }


# -------------------------------------------------------- dados sinteticos
def rede_sintetica(n_in, n_img, semente=1):
    """Pesos e imagens aleatorios, so para testar o hardware."""
    rng = np.random.default_rng(semente)
    W1 = rng.integers(-128, 128, size=(N_HID, n_in))
    W2 = rng.integers(-128, 128, size=(N_OUT, N_HID))
    b1 = rng.integers(-20000, 20000, size=N_HID)
    b2 = rng.integers(-2000, 2000, size=N_OUT)
    imagens = rng.integers(0, 128, size=(n_img, n_in))
    rotulos = rng.integers(0, 10, size=n_img)  # sem significado nos dados sinteticos
    # Escolhe o SHIFT para a camada oculta nao ficar toda saturada
    z1 = imagens @ W1.T + b1
    positivos = z1[z1 > 0]
    alvo = np.percentile(positivos, 90) if positivos.size else 1
    shift = 0
    while (int(alvo) >> shift) > 127:
        shift += 1
    return W1, b1, W2, b2, imagens, rotulos, shift


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--sintetico", action="store_true", help="gera pesos e imagens aleatorios")
    p.add_argument("--n-in", type=int, default=64)
    p.add_argument("--n-img", type=int, default=10)
    p.add_argument("--w-acc", type=int, default=None, help="padrao: 24 se N_IN <= 511, senao 25")
    p.add_argument("--semente", type=int, default=1)
    p.add_argument("--saida", default=os.path.join("hardware", "comum", "mem"))
    args = p.parse_args()

    if not args.sintetico:
        p.error("por enquanto so o modo --sintetico existe; para a rede treinada, "
                "chame exportar_rede() a partir do script de quantizacao")

    w_acc = args.w_acc or (24 if args.n_in <= 511 else 25)
    W1, b1, W2, b2, imagens, rotulos, shift = rede_sintetica(args.n_in, args.n_img, args.semente)
    resumo = exportar_rede(args.saida, W1, b1, W2, b2, imagens, rotulos, shift, w_acc)
    for chave, valor in resumo.items():
        print(f"{chave:>26}: {valor}")
    print(f"Arquivos gravados em {args.saida}")


if __name__ == "__main__":
    main()
