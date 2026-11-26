import numpy as np

from mnist import carregar
from modelo import Network

SEMENTE = 42
TAXA = 3.0
INDICE = 0

np.random.seed(SEMENTE)

(X_treino, Y_treino, y_treino), _ = carregar(lado=8)

x = X_treino[:, INDICE : INDICE + 1]
y = Y_treino[:, INDICE : INDICE + 1]

rede = Network([64, 16, 10])

saida = rede.feedforward(x)
print(f"Imagem {INDICE} (rotulo {y_treino[INDICE]})")
print(f"Predicao antes do ajuste: {int(np.argmax(saida))}")
print(f"Custo antes do ajuste: {rede.cost(x, y):.6f}")

rede.update_mini_batch(x, y, TAXA)

saida = rede.feedforward(x)
print(f"Predicao depois do ajuste: {int(np.argmax(saida))}")
print(f"Custo depois do ajuste: {rede.cost(x, y):.6f}")
