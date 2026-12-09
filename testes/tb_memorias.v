// =============================================================================
// tb_memorias.v - Testbench das memorias (Bloco C): rom.v e ram_oculta.v
//
// Usa os arquivos de testes/mem_sintetico/, gerados por:
//   python3 modelo/exportar_mem.py --sintetico --n-in 64 --n-img 10 --saida testes/mem_sintetico
//
// Grupos de teste:
//   1. Sinal: soma de todos os pesos e bias lidos pela porta da ROM, comparada
//      com a soma calculada no Python (params.vh). Pega erro de complemento de 2.
//   2. Latencia: enderecos aleatorios; q precisa mostrar o endereco do ciclo
//      ANTERIOR, nunca o atual.
//   3. RAM oculta: escrita, leitura com 1 ciclo de atraso e we = 0 sem escrita.
//   4. Pipeline ROM -> MAC -> ativacao: calcula as 16 ativacoes de cada imagem
//      com o mesmo atraso que a FSM vai usar e compara com ativ_ocultas.mem.
//      Se a latencia da ROM nao for tratada, todos os produtos ficam
//      desalinhados e este teste falha.
//
// Saida esperada no Transcript: "RESULTADO: TODOS OS TESTES PASSARAM"
// =============================================================================
`timescale 1ns/1ps
`include "params.vh"

