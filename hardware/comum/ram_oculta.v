// =============================================================================
// ram_oculta.v - Memoria das ativacoes da camada oculta
// Projeto: Rede neural quantizada na FPGA DE1 (Cyclone II EP2C20F484C7)
//
// Guarda as N_HID ativacoes (0..127) calculadas na camada 1, que viram a
// entrada da camada 2.
//
// Escrita sincrona: com we = 1, mem[addr] <= d na borda de subida.
// Leitura sincrona: q mostra mem[addr] 1 ciclo depois do endereco, com a mesma
// latencia das ROMs. Assim a FSM trata pixel (camada 1) e ativacao (camada 2)
// do mesmo jeito.
//
// Na FSM, a escrita (estado L1_ATIVA) e a leitura (estado L2_MAC) nunca
// acontecem no mesmo ciclo, entao nao ha conflito de leitura durante escrita.
// =============================================================================
`timescale 1ns/1ps

module ram_oculta #(
    parameter WIDTH = 8,
    parameter DEPTH = 16,
    parameter AW    = 4
) (
    input  wire             clk,
    input  wire             we,     // 1 = grava d em mem[addr] neste ciclo
    input  wire [AW-1:0]    addr,
    input  wire [WIDTH-1:0] d,
    output reg  [WIDTH-1:0] q
);
    reg [WIDTH-1:0] mem [0:DEPTH-1];

    always @(posedge clk) begin
        if (we)
            mem[addr] <= d;
        q <= mem[addr];
    end
endmodule
