"""Cada sudoku generado debe tener exactamente una solución (contada aparte, en Python)."""
import os, sys, time, random
import lupa.lua51 as lupa

PLUGIN = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "misudoku.koplugin")
PEERS = [[j for j in range(81) if j != i and (i//9 == j//9 or i % 9 == j % 9 or (i//27, i % 9//3) == (j//27, j % 9//3))] for i in range(81)]

def count(g):
    g = list(g)
    def go():
        best = None
        for i in range(81):
            if not g[i]:
                free = set(range(1, 10)) - {g[j] for j in PEERS[i]}
                if best is None or len(free) < len(best[1]): best = (i, free)
                if len(free) < 2: break
        if best is None: return 1
        total = 0
        for d in best[1]:
            g[best[0]] = d; total += go(); g[best[0]] = 0
            if total > 1: break
        return total
    return go()

lua = lupa.LuaRuntime(unpack_returned_tuples=True)
Logic = lua.execute(open(os.path.join(PLUGIN, "sd_logic.lua")).read())
lua.execute("math.randomseed(%d)" % random.randrange(1 << 30))
runs = int(sys.argv[1]) if len(sys.argv) > 1 else 10
bad = 0
for level in ("basico", "intermedio", "avanzado"):
    givens, times, hard = [], [], 0
    for _ in range(runs):
        t = time.time()
        p, s = Logic.generate(level)
        times.append(time.time() - t)
        p, s = [p[i] for i in range(1, 82)], [s[i] for i in range(1, 82)]
        assert all(a in (0, b) for a, b in zip(p, s))
        assert all(s[i] != s[j] for i in range(81) for j in PEERS[i])
        bad += count(p) != 1
        givens.append(81 - p.count(0))
        hard += not Logic.deducible(lua.table_from(p), 1)
    print(f"{level:10} números puestos {min(givens)}-{max(givens)}  promedio {sum(times)/runs*1000:.0f} ms  "
          f"peor {max(times)*1000:.0f} ms  piden técnica {hard}/{runs}")
print("puzzles sin solución única:", bad)
sys.exit(1 if bad else 0)
