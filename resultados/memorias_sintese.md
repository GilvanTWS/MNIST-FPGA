# Síntese das memórias — Bloco C

> Conferência de que as ROMs e a RAM viram blocos M4K (`top_mem_sintese.v`, dados de `testes/mem_sintetico/`, N_IN = 64, 10 imagens).

## Configuração

| Item | Valor |
|---|---|
| Data | 18/11/2026 |
| Ferramenta | Quartus II 64-Bit 13.0.1 Build 232 SP1 Web Edition |
| Dispositivo | Cyclone II EP2C20F484C7 |
| Topo | `top_mem_sintese` |
| Resultado | 0 erros, 33 avisos (ver abaixo) |

## Uso de recursos (Fitter → Resource Usage Summary)

| Recurso | Usado | Total | % |
|---|---|---|---|
| M4Ks | 8 | 52 | 15 % |
| Bits de memória (dados) | 15.552 | 239.616 | 6 % |
| Bits de memória (implementação) | 36.864 | 239.616 | 15 % |
| Registradores dedicados | 0 | 18.752 | 0 % |
| Multiplicadores | 0 | 52 | 0 % |

**Os bits batem exatamente com o esperado:**

| Memória | Cálculo | Bits |
|---|---|---|
| `rom` pesos | 1.184 × 8 | 9.472 |
| `rom` bias | 26 × 32 | 832 |
| `rom` imagens | 640 × 8 | 5.120 |
| `ram_oculta` | 16 × 8 | 128 |
| **Total** | | **15.552** |

O Quartus inferiu 4 memórias `altsyncram` (Analysis & Synthesis, mensagens 12130/12133), uma para cada instância. Os registradores de saída do topo (`q_*_out`) foram absorvidos pelos próprios blocos M4K, por isso a contagem de registradores é 0.

**Observação:** 36.864 bits de implementação = 8 blocos × 4.608. A `ram_oculta` (só 128 bits) ocupa um M4K inteiro. Com 64 entradas isso não importa. Com 784 entradas, se a memória ficar apertada, dá para mandá-la para lógica comum com `(* ramstyle = "logic" *)`.

## Avisos

| Aviso | Efeito |
|---|---|
| 10030: `mem.waddr_a`, `mem.we_a`, `mem.data_a` sem driver em `rom.v` | Nenhum. São as portas de escrita do bloco M4K, que uma ROM não usa |
| Portas de entrada e saída sem restrição (Unconstrained Paths) e "not fully constrained for hold" | Nenhum. O `rede_seq.sdc` foi escrito para as portas do `top_mac_sintese`; este topo só serve para conferir memória |
| Pinos sem posição definida, licença, jitter | Nenhum (iguais aos da síntese do MAC) |

## Conclusão

- [x] As três ROMs e a RAM foram implementadas em blocos M4K.
- [x] Nenhum aviso de arquivo `.mem` não encontrado ("Can't open").
- [x] Total de bits igual ao calculado: os arquivos foram lidos com o tamanho certo.
