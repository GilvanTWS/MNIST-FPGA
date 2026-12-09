// =============================================================================
// argmax.v - Indice do maior valor (o digito previsto)
// Projeto: Rede neural quantizada na FPGA DE1 (Cyclone II EP2C20F484C7)
// Modulo COMPARTILHADO entre a arquitetura sequencial e a paralela.
//
// Logica combinacional: uma cadeia de N-1 comparadores com sinal.
// Em caso de empate vence o MENOR indice, igual ao np.argmax do Python
// (a troca so acontece com ">" estrito).
// =============================================================================
`timescale 1ns/1ps

module argmax #(
    parameter N = 10,     // quantidade de valores
    parameter W = 24      // largura de cada valor (com sinal)
) (
    input  wire [N*W-1:0] valores,     // valor i nos bits [i*W +: W]
    output reg  [3:0]     indice
);
    integer i;
    reg signed [W-1:0] maior;
    reg signed [W-1:0] v;

    always @(*) begin
        indice = 4'd0;
        maior  = valores[W-1:0];
        for (i = 1; i < N; i = i + 1) begin
            v = valores[i*W +: W];
            if (v > maior) begin
                maior  = v;
                indice = i;
            end
        end
    end
endmodule
