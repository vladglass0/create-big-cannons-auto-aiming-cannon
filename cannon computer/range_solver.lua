local rad, sin, cos, exp, log, abs, sqrt, huge = math.rad, math.sin, math.cos, math.exp, math.log, math.abs, math.sqrt, math.huge

local DRAG = 0.99
local LOG_DRAG = log(DRAG)
local INV_1_MINUS_DRAG = 1 / (1 - DRAG)        -- 100
local AVG_FACTOR = (1 + DRAG) / (2 * (1 - DRAG)) -- 99.5


local function horizontalPosAtTick(vx, t)
    return vx * (1 - DRAG ^ t) * AVG_FACTOR
end


local function verticalPosAtTime(y0, vy, gravity, t)
    local gTerm = gravity * INV_1_MINUS_DRAG
    local dragT = exp(LOG_DRAG * t)
    return y0 - gTerm * t + (vy + gTerm) * (1 - dragT) * AVG_FACTOR
end


local function spawnState(pitch, speed, length, cannonY, gravity)
    local pitchRad = rad(pitch)
    local rawVx = cos(pitchRad) * speed
    local rawVy = sin(pitchRad) * speed
    local vx = rawVx * DRAG
    local vy = rawVy * DRAG - gravity
    local half = (1 + DRAG) / 2
    local tipX = length * cos(pitchRad) + rawVx * half
    local tipY = cannonY + length * sin(pitchRad) + rawVy * half
    return tipX, tipY, vx, vy
end


local function findCrossingTime(tipY, vy, gravity, targetY)
    if abs(tipY - targetY) < 1e-12 then return 0 end

    local gTerm = gravity * INV_1_MINUS_DRAG
    local tApex = 0
    if vy > 0 then
        local ratio = gTerm / (vy + gTerm)
        if ratio > 0 and ratio < 1 then
            tApex = log(ratio) / LOG_DRAG
        end
    end

    local function f(t) return verticalPosAtTime(tipY, vy, gravity, t) - targetY end

    local goingUp = targetY > tipY
    local lo, hi

    if goingUp then
        if f(tApex) < 0 then return nil end
        lo, hi = 0, tApex
    else
        lo = tApex
        hi = tApex + 1
        local tries = 0
        while f(hi) > 0 and tries < 200 do
            hi = hi * 2
            tries = tries + 1
        end
        if f(hi) > 0 then return nil end
    end

    for _ = 1, 200 do
        local mid = (lo + hi) / 2
        local fm = f(mid)
        if goingUp then
            if fm > 0 then hi = mid else lo = mid end 
        else
            if fm > 0 then lo = mid else hi = mid end 
        end
    end

    return (lo + hi) / 2
end

local function rangeForPitch(pitch, speed, length, cannonY, gravity, targetY)
    local tipX, tipY, vx, vy = spawnState(pitch, speed, length, cannonY, gravity)
    local t = findCrossingTime(tipY, vy, gravity, targetY)
    if t == nil then return nil end
    return tipX + horizontalPosAtTick(vx, t), t
end

local PHI = (sqrt(5) - 1) / 2
local function goldenSectionSearch(f, a, b, tol)
    tol = tol or 1e-9
    local c, d = b - PHI * (b - a), a + PHI * (b - a)
    local fc, fd = f(c), f(d)
    while (b - a) > tol do
        if fc < fd then
            b, d, fd = d, c, fc
            c = b - PHI * (b - a)
            fc = f(c)
        else
            a, c, fc = c, d, fd
            d = a + PHI * (b - a)
            fd = f(d)
        end
    end
    return (a + b) / 2
end

local function calculateRangeForHeightDiff(speed, length, dh, options)
    options = options or {}
    local amin = options.amin or -30
    local amax = options.amax or 60
    local gravity = options.gravity or 0.05
    local coarseStep = options.coarseStep or 0.5
    local cannonY = options.cannonY or 0
    local targetY = cannonY + dh


    local samples = {}
    local pitch = amin
    while pitch <= amax do
        local r = rangeForPitch(pitch, speed, length, cannonY, gravity, targetY)
        if r then table.insert(samples, {pitch = pitch, range = r}) end
        pitch = pitch + coarseStep
    end

    do
        local r = rangeForPitch(amax, speed, length, cannonY, gravity, targetY)
        if r then table.insert(samples, {pitch = amax, range = r}) end
    end

    if #samples == 0 then
        return {maxRange = nil, maxPitch = nil, minRange = nil, minPitch = nil}
    end

    local bestMax, bestMin = samples[1], samples[1]
    for _, s in ipairs(samples) do
        if s.range > bestMax.range then bestMax = s end
        if s.range < bestMin.range then bestMin = s end
    end

    local function objective(p)
        local r = rangeForPitch(p, speed, length, cannonY, gravity, targetY)
        return r
    end

    local function refineMax(seed)
        local lo = math.max(seed - coarseStep, amin)
        local hi = math.min(seed + coarseStep, amax)
        local function negObj(p)
            local r = objective(p)
            return r and -r or huge
        end
        local best = goldenSectionSearch(negObj, lo, hi, 1e-10)
        local r = objective(best)
        return r and best or nil, r
    end

    local function refineMin(seed)
        local lo = math.max(seed - coarseStep, amin)
        local hi = math.min(seed + coarseStep, amax)
        local function posObj(p)
            local r = objective(p)
            return r or huge
        end
        local best = goldenSectionSearch(posObj, lo, hi, 1e-10)
        local r = objective(best)
        return r and best or nil, r
    end

    local maxPitch, maxRange = refineMax(bestMax.pitch)
    local minPitch, minRange = refineMin(bestMin.pitch)

    if maxPitch == nil then maxPitch, maxRange = bestMax.pitch, bestMax.range end
    if minPitch == nil then minPitch, minRange = bestMin.pitch, bestMin.range end

    return {
        maxRange = maxRange, maxPitch = maxPitch,
        minRange = minRange, minPitch = minPitch,
    }
end

return {
    calculateRangeForHeightDiff = calculateRangeForHeightDiff,
    rangeForPitch = rangeForPitch,
    findCrossingTime = findCrossingTime,
}