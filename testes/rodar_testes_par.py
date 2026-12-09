"""
rodar_testes_par.py - Roda TODOS os testes da arquitetura paralela com o Icarus Verilog.

Uso (de dentro de testes/):
    python rodar_testes_par.py                         # memorias de hardware/memorias/
    python rodar_testes_par.py --memorias saida_digits # outra pasta de memorias
    python rodar_testes_par.py --rapido                # so P = 4 e LAT = 1

O que roda, em ordem (cada um imprime "TODOS OS TESTES PASSARAM" ou o erro):
  1. verificar_memorias.py      formato e conteudo dos .hex (sem simulador)
  2. tb_mac.v                   MAC compartilhado (o mesmo do sequencial)
  3. tb_rom_equiv.v             rom.v (sequencial) == rom_sinc.v (paralela)
  4. tb_ativacao.v              LUT de ativacao, LAT = 1 e 2
  5. tb_argmax.v                argmax, empates e sinais
  6. tb_rede_par.v              rede completa, P = 1, 2, 4, 8, 16 e LAT = 1, 2
  7. tb_top_par.v               topo da placa (displays e LEDs), P = 1, 4, 16

Precisa do Icarus Verilog no PATH (iverilog e vvp). No Windows: instalar de
https://bleyer.org/icarus/ e marcar "Add executable folder(s) to the user PATH".
No ModelSim, os mesmos testes rodam com os scripts .do.
D_ATIV vem de <memorias>/params.txt (gerado por modelo/exportar_par.py) ou e 9.
"""
import argparse
import os
import shutil
import subprocess
import sys
import tempfile

AQUI = os.path.dirname(os.path.abspath(__file__))
COMUM = os.path.join("..", "hardware", "comum")
PAR = os.path.join("..", "hardware", "paralelo")


def verilog(*nomes):
    return [os.path.join(COMUM if not n.startswith(("controle", "rede", "top")) else PAR, n) for n in nomes]


def d_ativ_de(pasta):
    caminho = os.path.join(pasta, "params.txt")
    if os.path.exists(caminho):
        for linha in open(caminho):
            if linha.startswith("D_ATIV="):
                return int(linha.split("=")[1])
    return 9


def contar_linhas(pasta, nome):
    with open(os.path.join(pasta, nome)) as f:
        return sum(1 for l in f if l.strip())


def simular(nome, fontes, params, tmp):
    exe = os.path.join(tmp, "sim.vvp")
    cmd = ["iverilog", "-g2001", "-o", exe]
    for chave, valor in params.items():
        cmd.append(f"-P{chave}={valor}")
    r = subprocess.run(cmd + fontes, cwd=AQUI, capture_output=True, text=True)
    if r.returncode != 0:
        return False, "erro de compilacao:\n" + r.stderr
    r = subprocess.run(["vvp", "-n", exe], cwd=AQUI, capture_output=True, text=True)
    saida = r.stdout
    ok = "TODOS OS TESTES PASSARAM" in saida
    resumo = [l for l in saida.splitlines() if l.startswith(("Verificacoes", "Imagens:", "Ciclos por", "ERRO"))]
    return ok, "\n".join(resumo[:6])


