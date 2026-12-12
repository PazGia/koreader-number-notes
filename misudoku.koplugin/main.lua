--[[--
Sudoku en castellano. Aparece en el menú Herramientas.

@module koplugin.MiSudoku
--]]

local plugin_dir = debug.getinfo(1, "S").source:match("^@(.*/)[^/]*$") or "./"
if not package.path:find(plugin_dir, 1, true) then
    package.path = plugin_dir .. "?.lua;" .. package.path
end

local Dispatcher = require("dispatcher")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")

local MiSudoku = WidgetContainer:extend{
    name = "misudoku",
    is_doc_only = false,
}

function MiSudoku:init()
    Dispatcher:registerAction("misudoku_open", {
        category = "none", event = "OpenMiSudoku", title = "Sudoku", general = true,
    })
    self.ui.menu:registerToMainMenu(self)
end

function MiSudoku:addToMainMenu(menu_items)
    menu_items.misudoku = {
        text = "Sudoku",
        sorting_hint = "tools",
        callback = function() self:open() end,
    }
end

function MiSudoku:open()
    local Game = require("sd_game")
    UIManager:show(Game:new{ ui = self.ui })
end

function MiSudoku:onOpenMiSudoku()
    self:open()
    return true
end

return MiSudoku
