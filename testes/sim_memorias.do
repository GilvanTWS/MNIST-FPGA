# =============================================================================
# sim_memorias.do - Simulacao das memorias (Bloco C) no ModelSim-Altera
#
# Uso, no Transcript do ModelSim (aspas obrigatorias por causa do espaco):
#   cd "C:/caminho/do/repositorio/testes"
#   do sim_memorias.do
#
# Precisa da pasta testes/mem_sintetico/ (ja vem no repositorio). Para gerar
# de novo, na raiz do repositorio:
#   python modelo/exportar_mem.py --sintetico --n-in 64 --n-img 10 --saida testes/mem_sintetico
#
# Resultado esperado no Transcript: "RESULTADO: TODOS OS TESTES PASSARAM"
# =============================================================================
if {[file exists work]} { vdel -lib work -all }
vlib work
vlog -vlog01compat +incdir+mem_sintetico \
    ../hardware/comum/mac.v \
    ../hardware/comum/rom.v \
    ../hardware/comum/ram_oculta.v \
    tb_memorias.v
vsim work.tb_memorias

add wave -divider "ROMs"
add wave /tb_memorias/clk
add wave -radix unsigned /tb_memorias/addr_w /tb_memorias/addr_img /tb_memorias/addr_b
add wave -radix decimal  /tb_memorias/q_w
add wave -radix unsigned /tb_memorias/q_img
add wave -divider "Pipeline do MAC"
add wave /tb_memorias/clr /tb_memorias/emite /tb_memorias/en_d
add wave -radix decimal /tb_memorias/acc
add wave -divider "RAM oculta"
add wave /tb_memorias/we_h
add wave -radix unsigned /tb_memorias/addr_h /tb_memorias/d_h /tb_memorias/q_h

run -all
wave zoom full
