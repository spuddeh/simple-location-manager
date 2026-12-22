-------------------------------------------------------------------
-- Mod Name: Simple Location Manager
-- Author: Spuddeh
-- Description: Entry point for the Simple Location Manager mod.
-- Mod Version: 1.8.0
-------------------------------------------------------------------

local Logic = require("modules/logic")
local UI = require("modules/ui")
local Utils = require("modules/utils")
local Impex = require("modules/impex")
local Env = require("modules/env")
local Camera = require("modules/camera")
local Loc = require("modules/loc")

-- Load the saved locations and settings
registerForEvent("onInit", function()
    Utils.Info("Initializing...")

    -- Before Logic, because a warning raised during load has to have text to say it in.
    -- The game's own language setting is not readable this early, so this settles on
    -- English and UI.OnOverlayOpen picks up the real language once the game is up.
    Loc.Init(nil)

    -- Codeware is required: weather has no vanilla scripted setter. Everything else
    -- keeps working without it, so this reports rather than stops.
    local codewareVersion = Env.GetCodewareVersion()
    if codewareVersion then
        Utils.Info("Codeware " .. codewareVersion .. " found.")
    else
        Utils.Warn("Codeware not found. Saved weather will be skipped; time of day still applies.")
    end

    -- Initialize Logic (Load Data)
    Logic.Init()

    -- Now that the saved settings are loaded, honour a language the player has pinned.
    Loc.Apply(Logic.settings.language)

    -- Load Presets (Auto-Import)
    Impex.LoadPresets()

    -- Initialize UI
    UI.Init(Logic)

    -- A loaded save brings back the pins it was saved with, whatever this session set since,
    -- so the handle from before the load no longer says which pin is current.
    Observe("PlayerPuppet", "OnGameAttached", function()
        Env.OnWorldAttached()
        Camera.Cancel()
        Logic.InvalidateMappin()
    end)

    Env.Init()

    Utils.Info("Ready.")
end)

-- A map pin outlives this mod's Lua state: reloading CET rebuilds the state with no handle
-- to the pin while the engine keeps it registered. Clearing on shutdown removes it.
registerForEvent("onShutdown", function()
    Logic.ClearMappin()
    Camera.Shutdown()
    Env.Shutdown()
end)

-- Register 'onOverlayOpen'
registerForEvent("onOverlayOpen", function()
    UI.OnOverlayOpen()
end)

-- Register 'onOverlayClose'
registerForEvent("onOverlayClose", function()
    UI.OnOverlayClose()
end)

-- onDraw is on the render path, so it runs whether or not the CET overlay is open.
-- That is why the weather hold ticks here and not from onUpdate, which stops while the
-- overlay is up - which is exactly when a teleport happens.
--
-- Nothing is drawn while no world is loaded: the window reads the game on every frame.
registerForEvent("onDraw", function()
    if not Env.IsWorldReady() then return end
    Logic.Tick()
    Camera.Tick()
    UI.Draw()
end)

-- Register Keybind for Quick Save
registerHotkey("SimpleLocationManager_QuickSave", "Quick Save Location", function()
    if not Env.IsWorldReady() then return end
    Logic.QuickSaveLocation()
end)
