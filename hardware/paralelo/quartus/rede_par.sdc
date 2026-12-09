# Restricoes de tempo - arquitetura parcialmente paralela
# Clock da DE1: 50 MHz (periodo de 20 ns)
create_clock -name clk -period 20.000 [get_ports CLOCK_50]
derive_clock_uncertainty

# Botoes e chaves passam por 2 flip-flops de sincronizacao no topo; LEDs e
# displays sao lidos por pessoas. So o caminho interno (registrador ->
# registrador) interessa para o Fmax.
set_false_path -from [get_ports {KEY[*] SW[*]}]
set_false_path -to   [get_ports {LEDR[*] HEX0[*] HEX1[*] HEX2[*] HEX3[*]}]
