import gzip
import os
import urllib.request

import numpy as np

URL_BASE = "https://ossci-datasets.s3.amazonaws.com/mnist/"

ARQUIVOS = {
    "treino_imagens": "train-images-idx3-ubyte.gz",
    "treino_rotulos": "train-labels-idx1-ubyte.gz",
    "teste_imagens": "t10k-images-idx3-ubyte.gz",
    "teste_rotulos": "t10k-labels-idx1-ubyte.gz",
}

PASTA_PADRAO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "dados")


def _baixar(nome, pasta):
    caminho = os.path.join(pasta, nome)
    if not os.path.exists(caminho):
        os.makedirs(pasta, exist_ok=True)
        print(f"Baixando {nome}...")
        urllib.request.urlretrieve(URL_BASE + nome, caminho)
    return caminho


def _ler_imagens(caminho):
    with gzip.open(caminho, "rb") as arquivo:
        dados = np.frombuffer(arquivo.read(), dtype=np.uint8, offset=16)
    return dados.reshape(-1, 28 * 28).astype(np.float64) / 255.0


def _ler_rotulos(caminho):
    with gzip.open(caminho, "rb") as arquivo:
        dados = np.frombuffer(arquivo.read(), dtype=np.uint8, offset=8)
    return dados.astype(np.int64)


def _one_hot(rotulos, classes=10):
    matriz = np.zeros((classes, rotulos.size))
    matriz[rotulos, np.arange(rotulos.size)] = 1.0
    return matriz


def carregar(pasta=PASTA_PADRAO):
    caminhos = {chave: _baixar(nome, pasta) for chave, nome in ARQUIVOS.items()}

    X_treino = _ler_imagens(caminhos["treino_imagens"]).T
    y_treino = _ler_rotulos(caminhos["treino_rotulos"])
    X_teste = _ler_imagens(caminhos["teste_imagens"]).T
    y_teste = _ler_rotulos(caminhos["teste_rotulos"])

    treino = (X_treino, _one_hot(y_treino), y_treino)
    teste = (X_teste, _one_hot(y_teste), y_teste)
    return treino, teste
