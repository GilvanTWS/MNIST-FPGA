// =============================================================================
// hex7seg.v - Decodificador de 4 bits para display de 7 segmentos
// Projeto: Rede neural quantizada na FPGA DE1 (Cyclone II EP2C20F484C7)
// Modulo COMPARTILHADO entre a arquitetura sequencial e a paralela.
//
// Os displays da DE1 sao ATIVOS EM 0: segmento aceso = bit 0.
// Ordem dos bits: seg[6:0] = {g, f, e, d, c, b, a}
//        a
//      f   b
//        g
//      e   c
//        d
// apaga = 1 desliga todos os segmentos.
// =============================================================================
`timescale 1ns/1ps

module hex7seg (
    input  wire [3:0] valor,
    input  wire       apaga,
    output reg  [6:0] seg
);
    always @(*) begin
        if (apaga)
            seg = 7'b1111111;
        else case (valor)
            4'h0: seg = 7'b1000000;
            4'h1: seg = 7'b1111001;
            4'h2: seg = 7'b0100100;
            4'h3: seg = 7'b0110000;
            4'h4: seg = 7'b0011001;
            4'h5: seg = 7'b0010010;
            4'h6: seg = 7'b0000010;
            4'h7: seg = 7'b1111000;
            4'h8: seg = 7'b0000000;
            4'h9: seg = 7'b0010000;
            4'hA: seg = 7'b0001000;
            4'hB: seg = 7'b0000011;
            4'hC: seg = 7'b1000110;
            4'hD: seg = 7'b0100001;
            4'hE: seg = 7'b0000110;
            default: seg = 7'b0001110;   // F
        endcase
    end
endmodule
