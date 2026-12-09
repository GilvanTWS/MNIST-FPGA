// =============================================================================
// tb_rom_equiv.v - A ROM do sequencial (rom.v) e a da paralela (rom_sinc.v)
//                  fazem a mesma coisa?
//
// As duas arquiteturas tem um modulo de ROM cada. Este teste le o MESMO
// arquivo com as duas e confere, ciclo a ciclo, que:
//   - rom_sinc com LATENCIA = 1 entrega exatamente o que rom.v entrega
//     (dado do endereco do ciclo t no ciclo t+1);
//   - rom_sinc com LATENCIA = 2 entrega o mesmo dado 1 ciclo depois.
// Usa a ROM de pesos com P = 4 (304 palavras de 32 bits): todos os enderecos
// em ordem e depois 3.000 enderecos aleatorios.
// Saida esperada: "RESULTADO: TODOS OS TESTES PASSARAM"
// =============================================================================
`timescale 1ns/1ps

module tb_rom_equiv;
    parameter CAMINHO = "../hardware/memorias/";
    localparam LARG = 32, PROF = 304, AW = 9;

    reg            clk;
    reg  [AW-1:0]  end_r;
    wire [LARG-1:0] q_rom, q_lat1, q_lat2;

    rom #(.WIDTH(LARG), .DEPTH(PROF), .AW(AW), .INIT_FILE({CAMINHO, "pesos_p04.hex"}))
        u_rom (.clk(clk), .addr(end_r), .q(q_rom));
    rom_sinc #(.LARGURA(LARG), .PROFUNDIDADE(PROF), .LARG_END(AW), .LATENCIA(1),
               .ARQUIVO({CAMINHO, "pesos_p04.hex"}))
        u_lat1 (.clk(clk), .endereco(end_r), .dado(q_lat1));
    rom_sinc #(.LARGURA(LARG), .PROFUNDIDADE(PROF), .LARG_END(AW), .LATENCIA(2),
               .ARQUIVO({CAMINHO, "pesos_p04.hex"}))
        u_lat2 (.clk(clk), .endereco(end_r), .dado(q_lat2));

    reg [LARG-1:0] arquivo [0:PROF-1];
    initial $readmemh({CAMINHO, "pesos_p04.hex"}, arquivo);

    initial clk = 1'b0;
    always #10 clk = ~clk;

    integer t, verificacoes, erros;
    reg [AW-1:0] ant1;                // endereco aplicado 1 ciclo antes do atual

    initial begin
        verificacoes = 0; erros = 0;
        end_r = 0; ant1 = 0;
        repeat (3) @(negedge clk);
        for (t = 0; t < PROF + 3000; t = t + 1) begin
            @(negedge clk);
            // end_r foi aplicado na descida anterior e lido na subida que passou:
            // latencia 1 ja mostra arquivo[end_r]; latencia 2 ainda mostra o anterior.
            if (t >= 2) begin
                verificacoes = verificacoes + 1;
                if (q_rom !== arquivo[end_r] || q_lat1 !== q_rom || q_lat2 !== arquivo[ant1]) begin
                    erros = erros + 1;
                    if (erros <= 10)
                        $display("ERRO  t=%0d: rom=%h lat1=%h lat2=%h, esperado %h / %h",
                                 t, q_rom, q_lat1, q_lat2, arquivo[end_r], arquivo[ant1]);
                end
            end
            ant1  = end_r;
            end_r = (t < PROF) ? t : ($unsigned($random) % PROF);
        end
        $display("------------------------------------------------------------");
        $display("Verificacoes: %0d   Erros: %0d", verificacoes, erros);
        if (erros == 0) $display("RESULTADO: TODOS OS TESTES PASSARAM");
        else            $display("RESULTADO: %0d ERRO(S)", erros);
        $display("------------------------------------------------------------");
        $stop;
    end
endmodule
