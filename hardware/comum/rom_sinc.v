// =============================================================================
// rom_sinc.v - ROM sincrona generica (blocos M4K do Cyclone II)
// Projeto: Rede neural quantizada na FPGA DE1 (Cyclone II EP2C20F484C7)
// Modulo COMPARTILHADO entre a arquitetura sequencial e a paralela.
//
// O conteudo vem de um arquivo hexadecimal: um valor por linha, a linha define
// o endereco (primeira linha = endereco 0). O mesmo arquivo serve para o
// ModelSim e para o Quartus ($readmemh).
//
// Latencia (parametro LATENCIA):
//   1 = so o registrador de entrada (obrigatorio no M4K). O dado do endereco
//       apresentado no ciclo t pode ser usado no ciclo t+1.
//   2 = registrador de entrada + registrador de saida. Dado no ciclo t+2.
//       Use se o TimeQuest mostrar que ROM -> MAC nao cabe em 20 ns.
// Quem le a ROM precisa atrasar o sinal de "valido" pelo mesmo numero de ciclos.
//
// Na arquitetura paralela, uma "palavra" pode guardar varios valores lado a
// lado (por exemplo, os pesos de P PEs). O Quartus monta palavras largas
// juntando varios blocos M4K em paralelo, sem nenhuma configuracao.
// =============================================================================
`timescale 1ns/1ps

module rom_sinc #(
    parameter LARGURA      = 8,          // bits por palavra
    parameter PROFUNDIDADE = 64,         // numero de palavras
    parameter LARG_END     = 6,          // bits do endereco (2^LARG_END >= PROFUNDIDADE)
    parameter LATENCIA     = 1,          // 1 ou 2 ciclos
    parameter ARQUIVO      = "rom.hex"   // arquivo de inicializacao
) (
    input  wire                 clk,
    input  wire [LARG_END-1:0]  endereco,
    output wire [LARGURA-1:0]   dado
);
    reg [LARGURA-1:0] mem [0:PROFUNDIDADE-1];

    initial $readmemh(ARQUIVO, mem);

    // Leitura sincrona: e este registrador que permite ao Quartus usar o M4K.
    // Uma leitura sem clock (assign dado = mem[endereco]) viraria logica comum.
    reg [LARGURA-1:0] q1;
    always @(posedge clk)
        q1 <= mem[endereco];

    generate
        if (LATENCIA == 2) begin : g_lat2
            reg [LARGURA-1:0] q2;          // registrador de saida (opcional no M4K)
            always @(posedge clk)
                q2 <= q1;
            assign dado = q2;
        end else begin : g_lat1
            assign dado = q1;
        end
    endgenerate
endmodule
