local text, dim, frost, back, rule = 'E9DED8', 'A1887B', 'D0C088', '40342E', '6A564C'
local bar = mp.create_osd_overlay('ass-events')
local probe = mp.create_osd_overlay('ass-events')
probe.compute_bounds, probe.hidden = true, true

local shown, inside, held, seen = false, false, false, false
local size, cell, line, items = 0, 0, nil, {}
local mouse = { x = 0, y = 0 }
local hide, tick

local function get(name, default)
    return mp.get_property_native(name, default)
end

local function zoom()
    return get('display-hidpi-scale', 1) / 1.2
end

local function high()
    return math.floor(36 * zoom())
end

local function clock(s, long)
    s = math.max(0, math.floor(s or 0))
    local rest = string.format('%02d:%02d', math.floor(s / 60) % 60, s % 60)
    return long and string.format('%d:%s', math.floor(s / 3600), rest) or rest
end

local function font(fs)
    return string.format('\\fnGeist Mono\\fs%d\\bord0\\shad0', fs)
end

local function measure(fs, d)
    if fs == size then return end
    probe.res_x, probe.res_y = d.w, d.h
    probe.data = '{\\an7\\pos(0,0)' .. font(fs) .. '}' .. ('0'):rep(50)
    local box = probe:update()
    if box and box.x1 then size, cell = fs, (box.x1 - box.x0) / 50 end
end

local function rect(x0, y0, x1, y1, color)
    return string.format('{\\an7\\pos(0,0)\\bord0\\shad0\\1c&H%s&\\p1}m %d %d l %d %d %d %d %d %d',
        color, x0, y0, x1, y0, x1, y1, x0, y1)
end

local function tracks(kind)
    local count, current = 0, 0
    for _, t in ipairs(get('track-list', {})) do
        if t.type == kind then
            count = count + 1
            if t.selected and (t['main-selection'] or 0) == 0 then current = count end
        end
    end
    return count, current
end

local function draw()
    local d = get('osd-dimensions')
    if not shown or not d or d.w == 0 or get('idle-active') then
        bar:remove()
        return
    end
    local scale = zoom()
    local fs, tall, pad = math.floor(20 * scale), high(), math.floor(14 * scale)
    measure(fs, d)
    if cell == 0 then return end
    local top, mid = d.h - tall, d.h - tall / 2
    local out = { rect(0, top, d.w, d.h, back) }
    items = {}

    local function put(x, label, color, action)
        local x1 = x + #label * cell
        local over = action and mouse.y >= top and mouse.x >= x - pad / 2 and mouse.x < x1 + pad / 2
        out[#out + 1] = string.format('{\\an4\\pos(%d,%d)%s\\1c&H%s&}%s', x, mid, font(fs), over and frost or color, label)
        if action then items[#items + 1] = { x - pad / 2, x1 + pad / 2, action } end
        return x1 + pad
    end

    local paused = get('pause')
    local x = put(pad, paused and 'play' or 'stop', text, 'cycle pause')
    if get('playlist-count', 1) > 1 then
        x = put(x, '<', dim, 'playlist-prev')
        x = put(x, '>', dim, 'playlist-next')
    end
    local length, at = get('duration', 0), get('time-pos', 0)
    local long = length >= 3600
    x = put(x, clock(at, long), text)

    local right = { { 'vol ' .. math.floor(get('volume', 100) + 0.5), get('mute') and dim or text, 'cycle mute' } }
    local subs, sub = tracks('sub')
    if subs > 0 then table.insert(right, 1, { 'sub ' .. sub .. '/' .. subs, sub > 0 and text or dim, 'cycle sub' }) end
    local audios, audio = tracks('audio')
    if audios > 1 then table.insert(right, 1, { 'audio ' .. audio .. '/' .. audios, text, 'cycle audio' }) end
    table.insert(right, 1, { clock(length, long), dim })
    local wide = -pad
    for _, r in ipairs(right) do wide = wide + #r[1] * cell + pad end
    local rx = d.w - pad - wide
    local x1 = rx - pad
    for _, r in ipairs(right) do rx = put(rx, r[1], r[2], r[3]) end

    line = nil
    if x1 - x > 4 * pad and length > 0 then
        line = { x, x1, length }
        local t = math.max(1, math.floor(scale))
        local to = x + (x1 - x) * math.min(1, at / length)
        out[#out + 1] = rect(x, mid - t, x1, mid + t, rule)
        out[#out + 1] = rect(x, mid - t, to, mid + t, frost)
    end
    bar.res_x, bar.res_y, bar.data = d.w, d.h, table.concat(out, '\n')
    bar:update()
end

local function seek(flags)
    if not line then return end
    local at = (mouse.x - line[1]) / (line[2] - line[1])
    mp.commandv('seek', math.max(0, math.min(1, at)) * line[3], 'absolute+' .. flags)
end

local function press()
    for _, i in ipairs(items) do
        if mouse.x >= i[1] and mouse.x < i[2] then
            mp.command('no-osd ' .. i[3])
            return
        end
    end
    if line and mouse.x >= line[1] and mouse.x <= line[2] then
        held = true
        seek('keyframes')
    end
end

local function release()
    if not held then return end
    held = false
    seek('exact')
end

local function catch(on, d)
    if on then mp.set_mouse_area(0, d.h - high(), d.w, d.h, 'bar') end
    if on == inside then return end
    inside = on
    if on then mp.enable_key_bindings('bar') else mp.disable_key_bindings('bar') end
end

local function show(on)
    shown = on
    if on then tick:resume() else
        tick:kill()
        catch(false)
    end
    draw()
end

mp.set_key_bindings({
    { 'mbtn_left', false, press, release },
    { 'mbtn_left_dbl', 'ignore' },
}, 'bar', 'force')

tick = mp.add_periodic_timer(0.25, draw)
tick:kill()
hide = mp.add_timeout(1, function()
    if held or inside then hide:resume() else show(false) end
end)
hide:kill()

mp.observe_property('mouse-pos', 'native', function(_, pos)
    if not pos then return end
    if not pos.hover and not held then
        seen = false
        hide:kill()
        show(false)
        return
    end
    if pos.x == mouse.x and pos.y == mouse.y then return end
    mouse = pos
    if not seen then
        seen = true
        return
    end
    if held then seek('keyframes') end
    local d = get('osd-dimensions')
    catch(held or pos.y >= d.h - high(), d)
    hide:kill()
    hide:resume()
    if not shown then show(true) else draw() end
end)

for _, name in ipairs({ 'pause', 'volume', 'mute', 'track-list', 'osd-dimensions' }) do
    mp.observe_property(name, 'native', function() if shown then draw() end end)
end
