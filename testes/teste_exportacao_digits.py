"""
teste_exportacao_digits.py - Testa o caminho modelo -> memorias -> circuito SEM o MNIST.

Para checar o modelo/exportar_par.py sem baixar o MNIST, este script treina a
MESMA rede da Pessoa 1 (modelo/modelo.py, 64-16-10 com sigmoide) na base
"digits" do scikit-learn: 1.797 digitos manuscritos de 8 x 8 pixels que vem
dentro da biblioteca. Depois exporta as memorias para uma pasta separada.

Os numeros de acuracia daqui NAO sao os do artigo (a base e outra). O objetivo
e so provar que uma rede sigmoide treinada passa pela quantizacao e que o
circuito reproduz o modelo inteiro bit a bit (rodando tb_rede_par com essa pasta).

Uso (de dentro de testes/; precisa de: pip install scikit-learn):
    python teste_exportacao_digits.py
    python rodar_testes_par.py --memorias saida_digits
"""
import os
import sys

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(AQUI, "..", "modelo"))

from exportar_par import exportar   # noqa: E402
from modelo import Network          # noqa: E402


def main():
    try:
        from sklearn.datasets import load_digits
    except ImportError:
        sys.exit("Precisa do scikit-learn: pip install scikit-learn")

    dados = load_digits()
    X = (dados.data / 16.0).T                      # (64, 1797), pixels 0..1
    y = dados.target.astype(np.int64)
    rng = np.random.default_rng(0)
    ordem = rng.permutation(y.size)
    X, y = X[:, ordem], y[ordem]
    Y = np.zeros((10, y.size))
    Y[y, np.arange(y.size)] = 1.0

    # 1.000 para treino, 297 para calibracao, 500 para teste
    tr, cal, te = slice(0, 1000), slice(1000, 1297), slice(1297, 1797)
    np.random.seed(42)
    rede = Network([64, 16, 10])
    print("Treinando a rede [64, 16, 10] com sigmoide na base digits...")
    rede.treinar(X[:, tr], Y[:, tr], epocas=60, tamanho_lote=16, taxa=3.0,
                 X_teste=X[:, te], y_teste=y[te], semente=1, verbose=False)

    saida = os.path.join(AQUI, "saida_digits")
    resumo = exportar(rede, X[:, cal], y[cal], X[:, te], y[te], saida, n_teste_hw=500)
    ok = resumo["acuracia_float"] - resumo["acuracia_inteira"] <= 0.03
    print(f"\nQueda pela quantizacao <= 3 pontos: {'sim' if ok else 'NAO'}")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
