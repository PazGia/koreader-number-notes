local Plugin = dofile(PLUGIN .. "/main.lua")
local plugin = Plugin:new{ ui = { menu = { registerToMainMenu = function() end } } }
local items = {}
plugin:addToMainMenu(items)
items.misudoku.callback()
local game
for _, w in ipairs(SHOWN) do if w.board then game = w end end
game:onShow()
local Logic = require("sd_logic")

local empties = {}
for i = 1, 81 do if not game:isGiven(i) then empties[#empties + 1] = i end end
local a = empties[1]
game:press(1); assert(game.message == "Primero tocá una casilla.")
-- toque por coordenadas
game[1]:paintTo(PAINT, 0, 0)
local b = game.board
b:onTapBoard(nil, { pos = { x = b.dimen.x + b.thick + ((a - 1) % 9) * b.cell + 5,
                            y = b.dimen.y + b.thick + math.floor((a - 1) / 9) * b.cell + 5 } })
assert(game.selected == a, "el toque no cayó en la casilla")
game:press(5); assert(game:value(a) == 5)
game:press(5); assert(game:value(a) == 0)
game:undo(); assert(game:value(a) == 5); game:undo(); assert(game:value(a) == 0 and #game.history == 0)

-- anotaciones: se borran solas al poner el número en un vecino, y vuelven al deshacer
local p, q
for _, i in ipairs(empties) do
    for _, j in ipairs(Logic.PEERS[i]) do
        if not game:isGiven(j) then p, q = i, j end
    end
    if p then break end
end
game.selected = nil; game:toggleNotes(); game:tapCell(p); game:press(3); game:press(7)
assert(game.notes[p] == 4 + 64)
game:toggleNotes(); game:tapCell(q); game:press(3)
assert(game.notes[p] == 64); game:undo(); assert(game.notes[p] == 68 and game:value(q) == 0)

game.selected = nil
for _ = 1, 4 do game:hint() end
assert(select(2, game:counts()) == 0)
local before = table.concat(game.user)
game:switch("level", "intermedio"); game:switch("level", "avanzado"); game:switch("level", "basico")
assert(table.concat(game.user) == before and game.notes[p] ~= nil, "no recuperó la partida")

local function press(label)
    game:showMenu()
    local d = SHOWN[#SHOWN]
    for _, row in ipairs(d.buttons) do
        for _, btn in ipairs(row) do
            if btn.text:find(label, 1, true) then btn.callback(); return SHOWN[#SHOWN] end
        end
    end
    error("falta " .. label)
end
for _, l in ipairs({ "Pista", "Dificultad", "Cómo se juega", "Autocontrol", "Autocontrol", "Reloj", "Reloj" }) do press(l) end
press("Reiniciar").ok_callback(); assert(#game.history == 0)
for _, i in ipairs(empties) do
    if not game.solved and game:value(i) == 0 then game:tapCell(i); game:press(game.solution[i]) end
end
assert(not game.solved and game.message == nil, "avisó solo al completar")
game:validate(); assert(game.solved, "Validar no marcó resuelto")
press("Sudoku nuevo"); assert(not game.solved)
game:onSuspend(); game:onResume(); game:onFlushSettings()

-- foto: partida a medias con anotaciones y un error
local n, sel = 0, nil
for i = 1, 81 do
    if not game:isGiven(i) then
        n = n + 1
        if n <= 9 then game.user[i] = game.solution[i]
        elseif n == 10 then game.user[i] = game.solution[i] % 9 + 1
        elseif n <= 14 then game.notes[i] = 1 + 8 + 64 + 256
        elseif not sel then sel = i; game.notes[i] = 511 end
    end
end
for i = 1, 81 do if game:value(i) == 5 then sel = i end end
game.selected, game.checked, game.message = sel, true, "Hay 1 número mal."
game:updateTexts()
game[1]:paintTo(PAINT, 0, 0)
print("todo el recorrido pasó")
