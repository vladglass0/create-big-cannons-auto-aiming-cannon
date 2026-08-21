-- this code requires a specific mod "CC:CBC" to run - CurseForge: https://www.curseforge.com/minecraft/mc-mods/cc-cbc
-- this mod gives you possibilities to control your cannons with a computer

-- you can chose what ever option of peripheral finding you want, 
-- the "cannon" is a cannon mount block
local cannon = peripheral.wrap("right")
-- i hope that you can read, the modem is on top
rednet.open("top")

-- imports some vibe coded (through blood and tears) calculation modules (pitch solver and max range solver)
local solvePitch = require("ballistic_solver")
local rangeSolver = require("range_solver")



local CANNON_LENGTH = 30        -- length of the cannons from the pivot point to the very end of the cannon
                                -- case we have a cannon like this
                                -- ====---
                                -- |         (| - cannon mount, here it is attached to the very beggining of the cannon chamber(=))
                                -- the length will be 7 (4 chambers(=), 3 barrels(-))

local GUNPOWDER_CHARGES = 9     -- the number of powder charges
                                -- (each gives 40 m/s of speed, so in my case, with 9 powder charges it will be 360 m/s)
                                -- each big cartrige gives 160 m/s, which is 4 bunpowder charges

local CONTROL_ID = 9            -- id of a computer that sends the fire requests
local LOADING_TIME = 3.6        -- the loading time of your mechanism in seconds (from the redstone pulse to be ready to assemble)
local ENABLE_ENCRYPTION = false -- Optional message authentication.
                                -- If enabled, the key is loaded from encryption.key.
                                -- Otherwise "000" is used.
                                -- as tou may understad, in order for it to work, both files, on this computer and the control computer have to be the SAME

-- the legendary encryption key
local encryptionKey = "000"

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

-- gets the global cannon mount position when the cannon is on a sublevel
-- for it to run you need a separate mod "CC: sable" - CurseForge: https://www.curseforge.com/minecraft/mc-mods/cc-sable
-- it gives a lot of possibilities for getting sublevels position, orientation and so on
local function getCannonPosition()
    local cannonInfo = cannon.getInfo()

    local x = cannonInfo.x
    local y = cannonInfo.y
    local z = cannonInfo.z

    -- if NOT on a sublevel returns the global position of the cannon mount + globalOffset
    if not sublevel.isInPlotGrid() then
        return{x=x + 0.5,y=y + 2.5,z=z + 0.5}
    end

    local cannonPos = vector.new(x, y, z)

    local pose = sublevel.getLogicalPose()

    local orientation = pose.orientation
    local globalCenterPos = pose.position
    local localCentreOfRotation = sublevel.getCenterOfMass()
    

    local a = cannonPos - localCentreOfRotation

    local function rotateVector(q, v)
        local u = q.v      -- axis part (x,y,z)
        local w = q.a      -- scalar part

        local uv = u:cross(v)
        local uuv = u:cross(uv)

        return v + uv * (2 * w) + uuv * 2
    end

    
    local globalOffset = rotateVector(orientation, a)
    local globalCannonPos = globalOffset + globalCenterPos

    return {x=globalCannonPos.x + 0.5,y=globalCannonPos.y + 2.5,z=globalCannonPos.z + 0.5}
end

-- gets the global orientation of the cannon when on the sublevel
-- for it to run you need a separate mod "CC: sable" - https://www.curseforge.com/minecraft/mc-mods/cc-sable
local function getCannonOrientation()
    if not sublevel.isInPlotGrid() then
        return{pitch = 0, yaw = 0}
    end
    local pitch, yaw = sublevel.getLogicalPose().orientation:toEuler()

    return {pitch = math.deg(pitch), yaw = math.deg(yaw)}
end

