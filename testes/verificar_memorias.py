"""
verificar_memorias.py - Confere os arquivos .hex da arquitetura paralela, sem simulador.

Le hardware/memorias/ e verifica, com uma conta escrita de forma independente
dos geradores (testes/gerar_memorias_teste.py e modelo/exportar_par.py):

  1. Formato: numero de linhas e de digitos de cada arquivo, para P = 1, 2, 4, 8, 16.
  2. Consistencia entre os P: desempacotando cada pesos_pXX/bias_pXX, todos dao
     exatamente as mesmas matrizes W1, b1, W2, b2. Neuronios inexistentes = 0.
  3. Faixas: pixels 0..127, LUT 0..127 e nao decrescente, valores em 24 bits.
  4. Respostas: recalcula as 10 pontuacoes de cada imagem de teste e compara
     com esperado_teste.hex (o que o testbench usa como gabarito).
  5. Placa: mostra o digito que o circuito vai calcular para cada imagem da
     placa e se ele e igual ao de rotulos_placa.hex (o LEDR[8]).

Uso (de dentro de testes/):
    python verificar_memorias.py
    python verificar_memorias.py --pasta ../hardware/memorias --d 9

Se --d nao for dado, usa D_ATIV de params.txt (gerado por exportar_par.py) ou 9.
Termina com codigo 0 se tudo passou e 1 se algo falhou.
"""
import argparse
import os
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))
PADRAO = os.path.join(AQUI, "..", "hardware", "memorias")
N_IN, N_HID, N_OUT = 64, 16, 10


def ler(pasta, nome):
    with open(os.path.join(pasta, nome)) as f:
        return [linha.strip() for linha in f if linha.strip()]


def com_sinal(valor, bits):
    return valor - (1 << bits) if valor >= 1 << (bits - 1) else valor


def fatiar(linha, bits, quantos):
    """Linha hexadecimal com 'quantos' campos; campo 0 = bits mais baixos (direita)."""
    v = int(linha, 16)
    return [com_sinal((v >> (k * bits)) & ((1 << bits) - 1), bits) for k in range(quantos)]


def desloca_piso(z, d):
    """z / 2^d arredondado para baixo (o que o >>> aritmetico faz), sem usar >>."""
    return z // (2 ** d)


class Verificador:
    def __init__(self):
        self.falhas = 0

    def checa(self, ok, msg):
        print(("  ok    " if ok else "  FALHA ") + msg)
        if not ok:
            self.falhas += 1
        return ok


