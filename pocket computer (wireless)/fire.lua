peripheral.find("modem", rednet.open)

local MULTY_FIRE = true         -- if enabled will ask the number of shots that you want to make
                                -- Otherwise will automaticaly send a fire request with the number of shots 1
local CANNON_ID = 10            -- id of a computer controling cannon
local ENABLE_ENCRYPTION = false  -- Optional message authentication.
                                -- if enabled, the key is loaded from encryption.key.
                                -- Otherwise "000" is used.
local TIMEOUT_TIME = 20         -- time, whitch the controller will wait for response from the cannon computer
                                -- it HAS to be more than the whole fireing cycle(it depends on your rotation speed of the cannon mount)

-- the legendary encryption key
local encryptionKey = "000"

-- here is a beautiful timer to the hit
local function displayTimeToHit(time)
    local id, msg = rednet.receive("roundShot" .. encryptionKey, TIMEOUT_TIME)
    if not msg then
        print("time out")
        return
    end

    local start = os.clock()

    local x, y = term.getCursorPos()
    while true do
        local elapsed = os.clock() - start
        local remaining = time - elapsed

        if remaining <= 0 then
            break
        end

        term.setCursorPos(x, y)
        term.clearLine()
        term.write("time to hit: " .. string.format("%.2f", remaining))

        sleep(0.05)
    end
    print("")
end

local function awaitForAllShotsResponse(numOfShots)
    local shotsToFire = numOfShots
    
    while shotsToFire > 0 do
        local id, msg = rednet.receive("roundShot" .. encryptionKey, TIMEOUT_TIME)
        if not msg then
            print("time out")
            return
        end
        shotsToFire = shotsToFire - 1
        print(numOfShots - shotsToFire,"/",numOfShots,"shots fired")
    end
    
end

if ENABLE_ENCRYPTION then
    if fs.exists("encryption.key") then
        local file = fs.open("encryption.key", "r")
        encryptionKey = file.readAll()
        file.close()

        encryptionKey = encryptionKey:gsub("%s+", "")
    else
        error("Encryption key file not found: encryption.key")
    end
end

-- unwraps numbers when you write womething like (fire 1 2 3){x=1,y=2,z=3}
local args = {...}

local x = tonumber(args[1])
local y = tonumber(args[2])
local z = tonumber(args[3])

print("X:", x)
print("Y:", y)
print("Z:", z)


rednet.send(CANNON_ID, {
            x = x,
            y = y,
            z = z
        }, "coords" .. encryptionKey)
local id, msg = rednet.receive("pitchChoice" .. encryptionKey, TIMEOUT_TIME)
-- will happen if the cannon computer is unavailable or, for example if encryption keys dont match
if not msg then
    print("time out")
    return
end

-- feedback about wrong inputed coordinates
if msg == "wrong input" then
    print("wrong input (coordinates)")
else
    ::choice::
    --yes
    local pitches = msg
    print("select pitch \n(1 - low, 2 - high)")
    print("==========================")
    if pitches.low then
        print("low pitch: " .. string.format("%.2f", pitches.low))
        print("time: " .. string.format("%.2f", pitches.time.low / 20) .. " s")
    else
        print("no low pitch")
    end
    
    print("==========================")

    if pitches.high then
        print("high pitch: " .. string.format("%.2f", pitches.high))
        print("time: " .. string.format("%.2f", pitches.time.high / 20) .. " s")
    else
        print("no high pitch")
    end

    print("==========================")

    if not (pitches.high or pitches.low) then
        rednet.send(CANNON_ID, "continue", "pitchChosen" .. encryptionKey)
        return
    end

    local answer = tonumber(read())

    if answer ~= 1 and answer ~= 2 then
        print("wrong input")
        goto choice
    else
        local pitch
        local time

        if answer == 1 then
            pitch = pitches.low
            time = pitches.time.low / 20
        elseif  answer == 2 then
            pitch = pitches.high
            time = pitches.time.high / 20
        else
            pitch = 0
        end

        local numOfShots = 1
        if MULTY_FIRE then
            print("select the number of shots:")
            numOfShots = tonumber(read())
        end

        rednet.send(CANNON_ID, {pitch=pitch,numOfShots=numOfShots}, "pitchChosen" .. encryptionKey)
        
        
        if not MULTY_FIRE then
            displayTimeToHit(time)
        else    
            awaitForAllShotsResponse(numOfShots)
        end
        
    end
end