-- outputs a beautiful range infos of the cannon on a flat range (from y to y heights(from 65 to 65 for example))
local function displayMaxRange()
    local speed = GUNPOWDER_CHARGES * 40 / 20 * 0.99
    local length = CANNON_LENGTH
    local cannonY = 63

    local result = rangeSolver.calculateRangeForHeightDiff(speed, length, -40, {
        cannonY = cannonY,
        gravity = 0.05,
        amin = -30,
        amax = 60,
    })

    print("Max range:", result.maxRange)
    print("with pitch", result.maxPitch)
    print("Min range:", result.minRange)
    print("with pitch", result.minPitch)
end

-- finds the yaw angle
local function solveYaw(cannon, target)
    return math.deg(math.atan(
        target.z - cannon.z,
        target.x - cannon.x
    ))
end


-- normalizes angle, so the part of rotation finding of the cannon works properly
local function normalizeAngle(a)
    while a > 180 do
        a = a - 360
    end

    while a < -180 do
        a = a + 360
    end

    return a
end


-- launches a fireing sequence, takes the pre-calculated yaw and pitch and 
-- 1. sends a redstone signal that HAS to activate loading system that you have
-- 2. waits till it is loaded, it means, that LOADING_TIME HAS to be higher than the whole loading mechenism takes
--      (from redstone pulse to fully stable, so you can surely assemble it)
-- 3. fires the cannon and disassenbles it
-- 4. some feedback is never bad
-- this function is designed so, that you can call it repeatedly and
local function fire(yaw, pitch)
    redstone.setOutput("bottom", true) 
    sleep(0.15)
    redstone.setOutput("bottom", false)
    
    sleep(LOADING_TIME)

    cannon.setComputerControl(true)
    cannon.assemble(true)

    cannon.setTargetAngles(yaw, pitch)

    -- waits for cannon to rotate, belive me, 0.0001 error is enough, cuz the mod it self has no more accuracy
    while true do
        local info = cannon.getInfo()
        if math.abs(info.yaw - info.targetYaw) < 0.00001 and math.abs(info.pitch - info.targetPitch) < 0.00001 then
            print("baka")   -- i dont want to remove it )))
            break
        end
    end
    sleep(0.1)  -- just to be sure, are you in a rush to get somewhere? I'm not.

    cannon.fire(true)
    cannon.fire(false)
    cannon.assemble(false)

    -- some feedback
    local info = cannon.getInfo()
    print("pitch: " .. info.targetPitch .. " yaw: " .. info.targetYaw)
    print("fired successfuly!")

    cannon.setComputerControl(false)
end

-- what do you think it does?

displayMaxRange()

while true do
    ::continue::
    local id, Tcoords = rednet.receive("coords" .. encryptionKey)
    local cannonCoords = getCannonPosition()
    local cannonOrientation = getCannonOrientation()

    -- case you entered coordinates unproperely
    if not (Tcoords.x and Tcoords.y and Tcoords.z) then
        rednet.send(CONTROL_ID, "wrong input", "pitchChoice" .. encryptionKey)
        goto continue
    end

    -- some calculation methods calls
    local yaw = solveYaw(cannonCoords, Tcoords) - 90
    
    local pitches = solvePitch(
        cannonCoords,
        Tcoords,
        GUNPOWDER_CHARGES * 2,
        CANNON_LENGTH - 1
    )

    
    -- sends the request to the controler to chose a pitch
    rednet.send(CONTROL_ID, pitches, "pitchChoice" .. encryptionKey)
    local id, msg = rednet.receive("pitchChosen" .. encryptionKey)

    local pitch = msg.pitch
    local numOfShots = msg.numOfShots

    -- in case, when low AND high pitches are imposible stops the procedure
    if pitch == "continue" then
        print("unable to shoot")
        goto continue
    end
    
    yaw = normalizeAngle(yaw + cannonOrientation.yaw)
    pitch = pitch + cannonOrientation.pitch

    for i = 1, numOfShots do
        -- fires the cannon
        fire(yaw, pitch)
        -- sends message to the sender so it can beautifully show you a timer
        rednet.send(CONTROL_ID, true, "roundShot" .. encryptionKey)
    end
end

-- i dont have bad english - you just cant understad writings of a genius