module tb_memorias;

    // ------------------------------------------------------------ parametros
    function integer clog2;
        input integer valor;
        integer v;
        begin
            v = valor - 1;
            for (clog2 = 0; v > 0; clog2 = clog2 + 1)
                v = v >> 1;
        end
    endfunction

    localparam N_IN    = `N_IN;
    localparam N_IMG   = `N_IMG;
    localparam N_HID   = 16;
    localparam N_OUT   = 10;
    localparam SHIFT   = `SHIFT;
    localparam W_ACC   = `W_ACC;
    localparam D_PESOS = N_HID * N_IN + N_OUT * N_HID;
    localparam D_IMG   = N_IMG * N_IN;
    localparam AW_P    = clog2(D_PESOS);
    localparam AW_I    = clog2(D_IMG);

    // ---------------------------------------------------------------- sinais
    reg                   clk;
    reg  [AW_P-1:0]       addr_w;
    reg  [4:0]            addr_b;
    reg  [AW_I-1:0]       addr_img;
    wire [7:0]            q_w, q_img;
    wire [31:0]           q_b;

    reg                   we_h;
    reg  [3:0]            addr_h;
    reg  [7:0]            d_h;
    wire [7:0]            q_h;

    reg                   rst, clr, emite, en_d;
    wire signed [W_ACC-1:0] acc;

    // ----------------------------------------------------- unidades sob teste
    rom #(.WIDTH(8),  .DEPTH(D_PESOS), .AW(AW_P), .INIT_FILE("mem_sintetico/pesos.mem"))
        u_pesos (.clk(clk), .addr(addr_w), .q(q_w));

    rom #(.WIDTH(32), .DEPTH(26), .AW(5), .INIT_FILE("mem_sintetico/bias.mem"))
        u_bias (.clk(clk), .addr(addr_b), .q(q_b));

    rom #(.WIDTH(8),  .DEPTH(D_IMG), .AW(AW_I), .INIT_FILE("mem_sintetico/imagens.mem"))
        u_img (.clk(clk), .addr(addr_img), .q(q_img));

    ram_oculta #(.WIDTH(8), .DEPTH(16), .AW(4))
        u_ram (.clk(clk), .we(we_h), .addr(addr_h), .d(d_h), .q(q_h));

    // O "en" do MAC e o "emite" atrasado de 1 ciclo: o dado da ROM chega
    // 1 ciclo depois do endereco. E exatamente o que a FSM vai fazer.
    always @(posedge clk) en_d <= emite;

    mac #(.W_IN(8), .W_ACC(W_ACC)) u_mac (
        .clk(clk), .rst(rst), .clr(clr), .en(en_d),
        .a(q_img), .b(q_w), .acc(acc)
    );

    // ------------------------------------------------ clock de 50 MHz (20 ns)
    initial clk = 1'b0;
    always #10 clk = ~clk;

    // -------------------------------------------------------- referencias
    reg [7:0]  ref_pesos [0:D_PESOS-1];
    reg [7:0]  ref_ativ  [0:N_IMG*N_HID-1];

    integer erros, checagens;
    integer i, j, n, k, semente;
    integer soma, z, ativ;
    reg [AW_P-1:0] addr_ant;

    task confere;
        input integer obtido;
        input integer esperado;
        input [8*48-1:0] nome;
        begin
            checagens = checagens + 1;
            if (obtido !== esperado) begin
                erros = erros + 1;
                if (erros <= 10)
                    $display("ERRO  %0s: obtido %0d, esperado %0d", nome, obtido, esperado);
            end
        end
    endtask

    initial begin
        erros = 0; checagens = 0; semente = 7;
        rst = 1; clr = 0; emite = 0; en_d = 0;
        we_h = 0; addr_h = 0; d_h = 0;
        addr_w = 0; addr_b = 0; addr_img = 0;
        $readmemh("mem_sintetico/pesos.mem", ref_pesos);
        $readmemh("mem_sintetico/ativ_ocultas.mem", ref_ativ);
        $display("------------------------------------------------------------");
        $display("N_IN = %0d, N_IMG = %0d, SHIFT = %0d, W_ACC = %0d", N_IN, N_IMG, SHIFT, W_ACC);
        $display("------------------------------------------------------------");
        @(negedge clk); rst = 0;

        // ---- 1. Sinal: somas lidas pela porta da ROM -----------------------
        soma = 0;
        for (i = 0; i < D_PESOS; i = i + 1) begin
            addr_w = i;
            @(negedge clk);                       // passou 1 borda: q = mem[i]
            soma = soma + $signed(q_w);
        end
        confere(soma, `SOMA_PESOS, "1. soma dos pesos (com sinal)");
        $display("%0s 1. Soma dos pesos lida da ROM = %0d (Python: %0d)",
                 (soma == `SOMA_PESOS) ? "OK   " : "ERRO ", soma, `SOMA_PESOS);

        soma = 0;
        for (i = 0; i < 26; i = i + 1) begin
            addr_b = i;
            @(negedge clk);
            soma = soma + $signed(q_b);
        end
        confere(soma, `SOMA_BIAS, "1. soma dos bias (com sinal)");
        $display("%0s 1. Soma dos bias lida da ROM  = %0d (Python: %0d)",
                 (soma == `SOMA_BIAS) ? "OK   " : "ERRO ", soma, `SOMA_BIAS);

        // ---- 2. Latencia: q segue o endereco do ciclo anterior ------------
        k = erros;
        addr_w = 0; @(negedge clk);
        for (i = 0; i < 2000; i = i + 1) begin
            addr_ant = addr_w;
            addr_w = $unsigned($random(semente)) % D_PESOS;
            #1 confere(q_w, ref_pesos[addr_ant], "2. q antes da borda");  // ainda o anterior
            @(negedge clk);
            confere(q_w, ref_pesos[addr_w], "2. q depois da borda");
        end
        $display("%0s 2. Latencia de 1 ciclo em 2000 enderecos aleatorios",
                 (erros == k) ? "OK   " : "ERRO ");

        // ---- 3. RAM oculta -----------------------------------------------
        k = erros;
        for (i = 0; i < 16; i = i + 1) begin   // grava 16 valores
            we_h = 1; addr_h = i; d_h = (i * 7 + 3) & 8'h7F;
            @(negedge clk);
        end
        we_h = 0;
        for (i = 0; i < 16; i = i + 1) begin   // le de volta
            addr_h = i;
            @(negedge clk);
            confere(q_h, (i * 7 + 3) & 8'h7F, "3. leitura da RAM");
        end
        addr_h = 5; d_h = 8'h55; we_h = 0;     // we = 0 nao pode gravar
        @(negedge clk); @(negedge clk);
        confere(q_h, (5 * 7 + 3) & 8'h7F, "3. we = 0 nao grava");
        $display("%0s 3. RAM oculta: escrita, leitura e we = 0", (erros == k) ? "OK   " : "ERRO ");

        // ---- 4. Pipeline ROM -> MAC -> ativacao --------------------------
        k = erros;
        for (n = 0; n < N_IMG; n = n + 1) begin
            for (j = 0; j < N_HID; j = j + 1) begin
                @(negedge clk);                 // L1_CLR
                clr = 1; emite = 0; addr_b = j;
                for (i = 0; i < N_IN; i = i + 1) begin
                    @(negedge clk);             // L1_MAC: um endereco por ciclo
                    clr = 0; emite = 1;
                    addr_img = n * N_IN + i;
                    addr_w   = j * N_IN + i;
                end
                @(negedge clk);                 // L1_DRAIN
                emite = 0;
                @(negedge clk);                 // L1_ATIVA: acc final aqui
                z = acc + $signed(q_b);
                if (n == 0 && j == 0)
                    confere(z, `Z1_IMG0_N0, "4. z1 da imagem 0, neuronio 0");
                ativ = (z < 0) ? 0 : (z >>> SHIFT);
                if (ativ > 127) ativ = 127;
                confere(ativ, ref_ativ[n * N_HID + j], "4. ativacao oculta");
            end
        end
        $display("%0s 4. Pipeline ROM -> MAC: %0d ativacoes iguais ao Python",
                 (erros == k) ? "OK   " : "ERRO ", N_IMG * N_HID);

        // ---- Resumo -------------------------------------------------------
        $display("------------------------------------------------------------");
        $display("Verificacoes: %0d   Erros: %0d", checagens, erros);
        if (erros == 0) $display("RESULTADO: TODOS OS TESTES PASSARAM");
        else            $display("RESULTADO: %0d TESTE(S) FALHARAM", erros);
        $display("------------------------------------------------------------");
        $stop;
    end
endmodule
