// =============================================================================
// top_mem_sintese.v - Topo TEMPORARIO para conferir a sintese das memorias
//
// Objetivo: confirmar no Quartus que as ROMs viram blocos M4K (e nao logica
// comum). Se o $readmemh nao achar o arquivo, o Quartus avisa e monta a
// memoria vazia ou em logica, sem dar erro. Por isso essa conferencia existe.
//
// Como usar:
//   1. Assignments -> Settings -> General -> Top-level entity: top_mem_sintese
//   2. Compilar e olhar Fitter -> Resource Usage Summary:
//        M4Ks esperados (N_IN = 64): ~3 (pesos) + 1 (bias) + 2 (imagens)
//        "Total block memory bits" > 0
//   3. Em Analysis & Synthesis -> Messages, procurar avisos sobre "mem" ou
//      ".mem": nao pode haver "Can't open" nem "uninitialized".
//   4. Voltar o topo para top_mac_sintese (ou top_seq, quando existir).
//
// Os caminhos dos arquivos sao relativos a hardware/sequencial/quartus/.
// =============================================================================
`timescale 1ns/1ps

module top_mem_sintese (
    input  wire        clk,
    input  wire [10:0] addr_w,
    input  wire [4:0]  addr_b,
    input  wire [9:0]  addr_img,
    input  wire        we_h,
    input  wire [3:0]  addr_h,
    input  wire [7:0]  d_h,
    output reg  [7:0]  q_w_out,
    output reg  [31:0] q_b_out,
    output reg  [7:0]  q_img_out,
    output reg  [7:0]  q_h_out
);
    wire [7:0]  q_w, q_img, q_h;
    wire [31:0] q_b;

    rom #(.WIDTH(8), .DEPTH(1184), .AW(11),
          .INIT_FILE("../../../testes/mem_sintetico/pesos.mem"))
        u_pesos (.clk(clk), .addr(addr_w), .q(q_w));

    rom #(.WIDTH(32), .DEPTH(26), .AW(5),
          .INIT_FILE("../../../testes/mem_sintetico/bias.mem"))
        u_bias (.clk(clk), .addr(addr_b), .q(q_b));

    rom #(.WIDTH(8), .DEPTH(640), .AW(10),
          .INIT_FILE("../../../testes/mem_sintetico/imagens.mem"))
        u_img (.clk(clk), .addr(addr_img), .q(q_img));

    ram_oculta #(.WIDTH(8), .DEPTH(16), .AW(4))
        u_ram (.clk(clk), .we(we_h), .addr(addr_h), .d(d_h), .q(q_h));

    // Saidas registradas, como no top_mac_sintese
    always @(posedge clk) begin
        q_w_out   <= q_w;
        q_b_out   <= q_b;
        q_img_out <= q_img;
        q_h_out   <= q_h;
    end
endmodule
