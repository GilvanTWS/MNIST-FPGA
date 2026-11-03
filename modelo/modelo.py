import numpy as np


def sigmoid(z):
    return 1.0 / (1.0 + np.exp(-z))


def sigmoid_derivada(z):
    s = sigmoid(z)
    return s * (1.0 - s)


class Network(object):
    def __init__(self, sizes):
        self.num_layers = len(sizes)
        self.sizes = list(sizes)
        self.biases = [np.random.randn(y, 1) for y in self.sizes[1:]]
        self.weights = [
            np.random.randn(y, x) for x, y in zip(self.sizes[:-1], self.sizes[1:])
        ]

    def feedforward(self, a):
        for b, w in zip(self.biases, self.weights):
            a = sigmoid(np.dot(w, a) + b)
        return a

    def cost(self, X, Y):
        saida = self.feedforward(X)
        return float(0.5 * np.mean(np.sum((saida - Y) ** 2, axis=0)))

    def backprop(self, X, Y):
        nabla_b = [np.zeros(b.shape) for b in self.biases]
        nabla_w = [np.zeros(w.shape) for w in self.weights]

        ativacao = X
        ativacoes = [X]
        zs = []
        for b, w in zip(self.biases, self.weights):
            z = np.dot(w, ativacao) + b
            zs.append(z)
            ativacao = sigmoid(z)
            ativacoes.append(ativacao)

        delta = (ativacoes[-1] - Y) * sigmoid_derivada(zs[-1])
        nabla_b[-1] = np.sum(delta, axis=1, keepdims=True)
        nabla_w[-1] = np.dot(delta, ativacoes[-2].T)

        for camada in range(2, self.num_layers):
            z = zs[-camada]
            delta = np.dot(self.weights[-camada + 1].T, delta) * sigmoid_derivada(z)
            nabla_b[-camada] = np.sum(delta, axis=1, keepdims=True)
            nabla_w[-camada] = np.dot(delta, ativacoes[-camada - 1].T)

        return nabla_b, nabla_w

    def update_mini_batch(self, X, Y, taxa):
        nabla_b, nabla_w = self.backprop(X, Y)
        tamanho = X.shape[1]
        self.weights = [
            w - (taxa / tamanho) * nw for w, nw in zip(self.weights, nabla_w)
        ]
        self.biases = [
            b - (taxa / tamanho) * nb for b, nb in zip(self.biases, nabla_b)
        ]
