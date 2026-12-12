-- Sudoku: resolver como una persona y generar puzzles. Lua puro (5.1).
-- Los candidatos de una casilla son un número de 9 bits (1 = puede ser 1, 2 = 2, 4 = 3…).

local Logic = {}
Logic.LEVELS = { "basico", "intermedio", "avanzado" }

local BIT = {}
for d = 1, 9 do BIT[d] = 2 ^ (d - 1) end
Logic.BIT = BIT

local function has(mask, d) return mask % (2 * BIT[d]) >= BIT[d] end
Logic.has = has

local COUNT, ONLY = {}, {}
for m = 0, 511 do
    local n = 0
    for d = 1, 9 do
        if has(m, d) then n = n + 1; ONLY[m] = d end
    end
    COUNT[m] = n
    if n ~= 1 then ONLY[m] = nil end
end

-- Las 27 zonas (9 filas, 9 columnas, 9 cuadrados) y los vecinos de cada casilla.
local ROW, COL, BOX = {}, {}, {}
local UNITS, PEERS = {}, {}
for u = 1, 27 do UNITS[u] = {} end
for i = 1, 81 do
    local r, c = math.floor((i - 1) / 9) + 1, (i - 1) % 9 + 1
    local b = math.floor((r - 1) / 3) * 3 + math.floor((c - 1) / 3) + 1
    ROW[i], COL[i], BOX[i] = r, c, b
    table.insert(UNITS[r], i)
    table.insert(UNITS[9 + c], i)
    table.insert(UNITS[18 + b], i)
end
for i = 1, 81 do
    PEERS[i] = {}
    for j = 1, 81 do
        if i ~= j and (ROW[i] == ROW[j] or COL[i] == COL[j] or BOX[i] == BOX[j]) then
            table.insert(PEERS[i], j)
        end
    end
end
Logic.ROW, Logic.COL, Logic.BOX, Logic.PEERS = ROW, COL, BOX, PEERS

local function newState()
    local s = { g = {}, cand = {}, left = 81 }
    for i = 1, 81 do s.g[i], s.cand[i] = 0, 511 end
    return s
end

local function remove(s, i, d)
    if has(s.cand[i], d) then
        s.cand[i] = s.cand[i] - BIT[d]
        return true
    end
    return false
end

local function place(s, i, d)
    s.g[i], s.cand[i] = d, 0
    s.left = s.left - 1
    for _, j in ipairs(PEERS[i]) do remove(s, j, d) end
end

local function load(givens)
    local s = newState()
    for i = 1, 81 do
        if givens[i] ~= 0 then
            if not has(s.cand[i], givens[i]) then return nil end
            place(s, i, givens[i])
        end
    end
    return s
end

-- Una casilla que ya se puede completar: casilla, número y por qué.
local function single(s)
    for i = 1, 81 do
        if s.g[i] == 0 and ONLY[s.cand[i]] then return i, ONLY[s.cand[i]], "solo" end
    end
    for u = 1, 27 do
        for d = 1, 9 do
            local where, n = nil, 0
            for _, i in ipairs(UNITS[u]) do
                if has(s.cand[i], d) then where, n = i, n + 1 end
            end
            if n == 1 then
                return where, d, u <= 9 and "fila" or (u <= 18 and "columna" or "cuadrado")
            end
        end
    end
end

-- Técnicas de "Avanzado": no completan nada, pero tachan candidatos.
local function eliminate(s)
    local changed = false
    -- Si en una zona un número cae todo dentro de otra, se tacha del resto de esa otra.
    for u = 1, 27 do
        for d = 1, 9 do
            local cells = {}
            for _, i in ipairs(UNITS[u]) do
                if has(s.cand[i], d) then cells[#cells + 1] = i end
            end
            if #cells > 1 then
                for _, kind in ipairs({ { ROW, 0 }, { COL, 9 }, { BOX, 18 } }) do
                    local of, base = kind[1], kind[2]
                    local v = base + of[cells[1]]
                    local same = v ~= u
                    for _, i in ipairs(cells) do
                        if base + of[i] ~= v then same = false end
                    end
                    if same then
                        local keep = {}
                        for _, i in ipairs(cells) do keep[i] = true end
                        for _, i in ipairs(UNITS[v]) do
                            if not keep[i] and remove(s, i, d) then changed = true end
                        end
                    end
                end
            end
        end
    end
    -- Dos casillas de una zona con los mismos dos candidatos.
    for u = 1, 27 do
        local unit = UNITS[u]
        for a = 1, 8 do
            local m = s.cand[unit[a]]
            if COUNT[m] == 2 then
                for b = a + 1, 9 do
                    if s.cand[unit[b]] == m then
                        for k = 1, 9 do
                            if k ~= a and k ~= b then
                                for d = 1, 9 do
                                    if has(m, d) and remove(s, unit[k], d) then changed = true end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return changed
end

-- ¿Se resuelve sin adivinar? depth 1: casillas directas; 2: además las técnicas.
-- Lo que se resuelve así tiene por fuerza una sola solución.
function Logic.deducible(givens, depth)
    local s = load(givens)
    if not s then return false end
    while s.left > 0 do
        local i, d = single(s)
        if i then
            place(s, i, d)
        elseif depth < 2 or not eliminate(s) then
            return false
        end
    end
    return true
end

-- Para la pista: una casilla que sale directo del tablero actual (sin errores).
function Logic.next(grid)
    local s = load(grid)
    if s then return single(s) end
end

local function shuffle(t, rnd)
    for i = #t, 2, -1 do
        local j = rnd(i)
        t[i], t[j] = t[j], t[i]
    end
    return t
end

function Logic.randomSolution(rnd)
    local g = {}
    for i = 1, 81 do g[i] = 0 end
    local function fill()
        local best, list
        for i = 1, 81 do
            if g[i] == 0 then
                local used = {}
                for _, j in ipairs(PEERS[i]) do used[g[j]] = true end
                local free = {}
                for d = 1, 9 do
                    if not used[d] then free[#free + 1] = d end
                end
                if not list or #free < #list then best, list = i, free end
                if #free <= 1 then break end
            end
        end
        if not best then return true end
        for _, d in ipairs(shuffle(list, rnd)) do
            g[best] = d
            if fill() then return true end
        end
        g[best] = 0
        return false
    end
    fill()
    return g
end

-- Saca números de a pares simétricos (como en los diarios) mientras siga saliendo.
local function carve(solution, level, rnd)
    local puzzle = {}
    for i = 1, 81 do puzzle[i] = solution[i] end
    local order = {}
    for i = 1, 41 do order[i] = i end
    shuffle(order, rnd)
    local depth = level == "avanzado" and 2 or 1
    local min_givens = level == "basico" and 38 or 17
    local givens = 81
    for _, i in ipairs(order) do
        local j = 82 - i
        local n = i == j and 1 or 2
        if givens - n >= min_givens then
            local a, b = puzzle[i], puzzle[j]
            puzzle[i], puzzle[j] = 0, 0
            if Logic.deducible(puzzle, depth) then
                givens = givens - n
            else
                puzzle[i], puzzle[j] = a, b
            end
        end
    end
    return puzzle
end

function Logic.generate(level, rnd)
    rnd = rnd or math.random
    local puzzle, solution
    for _ = 1, 15 do
        solution = Logic.randomSolution(rnd)
        puzzle = carve(solution, level, rnd)
        -- Avanzado tiene que pedir de verdad alguna técnica.
        if level ~= "avanzado" or not Logic.deducible(puzzle, 1) then break end
    end
    return puzzle, solution
end

return Logic