def desempacotar(pasta, P, v):
    G1, G2 = -(-N_HID // P), -(-N_OUT // P)
    pesos, bias = ler(pasta, f"pesos_p{P:02d}.hex"), ler(pasta, f"bias_p{P:02d}.hex")
    v.checa(len(pesos) == G1 * N_IN + G2 * N_HID and len(bias) == G1 + G2,
            f"P = {P:2d}: {len(pesos)} palavras de pesos e {len(bias)} de bias")
    v.checa(all(len(l) == 2 * P for l in pesos) and all(len(l) == 6 * P for l in bias),
            f"P = {P:2d}: largura das palavras ({8 * P} e {24 * P} bits)")

    W1 = [[0] * N_IN for _ in range(N_HID)]
    W2 = [[0] * N_HID for _ in range(N_OUT)]
    b1, b2 = [0] * N_HID, [0] * N_OUT
    sobra = 0                                    # pesos/bias de neuronios que nao existem
    for g in range(G1):
        bs = fatiar(bias[g], 24, P)
        for k in range(P):
            n = g * P + k
            linhas = [fatiar(pesos[g * N_IN + i], 8, P)[k] for i in range(N_IN)]
            if n < N_HID:
                b1[n], W1[n] = bs[k], linhas
            else:
                sobra += abs(bs[k]) + sum(map(abs, linhas))
    for g in range(G2):
        bs = fatiar(bias[G1 + g], 24, P)
        for k in range(P):
            n = g * P + k
            linhas = [fatiar(pesos[G1 * N_IN + g * N_HID + i], 8, P)[k] for i in range(N_HID)]
            if n < N_OUT:
                b2[n], W2[n] = bs[k], linhas
            else:
                sobra += abs(bs[k]) + sum(map(abs, linhas))
    v.checa(sobra == 0, f"P = {P:2d}: neuronios inexistentes tem peso e bias zero")
    return W1, b1, W2, b2


def rede(W1, b1, W2, b2, lut, d, x):
    z1 = [sum(W1[n][i] * x[i] for i in range(N_IN)) + b1[n] for n in range(N_HID)]
    h = [lut[min(127, max(-128, desloca_piso(z, d))) + 128] for z in z1]
    z2 = [sum(W2[n][j] * h[j] for j in range(N_HID)) + b2[n] for n in range(N_OUT)]
    return z1, z2


def argmax(v):
    melhor = 0
    for i in range(1, len(v)):
        if v[i] > v[melhor]:
            melhor = i
    return melhor


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[1])
    ap.add_argument("--pasta", default=PADRAO)
    ap.add_argument("--d", type=int, default=None, help="D_ATIV (padrao: params.txt ou 9)")
    ap.add_argument("--max-imagens", type=int, default=1000)
    a = ap.parse_args()

    d = a.d
    params = os.path.join(a.pasta, "params.txt")
    if d is None:
        d = 9
        if os.path.exists(params):
            for linha in open(params):
                if linha.startswith("D_ATIV="):
                    d = int(linha.split("=")[1])
    print(f"Memorias: {os.path.abspath(a.pasta)}   D_ATIV = {d}")
    v = Verificador()

    print("\n[1-2] Formato e consistencia entre os valores de P")
    ref = desempacotar(a.pasta, 1, v)
    for P in (2, 4, 8, 16):
        v.checa(desempacotar(a.pasta, P, v) == ref, f"P = {P:2d}: mesmas matrizes que P = 1")
    W1, b1, W2, b2 = ref

    print("\n[3] Faixas")
    lut = [int(l, 16) for l in ler(a.pasta, "ativacao.hex")]
    v.checa(len(lut) == 256 and all(0 <= h <= 127 for h in lut), "LUT: 256 valores de 0 a 127")
    v.checa(all(lut[i] <= lut[i + 1] for i in range(255)), "LUT nao decrescente (forma de sigmoide)")
    img = [int(l, 16) for l in ler(a.pasta, "imagens_teste.hex")]
    placa = [int(l, 16) for l in ler(a.pasta, "imagens_placa.hex")]
    v.checa(len(img) % N_IN == 0 and all(0 <= p <= 127 for p in img), f"imagens_teste: {len(img) // N_IN} imagens, pixels 0..127")
    v.checa(len(placa) == 10 * N_IN and all(0 <= p <= 127 for p in placa), "imagens_placa: 10 imagens, pixels 0..127")

    print("\n[4] Respostas esperadas (recalculadas aqui)")
    esp = [com_sinal(int(l, 16), 24) for l in ler(a.pasta, "esperado_teste.hex")]
    n = min(a.max_imagens, len(img) // N_IN, len(esp) // N_OUT)
    lim = 2 ** 23
    erradas, estouro = 0, 0
    for k in range(n):
        z1, z2 = rede(W1, b1, W2, b2, lut, d, img[k * N_IN:(k + 1) * N_IN])
        estouro += any(abs(z) >= lim for z in z1 + z2)
        erradas += z2 != esp[k * N_OUT:(k + 1) * N_OUT]
    v.checa(estouro == 0, f"{n} imagens: z1 e z2 cabem em 24 bits")
    v.checa(erradas == 0, f"{n} imagens: as 10 pontuacoes batem com esperado_teste.hex ({erradas} divergentes)")

    print("\n[5] Imagens da placa")
    rot = [int(l, 16) for l in ler(a.pasta, "rotulos_placa.hex")]
    acertos = 0
    for k in range(10):
        _, z2 = rede(W1, b1, W2, b2, lut, d, placa[k * N_IN:(k + 1) * N_IN])
        dig = argmax(z2)
        acertos += dig == rot[k]
        print(f"        imagem {k}: circuito calcula {dig}, rotulo {rot[k]}{'' if dig == rot[k] else '  (LEDR[8] apagado)'}")
    v.checa(acertos == 10, f"LEDR[8] acende nas 10 imagens da placa ({acertos}/10)")

    print("\n" + "-" * 60)
    if v.falhas == 0:
        print("RESULTADO: TODOS OS TESTES PASSARAM")
    else:
        print(f"RESULTADO: {v.falhas} VERIFICACAO(OES) FALHARAM")
    print("-" * 60)
    sys.exit(0 if v.falhas == 0 else 1)


if __name__ == "__main__":
    main()
