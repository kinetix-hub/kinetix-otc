-- Test the three views with real UI widgets in a simulated session, without a server.
-- Kinetix streams 18 x 14 tiles, including the movement margin.
local passed, failed = 0, 0
local steps = {}
local gi = modules.game_interface
local console = modules.game_console
local options = modules.client_options
local map = gi.getMapPanel()
local root = gi.getRootPanel()
local bottom = gi.getBottomPanel()
local record = 'records/zz_viewport.txt'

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

local function checkRange()
    local dimension = map:getVisibleDimension()
    assert(dimension.width <= 15 and dimension.height <= 11,
        'visible range exceeds streamed tiles: ' .. dimension.width .. ' x ' .. dimension.height)
end

-- All 15 x 11 tiles must be drawn inside the map widget, keeping their shape:
-- what does not fit the ratio shows the panel texture instead of being cropped by a zoom.
local function checkWholeViewShown()
    assert(map:isKeepAspectRatioEnabled(), 'map fills the widget, which crops the view')
    local camera = map:getCameraPosition()
    local first = map:getTileRect({ x = camera.x - 7, y = camera.y - 5, z = camera.z })
    local last = map:getTileRect({ x = camera.x + 7, y = camera.y + 5, z = camera.z })
    assert(first.width > 0 and last.width > 0, 'tiles were not projected')
    local left, top, right, bottomEdge = first.x, first.y, last.x + last.width, last.y + last.height
    local area = map:getPaddingRect()
    assert(left >= area.x - 2 and top >= area.y - 2 and right <= area.x + area.width + 2 and
        bottomEdge <= area.y + area.height + 2,
        string.format('view cropped: tiles %d,%d..%d,%d, widget %d,%d %dx%d', left, top, right, bottomEdge,
            area.x, area.y, area.width, area.height))
    local ratio = (right - left) / (bottomEdge - top)
    assert(math.abs(ratio - 15 / 11) < 0.05, 'picture is stretched: ' .. ratio)
end

local function checkRegularLayout()
    local left = gi.getLeftActionPanel()
    local right = gi.getRightActionPanel()
    assert(map:getX() >= left:getX() + left:getWidth() - 2,
        'map overlaps left action panel: ' .. map:getX() .. ' vs ' .. (left:getX() + left:getWidth()))
    assert(map:getX() + map:getWidth() <= right:getX() + 2,
        'map overlaps right action panel: ' .. (map:getX() + map:getWidth()) .. ' vs ' .. right:getX())
    assert(map:getY() + map:getHeight() <= bottom:getY(), 'map overlaps chat')
    assert(not map:isOn(), 'extended map padding was not reset')
    assert(gi.getLeftExtraPanel():isExplicitlyVisible(), 'left extra sidebar was lost')
    assert(gi.getRightExtraPanel():isExplicitlyVisible(), 'right extra sidebar was lost')
    assert(bottom:isExplicitlyVisible() and bottom:getHeight() > 0, 'chat is missing')
    assert(not bottom:isDraggable(), 'regular chat must not be draggable')
end

local function login()
    local version = g_game.getFixedClientVersion()
    g_game.setClientVersion(version)
    g_game.setProtocolVersion(g_game.getClientProtocolVersion(version))
    if EnterGame and EnterGame.hide then EnterGame.hide() end
    local file = assert(io.open(record, 'w'))
    file:write('< 100 000F\n< 200000 1D\n')
    file:close()
    g_game.playRecord('zz_viewport.txt')
end

step(function()
    g_minimap.saveOtmm = function() end
    login()
end)
step(function()
    os.remove(record)
    test('simulated session', function() assert(g_game.isOnline()) end)
    options.setOption('dontStretchShrink', false)
    options.setOption('scaleOnlyIntegralMultiples', false)
    options.setOption('showLeftPanel', true)
    options.setOption('showLeftExtraPanel', true)
    options.setOption('showRightExtraPanel', true)
    options.setOption('actionBarShowLeft1', true)
    options.setOption('actionBarShowRight1', true)
    options.setOption('actionBarShowBottom1', true)
    g_window.resize({ width = 1280, height = 800 })
end)

for view = 0, 2 do
    local mode = view
    step(function()
        gi.setupViewMode(mode)
    end)
    step(function()
        test('mode ' .. mode .. ': default streamed dimension', checkRange)
        test('mode ' .. mode .. ': 4K widget stays within streamed dimension', function()
            local size = map:getSize()
            map:setSize({ width = 3840, height = 2000 })
            assert(map:getWidth() == 3840 and map:getHeight() == 2000, 'test geometry did not apply')
            checkRange()
            map:setSize(size)
        end)
        test('mode ' .. mode .. ': zoom out cannot expose unloaded tiles', function()
            assert(map:getMaxZoomOut() == 11, 'unrestricted zoom: ' .. map:getMaxZoomOut())
            assert(not map:zoomOut(), 'zoom should already be at its limit')
            map:setZoom(99)
            assert(map:getZoom() == 11)
            checkRange()
        end)
        map:setZoom(11)
        test('mode ' .. mode .. ': zoom in remains available', function()
            assert(map:zoomIn())
            checkRange()
        end)
        map:setZoom(11)
        test('mode ' .. mode .. ': moving camera retains range', function()
            for _, position in ipairs({ { x = 1000, y = 1000, z = 7 },
                { x = 1001, y = 1000, z = 7 }, { x = 1001, y = 1001, z = 7 } }) do
                g_map.setCentralPosition(position)
                map:setCameraPosition(position)
                checkRange()
            end
        end)
        if mode ~= 2 then test('mode ' .. mode .. ': regular layout with sidebars and action bars', checkRegularLayout) end
        g_window.resize({ width = 1920, height = 600 })
        map:setZoom(11)
    end)
    step(function()
        test('mode ' .. mode .. ': wide window shows side borders, not a zoom', checkWholeViewShown)
        test('mode ' .. mode .. ': borders use the window texture', function()
            local source = map:getImageSource()
            assert(source:find('images/ui/background', 1, true), 'no panel texture around the map: ' .. source)
        end)
        map:setCameraPosition({ x = 1002, y = 1001, z = 7 })
    end)
    step(function()
        test('mode ' .. mode .. ': walking keeps the whole view', checkWholeViewShown)
        g_window.resize({ width = 1600, height = 900 })
    end)
    step(function()
        test('mode ' .. mode .. ': resized window', function()
            checkRange()
            if mode ~= 2 then checkRegularLayout() end
        end)
        g_window.resize({ width = 1280, height = 800 })
    end)
