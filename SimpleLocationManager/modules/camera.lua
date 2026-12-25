-------------------------------------------------------------------
-- Mod Name: Simple Location Manager
-- Author: Spuddeh
-- Description: Reads and restores how far up or down V is looking.
-- Mod Version: 1.9.1
-------------------------------------------------------------------

local Env = require("modules/env")
local Utils = require("modules/utils")

local Camera = {}

-- A teleport sets V's position and heading but not the camera's pitch, and
-- gameFPPCameraComponent has no pitch setter. Closing its pitch limits onto an angle moves
-- the view there, and it stays there once the limits are put back.
local LOCK_MARGIN = 0.01
local HOLD_SECONDS = 0.3
local HOLD_LIMIT_SECONDS = 2.0
local ARRIVE_LIMIT_SECONDS = 20.0
local ARRIVE_DISTANCE_SQ = 9.0
local TOLERANCE = 0.1

-- { pos, pitch, started, lockedAt, min, max } while a view is being restored.
local pending = nil

--- Whether the view on screen is V's own eyes on foot. A vehicle and Photo Mode each have
--- their own camera, whose angle means nothing to the first-person one.
---@param player userdata
---@return boolean
local function IsFirstPersonOnFoot(player)
    if IsDefined(player:GetMountedVehicle()) then return false end

    local defs = Game.GetAllBlackboardDefs()
    local photoMode = Game.GetBlackboardSystem():Get(defs.PhotoMode)
    return not (photoMode and photoMode:GetBool(defs.PhotoMode.IsActive))
end

local function ReadPitch()
    local forward = Game.GetCameraSystem():GetActiveCameraForward()
    return math.deg(math.asin(math.max(-1, math.min(1, forward.z))))
end

local function Release()
    if pending and pending.lockedAt then
        local player = Game.GetPlayer()
        local fpp = player and player:GetFPPCameraComponent()
        if fpp then
            fpp.pitchMin, fpp.pitchMax = pending.min, pending.max
        end
    end
    pending = nil
end

--- The view's pitch in degrees, negative looking down.
---@return number|nil pitch nil when the view is not V's own
function Camera.GetPitch()
    if not Env.IsWorldReady() then return nil end

    local player = Game.GetPlayer()
    if not player or not IsFirstPersonOnFoot(player) then return nil end
    return ReadPitch()
end

--- Restore a pitch once V has arrived at a position. Replaces any restore still running.
---@param pos table { x, y, z }
---@param pitch number|nil nil leaves the view alone
function Camera.RestoreAt(pos, pitch)
    if not Env.IsWorldReady() then return end
    Release()
    if type(pitch) ~= "number" then return end
    pending = { pos = pos, pitch = pitch, started = os.clock() }
end

--- Run the restore. Called every rendered frame; does nothing when none is pending.
function Camera.Tick()
    if not pending then return end

    local now = os.clock()
    local player = Game.GetPlayer()
    if not player then return end

    if not pending.lockedAt then
        if now - pending.started > ARRIVE_LIMIT_SECONDS then
            pending = nil
            return
        end

        local at = player:GetWorldPosition()
        local dx, dy, dz = at.x - pending.pos.x, at.y - pending.pos.y, at.z - pending.pos.z
        if dx * dx + dy * dy + dz * dz > ARRIVE_DISTANCE_SQ then return end

        local fpp = player:GetFPPCameraComponent()
        if not fpp or not IsFirstPersonOnFoot(player) then
            pending = nil
            return
        end

        pending.min, pending.max = fpp.pitchMin, fpp.pitchMax
        fpp.pitchMin, fpp.pitchMax = pending.pitch - LOCK_MARGIN, pending.pitch + LOCK_MARGIN
        pending.lockedAt = now
        return
    end

    local held = now - pending.lockedAt
    if held < HOLD_SECONDS then return end

    local actual = ReadPitch()
    local reached = math.abs(actual - pending.pitch) <= TOLERANCE
    if reached or held >= HOLD_LIMIT_SECONDS then
        Utils.Debug(string.format("Camera pitch: wanted %.2f, got %.2f.", pending.pitch, actual))
        Release()
    end
end

--- Forget a restore that a world unload interrupted: its camera no longer exists.
function Camera.Cancel()
    pending = nil
end

--- Put the pitch limits back before this Lua state goes, or V could not look up or down.
function Camera.Shutdown()
    if Env.IsWorldReady() then Release() end
end

return Camera
