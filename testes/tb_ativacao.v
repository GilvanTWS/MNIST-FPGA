// =============================================================================
// tb_ativacao.v - Testbench autoverificavel da ativacao por tabela (ativacao.v)
//
// O que confere:
//   indice = satura8(z >>> D_ATIV) + 128   e   h = LUT[indice]
//   - as duas bordas de TODAS as 256 faixas da tabela (z = i*2^D e i*2^D - 1);
//   - a saturacao: z muito acima de 127*2^D usa a ultima posicao, muito
//     abaixo de -128*2^D usa a primeira, incluindo os extremos de 24 bits;
//   - z negativo: o deslocamento e aritmetico (arredonda para baixo), entao
//     z = -1 cai na faixa -1, nao na 0;
//   - 5.000 valores aleatorios;
//   - a latencia: h aparece exatamente LAT ciclos depois de z.
// A referencia calcula o indice com divisao inteira arredondada para baixo,
// sem usar >>>, para nao repetir a conta do circuito.
//
// Parametros: D_ATIV, LAT (1 ou 2), CAMINHO (pasta do ativacao.hex).
// Rodar de dentro de testes/.  Saida esperada: "RESULTADO: TODOS OS TESTES PASSARAM"
// =============================================================================
`timescale 1ns/1ps

module tb_ativacao;
    parameter D_ATIV  = 9;
    parameter LAT     = 1;
    parameter CAMINHO = "../hardware/memorias/";

    localparam W = 24;

    reg                 clk;
    reg  signed [W-1:0] z;
    wire        [7:0]   h;

    ativacao #(.W_ACC(W), .D_ATIV(D_ATIV), .LATENCIA(LAT),
               .ARQUIVO({CAMINHO, "ativacao.hex"})) uut (.clk(clk), .z(z), .h(h));

    initial clk = 1'b0;
    always #10 clk = ~clk;

    reg [7:0] lut [0:255];
    initial $readmemh({CAMINHO, "ativacao.hex"}, lut);

    integer verificacoes, erros, i, q;
    integer passo;

    // Indice de referencia: piso(z / 2^D) saturado em -128..127, mais 128
    function integer indice_ref(input integer zz);
        integer qq;
        begin
            if (zz >= 0) qq = zz / passo;
            else         qq = -((-zz + passo - 1) / passo);
            if (qq > 127)  qq = 127;
            if (qq < -128) qq = -128;
            indice_ref = qq + 128;
        end
    endfunction

    task testa(input integer zz);
        reg [7:0] esperado;
        begin
            @(negedge clk);
            z = zz;
            esperado = lut[indice_ref(zz)];
            repeat (LAT) @(posedge clk);
            #1;
            verificacoes = verificacoes + 1;
            if (h !== esperado) begin
                erros = erros + 1;
                if (erros <= 10)
                    $display("ERRO  z = %0d: h = %0d, esperado %0d (indice %0d)",
                             zz, h, esperado, indice_ref(zz));
            end
        end
    endtask

    initial begin
        verificacoes = 0; erros = 0; z = 0;
        passo = 1 << D_ATIV;
        $display("==== Ativacao por tabela: D_ATIV = %0d, LAT = %0d ====", D_ATIV, LAT);

        // 1) Bordas de todas as faixas, e um pouco alem da tabela dos dois lados
        for (i = -130; i <= 130; i = i + 1) begin
            testa(i * passo);
            testa(i * passo - 1);
        end

        // 2) Perto de zero e extremos de 24 bits
        testa(0); testa(1); testa(-1);
        testa(8388607); testa(-8388608); testa(8388606); testa(-8388607);

        // 3) Aleatorios em toda a faixa de 24 bits e concentrados na tabela
        for (i = 0; i < 2500; i = i + 1) begin
            q = $random;
            testa(q >>> 8);                          // 24 bits com sinal
            testa(($random % (300 * passo)));        // mais perto da faixa util
        end

        $display("------------------------------------------------------------");
        $display("Verificacoes: %0d   Erros: %0d", verificacoes, erros);
        if (erros == 0) $display("RESULTADO: TODOS OS TESTES PASSARAM");
        else            $display("RESULTADO: %0d ERRO(S)", erros);
        $display("------------------------------------------------------------");
        $stop;
    end
endmodule
