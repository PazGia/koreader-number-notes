-- Pantalla de juego.
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local ConfirmBox = require("ui/widget/confirmbox")
local DataStorage = require("datastorage")
local Device = require("device")
local Event = require("ui/event")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local LuaSettings = require("luasettings")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("ui/widget/titlebar")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Board = require("sd_board")
local Logic = require("sd_logic")
local Screen = Device.screen

local LEVEL_NAMES = { basico = "Básico", intermedio = "Intermedio", avanzado = "Avanzado" }
local DEFAULTS = { level = "basico", autocheck = false, clock = true }

local RULES = [[Completá el tablero para que cada fila, cada columna y cada cuadrado de 3×3 tengan los números del 1 al 9, sin repetir.

Tocá una casilla y después un número. Para sacarlo, tocá el mismo número otra vez o "Borrar".

Con "Anotar" activado, los números se escriben chiquitos como posibles opciones. Al poner un número, se borra solo de las anotaciones de su fila, columna y cuadrado.

Cada puzzle tiene una sola solución.]]

local function encode(t) return table.concat(t) end
local function decode(s)
    local t = {}
    for ch in s:gmatch("%d") do t[#t + 1] = tonumber(ch) end
    return t
end

local function fmtTime(secs)
    local m, s = math.floor(secs / 60), secs % 60
    if m >= 60 then return string.format("%d:%02d:%02d", math.floor(m / 60), m % 60, s) end
    return string.format("%d:%02d", m, s)
end

local Game = InputContainer:extend{
    ui = nil,
    covers_fullscreen = true,
}

function Game:opt(name)
    local v = self.settings:readSetting(name)
    if v == nil then return DEFAULTS[name] end
    return v
end

function Game:setOpt(name, v)
    self.settings:saveSetting(name, v)
    self.settings:flush()
end

function Game:init()
    self.settings = LuaSettings:open(DataStorage:getSettingsDir() .. "/misudoku.lua")
    math.randomseed(os.time())
    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
    end
    self.tick = function()
        if not self.open then return end
        if self:opt("clock") and not self.solved then
            self:updateTexts()
            self:refresh()
        end
        UIManager:scheduleIn(60, self.tick)
    end
    self:loadGame()
end

-- Partidas --------------------------------------------------------------------
-- Se guarda una partida por dificultad.

function Game:loadGame(force_new)
    self.level = self:opt("level")
    local games = self.settings:readSetting("games") or {}
    local saved = not force_new and games[self.level]
    self.message, self.checked, self.selected, self.noting = nil, nil, nil, false
    if saved then
        self.givens, self.solution = decode(saved.givens), decode(saved.solution)
        self.user = decode(saved.user)
        self.notes = {}
        for i = 1, 81 do self.notes[i] = saved.notes[i] end
        self.history = saved.history or {}
        self.elapsed, self.solved = saved.elapsed or 0, saved.solved or false
    else
        local msg = InfoMessage:new{ text = "Armando el sudoku…" }
        UIManager:show(msg)
        UIManager:forceRePaint()
        self.givens, self.solution = Logic.generate(self.level)
        UIManager:close(msg)
        self:clear()
    end
    self.since = os.time()
    self:save()
    self:buildLayout()
end

function Game:clear()
    self.user, self.notes = {}, {}
    for i = 1, 81 do self.user[i], self.notes[i] = 0, 0 end
    self.history, self.elapsed, self.solved = {}, 0, false
end

function Game:time()
    if self.solved or not self.since then return self.elapsed end
    return self.elapsed + math.max(0, os.time() - self.since)
end

function Game:stopClock()
    self.elapsed = self:time()
    self.since = nil
end

function Game:save()
    local games = self.settings:readSetting("games") or {}
    games[self.level] = {
        givens = encode(self.givens), solution = encode(self.solution),
        user = encode(self.user), notes = self.notes, history = self.history,
        elapsed = self:time(), solved = self.solved,
    }
    self.settings:saveSetting("games", games)
    self.settings:flush()
end

-- Estado de las casillas (lo usa el tablero) -----------------------------------

function Game:isGiven(i) return self.givens[i] ~= 0 end
function Game:value(i)
    if self.givens[i] ~= 0 then return self.givens[i] end
    return self.user[i]
end
function Game:isMistake(i)
    return self.user[i] ~= 0 and self.user[i] ~= self.solution[i]
end
function Game:isWrong(i)
    if not (self.checked or self:opt("autocheck")) then return false end
    return self:isMistake(i)
end

function Game:counts()
    local empty, wrong = 0, 0
    for i = 1, 81 do
        if self:value(i) == 0 then empty = empty + 1 end
        if self:isMistake(i) then wrong = wrong + 1 end
    end
    return empty, wrong
end

function Game:grid()
    local g = {}
    for i = 1, 81 do g[i] = self:value(i) end
    return g
end

-- Pantalla --------------------------------------------------------------------

function Game:statusText()
    local empty = self:counts()
    local parts = { LEVEL_NAMES[self.level], "Faltan " .. empty }
    if self:opt("clock") then
        -- mientras se juega, por minutos: la pantalla de tinta no da para segundos
        parts[#parts + 1] = self.solved and fmtTime(self.elapsed)
            or (math.floor(self:time() / 60) .. " min")
    end
    return table.concat(parts, "  ·  ")
end

function Game:messageText()
    if self.message then return self.message end
    if self.solved then return "¡Resuelto! Tocá Menú para otro sudoku." end
    if self.noting then return "Anotando: los números van chiquitos." end
    return "Tocá una casilla y después un número."
end

function Game:updateTexts()
    self.status:setText(self:statusText())
    self.note:setText(self:messageText())
end

function Game:buildLayout()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local margin = Size.padding.large
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    local title = TitleBar:new{
        width = sw,
        fullscreen = true,
        title = "Sudoku",
        with_bottom_line = true,
        close_callback = function() self:onClose() end,
    }
    local face = Font:getFace("cfont", 20)
    self.status = TextWidget:new{ text = self:statusText(), face = face, max_width = sw - 2 * margin }
    self.note = TextWidget:new{ text = self:messageText(), face = face, max_width = sw - 2 * margin }
    local line_h = math.floor(face.ftsize:getHeightAndAscender() * 1.5)
    local digits = {}
    for d = 1, 9 do
        digits[d] = { text = tostring(d), font_size = 30, callback = function() self:press(d) end }
    end
    local numbers = ButtonTable:new{
        width = sw - 2 * margin,
        buttons = { digits },
        show_parent = self,
    }
    local buttons = ButtonTable:new{
        width = sw - 2 * margin,
        buttons = { {
            { text = "Borrar", callback = function() self:erase() end },
            { text = self.noting and "● Anotar" or "Anotar", callback = function() self:toggleNotes() end },
            { text = "Deshacer", callback = function() self:undo() end },
            { text = "Validar", callback = function() self:validate() end },
            { text = "Menú", callback = function() self:showMenu() end },
        } },
        show_parent = self,
    }
    local nh, bh = numbers:getSize().h, buttons:getSize().h
    local room = sh - title:getHeight() - 2 * line_h - nh - bh - 7 * margin
    self.board = Board:new{ size = math.min(sw - 2 * margin, room), game = self }
    local function row(h, widget)
        return CenterContainer:new{ dimen = Geom:new{ w = sw, h = h }, widget }
    end
    local spare = math.max(0, room - self.board.dimen.h)
    self[1] = FrameContainer:new{
        width = sw, height = sh, padding = 0, margin = 0, bordersize = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "center",
            title,
            VerticalSpan:new{ width = margin + math.floor(spare * 0.3) },
            row(line_h, self.status),
            VerticalSpan:new{ width = margin },
            row(self.board.dimen.h, self.board),
            VerticalSpan:new{ width = margin },
            row(line_h, self.note),
            VerticalSpan:new{ width = margin + math.floor(spare * 0.7) },
            row(nh, numbers),
            VerticalSpan:new{ width = 2 * margin },
            row(bh, buttons),
            VerticalSpan:new{ width = margin },
        },
    }
end

function Game:refresh()
    UIManager:setDirty(self, function() return "ui", self.dimen end)
end

function Game:update()
    self:updateTexts()
    self:refresh()
end

-- Jugadas ---------------------------------------------------------------------
-- Cada jugada guarda lo que cambió, así "Deshacer" la revierte entera.

function Game:change(tx, i, value, notes)
    if self.user[i] == value and self.notes[i] == notes then return end
    tx[#tx + 1] = { i, self.user[i], self.notes[i] }
    self.user[i], self.notes[i] = value, notes
end

function Game:commit(tx)
    if #tx > 0 then self.history[#self.history + 1] = tx end
    local empty, wrong = self:counts()
    if empty == 0 then
        if wrong == 0 then
            self:stopClock()
            self.solved, self.checked, self.selected = true, nil, nil
            self.message = nil
        else
            self.message = "Completo, pero algo no cierra: Validar."
        end
    end
    self:save()
    self:update()
end

function Game:tapCell(i)
    if self.solved then return end
    self.message, self.checked = nil, nil
    self.selected = self.selected ~= i and i or nil
    self:update()
end

-- Pone un número y lo tacha de las anotaciones de fila, columna y cuadrado.
function Game:put(tx, i, d)
    self:change(tx, i, d, 0)
    for _, j in ipairs(Logic.PEERS[i]) do
        if Logic.has(self.notes[j], d) then
            self:change(tx, j, self.user[j], self.notes[j] - Logic.BIT[d])
        end
    end
end

function Game:editable()
    if self.solved then return false end
    local i = self.selected
    if not i then
        self.message = "Primero tocá una casilla."
    elseif self:isGiven(i) then
        self.message = "Ese número ya venía puesto."
    else
        self.message, self.checked = nil, nil
        return i
    end
    self:update()
    return false
end

function Game:press(d)
    local i = self:editable()
    if not i then return end
    local tx = {}
    if self.noting then
        if self.user[i] ~= 0 then
            self.message = "Borrá el número para anotar."
        elseif Logic.has(self.notes[i], d) then
            self:change(tx, i, 0, self.notes[i] - Logic.BIT[d])
        else
            self:change(tx, i, 0, self.notes[i] + Logic.BIT[d])
        end
    elseif self.user[i] == d then
        self:change(tx, i, 0, 0)
    else
        self:put(tx, i, d)
    end
    self:commit(tx)
end

function Game:erase()
    local i = self:editable()
    if not i then return end
    local tx = {}
    self:change(tx, i, 0, 0)
    self:commit(tx)
end

function Game:toggleNotes()
    self.noting = not self.noting
    self.message = nil
    self:buildLayout()
    self:refresh()
end

function Game:undo()
    if self.solved then return end
    local tx = table.remove(self.history)
    self.checked = nil
    if tx then
        for k = #tx, 1, -1 do
            local c = tx[k]
            self.user[c[1]], self.notes[c[1]] = c[2], c[3]
        end
        self.selected, self.message = tx[1][1], nil
    else
        self.message = "No hay nada para deshacer."
    end
    self:save()
    self:update()
end

function Game:validate()
    local _, wrong = self:counts()
    if self.solved then
        self.message = nil
    elseif wrong > 0 then
        self.checked = true
        self.message = wrong == 1 and "Hay 1 número mal." or ("Hay " .. wrong .. " números mal.")
    else
        self.message = "Vas bien, sin errores."
    end
    self:update()
end

local WHY = {
    solo = "es la única opción de esa casilla.",
    fila = "en su fila solo puede ir ahí.",
    columna = "en su columna solo puede ir ahí.",
    cuadrado = "en su cuadrado solo puede ir ahí.",
}

function Game:hint()
    if self.solved then return end
    local _, wrong = self:counts()
    if wrong > 0 then
        self:validate()
        self.message = "Primero corregí lo marcado en gris."
        self:update()
        return
    end
    local cell, d, why = Logic.next(self:grid())
    local msg
    if cell then
        msg = "Va un " .. d .. ": " .. WHY[why]
    else
        local free = {}
        for i = 1, 81 do
            if self:value(i) == 0 then free[#free + 1] = i end
        end
        if #free == 0 then return end
        cell = free[math.random(#free)]
        d = self.solution[cell]
        msg = "Te completé una casilla."
    end
    self.selected, self.checked, self.message = cell, nil, msg
    local tx = {}
    self:put(tx, cell, d)
    self:commit(tx)
end

function Game:restart()
    self:clear()
    self.since = os.time()
    self.message, self.checked, self.selected = nil, nil, nil
    self:save()
    self:update()
end

-- Menú ------------------------------------------------------------------------

function Game:hasProgress()
    return not self.solved and #self.history > 0
end

-- Cambiar de dificultad sigue la partida guardada de esa o arma una nueva.
function Game:switch(name, value)
    self:stopClock()
    self:save()
    self:setOpt(name, value)
    self:loadGame()
    UIManager:setDirty(self, "ui")
end

function Game:choose(title, name, values, label)
    local dialog
    local rows = {}
    for _, v in ipairs(values) do
        rows[#rows + 1] = { {
            text = (self:opt(name) == v and "● " or "") .. label(v),
            callback = function()
                UIManager:close(dialog)
                if self:opt(name) ~= v then self:switch(name, v) end
            end,
        } }
    end
    dialog = ButtonDialog:new{ title = title, buttons = rows }
    UIManager:show(dialog)
end

function Game:showMenu()
    local dialog
    local function item(text, fn)
        return { text = text, callback = function()
            UIManager:close(dialog)
            fn()
        end }
    end
    local function toggle(name)
        self:setOpt(name, not self:opt(name))
        self:updateTexts()
        self:refresh()
    end
    local function yes(v) return v and "sí" or "no" end
    local function newPuzzle()
        self:loadGame(true)
        UIManager:setDirty(self, "ui")
    end
    local function ask(text, ok_text, fn)
        UIManager:show(ConfirmBox:new{ text = text, ok_text = ok_text, cancel_text = "Cancelar", ok_callback = fn })
    end
    dialog = ButtonDialog:new{ buttons = {
        { item("Pista", function() self:hint() end),
          item("Reiniciar", function()
              ask("¿Borrar todo lo que escribiste en este sudoku?", "Borrar", function() self:restart() end)
          end) },
        { item("Sudoku nuevo", function()
              if self:hasProgress() then
                  ask("¿Dejar este sudoku y armar otro?", "Armar otro", newPuzzle)
              else
                  newPuzzle()
              end
          end) },
        { item("Dificultad: " .. LEVEL_NAMES[self.level], function()
              self:choose("Dificultad", "level", Logic.LEVELS, function(v) return LEVEL_NAMES[v] end)
          end),
          item("Autocontrol: " .. yes(self:opt("autocheck")), function() toggle("autocheck") end) },
        { item("Reloj: " .. yes(self:opt("clock")), function() toggle("clock") end),
          item("Cómo se juega", function() UIManager:show(InfoMessage:new{ text = RULES }) end) },
    } }
    UIManager:show(dialog)
end

-- Eventos ---------------------------------------------------------------------

function Game:onShow()
    self.open = true
    UIManager:setDirty(self, "full")
    UIManager:scheduleIn(60, self.tick)
end

function Game:onClose()
    self:save()
    UIManager:close(self, "full")
    return true
end

function Game:onCloseWidget()
    self.open = false
    UIManager:unschedule(self.tick)
    UIManager:setDirty(nil, "full")
end

function Game:onSuspend()
    self:stopClock()
    self:save()
end

function Game:onResume()
    self.since = os.time()
end

function Game:onFlushSettings()
    self:save()
end

function Game:onScreenResize()
    self:buildLayout()
    UIManager:setDirty(self, "full")
    return false
end

function Game:onSetRotationMode(mode)
    if mode == nil or mode == Screen:getRotationMode() then return true end
    if self.ui then
        self.ui:handleEvent(Event:new("SetRotationMode", mode))
    else
        Screen:setRotationMode(mode)
    end
    self:buildLayout()
    UIManager:setDirty("all", "full")
    return true
end

return Game
