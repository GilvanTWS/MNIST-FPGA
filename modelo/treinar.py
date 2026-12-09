import argparse
import os

import numpy as np

from mnist import carregar
from modelo import Network

SAIDA_PADRAO = os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "modelo_treinado.npz"
)


def main():
    parser = argparse.ArgumentParser(
        description="Treina a rede neural no MNIST (8x8 por padrao, alinhado a FPGA)."
    )
    parser.add_argument("--epocas", type=int, default=30, help="Numero de epocas")
    parser.add_argument("--lote", type=int, default=32, help="Tamanho do mini-batch")
    parser.add_argument("--taxa", type=float, default=3.0, help="Taxa de aprendizado")
    parser.add_argument(
        "--oculta", type=int, default=16, help="Neuronios na camada oculta"
    )
    parser.add_argument(
        "--lado",
        type=int,
        default=8,
        choices=[8, 28],
        help="Lado da imagem (8 = 64 entradas para FPGA; 28 = 784 entradas originais)",
    )
    parser.add_argument("--semente", type=int, default=42, help="Semente aleatoria")
    parser.add_argument(
        "--saida", default=SAIDA_PADRAO, help="Caminho do arquivo .npz de saida"
    )
    args = parser.parse_args()

    np.random.seed(args.semente)
    (X_treino, Y_treino, _), (X_teste, _, y_teste) = carregar(lado=args.lado)

    n_entradas = args.lado * args.lado
    rede = Network([n_entradas, args.oculta, 10])
    print(f"Treinando rede {rede.sizes} (lote={args.lote}, taxa={args.taxa})...")

    rede.treinar(
        X_treino,
        Y_treino,
        epocas=args.epocas,
        tamanho_lote=args.lote,
        taxa=args.taxa,
        X_teste=X_teste,
        y_teste=y_teste,
        semente=args.semente,
    )

    acuracia_final = rede.evaluate(X_teste, y_teste)
    rede.salvar(args.saida)
    print(f"\nAcuracia final no teste: {acuracia_final * 100:.2f}%")
    print(f"Modelo salvo em: {args.saida}")


if __name__ == "__main__":
    main()
