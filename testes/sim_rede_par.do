# =============================================================================
# sim_rede_par.do - Simulacao da rede paralela no ModelSim-Altera
#
# Uso, no Transcript do ModelSim (aspas obrigatorias por causa do espaco):
#   cd "C:/caminho/do/repositorio/testes"
#   do sim_rede_par.do
#
# Antes da primeira simulacao, gere as memorias sinteticas (de dentro de testes/):
#   python gerar_memorias_teste.py
#
# Para outro numero de PEs, edite as variaveis abaixo (P = 1, 2, 4, 8 ou 16).
# D_ATIV precisa ser o mesmo das memorias: 9 nas sinteticas; com a rede treinada,
# o valor de hardware/memorias/params.txt (impresso por modelo/exportar_par.py).
#
# Resultado esperado no Transcript: "RESULTADO: TODOS OS TESTES PASSARAM"
# =============================================================================
set P       4
set LAT     1
set N_TESTE 1000
set D_ATIV  9

if {[file exists work]} { vdel -lib work -all }
vlib work
vlog -vlog01compat \
    ../hardware/comum/mac.v \
    ../hardware/comum/rom_sinc.v \
    ../hardware/comum/ativacao.v \
    ../hardware/comum/argmax.v \
    ../hardware/paralelo/controle_par.v \
    ../hardware/paralelo/rede_par.v \
    tb_rede_par.v
vsim -gP=$P -gLAT=$LAT -gN_TESTE=$N_TESTE -gD_ATIV=$D_ATIV work.tb_rede_par

add wave -divider "Controle (FSM)"
add wave /tb_rede_par/clk /tb_rede_par/iniciar /tb_rede_par/pronto
add wave -radix unsigned /tb_rede_par/uut/u_controle/estado /tb_rede_par/uut/u_controle/fase_r
add wave -radix unsigned /tb_rede_par/uut/u_controle/grupo /tb_rede_par/uut/u_controle/c
add wave /tb_rede_par/uut/u_controle/valido /tb_rede_par/uut/en_mac
add wave /tb_rede_par/uut/clr /tb_rede_par/uut/captura
add wave -divider "Dados (o mesmo x vai para todos os PEs)"
add wave -radix unsigned /tb_rede_par/uut/x
add wave -radix hexadecimal /tb_rede_par/uut/pesos
add wave -radix decimal /tb_rede_par/uut/g_pe[0]/acc
add wave -divider "Resultado"
add wave -radix unsigned /tb_rede_par/digito /tb_rede_par/ciclos

run -all
wave zoom full
