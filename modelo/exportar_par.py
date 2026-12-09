"""
exportar_par.py - Converte a rede treinada (.npz) nas memorias da arquitetura paralela.

Liga o modelo da Pessoa 1 (modelo/treinar.py, rede 64-16-10 com sigmoide, em
ponto flutuante) ao circuito de hardware/paralelo/. Gera, em hardware/memorias/,
os mesmos arquivos que testes/gerar_memorias_teste.py gera com dados sorteados,
mas agora com a rede treinada e imagens reais do MNIST.

Uso (da raiz do repositorio):
    python modelo/treinar.py                 # gera modelo/modelo_treinado.npz
    python modelo/exportar_par.py            # gera hardware/memorias/*.hex

Quantizacao (inteiros de 8 bits, a mesma conta do circuito):
    x_q  = round(127 * x)                     pixels 0..127      (x em 0..1)
    W_q  = round(W / s_w),  s_w = max|W| / 127 por camada (com corte opcional)
    b_q  = round(b / (s_w * s_x))             bias na escala do acumulador
    z1   = W1_q . x_q + b1_q                  24 bits com sinal
    h    = LUT[ satura8(z1 >> D_ATIV) + 128 ] 0..127 = 127 * sigmoide(z1 real)
    z2   = W2_q . h + b2_q                    pontuacoes (sem sigmoide: a sigmoide
    digito = argmax(z2)                        nao muda qual e a maior)

A LUT tem 256 posicoes. A posicao i (i = -128..127) cobre os acumuladores de
i * 2^D ate (i+1) * 2^D - 1 e guarda 127 * sigmoide do ponto do meio desse
intervalo. D_ATIV e o corte dos pesos sao escolhidos automaticamente pela
melhor acuracia inteira num conjunto de calibracao (parte do treino, nunca o
teste).

Saida: pesos_pXX.hex, bias_pXX.hex (P = 1, 2, 4, 8, 16), ativacao.hex,
imagens_teste.hex, esperado_teste.hex, imagens_placa.hex, rotulos_placa.hex,
params.txt (D_ATIV e escalas) e LEIA-ME.txt. Formato: hardware/paralelo/README.md.

IMPORTANTE: depois de exportar, use o D_ATIV impresso no fim
(rede_par.qsf: set_parameter -name D_ATIV ..., e sim_rede_par.do: set D_ATIV ...).
"""
import argparse
import os
import sys

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)

RAIZ = os.path.dirname(AQUI)
PADRAO_MODELO = os.path.join(AQUI, "modelo_treinado.npz")
PADRAO_SAIDA = os.path.join(RAIZ, "hardware", "memorias")
LISTA_P = [1, 2, 4, 8, 16]
W_ACC = 24
N_IN, N_HID, N_OUT = 64, 16, 10
N_TESTE_HW = 1000          # imagens em imagens_teste.hex (N_TOTAL do tb_rede_par.v)


# --------------------------------------------------------------------- formato
def hexa(valor, bits):
    return f"{int(valor) & ((1 << bits) - 1):0{bits // 4}X}"


def escrever(caminho, linhas):
    with open(caminho, "w") as f:
        f.write("\n".join(linhas) + "\n")


