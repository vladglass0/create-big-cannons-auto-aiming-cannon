local rad, sin, cos, exp, log, abs, sqrt, huge = math.rad, math.sin, math.cos, math.exp, math.log, math.abs, math.sqrt, math.huge
local tu = table.unpack

local DRAG = 0.99
local LOG_DRAG = log(DRAG)              -- ln(0.99)
local INV_1_MINUS_DRAG = 1 / (1 - DRAG) -- 100
local AVG_FACTOR = (1 + DRAG) / (2 * (1 - DRAG))

local function horizontalPosAtTick(vx, t)
    return vx * (1 - DRAG ^ t) * AVG_FACTOR
end

local function horizontalTimeForDistance(vx, distance)
    local part = 1 - distance / (vx * AVG_FACTOR) 
    if part <= 0 then return nil end
    return log(part) / LOG_DRAG
end

local function verticalPosAtTime(y0, vy, gravity, t)
    local gTerm = gravity * INV_1_MINUS_DRAG
    local dragT = exp(LOG_DRAG * t)
    return y0 - gTerm * t + (vy + gTerm) * (1 - dragT) * AVG_FACTOR
end

local function evaluatePitch(pitch, speed, length, distance, cannonY, targetY, gravity)
    local pitchRad = rad(pitch)

    local rawVx = cos(pitchRad) * speed
    local rawVy = sin(pitchRad) * speed

    local vx = rawVx * DRAG
    local vy = rawVy * DRAG - gravity

    local halfSumFactor = (1 + DRAG) / 2  -- = 0.995
    local tipX = length * cos(pitchRad) + rawVx * halfSumFactor
    local tipY = cannonY + length * sin(pitchRad) + rawVy * halfSumFactor

    local remaining = distance - tipX
    if vx == 0 or remaining < 0 then return nil end

    local t = horizontalTimeForDistance(vx, remaining)
    if t == nil then return nil end

    local yAtArrival = verticalPosAtTime(tipY, vy, gravity, t)
    local miss = abs(yAtArrival - targetY)

    return miss, t
end


local function findBracket(samples, fromEnd)
    if fromEnd then
        for i = #samples - 1, 1, -1 do
            if samples[i].miss > samples[i + 1].miss then return samples[i + 1] end
        end
        return samples[1]
    else
        for i = 2, #samples do
            if samples[i - 1].miss < samples[i].miss then return samples[i - 1] end
        end
        return samples[#samples]
    end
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

local function solvePitch(cannon, target, speed, length, options)
    options = options or {}
    local minPitch = options.minPitch or -30
    local maxPitch = options.maxPitch or 60
    local gravity  = options.gravity or 0.05
    local step     = options.step or -1
    local bracketHalf = options.bracketHalf or 2
    local tol      = options.tol or 1e-12
    local maxMiss  = options.maxMiss or 0.1

    local dx = cannon.x - target.x
    local dz = cannon.z - target.z
    local distance = sqrt(dx * dx + dz * dz)

    local samples = {}
    for pitch = maxPitch, minPitch, step do
        local miss, t = evaluatePitch(pitch, speed, length, distance, cannon.y, target.y, gravity)
        if miss then
            table.insert(samples, {pitch = pitch, miss = miss, time = t})
        end
    end

    if #samples == 0 then
        return nil
    end

    local lowSample  = findBracket(samples, true)
    local highSample = findBracket(samples, false)

    local function refine(seed)
        local lo = math.max(seed - bracketHalf, minPitch)
        local hi = math.min(seed + bracketHalf, maxPitch)

        local function objective(pitch)
            local miss = evaluatePitch(pitch, speed, length, distance, cannon.y, target.y, gravity)
            return miss or huge
        end

        local best = goldenSectionSearch(objective, lo, hi, tol)
        local miss, t = evaluatePitch(best, speed, length, distance, cannon.y, target.y, gravity)
        if not miss or miss > maxMiss then return nil end
        return best, t
    end

    local lowPitch, lowTime   = refine(lowSample.pitch)
    local highPitch, highTime = refine(highSample.pitch)

    if lowPitch == nil and lowSample.miss <= maxMiss then
        lowPitch, lowTime = lowSample.pitch, lowSample.time
    end
    if highPitch == nil and highSample.miss <= maxMiss then
        highPitch, highTime = highSample.pitch, highSample.time
    end

    if lowPitch and highPitch and lowPitch > highPitch then
        lowPitch, highPitch = highPitch, lowPitch
        lowTime, highTime = highTime, lowTime
    end

    return {
        low = lowPitch,
        high = highPitch,
        time = {
            low = lowTime,
            high = highTime,
        },
    }
end

return solvePitch