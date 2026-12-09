// =============================================================================
// rom.v - Memoria somente leitura generica, inicializada por arquivo .mem
// Projeto: Rede neural quantizada na FPGA DE1 (Cyclone II EP2C20F484C7)
// Modulo COMPARTILHADO entre a arquitetura sequencial e a paralela.
//
// Uma unica ROM serve para pesos, bias e imagens: muda so a parametrizacao.
//   pesos  : WIDTH = 8,  DEPTH = 16*N_IN + 160, INIT_FILE = "pesos.mem"
//   bias   : WIDTH = 32, DEPTH = 26,            INIT_FILE = "bias.mem"
//   imagens: WIDTH = 8,  DEPTH = N_IMG*N_IN,    INIT_FILE = "imagens.mem"
//
// Formato do arquivo: docs/formato_dados.md (um valor hexadecimal por linha,
// negativos em complemento de 2).
//
// LATENCIA: leitura sincrona. O endereco apresentado no ciclo t aparece em q
// no ciclo t+1. Isso e obrigatorio para o Quartus usar os blocos M4K, que no
// Cyclone II so leem de forma sincrona.
//
// A saida q nao tem sinal: quem usa converte com $signed() quando precisa
// (pesos e bias). Pixels sao 0..127, entao tanto faz.
//
// O caminho de INIT_FILE e relativo a pasta de onde a ferramenta roda:
//   ModelSim: pasta testes/          Quartus: hardware/sequencial/quartus/
// =============================================================================
`timescale 1ns/1ps

module rom #(
    parameter WIDTH     = 8,             // bits por palavra
    parameter DEPTH     = 1184,          // numero de palavras
    parameter AW        = 11,            // bits de endereco (2^AW >= DEPTH)
    parameter INIT_FILE = "pesos.mem"    // arquivo de inicializacao
) (
    input  wire             clk,
    input  wire [AW-1:0]    addr,
    output reg  [WIDTH-1:0] q
);
    (* romstyle = "M4K" *) reg [WIDTH-1:0] mem [0:DEPTH-1];

    initial $readmemh(INIT_FILE, mem);

    always @(posedge clk)
        q <= mem[addr];
endmodule
