// =============================================================================
// tb_rede_par.v - Testbench autoverificavel da rede paralela (rede_par.v)
//
// Estrategia:
//   As memorias sao sinteticas (testes/gerar_memorias_teste.py): pesos, biases
//   e imagens sorteados, e as respostas calculadas com inteiros pela mesma
//   conta que o circuito deve fazer. Para cada imagem, compara:
//     - as 10 pontuacoes o0..o9, bit a bit;
//     - o digito escolhido pelo argmax;
//     - o numero de ciclos, com a formula da FSM.
//   Nao depende do modelo treinado: testa so o circuito.
//
// Parametros (mudar com -gP=8 no ModelSim ou -Ptb_rede_par.P=8 no Icarus):
//   P        numero de PEs (1, 2, 4, 8, 16)
//   LAT      latencia das ROMs (1 ou 2)
//   N_TESTE  quantas imagens testar (ate N_TOTAL)
//   D_ATIV   o mesmo usado para gerar as memorias (padrao 9)
//
// Antes de simular: python gerar_memorias_teste.py (de dentro de testes/).
// Rodar de dentro da pasta testes/ (os .hex sao procurados em CAMINHO).
// Saida esperada: "RESULTADO: TODOS OS TESTES PASSARAM"
// =============================================================================
`timescale 1ns/1ps

module tb_rede_par;
    parameter P       = 4;
    parameter LAT     = 1;
    parameter N_TESTE = 1000;
    parameter N_TOTAL = 1000;                   // imagens em imagens_teste.hex
    parameter D_ATIV  = 9;
    parameter CAMINHO = "../hardware/memorias/";

    localparam G1      = (16 + P - 1) / P;
    localparam G2      = (10 + P - 1) / P;
    localparam CICLOS_ESPERADOS = G1*(64 + LAT) + (LAT + 1) + G2*(16 + LAT) + 1;

    // ---------------------------------------------------------------- sinais
    reg          clk, rst, iniciar;
    reg  [13:0]  sel;
    wire         pronto;
    wire [3:0]   digito;
    wire [15:0]  ciclos;
    wire [239:0] pontuacoes;

    rede_par #(
        .P(P), .LAT(LAT), .D_ATIV(D_ATIV), .N_IMG(N_TOTAL), .LARG_SEL(14), .LARG_END_IMG(20),
        .CAMINHO(CAMINHO), .ARQ_IMAGENS("imagens_teste.hex")
    ) uut (
        .clk(clk), .rst(rst), .iniciar(iniciar), .sel_imagem(sel),
        .pronto(pronto), .digito(digito), .ciclos(ciclos), .pontuacoes(pontuacoes)
    );

    initial clk = 1'b0;
    always #10 clk = ~clk;                      // 50 MHz

    // -------------------------------------------------- respostas esperadas
    reg [23:0] esperado [0:N_TOTAL*10-1];       // o0..o9 de cada imagem
    initial $readmemh({CAMINHO, "esperado_teste.hex"}, esperado);

    integer i, j, erros, erros_img, d_esp;
    reg signed [23:0] maior, v_esp, v_obt;

    initial begin
        erros = 0;
        rst = 1; iniciar = 0; sel = 0;

        $display("==== Rede paralela: P = %0d PEs, LAT = %0d, %0d imagens ====", P, LAT, N_TESTE);
        $display("Ciclos esperados por imagem: %0d (%0d ns a 50 MHz)",
                 CICLOS_ESPERADOS, CICLOS_ESPERADOS * 20);

        repeat (3) @(negedge clk);
        rst = 0;

        for (i = 0; i < N_TESTE; i = i + 1) begin
            // pulso de iniciar com a imagem i
            @(negedge clk);
            sel = i; iniciar = 1;
            @(negedge clk);
            iniciar = 0;
            while (!pronto) @(negedge clk);

            // digito esperado: argmax das pontuacoes esperadas (empate -> menor indice)
            d_esp = 0; maior = esperado[i*10];
            for (j = 1; j < 10; j = j + 1) begin
                v_esp = esperado[i*10 + j];
                if (v_esp > maior) begin maior = v_esp; d_esp = j; end
            end

            erros_img = 0;
            for (j = 0; j < 10; j = j + 1) begin
                v_obt = pontuacoes[j*24 +: 24];
                v_esp = esperado[i*10 + j];
                if (v_obt !== v_esp) begin
                    if (erros_img < 3)
                        $display("ERRO  imagem %0d: o%0d = %0d, esperado %0d", i, j, v_obt, v_esp);
                    erros_img = erros_img + 1;
                end
            end
            if (digito !== d_esp) begin
                $display("ERRO  imagem %0d: digito = %0d, esperado %0d", i, digito, d_esp);
                erros_img = erros_img + 1;
            end
            if (ciclos !== CICLOS_ESPERADOS) begin
                $display("ERRO  imagem %0d: %0d ciclos, esperado %0d", i, ciclos, CICLOS_ESPERADOS);
                erros_img = erros_img + 1;
            end
            if (erros_img != 0) erros = erros + 1;

            if (i < 5)
                $display("Imagem %0d: digito %0d (esperado %0d), %0d ciclos, o%0d = %0d",
                         i, digito, d_esp, ciclos, digito,
                         $signed(pontuacoes[digito*24 +: 24]));
        end

        // ---- Resultado final ------------------------------------------------
        $display("------------------------------------------------------------");
        $display("Imagens: %0d   Imagens com divergencia: %0d", N_TESTE, erros);
        $display("Ciclos por imagem: %0d  ->  %0d ns a 50 MHz", CICLOS_ESPERADOS, CICLOS_ESPERADOS * 20);
        if (erros == 0)
            $display("RESULTADO: TODOS OS TESTES PASSARAM");
        else
            $display("RESULTADO: %0d IMAGEM(NS) COM DIVERGENCIA", erros);
        $display("------------------------------------------------------------");
        $stop;
    end
endmodule
