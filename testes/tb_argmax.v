// =============================================================================
// tb_argmax.v - Testbench autoverificavel do argmax (argmax.v)
//
// O que confere (10 valores de 24 bits com sinal):
//   - o maior em cada uma das 10 posicoes;
//   - empate: vence o MENOR indice (igual ao np.argmax);
//   - todos iguais -> 0;
//   - todos negativos (a comparacao precisa ser com sinal);
//   - extremos -8.388.608 e 8.388.607;
//   - 10.000 vetores aleatorios, metade com empates forcados.
// Saida esperada: "RESULTADO: TODOS OS TESTES PASSARAM"
// =============================================================================
`timescale 1ns/1ps

module tb_argmax;
    localparam N = 10, W = 24;

    reg  [N*W-1:0] valores;
    wire [3:0]     indice;

    argmax #(.N(N), .W(W)) uut (.valores(valores), .indice(indice));

    integer v [0:N-1];
    integer i, k, t, verificacoes, erros;

    task aplica_e_confere;
        integer j, melhor;
        begin
            for (j = 0; j < N; j = j + 1)
                valores[j*W +: W] = v[j];
            melhor = 0;
            for (j = 1; j < N; j = j + 1)
                if (v[j] > v[melhor]) melhor = j;
            #1;
            verificacoes = verificacoes + 1;
            if (indice !== melhor) begin
                erros = erros + 1;
                if (erros <= 10)
                    $display("ERRO  indice = %0d, esperado %0d (v = %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d)",
                             indice, melhor, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9]);
            end
        end
    endtask

    // Valor aleatorio de 24 bits com sinal
    function integer aleat24(input integer dummy);
        aleat24 = $random >>> 8;
    endfunction

    initial begin
        verificacoes = 0; erros = 0;
        $display("==== Argmax: %0d valores de %0d bits ====", N, W);

        // Maior em cada posicao, com os outros negativos e positivos
        for (k = 0; k < N; k = k + 1) begin
            for (i = 0; i < N; i = i + 1) v[i] = -1000 + i;
            v[k] = 5;
            aplica_e_confere;
            for (i = 0; i < N; i = i + 1) v[i] = -8388608;
            v[k] = -8388607;
            aplica_e_confere;
            for (i = 0; i < N; i = i + 1) v[i] = 100;
            v[k] = 8388607;
            aplica_e_confere;
        end

        // Todos iguais
        for (i = 0; i < N; i = i + 1) v[i] = 42;
        aplica_e_confere;
        for (i = 0; i < N; i = i + 1) v[i] = -7;
        aplica_e_confere;

        // Empates entre duas posicoes: vence a menor
        for (k = 0; k < N; k = k + 1)
            for (t = k + 1; t < N; t = t + 1) begin
                for (i = 0; i < N; i = i + 1) v[i] = -3;
                v[k] = 77; v[t] = 77;
                aplica_e_confere;
            end

        // Aleatorios
        for (t = 0; t < 10000; t = t + 1) begin
            for (i = 0; i < N; i = i + 1) v[i] = aleat24(0);
            if (t % 2) v[$unsigned($random) % N] = v[$unsigned($random) % N];   // forca empate
            aplica_e_confere;
        end

        $display("------------------------------------------------------------");
        $display("Verificacoes: %0d   Erros: %0d", verificacoes, erros);
        if (erros == 0) $display("RESULTADO: TODOS OS TESTES PASSARAM");
        else            $display("RESULTADO: %0d ERRO(S)", erros);
        $display("------------------------------------------------------------");
        $stop;
    end
endmodule
