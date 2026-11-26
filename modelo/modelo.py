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

    def predict(self, X):
        """Retorna o indice da classe com maior ativacao na saida."""
        return np.argmax(self.feedforward(X), axis=0)

    def evaluate(self, X, y):
        """Retorna a acuracia (0.0 a 1.0) comparando predicoes com rotulos inteiros y."""
        return float(np.mean(self.predict(X) == y))

    def treinar(
        self,
        X_treino,
        Y_treino,
        epocas,
        tamanho_lote,
        taxa,
        X_teste=None,
        y_teste=None,
        semente=None,
        verbose=True,
    ):
        """Executa o treinamento por epocas usando gradiente descendente em mini-batches."""
        rng = np.random.default_rng(semente)
        n_treino = X_treino.shape[1]
        historico = []

        for epoca in range(1, epocas + 1):
            ordem = rng.permutation(n_treino)
            X_emb = X_treino[:, ordem]
            Y_emb = Y_treino[:, ordem]

            for inicio in range(0, n_treino, tamanho_lote):
                fim = inicio + tamanho_lote
                self.update_mini_batch(X_emb[:, inicio:fim], Y_emb[:, inicio:fim], taxa)

            custo = self.cost(X_treino, Y_treino)
            acuracia = self.evaluate(X_teste, y_teste) if X_teste is not None else None
            historico.append({"epoca": epoca, "custo": custo, "acuracia": acuracia})

            if verbose:
                msg = f"Epoca {epoca:2d}/{epocas} | custo: {custo:.4f}"
                if acuracia is not None:
                    msg += f" | acuracia teste: {acuracia * 100:.2f}%"
                print(msg)

        return historico

    def salvar(self, caminho):
        """Salva a arquitetura, pesos e biases em arquivo .npz."""
        dados = {"sizes": np.array(self.sizes, dtype=np.int64)}
        for i, (w, b) in enumerate(zip(self.weights, self.biases)):
            dados[f"w_{i}"] = w
            dados[f"b_{i}"] = b
        np.savez(caminho, **dados)

    @classmethod
    def carregar(cls, caminho):
        """Carrega uma rede salva com o metodo salvar()."""
        with np.load(caminho) as dados:
            sizes = dados["sizes"].tolist()
            rede = cls(sizes)
            rede.weights = [dados[f"w_{i}"] for i in range(len(sizes) - 1)]
            rede.biases = [dados[f"b_{i}"] for i in range(len(sizes) - 1)]
        return rede
