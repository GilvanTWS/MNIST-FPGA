# =============================================================================
# sim_unidades_par.do - Testes de unidade dos modulos usados pela paralela (ModelSim)
#
# Uso, no Transcript do ModelSim:
#   cd "C:/caminho/do/repositorio/testes"
#   do sim_unidades_par.do
#
# Roda, um depois do outro:
#   tb_ativacao   (LUT de ativacao)        -> precisa de hardware/memorias/ativacao.hex
#   tb_argmax     (indice da maior saida)
#   tb_rom_equiv  (rom.v == rom_sinc.v)    -> so se hardware/comum/rom.v existir
# Cada um termina com "RESULTADO: TODOS OS TESTES PASSARAM". Depois de cada
# $stop, digite "run -continue" ou siga para o proximo com o script.
# D_ATIV: 9 nas memorias sinteticas; com a rede treinada, o de params.txt.
# =============================================================================
set D_ATIV 9
set LAT    1

if {[file exists work]} { vdel -lib work -all }
vlib work
vlog -vlog01compat \
    ../hardware/comum/rom_sinc.v \
    ../hardware/comum/ativacao.v \
    ../hardware/comum/argmax.v \
    tb_ativacao.v tb_argmax.v

vsim -c -gD_ATIV=$D_ATIV -gLAT=$LAT work.tb_ativacao
run -all
quit -sim

vsim -c work.tb_argmax
run -all
quit -sim

if {[file exists ../hardware/comum/rom.v]} {
    vlog -vlog01compat ../hardware/comum/rom.v tb_rom_equiv.v
    vsim -c work.tb_rom_equiv
    run -all
    quit -sim
}
