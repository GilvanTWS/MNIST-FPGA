// =============================================================================
// ativacao.v - Funcao de ativacao da camada oculta por tabela (LUT em ROM)
// Projeto: Rede neural quantizada na FPGA DE1 (Cyclone II EP2C20F484C7)
// Modulo COMPARTILHADO entre a arquitetura sequencial e a paralela.
//
//   z      = acc + bias              (24 bits, escala do acumulador)
//   indice = satura8(z >>> D_ATIV)   (-128 .. 127)
//   h      = LUT[indice + 128]       (0 .. 127, entrada da camada 2)
//
// A LUT (ativacao.hex, 256 linhas) define a funcao de ativacao: o modelo atual
// usa sigmoide, mas ReLU ou qualquer outra funcao so muda o arquivo; este
// circuito continua o mesmo.
//
// Deslocar z por D_ATIV bits e dividir por 2^D_ATIV sem nenhum circuito: o
// sintetizador so liga os fios a partir do bit D_ATIV. A saturacao garante que
// valores fora da faixa da tabela usem a primeira ou a ultima posicao, onde a
// sigmoide ja vale 0 ou 127.
//
// Latencia: a da ROM. O h correspondente ao z do ciclo t sai no ciclo t+LATENCIA.
// =============================================================================
`timescale 1ns/1ps

module ativacao #(
    parameter W_ACC    = 24,
    parameter D_ATIV   = 7,
    parameter LATENCIA = 1,
    parameter ARQUIVO  = "ativacao.hex"
) (
    input  wire                     clk,
    input  wire signed [W_ACC-1:0]  z,
    output wire [7:0]               h
);
    wire signed [W_ACC-1:0] z_desl = z >>> D_ATIV;      // deslocamento aritmetico

    // Satura em 8 bits com sinal e soma 128 (inverter o bit 7 faz exatamente isso)
    wire [7:0] indice = (z_desl > 127)  ? 8'd255 :
                        (z_desl < -128) ? 8'd0   :
                                          {~z_desl[7], z_desl[6:0]};

    rom_sinc #(
        .LARGURA(8), .PROFUNDIDADE(256), .LARG_END(8),
        .LATENCIA(LATENCIA), .ARQUIVO(ARQUIVO)
    ) u_lut (
        .clk(clk), .endereco(indice), .dado(h)
    );
endmodule
