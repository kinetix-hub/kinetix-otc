-- Exercise real C++ widgets and the same game-interface logout callback used by Ctrl+Q.
local passed, failed = 0, 0
local steps = {}
local gi = modules.game_interface
local record = 'records/zz_widgetreparent.txt'

local function step(fn) steps[#steps + 1] = fn end
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        g_logger.info('LUATEST PASS ' .. name)
    else
        failed = failed + 1
        g_logger.error('LUATEST FAIL ' .. name .. ': ' .. tostring(err))
    end
end

local function assertOrder(parent, expected)
    local actual = parent:getChildren()
    assert(#actual == #expected, 'wrong number of children')
    for i, child in ipairs(expected) do
        assert(actual[i] == child, 'wrong child order at ' .. i)
        assert(child:getParent() == parent, 'wrong parent at ' .. i)
        assert(parent:getChildIndex(child) == i and child:getChildIndex() == i,
            'stale child index at ' .. i .. ': ' .. child:getChildIndex())
    end
end

local function create(parent, id)
    local child = g_ui.createWidget('UIWidget', parent)
    child:setId(id)
    return child
end

local function summary()
    g_logger.warning(string.format('LUATEST SUMMARY passed=%d failed=%d', passed, failed))
    g_app.exit()
end

step(function()
    test('addChild reparents and updates both lists', function()
        local a, b = create(rootWidget, 'reparentOld'), create(rootWidget, 'reparentNew')
        local one, two, three = create(a, 'one'), create(a, 'two'), create(a, 'three')
        local other = create(b, 'other')
        b:addChild(one)
        assertOrder(a, { two, three })
        assertOrder(b, { other, one })
        b:moveChildToIndex(one, 1)
        assertOrder(b, { one, other })
        a:destroy(); b:destroy()
    end)
    test('insertChild accepts a reparented widget at its previous index', function()
        local a, b = create(rootWidget, 'insertOld'), create(rootWidget, 'insertNew')
        local one, two = create(a, 'one'), create(a, 'two')
        local other = create(b, 'other')
        b:insertChild(1, one)
        assertOrder(a, { two })
        assertOrder(b, { one, other })
        a:destroy(); b:destroy()
    end)
    test('reordering updates cached indices and subsequent removals', function()
        local p = create(rootWidget, 'reorderParent')
        local a, b, c = create(p, 'a'), create(p, 'b'), create(p, 'c')
        p:reorderChildren({ c, a, b })
        assertOrder(p, { c, a, b })
        p:moveChildToIndex(b, 1)
        assertOrder(p, { b, c, a })
        p:removeChild(c)
        assertOrder(p, { b, a })
        assert(c:getParent() == nil and c:getChildIndex() == -1)
        c:destroy(); p:destroy()
    end)
    -- On old builds the preceding checks identify the fault without making an
    -- invalid native indexing call during an attempted logout.
    if failed > 0 then summary(); return end
    g_minimap.saveOtmm = function() end
    local version = g_game.getFixedClientVersion()
    g_game.setClientVersion(version)
    g_game.setProtocolVersion(g_game.getClientProtocolVersion(version))
    if EnterGame and EnterGame.hide then EnterGame.hide() end
    local file = assert(io.open(record, 'w'))
    file:write('< 100 000F\n< 200000 1D\n')
    file:close()
    g_game.playRecord('zz_widgetreparent.txt')
end)
step(function()
    if failed > 0 then return end
    os.remove(record)
    test('simulated login', function() assert(g_game.isOnline()) end)
    gi.setupViewMode(0)
    gi.setupViewMode(1)
    gi.setupViewMode(2)
end)
step(function()
    if failed > 0 then return end
    test('extended view top buttons have consistent indices', function()
        assert(gi.currentViewMode == 2)
        local panel = modules.client_topmenu.getRightGameButtonsPanel()
        assert(#panel:getChildren() > 0, 'extended top menu is empty')
        assertOrder(panel, panel:getChildren())
    end)
    gi.tryLogout(false)
end)
step(function()
    if failed == 0 then
        test('Ctrl+Q logout callback restores normal view without crashing', function()
            assert(not g_game.isOnline(), 'still online')
            assert(gi.currentViewMode == 0, 'extended view was not reset')
            local mainPanel = gi.getMainRightPanel()
            assertOrder(mainPanel, mainPanel:getChildren())
        end)
    end
    summary()
end)

function init()
    local i = 0
    local function nextStep()
        i = i + 1
        if steps[i] then
            local ok, err = pcall(steps[i])
            if not ok then
                failed = failed + 1
                g_logger.error('LUATEST FAIL step ' .. i .. ': ' .. tostring(err))
            end
            scheduleEvent(nextStep, 1000)
        end
    end
    scheduleEvent(nextStep, 3000)
end
