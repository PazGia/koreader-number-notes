-- El tablero dibujado a mano, solo en grises.
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local RenderText = require("ui/rendertext")
local Logic = require("sd_logic")
local Screen = Device.screen

local Board = InputContainer:extend{
    size = 600,  -- lado máximo en píxeles
    game = nil,
}

-- Font:getFace() agranda según los DPI; acá queremos píxeles exactos.
local function face(px)
    local unit = Screen:scaleBySize(1000) / 1000
    return Font:getFace("cfont", math.max(5, math.floor(px / unit)))
end

function Board:init()
    self.thick = math.max(3, Screen:scaleBySize(3))
    self.cell = math.floor((self.size - 2 * self.thick) / 9)
    local side = self.cell * 9 + 2 * self.thick
    self.dimen = Geom:new{ x = 0, y = 0, w = side, h = side }
    self.big_px, self.small_px = self.cell * 0.62, self.cell * 0.26
    self.big, self.small = face(self.big_px), face(self.small_px)
    self.ges_events = {
        TapBoard = { GestureRange:new{ ges = "tap", range = self.dimen } },
    }
end

local function centered(bb, f, px, text, cx, cy, bold, color)
    local w = RenderText:sizeUtf8Text(0, Screen:getWidth(), f, text, true, bold).x
    -- los números miden unas 0,72 veces el tamaño de la letra
    RenderText:renderUtf8Text(bb, math.floor(cx - w / 2), math.floor(cy + px * 0.36), f, text, true, bold, color)
end

local function frame(bb, x, y, s, th, color)
    bb:paintRect(x, y, s, th, color)
    bb:paintRect(x, y + s - th, s, th, color)
    bb:paintRect(x, y, th, s, color)
    bb:paintRect(x + s - th, y, th, s, color)
end

function Board:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local cs, th, g = self.cell, self.thick, self.game
    local ox, oy = x + th, y + th
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, Blitbuffer.COLOR_WHITE)

    local sel = g.selected
    for i = 1, 81 do
        local cx = ox + ((i - 1) % 9) * cs
        local cy = oy + math.floor((i - 1) / 9) * cs
        local v = g:value(i)
        local wrong = g:isWrong(i)
        local bg
        if wrong then bg = Blitbuffer.COLOR_GRAY_5
        elseif g:isGiven(i) then bg = Blitbuffer.COLOR_GRAY_E end
        if bg then bb:paintRect(cx, cy, cs, cs, bg) end
        if v ~= 0 then
            centered(bb, self.big, self.big_px, tostring(v), cx + cs / 2, cy + cs / 2, g:isGiven(i),
                wrong and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_BLACK)
        else
            local mask = g.notes[i]
            for d = 1, 9 do
                if Logic.has(mask, d) then
                    local nx = cx + (((d - 1) % 3) + 0.5) * cs / 3
                    local ny = cy + (math.floor((d - 1) / 3) + 0.5) * cs / 3
                    centered(bb, self.small, self.small_px, tostring(d), nx, ny, false, Blitbuffer.COLOR_BLACK)
                end
            end
        end
    end

    local thin = math.max(1, Screen:scaleBySize(1))
    for k = 0, 9 do
        local box = k % 3 == 0
        local w = box and th or thin
        local color = box and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_GRAY_7
        local off = k * cs - (box and math.floor(w / 2) or 0)
        if k == 0 then off = -th elseif k == 9 then off = 9 * cs end
        bb:paintRect(ox + off, y, w, self.dimen.h, color)
        bb:paintRect(x, oy + off, self.dimen.w, w, color)
    end

    if sel then
        frame(bb, ox + ((sel - 1) % 9) * cs, oy + math.floor((sel - 1) / 9) * cs, cs,
            math.max(5, math.floor(cs * 0.09)), Blitbuffer.COLOR_BLACK)
    end
end

function Board:onTapBoard(_, ges)
    local c = math.floor((ges.pos.x - self.dimen.x - self.thick) / self.cell)
    local r = math.floor((ges.pos.y - self.dimen.y - self.thick) / self.cell)
    if c >= 0 and c < 9 and r >= 0 and r < 9 then
        self.game:tapCell(r * 9 + c + 1)
    end
    return true
end

return Board