def empacotar(W1, b1, W2, b2, P):
    """Pesos e biases dos P PEs lado a lado: PE P-1 nos bits altos, PE 0 nos baixos.

    Na rodada g, o PE k calcula o neuronio g*P + k. Neuronios que nao existem
    (ultima rodada incompleta) recebem peso e bias zero.
    """
    camadas = [(W1, b1, N_IN, N_HID), (W2, b2, N_HID, N_OUT)]
    pesos, bias = [], []
    for W, b, n_ent, n_neur in camadas:
        for g in range((n_neur + P - 1) // P):
            neur = [g * P + k for k in range(P)]
            bias.append("".join(hexa(b[n] if n < n_neur else 0, 24) for n in reversed(neur)))
            for i in range(n_ent):
                pesos.append("".join(hexa(W[n, i] if n < n_neur else 0, 8) for n in reversed(neur)))
    return pesos, bias


# ----------------------------------------------------------------- quantizacao
def sigmoide(z):
    return 1.0 / (1.0 + np.exp(-z))


def quantizar_pixels(X):
    """X: (64, N) em 0..1 -> (N, 64) inteiros 0..127."""
    return np.clip(np.round(X.T * 127), 0, 127).astype(np.int64)


def quantizar_pesos(W, corte_pct):
    limite = np.percentile(np.abs(W), corte_pct) if corte_pct < 100 else np.abs(W).max()
    s_w = limite / 127.0
    return np.clip(np.round(W / s_w), -128, 127).astype(np.int64), s_w


def montar_lut(d, escala_acc):
    """LUT[i + 128] = 127 * sigmoide(acumulador do meio do intervalo i, em escala real)."""
    i = np.arange(-128, 128)
    z_real = (i + 0.5) * (2 ** d) * escala_acc
    return np.clip(np.round(127 * sigmoide(z_real)), 0, 127).astype(np.int64)


def modelo_inteiro(q, x_q):
    """A mesma conta do circuito. x_q: (N, 64) inteiros. Devolve z1, h, z2."""
    z1 = x_q @ q["W1"].T + q["b1"]
    h = q["lut"][np.clip(z1 >> q["d"], -128, 127) + 128]
    z2 = h @ q["W2"].T + q["b2"]
    return z1, h, z2


def quantizar_rede(rede, corte_pct, d):
    W1, b1 = rede.weights[0], rede.biases[0].ravel()
    W2, b2 = rede.weights[1], rede.biases[1].ravel()
    W1_q, s_w1 = quantizar_pesos(W1, corte_pct)
    W2_q, s_w2 = quantizar_pesos(W2, corte_pct)
    s_x = s_h = 1.0 / 127                       # pixel e h: 127 representa 1.0
    esc1, esc2 = s_w1 * s_x, s_w2 * s_h         # escala real de 1 unidade do acumulador
    return {
        "W1": W1_q, "b1": np.round(b1 / esc1).astype(np.int64),
        "W2": W2_q, "b2": np.round(b2 / esc2).astype(np.int64),
        "lut": montar_lut(d, esc1), "d": d,
        "s_w1": s_w1, "s_w2": s_w2, "esc1": esc1, "esc2": esc2, "corte_pct": corte_pct,
    }


def d_para_faixa(faixa_real, esc1):
    """D tal que a LUT (256 posicoes) cubra aproximadamente [-faixa, +faixa] em z real."""
    return max(0, int(round(np.log2(faixa_real / (128 * esc1)))))


def cabe_24_bits(q):
    lim = 2 ** (W_ACC - 1)
    pior1 = (np.abs(q["W1"]).sum(axis=1) * 127 + np.abs(q["b1"])).max()
    pior2 = (np.abs(q["W2"]).sum(axis=1) * 127 + np.abs(q["b2"])).max()
    return pior1 < lim and pior2 < lim and np.abs(q["b1"]).max() < lim and np.abs(q["b2"]).max() < lim


def calibrar(rede, X_cal, y_cal, verbose=True):
    """Escolhe corte dos pesos e D_ATIV pela melhor acuracia inteira na calibracao."""
    x_q = quantizar_pixels(X_cal)
    melhor = None
    for corte in (100.0, 99.9, 99.5, 99.0):
        _, s_w1 = quantizar_pesos(rede.weights[0], corte)
        esc1 = s_w1 / 127
        ds = sorted({d_para_faixa(f, esc1) for f in (3, 4, 6, 8, 10, 12, 16)})
        for d in ds:
            q = quantizar_rede(rede, corte, d)
            if not cabe_24_bits(q):
                continue
            acc = float(np.mean(modelo_inteiro(q, x_q)[2].argmax(axis=1) == y_cal))
            if verbose:
                faixa = 128 * (2 ** d) * q["esc1"]
                print(f"  corte {corte:5.1f}%  D_ATIV {d:2d}  (LUT cobre z = +-{faixa:5.2f})"
                      f"  acuracia inteira {acc * 100:6.2f}%")
            if melhor is None or acc > melhor[0] + 1e-12:
                melhor = (acc, q)
    if melhor is None:
        raise ValueError("Nenhuma combinacao coube em 24 bits: os pesos ou biases sao grandes demais.")
    return melhor[1]


# --------------------------------------------------------------------- exportar
def exportar(rede, X_cal, y_cal, X_teste, y_teste, saida, n_teste_hw=N_TESTE_HW, verbose=True):
    """Calibra, mede a acuracia e grava todas as memorias. Devolve um resumo."""
    if list(rede.sizes) != [N_IN, N_HID, N_OUT]:
        raise ValueError(f"O circuito espera a rede [64, 16, 10]; o modelo e {rede.sizes}.")
    if n_teste_hw > X_teste.shape[1]:
        raise ValueError("Imagens de teste insuficientes.")

    if verbose:
        print("Calibrando (conjunto de calibracao, nao o de teste):")
    q = calibrar(rede, X_cal, y_cal, verbose)

    acc_float = float(np.mean(rede.predict(X_teste) == y_teste))
    x_teste_q = quantizar_pixels(X_teste)
    z1, h, z2 = modelo_inteiro(q, x_teste_q)
    pred = z2.argmax(axis=1)
    acc_int = float(np.mean(pred == y_teste))

    os.makedirs(saida, exist_ok=True)
    for P in LISTA_P:
        pesos, bias = empacotar(q["W1"], q["b1"], q["W2"], q["b2"], P)
        escrever(os.path.join(saida, f"pesos_p{P:02d}.hex"), pesos)
        escrever(os.path.join(saida, f"bias_p{P:02d}.hex"), bias)
    escrever(os.path.join(saida, "ativacao.hex"), [hexa(v, 8) for v in q["lut"]])

    n = n_teste_hw
    escrever(os.path.join(saida, "imagens_teste.hex"), [hexa(p, 8) for p in x_teste_q[:n].ravel()])
    escrever(os.path.join(saida, "esperado_teste.hex"), [hexa(v, 24) for v in z2[:n].ravel()])

    # Placa: para cada digito 0..9, a primeira imagem de teste com esse rotulo
    # que o modelo inteiro acerta (assim o LED de acerto acende nas 10).
    placa = []
    for d in range(10):
        ok = np.flatnonzero((y_teste == d) & (pred == d))
        qualquer = np.flatnonzero(y_teste == d)
        placa.append(int(ok[0]) if ok.size else int(qualquer[0]))
    escrever(os.path.join(saida, "imagens_placa.hex"), [hexa(p, 8) for i in placa for p in x_teste_q[i]])
    escrever(os.path.join(saida, "rotulos_placa.hex"), [hexa(y_teste[i], 4) for i in placa])

    resumo = {
        "D_ATIV": q["d"], "corte_pct": q["corte_pct"],
        "s_w1": q["s_w1"], "s_w2": q["s_w2"],
        "acuracia_float": acc_float, "acuracia_inteira": acc_int,
        "acuracia_inteira_hw": float(np.mean(pred[:n] == y_teste[:n])),
        "concordancia": float(np.mean(pred == rede.predict(X_teste))),
        "h_saturado_pct": float(np.mean((h == 0) | (h == 127)) * 100),
        "z1": (int(z1.min()), int(z1.max())), "z2": (int(z2.min()), int(z2.max())),
        "imagens_placa": placa,
    }

    with open(os.path.join(saida, "params.txt"), "w") as f:
        f.write(f"D_ATIV={q['d']}\n")
    with open(os.path.join(saida, "LEIA-ME.txt"), "w") as f:
        f.write(
            "Memorias da REDE TREINADA, geradas por modelo/exportar_par.py.\n"
            f"D_ATIV = {q['d']}  (usar no rede_par.qsf e no sim_rede_par.do)\n"
            f"Corte dos pesos: percentil {q['corte_pct']}; s_w1 = {q['s_w1']:.6g}, s_w2 = {q['s_w2']:.6g}\n"
            f"Acuracia no teste ({len(y_teste)} imagens): ponto flutuante {acc_float * 100:.2f}%, "
            f"inteira (igual ao circuito) {acc_int * 100:.2f}%\n"
            f"imagens_teste.hex: as {n} primeiras imagens de teste; esperado_teste.hex: suas 10 pontuacoes.\n"
            f"imagens_placa.hex: imagens de teste {placa} (digitos 0 a 9); rotulos_placa.hex: rotulo verdadeiro.\n"
        )

    if verbose:
        print(f"\nMemorias gravadas em {os.path.abspath(saida)}")
        print(f"  Acuracia em ponto flutuante : {acc_float * 100:6.2f}%")
        print(f"  Acuracia inteira (circuito) : {acc_int * 100:6.2f}%"
              f"   (queda de {(acc_float - acc_int) * 100:.2f} pontos)")
        print(f"  Mesma resposta que o float  : {resumo['concordancia'] * 100:6.2f}% das imagens")
        print(f"  z1 em {resumo['z1']}, z2 em {resumo['z2']} (limite de 24 bits: +-8.388.607)")
        print(f"  Imagens da placa (indices no teste): {placa}")
        print(f"\n  >>> Use D_ATIV = {q['d']} no rede_par.qsf, no sim_rede_par.do e no top_par.v <<<")
    return resumo


def main():
    ap = argparse.ArgumentParser(description="Exporta a rede treinada para as ROMs da arquitetura paralela.")
    ap.add_argument("--modelo", default=PADRAO_MODELO, help="arquivo .npz gerado por treinar.py")
    ap.add_argument("--saida", default=PADRAO_SAIDA, help="pasta das memorias (padrao hardware/memorias)")
    ap.add_argument("--calibracao", type=int, default=5000,
                    help="imagens do FIM do treino usadas para escolher D_ATIV e o corte")
    a = ap.parse_args()

    from mnist import carregar
    from modelo import Network

    rede = Network.carregar(a.modelo)
    (X_treino, _, y_treino), (X_teste, _, y_teste) = carregar(lado=8)
    X_cal, y_cal = X_treino[:, -a.calibracao:], y_treino[-a.calibracao:]
    exportar(rede, X_cal, y_cal, X_teste, y_teste, a.saida)


if __name__ == "__main__":
    main()
