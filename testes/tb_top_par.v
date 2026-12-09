// =============================================================================
// tb_top_par.v - Teste do topo da placa (top_par.v): botao, chaves e displays
//
// Simula o uso na DE1: solta o reset, espera o resultado de cada uma das 10
// imagens da placa (trocando SW[3:0]) e confere o display HEX0 com o padrao
// de 7 segmentos do digito esperado (rotulos_placa.hex), alem dos LEDs.
// Com as memorias sinteticas, os digitos esperados sao 0, 1, ..., 9.
//
// Rodar de dentro da pasta testes/ (CAMINHO aponta para hardware/memorias/).
// Saida esperada: "RESULTADO: TODOS OS TESTES PASSARAM"
// =============================================================================
`timescale 1ns/1ps

module tb_top_par;
    parameter P       = 4;
    parameter LAT     = 1;
    parameter D_ATIV  = 9;
    parameter CAMINHO = "../hardware/memorias/";

    reg        clk;
    reg  [3:0] KEY;
    reg  [9:0] SW;
    wire [9:0] LEDR;
    wire [6:0] HEX0, HEX1, HEX2, HEX3;

    top_par #(.P(P), .LAT(LAT), .D_ATIV(D_ATIV), .CAMINHO(CAMINHO)) uut (
        .CLOCK_50(clk), .KEY(KEY), .SW(SW), .LEDR(LEDR),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3)
    );

    initial clk = 1'b0;
    always #10 clk = ~clk;

    reg [6:0] padrao [0:9];
    reg [3:0] esp    [0:9];
    initial $readmemh({CAMINHO, "rotulos_placa.hex"}, esp);
    initial begin
        padrao[0] = 7'b1000000; padrao[1] = 7'b1111001; padrao[2] = 7'b0100100;
        padrao[3] = 7'b0110000; padrao[4] = 7'b0011001; padrao[5] = 7'b0010010;
        padrao[6] = 7'b0000010; padrao[7] = 7'b1111000; padrao[8] = 7'b0000000;
        padrao[9] = 7'b0010000;
    end

    integer img, erros;
    initial begin
        erros = 0;
        KEY = 4'b1110;                 // KEY[0] apertado (reset)
        SW  = 10'd0;
        repeat (5) @(negedge clk);
        KEY[0] = 1'b1;                 // solta o reset: comeca a imagem 0

        for (img = 0; img < 10; img = img + 1) begin
            if (img > 0) begin
                @(negedge clk); SW[3:0] = img;            // trocar a chave recomeca
                repeat (6) @(negedge clk);                // sincronizador + pronto cair
            end
            while (!LEDR[9]) @(negedge clk);
            repeat (2) @(negedge clk);
            if (HEX0 !== padrao[esp[img]] || LEDR[8] !== 1'b1 || LEDR[3:0] !== esp[img]) begin
                $display("ERRO  imagem %0d: HEX0 = %b (esperado %b), acerto = %b, LEDR[3:0] = %0d",
                         img, HEX0, padrao[esp[img]], LEDR[8], LEDR[3:0]);
                erros = erros + 1;
            end else
                $display("OK    imagem %0d: HEX0 mostra %0d, LEDR8 aceso, ciclos (HEX3..1) = %h%h%h",
                         img, esp[img], uut.ciclos[11:8], uut.ciclos[7:4], uut.ciclos[3:0]);
        end

        $display("------------------------------------------------------------");
        if (erros == 0) $display("RESULTADO: TODOS OS TESTES PASSARAM");
        else            $display("RESULTADO: %0d TESTE(S) FALHARAM", erros);
        $display("------------------------------------------------------------");
        $stop;
    end
endmodule
