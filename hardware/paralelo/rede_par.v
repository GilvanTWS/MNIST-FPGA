// =============================================================================
// rede_par.v - Nucleo da rede 64-16-10 com P PEs em paralelo
// Projeto: Rede neural quantizada na FPGA DE1 (Cyclone II EP2C20F484C7)
//
//                +--------------+    x (o mesmo fio para todos os PEs)
//   sel_imagem ->| ROM imagens  |---+--------------------------+
//                +--------------+   |  (camada 1)              |
//                                   v                          |
//                +--------------+  MUX x <-- buffer oculto ----+ (camada 2)
//   controle --->| ROM pesos    |  |  peso do PE k = bits [k*8 +: 8]
//   (FSM)        | P x 8 bits   |  v
//                +--------------+  P x MAC (hardware/comum/mac.v)
//                | ROM biases   |  |  z_k = acc_k + bias_k
//                | P x 24 bits  |  v
//                +--------------+  camada 1: ativacao (LUT) -> buffer oculto h0..h15
//                                  camada 2: z direto       -> buffer de saida o0..o9
//                                                            -> argmax -> digito
//
// O PE k e o MAC compartilhado (mac.v) sem nenhuma alteracao: ele so
// multiplica e acumula. O bias e somado na captura, junto com a ativacao.
//
// Todas as fontes de dados do MAC tem a mesma latencia LAT (ROM de imagens,
// ROM de pesos e leitura do buffer oculto), entao pixel/h e peso chegam
// alinhados. O sinal de valido da FSM e atrasado LAT ciclos e vira o en do MAC.
//
// Arquivos de memoria, procurados em CAMINHO: pesos_pXX.hex, bias_pXX.hex,
// ativacao.hex e ARQ_IMAGENS. O formato esta em hardware/paralelo/README.md.
// O circuito nao depende do modelo: qualquer conteudo nesse formato funciona.
// D_ATIV depende da escala do modelo e deve ser ajustado junto com a LUT.
// P precisa ser 1, 2, 4, 8 ou 16 (os valores com arquivos gerados).
// =============================================================================
`timescale 1ns/1ps

module rede_par #(
    parameter P            = 4,                     // numero de PEs
    parameter LAT          = 1,                     // latencia das ROMs
    parameter N_IMG        = 10,                    // imagens na ROM de imagens
    parameter LARG_SEL     = 4,                     // bits para escolher a imagem
    parameter LARG_END_IMG = 10,                    // bits do endereco da ROM de imagens
    parameter D_ATIV       = 9,                     // z >>> D_ATIV vira o endereco da LUT
    parameter CAMINHO      = "../../memorias/",     // pasta dos .hex
    parameter ARQ_IMAGENS  = "imagens_placa.hex"
) (
    input  wire                 clk,
    input  wire                 rst,
    input  wire                 iniciar,            // pulso de 1 ciclo
    input  wire [LARG_SEL-1:0]  sel_imagem,         // estavel enquanto calcula
    output wire                 pronto,
    output wire [3:0]           digito,             // valido quando pronto = 1
    output reg  [15:0]          ciclos,             // ciclos gastos na imagem
    output wire [10*24-1:0]     pontuacoes          // o0..o9 (o_i nos bits [i*24 +: 24])
);
    localparam W_ACC      = 24;
    localparam G1         = (16 + P - 1) / P;
    localparam G2         = (10 + P - 1) / P;
    localparam PROF_PESOS = G1*64 + G2*16;
    localparam PROF_BIAS  = G1 + G2;
    localparam LARG_END_W = 11;                     // ate 2048 palavras (P = 1 usa 1184)
    localparam LARG_END_B = 5;                      // ate 32 palavras   (P = 1 usa 26)
    localparam LARG_GRUPO = 5;

    // Nomes com o mesmo tamanho, para o parametro de string ter largura fixa
    localparam [8*13-1:0] ARQ_PESOS = (P == 1) ? "pesos_p01.hex" :
                                      (P == 2) ? "pesos_p02.hex" :
                                      (P == 4) ? "pesos_p04.hex" :
                                      (P == 8) ? "pesos_p08.hex" : "pesos_p16.hex";
    localparam [8*12-1:0] ARQ_BIAS  = (P == 1) ? "bias_p01.hex" :
                                      (P == 2) ? "bias_p02.hex" :
                                      (P == 4) ? "bias_p04.hex" :
                                      (P == 8) ? "bias_p08.hex" : "bias_p16.hex";

    // ------------------------------------------------------------- controle
    wire                   ocupado, valido, fase, clr, captura, cap_fase;
    wire [5:0]             idx;
    wire [LARG_END_W-1:0]  end_peso;
    wire [LARG_END_B-1:0]  end_bias;
    wire [LARG_GRUPO-1:0]  cap_grupo;

    controle_par #(
        .P(P), .LAT(LAT),
        .LARG_END_W(LARG_END_W), .LARG_END_B(LARG_END_B), .LARG_GRUPO(LARG_GRUPO)
    ) u_controle (
        .clk(clk), .rst(rst), .iniciar(iniciar),
        .ocupado(ocupado), .pronto(pronto),
        .valido(valido), .fase(fase), .idx(idx),
        .end_peso(end_peso), .end_bias(end_bias),
        .clr(clr), .captura(captura), .cap_fase(cap_fase), .cap_grupo(cap_grupo)
    );

    // Atrasos de LAT ciclos: alinham o controle com os dados que saem das ROMs
    reg [LAT-1:0]        valido_sr;       // vira o en dos MACs
    reg [LAT-1:0]        fase_sr;         // escolhe a fonte de x
    reg [LAT-1:0]        grava_sr;        // grava h no buffer oculto
    reg [LARG_GRUPO-1:0] grupo_sr [0:LAT-1];
    integer s;

    always @(posedge clk) begin
        if (rst) begin
            valido_sr <= {LAT{1'b0}};
            grava_sr  <= {LAT{1'b0}};
            fase_sr   <= {LAT{1'b0}};
        end else begin
            valido_sr <= {valido_sr, valido};
            fase_sr   <= {fase_sr, fase};
            grava_sr  <= {grava_sr, captura & ~cap_fase};
        end
        grupo_sr[0] <= cap_grupo;
        for (s = 1; s < LAT; s = s + 1)
            grupo_sr[s] <= grupo_sr[s-1];
    end

    wire                  en_mac     = valido_sr[LAT-1];
    wire                  fase_dados = fase_sr[LAT-1];
    wire                  grava_h    = grava_sr[LAT-1];
    wire [LARG_GRUPO-1:0] grupo_h    = grupo_sr[LAT-1];

    // ------------------------------------------------------------- memorias
    wire [7:0]       pixel;
    wire [8*P-1:0]   pesos;       // peso do PE k nos bits [k*8 +: 8]
    wire [24*P-1:0]  biases;      // bias do PE k nos bits [k*24 +: 24]

    wire [LARG_END_IMG-1:0] end_img = sel_imagem * 64 + idx;

    rom_sinc #(.LARGURA(8), .PROFUNDIDADE(N_IMG*64), .LARG_END(LARG_END_IMG),
               .LATENCIA(LAT), .ARQUIVO({CAMINHO, ARQ_IMAGENS}))
        u_rom_imagens (.clk(clk), .endereco(end_img), .dado(pixel));

    rom_sinc #(.LARGURA(8*P), .PROFUNDIDADE(PROF_PESOS), .LARG_END(LARG_END_W),
               .LATENCIA(LAT), .ARQUIVO({CAMINHO, ARQ_PESOS}))
        u_rom_pesos (.clk(clk), .endereco(end_peso), .dado(pesos));

    rom_sinc #(.LARGURA(24*P), .PROFUNDIDADE(PROF_BIAS), .LARG_END(LARG_END_B),
               .LATENCIA(LAT), .ARQUIVO({CAMINHO, ARQ_BIAS}))
        u_rom_bias (.clk(clk), .endereco(end_bias), .dado(biases));

    // ------------------------------------------------------------- buffer oculto
    // 16 registradores de 8 bits (h0..h15). A leitura tambem e registrada com
    // LAT estagios, para h chegar ao MAC alinhado com o peso da ROM.
    reg [7:0] oculto [0:15];
    reg [7:0] h_lido [0:LAT-1];
    always @(posedge clk) begin
        h_lido[0] <= oculto[idx[3:0]];
        for (s = 1; s < LAT; s = s + 1)
            h_lido[s] <= h_lido[s-1];
    end

    // x: pixel na camada 1, h na camada 2. O mesmo fio vai para todos os PEs.
    wire [7:0] x = fase_dados ? h_lido[LAT-1] : pixel;

    // ------------------------------------------------------------- P PEs
    wire [W_ACC*P-1:0] z_todos;     // acc + bias de cada PE
    wire [8*P-1:0]     h_todos;     // saida da LUT de cada PE

    genvar k;
    generate
        for (k = 0; k < P; k = k + 1) begin : g_pe
            wire signed [W_ACC-1:0] acc;

            mac #(.W_IN(8), .W_ACC(W_ACC)) u_mac (
                .clk(clk), .rst(rst), .clr(clr), .en(en_mac),
                .a(x), .b(pesos[k*8 +: 8]), .acc(acc)
            );

            wire signed [W_ACC-1:0] bias_k = biases[k*24 +: 24];
            wire signed [W_ACC-1:0] z_k    = acc + bias_k;
            assign z_todos[k*W_ACC +: W_ACC] = z_k;

            ativacao #(.W_ACC(W_ACC), .D_ATIV(D_ATIV), .LATENCIA(LAT),
                       .ARQUIVO({CAMINHO, "ativacao.hex"})) u_ativ (
                .clk(clk), .z(z_k), .h(h_todos[k*8 +: 8])
            );
        end
    endgenerate

    // ------------------------------------------------------------- escrita dos resultados
    // Camada 1: o z capturado entra na LUT; LAT ciclos depois o h sai e e gravado.
    // Camada 2: o z capturado vai direto para o buffer de saida (sem ativacao:
    //           a sigmoide nao muda qual pontuacao e a maior).
    reg signed [W_ACC-1:0] saida [0:9];
    integer j, n;

    always @(posedge clk) begin
        if (rst) begin
            for (j = 0; j < 10; j = j + 1)
                saida[j] <= {W_ACC{1'b0}};
        end else begin
            if (grava_h)
                for (j = 0; j < P; j = j + 1) begin
                    n = grupo_h * P + j;
                    if (n < 16)
                        oculto[n] <= h_todos[j*8 +: 8];
                end
            if (captura && cap_fase)
                for (j = 0; j < P; j = j + 1) begin
                    n = cap_grupo * P + j;
                    if (n < 10)
                        saida[n] <= z_todos[j*W_ACC +: W_ACC];
                end
        end
    end

    genvar i;
    generate
        for (i = 0; i < 10; i = i + 1) begin : g_saida
            assign pontuacoes[i*24 +: 24] = saida[i];
        end
    endgenerate

    argmax #(.N(10), .W(24)) u_argmax (.valores(pontuacoes), .indice(digito));

    // ------------------------------------------------------------- contador de ciclos
    always @(posedge clk) begin
        if (rst || iniciar)
            ciclos <= 16'd0;
        else if (ocupado)
            ciclos <= ciclos + 1'b1;
    end

    // synthesis translate_off
    initial begin
        if (!(P == 1 || P == 2 || P == 4 || P == 8 || P == 16))
            $display("ERRO rede_par: P = %0d, mas so ha memorias para P = 1, 2, 4, 8 e 16", P);
        if (!(LAT == 1 || LAT == 2))
            $display("ERRO rede_par: LAT = %0d, use 1 ou 2", LAT);
    end
    // synthesis translate_on
endmodule