def main():
    ap = argparse.ArgumentParser(description="Roda todos os testes da arquitetura paralela.")
    ap.add_argument("--memorias", default=os.path.join("..", "hardware", "memorias"))
    ap.add_argument("--rapido", action="store_true", help="so P = 4 e LAT = 1 na rede completa")
    a = ap.parse_args()

    for prog in ("iverilog", "vvp"):
        if shutil.which(prog) is None:
            sys.exit(f"{prog} nao encontrado no PATH. Instale o Icarus Verilog (veja o inicio deste arquivo).")

    mem = a.memorias if os.path.isabs(a.memorias) else os.path.relpath(os.path.join(AQUI, a.memorias), AQUI)
    caminho = '"' + mem.replace("\\", "/").rstrip("/") + '/"'
    d = d_ativ_de(os.path.join(AQUI, mem))
    n_img = contar_linhas(os.path.join(AQUI, mem), "imagens_teste.hex") // 64
    print(f"Memorias: {mem}   D_ATIV = {d}   imagens de teste = {n_img}\n")

    resultados = []

    def registra(nome, ok, detalhe=""):
        resultados.append((nome, ok))
        print(f"{'PASSOU' if ok else 'FALHOU'}  {nome}")
        if detalhe and not ok:
            print("        " + detalhe.replace("\n", "\n        "))

    r = subprocess.run([sys.executable, "verificar_memorias.py", "--pasta", mem, "--d", str(d)],
                       cwd=AQUI, capture_output=True, text=True)
    registra("verificar_memorias.py", r.returncode == 0, r.stdout[-1500:])

    with tempfile.TemporaryDirectory() as tmp:
        ok, det = simular("tb_mac", verilog("mac.v") + ["tb_mac.v"], {}, tmp)
        registra("tb_mac.v (MAC)", ok, det)

        if os.path.exists(os.path.join(AQUI, COMUM, "rom.v")):
            ok, det = simular("tb_rom_equiv", verilog("rom.v", "rom_sinc.v") + ["tb_rom_equiv.v"],
                              {"tb_rom_equiv.CAMINHO": caminho}, tmp)
            registra("tb_rom_equiv.v (rom.v == rom_sinc.v)", ok, det)
        else:
            print("PULOU   tb_rom_equiv.v (hardware/comum/rom.v nao existe)")

        for lat in (1, 2):
            ok, det = simular("tb_ativacao", verilog("rom_sinc.v", "ativacao.v") + ["tb_ativacao.v"],
                              {"tb_ativacao.CAMINHO": caminho, "tb_ativacao.D_ATIV": d,
                               "tb_ativacao.LAT": lat}, tmp)
            registra(f"tb_ativacao.v (LAT = {lat})", ok, det)

        ok, det = simular("tb_argmax", verilog("argmax.v") + ["tb_argmax.v"], {}, tmp)
        registra("tb_argmax.v", ok, det)

        nucleo = verilog("mac.v", "rom_sinc.v", "ativacao.v", "argmax.v", "controle_par.v", "rede_par.v")
        combinacoes = [(4, 1)] if a.rapido else [(p, l) for p in (1, 2, 4, 8, 16) for l in (1, 2)]
        for p, lat in combinacoes:
            ok, det = simular("tb_rede_par", nucleo + ["tb_rede_par.v"],
                              {"tb_rede_par.CAMINHO": caminho, "tb_rede_par.D_ATIV": d,
                               "tb_rede_par.P": p, "tb_rede_par.LAT": lat,
                               "tb_rede_par.N_TOTAL": n_img, "tb_rede_par.N_TESTE": n_img}, tmp)
            ciclos = next((l for l in det.splitlines() if l.startswith("Ciclos")), "")
            registra(f"tb_rede_par.v (P = {p:2d}, LAT = {lat})  {ciclos}", ok, det)

        topo = nucleo + verilog("hex7seg.v", "top_par.v") + ["tb_top_par.v"]
        for p in ((4,) if a.rapido else (1, 4, 16)):
            ok, det = simular("tb_top_par", topo,
                              {"tb_top_par.CAMINHO": caminho, "tb_top_par.D_ATIV": d, "tb_top_par.P": p}, tmp)
            registra(f"tb_top_par.v (P = {p:2d})", ok, det)

    falhas = sum(1 for _, ok in resultados if not ok)
    print("\n" + "-" * 60)
    print(f"{len(resultados)} testes, {falhas} falha(s)")
    print("RESULTADO: TODOS OS TESTES PASSARAM" if falhas == 0 else "RESULTADO: HA TESTES FALHANDO")
    print("-" * 60)
    sys.exit(0 if falhas == 0 else 1)


if __name__ == "__main__":
    main()
