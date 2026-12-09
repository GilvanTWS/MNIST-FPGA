// =============================================================================
// controle_par.v - Maquina de estados da arquitetura parcialmente paralela
// Projeto: Rede neural quantizada na FPGA DE1 (Cyclone II EP2C20F484C7)
//
// P PEs calculam P neuronios ao mesmo tempo. Os neuronios sao divididos em
// rodadas (grupos): na rodada g, o PE k calcula o neuronio g*P + k.
//   camada 1: G1 = teto(16/P) rodadas de 64 entradas (pixels)
//   camada 2: G2 = teto(10/P) rodadas de 16 entradas (h0..h15)
//
// Cada rodada dura N + LAT ciclos (N = 64 ou 16):
//   c = 0 .. N-1      emite o endereco da entrada c   (valido = 1)
//   c = N .. N+LAT-1  esvazia: os ultimos dados saem da ROM (valido = 0)
// O MAC recebe en = valido atrasado LAT ciclos (feito no nucleo), entao soma
// exatamente nos ciclos em que o dado esta na saida da ROM.
//
// No ciclo c = 0 os MACs estao parados (en = 0), por isso ele e usado para:
//   clr     = 1 -> zera os acumuladores para a nova rodada
//   captura = 1 -> (se nao for a primeira rodada da camada) copia acc + bias
//                  da rodada anterior para a ativacao/buffer, na mesma borda.
//
// Estados:
//   OCIOSO  espera iniciar
//   RODADA  as rodadas das duas camadas
//   TROCA   LAT+1 ciclos entre as camadas: captura a ultima rodada da camada 1
//           e espera o h passar pela LUT e ser gravado antes da camada 2 ler
//   FIM     captura a ultima rodada da camada 2
//   PRONTO  resultado disponivel; iniciar recomeca
//
// Ciclos por imagem (de iniciar ate pronto):
//   G1*(64+LAT) + (LAT+1) + G2*(16+LAT) + 1
//   com LAT = 1: P=1 -> 1213, P=2 -> 608, P=4 -> 314, P=8 -> 167, P=16 -> 85
// =============================================================================
`timescale 1ns/1ps

module controle_par #(
    parameter P          = 4,    // numero de PEs
    parameter LAT        = 1,    // latencia das ROMs (1 ou 2)
    parameter LARG_END_W = 11,   // bits do endereco da ROM de pesos
    parameter LARG_END_B = 5,    // bits do endereco da ROM de biases
    parameter LARG_GRUPO = 5     // bits do contador de rodadas
) (
    input  wire                   clk,
    input  wire                   rst,
    input  wire                   iniciar,     // pulso: comeca (ou recomeca) uma imagem
    output wire                   ocupado,     // 1 enquanto calcula (conta os ciclos)
    output reg                    pronto,      // 1 quando as 10 pontuacoes estao prontas

    // ---- estagio de emissao (vai para as ROMs) ----
    output wire                   valido,      // o endereco deste ciclo e uma entrada valida
    output wire                   fase,        // 0 = camada 1, 1 = camada 2
    output wire [5:0]             idx,         // entrada atual: pixel 0..63 ou h 0..15
    output wire [LARG_END_W-1:0]  end_peso,
    output wire [LARG_END_B-1:0]  end_bias,

    // ---- controle dos MACs e da escrita dos resultados ----
    output wire                   clr,         // zera os acumuladores
    output wire                   captura,     // copia acc + bias neste ciclo
    output wire                   cap_fase,    // camada do resultado capturado
    output wire [LARG_GRUPO-1:0]  cap_grupo    // rodada do resultado capturado
);
    localparam G1 = (16 + P - 1) / P;
    localparam G2 = (10 + P - 1) / P;

    localparam OCIOSO = 3'd0,
               RODADA = 3'd1,
               TROCA  = 3'd2,
               FIM    = 3'd3,
               PRONTO = 3'd4;

    reg [2:0]            estado;
    reg                  fase_r;
    reg [LARG_GRUPO-1:0] grupo;
    reg [6:0]            c;          // ciclo dentro da rodada (0 .. N+LAT-1)
    reg [1:0]            espera;     // ciclos dentro de TROCA

    wire [6:0] n_ent        = fase_r ? 7'd16 : 7'd64;
    wire       ultimo_ciclo = (c == n_ent + LAT - 1);
    wire       ultimo_grupo = fase_r ? (grupo == G2 - 1) : (grupo == G1 - 1);

    always @(posedge clk) begin
        if (rst) begin
            estado <= OCIOSO;
            fase_r <= 1'b0;
            grupo  <= 0;
            c      <= 7'd0;
            espera <= 2'd0;
            pronto <= 1'b0;
        end else if (iniciar) begin               // recomeca de qualquer estado
            estado <= RODADA;
            fase_r <= 1'b0;
            grupo  <= 0;
            c      <= 7'd0;
            espera <= 2'd0;
            pronto <= 1'b0;
        end else begin
            case (estado)
                RODADA: begin
                    if (ultimo_ciclo) begin
                        c <= 7'd0;
                        if (!ultimo_grupo)
                            grupo <= grupo + 1'b1;          // proxima rodada, mesma camada
                        else if (!fase_r) begin
                            estado <= TROCA;                // acabou a camada 1
                            espera <= 2'd0;
                        end else
                            estado <= FIM;                  // acabou a camada 2
                    end else
                        c <= c + 1'b1;
                end
                TROCA: begin
                    if (espera == LAT) begin                // o ultimo h ja foi gravado
                        estado <= RODADA;
                        fase_r <= 1'b1;
                        grupo  <= 0;
                        c      <= 7'd0;
                    end else
                        espera <= espera + 1'b1;
                end
                FIM: begin
                    estado <= PRONTO;
                    pronto <= 1'b1;
                end
                default: ;                                  // OCIOSO e PRONTO esperam iniciar
            endcase
        end
    end

    wire em_rodada = (estado == RODADA);
    wire inicio_troca = (estado == TROCA) && (espera == 2'd0);

    assign ocupado  = em_rodada || (estado == TROCA) || (estado == FIM);
    assign valido   = em_rodada && (c < n_ent);
    assign fase     = fase_r;
    assign idx      = valido ? c[5:0] : 6'd0;

    // Endereco da ROM de pesos: camada 1 em [0, G1*64), camada 2 logo depois.
    // Com P = 1 e exatamente o layout do sequencial (neuronio por neuronio).
    assign end_peso = fase_r ? (G1*64 + grupo*16 + idx) : (grupo*64 + idx);

    // A ROM de biases fica no endereco da rodada atual. Como ela tem latencia
    // LAT, no ciclo de captura (c = 0 da rodada seguinte, TROCA ou FIM) sua
    // saida ainda e o bias da rodada que terminou.
    assign end_bias = fase_r ? (G1 + grupo) : grupo;

    assign clr       = (em_rodada && c == 7'd0) || inicio_troca;
    assign captura   = (em_rodada && c == 7'd0 && grupo != 0) || inicio_troca || (estado == FIM);
    assign cap_fase  = (estado == TROCA) ? 1'b0 : fase_r;
    assign cap_grupo = em_rodada ? (grupo - 1'b1) : grupo;
endmodule
