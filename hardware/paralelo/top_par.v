// =============================================================================
// top_par.v - Topo da arquitetura paralela na placa DE1
// Projeto: Rede neural quantizada na FPGA DE1 (Cyclone II EP2C20F484C7)
//
// Uso na placa:
//   SW[3:0]   escolhe a imagem de teste (0 a 9; acima de 9 vale 9).
//             Mudar as chaves recomeca a classificacao sozinho.
//   KEY[0]    reset (ativo em 0). Ao soltar, classifica a imagem escolhida.
//   HEX0      digito previsto pela rede
//   HEX3..1   ciclos gastos na imagem, em hexadecimal (ex.: 13A = 314)
//   LEDR[9]   pronto
//   LEDR[8]   acertou (digito previsto = digito esperado da imagem)
//   LEDR[3:0] digito esperado da imagem, em binario (rotulos_placa.hex)
//
// Os nomes das portas seguem o DE1_pin_assignments.csv da Terasic:
// Assignments -> Import Assignments importa todos os pinos.
//
// Para mudar o numero de PEs: parametro P abaixo (1, 2, 4, 8 ou 16), ou
// Assignments -> Settings -> Default Parameters no Quartus.
// Enquanto o modelo nao fica pronto, hardware/memorias/ tem dados sinteticos
// (testes/gerar_memorias_teste.py ou modelo/exportar_par.py): o display mostra o digito que o circuito
// calcula para eles, nao um digito manuscrito de verdade.
// =============================================================================
`timescale 1ns/1ps

module top_par #(
    parameter P      = 4,
    parameter LAT    = 1,
    parameter D_ATIV = 9,
    // Pasta dos .hex, relativa a pasta de onde a ferramenta roda.
    // Quartus: hardware/paralelo/quartus/ -> "../../memorias/" (padrao)
    // ModelSim/Icarus a partir de testes/ -> "../hardware/memorias/"
    parameter CAMINHO = "../../memorias/"
) (
    input  wire       CLOCK_50,
    input  wire [3:0] KEY,
    input  wire [9:0] SW,
    output wire [9:0] LEDR,
    output wire [6:0] HEX0,
    output wire [6:0] HEX1,
    output wire [6:0] HEX2,
    output wire [6:0] HEX3
);
    wire clk = CLOCK_50;

    // ---- reset sincronizado (2 flip-flops; liga em reset) ----
    reg [1:0] rst_sinc = 2'b11;
    always @(posedge clk)
        rst_sinc <= {rst_sinc[0], ~KEY[0]};
    wire rst = rst_sinc[1];

    // ---- chaves sincronizadas (2 flip-flops) e limitadas a 0..9 ----
    reg [3:0] sw_a, sw_b;
    always @(posedge clk) begin
        sw_a <= SW[3:0];
        sw_b <= sw_a;
    end
    wire [3:0] sel = (sw_b > 4'd9) ? 4'd9 : sw_b;

    // ---- iniciar: 1 ciclo depois de soltar o reset ou de mudar a imagem ----
    reg       rst_ant;
    reg [3:0] sel_ant;
    always @(posedge clk) begin
        rst_ant <= rst;
        sel_ant <= sel;
    end
    wire iniciar = !rst && (rst_ant || (sel != sel_ant));

    // ---- nucleo ----
    wire        pronto;
    wire [3:0]  digito;
    wire [15:0] ciclos;
    wire [239:0] pontuacoes;

    rede_par #(
        .P(P), .LAT(LAT), .D_ATIV(D_ATIV), .N_IMG(10), .LARG_SEL(4), .LARG_END_IMG(10),
        .CAMINHO(CAMINHO), .ARQ_IMAGENS("imagens_placa.hex")
    ) u_rede (
        .clk(clk), .rst(rst), .iniciar(iniciar), .sel_imagem(sel),
        .pronto(pronto), .digito(digito), .ciclos(ciclos), .pontuacoes(pontuacoes)
    );

    // ---- rotulo correto de cada imagem da placa ----
    wire [3:0] rotulo;
    rom_sinc #(.LARGURA(4), .PROFUNDIDADE(10), .LARG_END(4), .LATENCIA(1),
               .ARQUIVO({CAMINHO, "rotulos_placa.hex"}))
        u_rotulos (.clk(clk), .endereco(sel), .dado(rotulo));

    // ---- saidas ----
    assign LEDR[9]   = pronto;
    assign LEDR[8]   = pronto && (digito == rotulo);
    assign LEDR[7:4] = 4'b0000;
    assign LEDR[3:0] = rotulo;

    hex7seg u_h0 (.valor(digito),       .apaga(!pronto), .seg(HEX0));
    hex7seg u_h1 (.valor(ciclos[3:0]),  .apaga(!pronto), .seg(HEX1));
    hex7seg u_h2 (.valor(ciclos[7:4]),  .apaga(!pronto), .seg(HEX2));
    hex7seg u_h3 (.valor(ciclos[11:8]), .apaga(!pronto), .seg(HEX3));
endmodule