end

step(function()
    test('extended view supports hiding and restoring chat', function()
        console.extendedViewHide(true)
        assert(not bottom:isExplicitlyVisible(), 'chat was not hidden')
        console.extendedViewHide(false)
        assert(bottom:isExplicitlyVisible(), 'chat was not restored')
    end)
    test('extended view does not change the splitter for integral scaling', function()
        options.setOption('scaleOnlyIntegralMultiples', true)
        gi.updateStretchShrink()
        assert(gi.integralExtraMargin == 0, 'extended view incorrectly applies integral margin ' .. gi.integralExtraMargin)
    end)
    options.setOption('scaleOnlyIntegralMultiples', false)
    test('extended view ignores fixed-size map stretching', function()
        local margin = gi.getBottomSplitter():getMarginBottom()
        options.setOption('dontStretchShrink', true)
        gi.updateStretchShrink()
        assert(gi.getBottomSplitter():getMarginBottom() == margin, 'extended splitter moved')
    end)
    options.setOption('dontStretchShrink', false)
    test('transparent chat restores the previous control visibility', function()
        local panel = bottom:getChildById('consolePanel')
        local close = panel:getChildById('closeChannelButton')
        local wasVisible = close:isExplicitlyVisible()
        console.extendedViewHide(true)
        console.extendedViewCanSee(true)
        assert(bottom:isPhantom())
        console.extendedViewCanSee(false)
        console.extendedViewHide(false)
        assert(close:isExplicitlyVisible() == wasVisible, 'close button visibility changed')
        assert(panel:getChildById('consoleContentPanel'):isEnabled())
        assert(not bottom:isPhantom())
    end)
    console.extendedViewHide(true)
    console.extendedViewCanSee(true)
    test('extended transparent chat is phantom', function() assert(bottom:isPhantom()) end)
    gi.setupViewMode(0)
end)
step(function()
    test('returning from extended view restores normal geometry', checkRegularLayout)
    test('returning from transparent chat restores input', function()
        local panel = bottom:getChildById('consolePanel')
        assert(not bottom:isPhantom(), 'chat still ignores interaction')
        assert(panel:getChildById('consoleTabBar'):isExplicitlyVisible(), 'tab bar still hidden')
        assert(panel:getChildById('consoleContentPanel'):isEnabled(), 'content still disabled')
        assert(panel:getChildById('consoleTextEdit'):isExplicitlyVisible(), 'input still hidden')
    end)
    gi.setupViewMode(1)
    gi.setupViewMode(2)
    gi.setupViewMode(0)
end)
step(function()
    test('rapid switching leaves the regular interface complete', checkRegularLayout)
    gi.setupViewMode(2)
end)
step(function()
    console.extendedViewHide(true)
    gi.tryLogout(false)
end)
step(function()
    test('logout with hidden extended chat resets the view', function()
        assert(not g_game.isOnline(), 'still online')
        assert(gi.currentViewMode == 0, 'view did not reset')
    end)
end)

for view = 0, 1 do
    local mode = view
    step(login)
    step(function()
        os.remove(record)
        gi.setupViewMode(mode)
    end)
    step(function()
        test('mode ' .. mode .. ': login after previous logout', function()
            assert(g_game.isOnline())
            checkRange()
            checkRegularLayout()
        end)
    end)
    for _, resizeMode in ipairs({ 'chat', 'both', 'map' }) do
        local kind = resizeMode
        step(function()
            gi.setResizeMode(kind)
            g_window.resize({ width = 1400, height = 850 })
        end)
        step(function()
            test('mode ' .. mode .. ': normal ' .. kind .. ' resize keeps layout', checkRegularLayout)
            g_window.resize({ width = 1280, height = 800 })
        end)
    end
    step(function() gi.tryLogout(false) end)
    step(function()
        test('mode ' .. mode .. ': logout callback succeeds', function()
            assert(not g_game.isOnline())
            assert(gi.currentViewMode == 0)
        end)
    end)
end
step(function()
    g_logger.warning(string.format('LUATEST SUMMARY passed=%d failed=%d', passed, failed))
    g_app.exit()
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
            scheduleEvent(nextStep, 700)
        end
    end
    scheduleEvent(nextStep, 3000)
end
