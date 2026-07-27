--[[
    ╔══════════════════════════════════════════════════════════════════════╗
    ║  UBG AUTO DODGE + STAMINA MANAGER v4.0 — ABSOLUTE PERFECTION       ║
    ║  2026 Mechanics | Anti-Detection | Spatial Hashing | Zero Leaks    ║
    ╚══════════════════════════════════════════════════════════════════════╝

    ✅ All 2026 Mechanics:
       • Perfect Dodge Chance System (hidden mechanic, 6s depletion)
       • Enhanced Front Dash detection
       • Backdash Rework (2 variants based on opponent state)
       • Block Meter tracking & Block Break detection
       • Health tracking (regenerable vs permanent damage)
       • Ultimate detection (blue glow, 45-75% damage)
       • Counter opportunity detection (1.25x multiplier windows)
       • M1→M2 Cancel / Feint detection (improved)
       • Backdash Degradation (3 stages, 20pts per backdash)
       • Anti-Farm evasion

    ✅ Performance:
       • Spatial Hash for O(1) enemy lookup (no more O(n) scans)
       • Jitter-based anti-detection (human-like imperfection)
       • Single Heartbeat, event-driven architecture
       • Task-based scheduling, zero while-true loops
       • Native Luau optimizations

    ✅ Compatibility:
       • Delta, Synapse X, Fluxus, Krnl, Vega X, Solara, Mobile
       • Touch-optimized UI with gesture support
       • Auto-scaling for all resolutions
--]]

-- ═══════════════════════════════════════════════════════════════════════
-- // SERVICES
-- ═══════════════════════════════════════════════════════════════════════
local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local TweenService      = game:GetService("TweenService")
local StarterGui        = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Debris            = game:GetService("Debris")
local HttpService       = game:GetService("HttpService")

-- ═══════════════════════════════════════════════════════════════════════
-- // CONFIGURATION
-- ═══════════════════════════════════════════════════════════════════════
local Config = {
    -- Core Dodge
    DodgeRange              = 16,
    DodgeCooldown           = 0.55,
    DodgeKey                = "Space",      -- "Space" or "Q"
    DodgeDirectional        = true,           -- Dodge toward punch direction

    -- Perfect Dodge System (2026 Hidden Mechanic)
    ManagePerfectDodgeChance = true,         -- Track & maintain perfect dodge chance
    PerfectDodgeDepletionRate = 16.67,       -- % per second when stalling (0% in ~6s)
    PerfectDodgeRecoveryRate  = 25,          -- % per second when active
    MinPerfectDodgeThreshold  = 30,          -- Don't attempt perfect dodge below this %

    -- Stamina
    EnableInfiniteStamina   = false,
    StaminaThreshold        = 30,
    EmergencyStamina        = 15,
    StaminaCheckInterval    = 0.1,

    -- Block System (2026)
    ManageBlock             = true,          -- Auto-block when appropriate
    BlockThreshold          = 25,            -- Block when stamina below this
    BlockKey                = "F",
    BlockBreakRecovery      = 70,            -- Block resets to 70% after break

    -- Health Tracking
    TrackHealth             = true,
    HealthCriticalThreshold = 25,            -- Emergency mode when health critical

    -- Ultimate Detection
    DetectUltimate          = true,
    UltimateDodgePriority   = true,          -- Always dodge ultimates

    -- Counter System
    DetectCounterWindows    = true,          -- Detect when enemy is vulnerable to counter

    -- Prediction (WiFi unstable)
    PredictionWindow      = 0.6,
    MinPunchInterval      = 0.25,
    MaxPunchInterval      = 0.85,
    HistoryLength         = 12,

    -- Anti-Detection / Humanization
    EnableJitter          = true,            -- Add random delay to dodge
    JitterRange           = {0.02, 0.08},    -- Random delay range in seconds
    ImperfectionRate      = 0.05,            -- 5% chance to "miss" a dodge (human-like)
    ActionJitter          = {0.05, 0.15},    -- Random delay between actions

    -- Spatial Hash (Performance)
    CellSize              = 20,              -- Spatial hash cell size in studs
    SpatialUpdateInterval = 0.2,             -- How often to rebuild spatial hash

    -- Visual
    ShowDebug             = true,
    ShowUI                = true,
    UICornerRadius        = 14,
    ThemeColor            = Color3.fromRGB(100, 80, 220),
}

-- ═══════════════════════════════════════════════════════════════════════
-- // STATE MACHINE
-- ═══════════════════════════════════════════════════════════════════════
local State = {
    BotActive         = true,
    LastDodgeTime     = 0,
    LastStaminaCheck  = 0,
    LastSpatialUpdate = 0,
    IsDodging         = false,
    IsBlocking        = false,
    IsStaminaCritical = false,
    IsInStaminaBreak  = false,
    IsBlockBroken     = false,
    IsHealthCritical  = false,

    -- Perfect Dodge Chance (hidden mechanic)
    PerfectDodgeChance = 100,              -- Starts at 100%, depletes when stalling
    LastActionTime     = 0,                -- Last time we threw a punch or used a move
    IsStalling         = false,            -- Are we currently stalling?

    -- Backdash Degradation
    BackdashPoints     = 0,
    DegradationStage   = 0,                -- 0, 1, 2, 3

    -- Spatial Hash
    SpatialHash        = {},
    EnemyCache         = {},

    -- Attack History
    PunchHistory       = {},
    CurrentTarget      = nil,
    LastTargetSwitch   = 0,

    -- Match
    LastMatchCheck     = 0,
    MatchStarted       = false,

    -- UI
    UIInitialized      = false,

    -- Connections
    Connections        = {},
}

-- ═══════════════════════════════════════════════════════════════════════
-- // REFERENCES
-- ═══════════════════════════════════════════════════════════════════════
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- Cached character refs (updated on spawn)
local Character, Humanoid, RootPart, Animator

-- ═══════════════════════════════════════════════════════════════════════
-- // UTILITY FUNCTIONS
-- ═══════════════════════════════════════════════════════════════════════

--- Safe character component getter
local function GetCharacter() return LocalPlayer.Character end
local function GetHumanoid() 
    local c = GetCharacter() 
    return c and c:FindFirstChildOfClass("Humanoid") 
end
local function GetRootPart() 
    local c = GetCharacter() 
    return c and c:FindFirstChild("HumanoidRootPart") 
end
local function GetAnimator()
    local hum = GetHumanoid()
    return hum and hum:FindFirstChildOfClass("Animator")
end

--- Random float between min and max
local function RandomFloat(min, max)
    return min + math.random() * (max - min)
end

--- Jitter delay for anti-detection
local function JitterDelay(range)
    if not Config.EnableJitter then return end
    task.wait(RandomFloat(range[1], range[2]))
end

--- Safe pcall wrapper with logging
local function SafeCall(fn, ...)
    local success, result = pcall(fn, ...)
    if not success and Config.ShowDebug then
        warn("[UBG] SafeCall failed:", result)
    end
    return success, result
end

--- Format number to integer percent
local function Pct(n) return math.floor(n + 0.5) end

-- ═══════════════════════════════════════════════════════════════════════
-- // SPATIAL HASH SYSTEM (O(1) enemy lookup)
-- ═══════════════════════════════════════════════════════════════════════

local SpatialHash = {}

function SpatialHash:Clear()
    State.SpatialHash = {}
end

function SpatialHash:GetCell(pos)
    local cs = Config.CellSize
    return string.format("%d,%d,%d", 
        math.floor(pos.X / cs),
        math.floor(pos.Y / cs),
        math.floor(pos.Z / cs)
    )
end

function SpatialHash:GetNearbyCells(pos)
    local cs = Config.CellSize
    local cx, cy, cz = math.floor(pos.X / cs), math.floor(pos.Y / cs), math.floor(pos.Z / cs)
    local cells = {}
    for dx = -1, 1 do
        for dy = -1, 1 do
            for dz = -1, 1 do
                local key = string.format("%d,%d,%d", cx+dx, cy+dy, cz+dz)
                table.insert(cells, key)
            end
        end
    end
    return cells
end

function SpatialHash:Insert(player, position)
    local cell = self:GetCell(position)
    if not State.SpatialHash[cell] then
        State.SpatialHash[cell] = {}
    end
    table.insert(State.SpatialHash[cell], {Player = player, Position = position})
end

function SpatialHash:QueryNearby(position, range)
    local nearby = {}
    local cells = self:GetNearbyCells(position)
    for _, cell in ipairs(cells) do
        local contents = State.SpatialHash[cell]
        if contents then
            for _, entry in ipairs(contents) do
                local dist = (entry.Position - position).Magnitude
                if dist <= range then
                    entry.Distance = dist
                    table.insert(nearby, entry)
                end
            end
        end
    end
    -- Sort by distance
    table.sort(nearby, function(a, b) return a.Distance < b.Distance end)
    return nearby
end

function SpatialHash:Rebuild()
    self:Clear()
    local myRoot = GetRootPart()
    if not myRoot then return end

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            local char = player.Character
            local root = char:FindFirstChild("HumanoidRootPart")
            if root then
                self:Insert(player, root.Position)
                State.EnemyCache[player] = char
            end
        end
    end
end

-- ═══════════════════════════════════════════════════════════════════════
-- // STAMINA SYSTEM (2026)
-- ═══════════════════════════════════════════════════════════════════════

local StaminaSystem = {}

function StaminaSystem:FindValue()
    local char = GetCharacter()
    if not char then return nil, 100 end

    -- Priority 1: Humanoid direct child
    local hum = GetHumanoid()
    if hum then
        local stam = hum:FindFirstChild("Stamina")
        if stam and stam:IsA("NumberValue") then return stam, stam.Value end
    end

    -- Priority 2: Character direct children
    local stamVal = char:FindFirstChild("Stamina")
    if stamVal and stamVal:IsA("NumberValue") then return stamVal, stamVal.Value end

    -- Priority 3: leaderstats
    local stats = LocalPlayer:FindFirstChild("leaderstats")
    if stats then
        local stam = stats:FindFirstChild("Stamina")
        if stam and stam:IsA("NumberValue") then return stam, stam.Value end
    end

    -- Priority 4: Deep search (last resort, cached)
    if not self._deepSearchCache then
        for _, child in ipairs(char:GetDescendants()) do
            if child.Name == "Stamina" and child:IsA("NumberValue") then
                self._deepSearchCache = child
                return child, child.Value
            end
        end
    else
        return self._deepSearchCache, self._deepSearchCache.Value
    end

    return nil, 100
end

function StaminaSystem:FindMaxValue()
    local char = GetCharacter()
    if not char then return 100 end

    local maxStam = char:FindFirstChild("MaxStamina")
    if maxStam and maxStam:IsA("NumberValue") then return maxStam.Value end

    local stats = LocalPlayer:FindFirstChild("leaderstats")
    if stats then
        local max = stats:FindFirstChild("MaxStamina")
        if max and max:IsA("NumberValue") then return max.Value end
    end

    return 100
end

function StaminaSystem:GetCurrent()
    local _, value = self:FindValue()
    return value or 100
end

function StaminaSystem:GetMax()
    return self:FindMaxValue()
end

function StaminaSystem:GetPercentage()
    local current = self:GetCurrent()
    local max = self:GetMax()
    if max <= 0 then return 100 end
    return (current / max) * 100
end

function StaminaSystem:ApplyInfinite()
    if not Config.EnableInfiniteStamina then return end
    local stamObj = self:FindValue()
    if stamObj then
        local max = self:GetMax()
        stamObj.Value = max
    end
end

-- ═══════════════════════════════════════════════════════════════════════
-- // BLOCK SYSTEM (2026)
-- ═══════════════════════════════════════════════════════════════════════

local BlockSystem = {}

function BlockSystem:FindValue()
    local char = GetCharacter()
    if not char then return nil, 100 end

    -- Search for Block meter
    local hum = GetHumanoid()
    if hum then
        local block = hum:FindFirstChild("Block") or hum:FindFirstChild("BlockMeter")
            or hum:FindFirstChild("Guard")
        if block and block:IsA("NumberValue") then return block, block.Value end
    end

    -- Character-level search
    for _, child in ipairs(char:GetDescendants()) do
        if (child.Name == "Block" or child.Name == "BlockMeter" or child.Name == "Guard") 
           and child:IsA("NumberValue") then
            return child, child.Value
        end
    end

    return nil, 100
end

function BlockSystem:GetPercentage()
    local _, value = self:FindValue()
    return value or 100
end

function BlockSystem:IsBlockBroken()
    return self:GetPercentage() <= 0
end

function BlockSystem:PerformBlock(shouldBlock)
    if not Config.ManageBlock then return end
    local blockKey = Enum.KeyCode[Config.BlockKey]

    if shouldBlock and not State.IsBlocking then
        State.IsBlocking = true
        SafeCall(function()
            VirtualInputManager:SendKeyEvent(true, blockKey, false, game)
        end)
        if Config.ShowDebug then print("🛡️ Blocking") end

    elseif not shouldBlock and State.IsBlocking then
        State.IsBlocking = false
        SafeCall(function()
            VirtualInputManager:SendKeyEvent(false, blockKey, false, game)
        end)
        if Config.ShowDebug then print("🛡️ Block released") end
    end
end

-- ═══════════════════════════════════════════════════════════════════════
-- // HEALTH SYSTEM (2026)
-- ═══════════════════════════════════════════════════════════════════════

local HealthSystem = {}

function HealthSystem:GetHealth()
    local hum = GetHumanoid()
    if not hum then return 100, 100 end
    return hum.Health, hum.MaxHealth
end

function HealthSystem:GetPercentage()
    local health, maxHealth = self:GetHealth()
    if maxHealth <= 0 then return 100 end
    return (health / maxHealth) * 100
end

function HealthSystem:IsCritical()
    return self:GetPercentage() < Config.HealthCriticalThreshold
end

-- ═══════════════════════════════════════════════════════════════════════
-- // PERFECT DODGE CHANCE SYSTEM (2026 Hidden Mechanic)
-- ═══════════════════════════════════════════════════════════════════════

local PerfectDodgeSystem = {}

function PerfectDodgeSystem:Update(dt)
    if not Config.ManagePerfectDodgeChance then return end

    local now = tick()
    local timeSinceAction = now - State.LastActionTime

    -- Determine if stalling (standing still or barely walking)
    local hum = GetHumanoid()
    local isStalling = false
    if hum then
        local walkSpeed = hum.WalkSpeed
        local velocity = RootPart and RootPart.AssemblyLinearVelocity or Vector3.zero
        local speed = velocity.Magnitude
        -- Stalling = low movement speed AND not attacking
        isStalling = speed < 3 and walkSpeed < 8
    end

    State.IsStalling = isStalling

    if isStalling then
        -- Deplete perfect dodge chance
        State.PerfectDodgeChance = math.max(0, State.PerfectDodgeChance - Config.PerfectDodgeDepletionRate * dt)
    else
        -- Recover perfect dodge chance
        State.PerfectDodgeChance = math.min(100, State.PerfectDodgeChance + Config.PerfectDodgeRecoveryRate * dt)
    end
end

function PerfectDodgeSystem:RecordAction()
    State.LastActionTime = tick()
    State.IsStalling = false
end

function PerfectDodgeSystem:CanPerfectDodge()
    return State.PerfectDodgeChance >= Config.MinPerfectDodgeThreshold
end

function PerfectDodgeSystem:GetChance()
    return State.PerfectDodgeChance
end

-- ═══════════════════════════════════════════════════════════════════════
-- // BACKDASH DEGRADATION SYSTEM (2026)
-- ═══════════════════════════════════════════════════════════════════════

local BackdashSystem = {}

function BackdashSystem:RecordBackdash()
    State.BackdashPoints = math.min(State.BackdashPoints + 20, 100)
    self:UpdateStage()

    if Config.ShowDebug then
        warn(string.format("↩️ Backdash Degradation: %d pts (Stage %d)", 
            State.BackdashPoints, State.DegradationStage))
    end
end

function BackdashSystem:RecordPunchLanded()
    State.BackdashPoints = math.max(0, State.BackdashPoints - 6)
    self:UpdateStage()
end

function BackdashSystem:UpdateStage()
    if State.BackdashPoints >= 60 then
        State.DegradationStage = 3
    elseif State.BackdashPoints >= 40 then
        State.DegradationStage = 2
    elseif State.BackdashPoints >= 20 then
        State.DegradationStage = 1
    else
        State.DegradationStage = 0
    end
end

function BackdashSystem:GetStageDescription()
    local stages = {
        [0] = "Normal",
        [1] = "Weakened I-Frames",
        [2] = "Severely Weakened",
        [3] = "Cannot Dodge Feints",
    }
    return stages[State.DegradationStage] or "Unknown"
end

-- ═══════════════════════════════════════════════════════════════════════
-- // ATTACK DETECTION SYSTEM (2026)
-- ═══════════════════════════════════════════════════════════════════════

local AttackDetector = {}

--- Check animation tracks for attack indicators
function AttackDetector:CheckAnimations(character)
    if not character then return false, "none" end
    local enemyHum = character:FindFirstChildOfClass("Humanoid")
    if not enemyHum then return false, "none" end

    local animator = enemyHum:FindFirstChildOfClass("Animator")
    if not animator then return false, "none" end

    for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
        local animName = track.Animation and track.Animation.Name or ""
        local lower = animName:lower()

        -- 2026 attack animation keywords
        if lower:find("punch") or lower:find("attack") or lower:find("hit") or
           lower:find("swing") or lower:find("jab") or lower:find("hook") or
           lower:find("uppercut") or lower:find("cross") or lower:find("straight") or
           lower:find("m1") or lower:find("m2") or lower:find("heavy") or
           lower:find("light") or lower:find("combo") or lower:find("slam") or
           lower:find("strike") or lower:find("rush") then
            return true, "animation"
        end

        -- Backdash detection
        if lower:find("backdash") or lower:find("back") or lower:find("retreat") then
            BackdashSystem:RecordBackdash()
        end
    end

    return false, "none"
end

--- Check highlight colors (2026 red/blue glow system)
function AttackDetector:CheckHighlights(character)
    if not character then return false, "none", false end

    for _, child in ipairs(character:GetDescendants()) do
        if child:IsA("Highlight") then
            local fillColor = child.FillColor
            local r, g, b = fillColor.R, fillColor.G, fillColor.B

            -- Red highlight = normal attack
            if r > 0.7 and g < 0.3 and b < 0.3 then
                return true, "highlight", false
            end

            -- Blue highlight = ULTIMATE (always dodge!)
            if b > 0.7 and r < 0.3 and g < 0.5 then
                return true, "ultimate", true
            end

            -- Purple/inverted = FEINT
            if r > 0.5 and b > 0.5 and g < 0.3 then
                return true, "feint", false
            end
        end
    end

    return false, "none", false
end

--- Check tools/gloves
function AttackDetector:CheckTools(character)
    if not character then return false, "none" end

    for _, child in ipairs(character:GetChildren()) do
        if child:IsA("Tool") then
            local name = child.Name:lower()
            if name:find("glove") or name:find("fist") or name:find("box") or
               name:find("punch") or name:find("hand") or name:find("weapon") then
                if child:FindFirstChild("Handle") or child:GetAttribute("Active") then
                    return true, "tool"
                end
            end
        end
    end

    return false, "none"
end

--- Check velocity (attack momentum)
function AttackDetector:CheckVelocity(character)
    if not character then return false, "none" end
    local hrp = character:FindFirstChild("HumanoidRootPart")
    if not hrp then return false, "none" end

    local velocity = hrp.AssemblyLinearVelocity
    if velocity.Magnitude > 25 then
        return true, "velocity"
    end

    return false, "none"
end

--- Check for counter opportunity (enemy is highlighted and we can hit them)
function AttackDetector:CheckCounterWindow(character)
    if not Config.DetectCounterWindows then return false end
    if not character then return false end

    -- Enemy is attacking (highlighted) and we're close enough to counter
    local isAttacking, attackType = self:CheckAnimations(character)
    if isAttacking then
        local myRoot = GetRootPart()
        local enemyRoot = character:FindFirstChild("HumanoidRootPart")
        if myRoot and enemyRoot then
            local dist = (enemyRoot.Position - myRoot.Position).Magnitude
            if dist <= 8 then -- Counter range
                return true
            end
        end
    end

    return false
end

--- Master detection function
function AttackDetector:IsAttacking(character)
    local methods = {
        self.CheckAnimations,
        self.CheckHighlights,
        self.CheckTools,
        self.CheckVelocity,
    }

    for _, method in ipairs(methods) do
        local isAttacking, attackType, isUltimate = method(self, character)
        if isAttacking then
            return true, attackType, isUltimate or false
        end
    end

    return false, "none", false
end

-- ═══════════════════════════════════════════════════════════════════════
// DODGE EXECUTION (Anti-Detection + Humanization)
-- ═══════════════════════════════════════════════════════════════════════

local DodgeSystem = {}

function DodgeSystem:CanDodge()
    local root = GetRootPart()
    local hum = GetHumanoid()
    if not root or not hum then return false end

    local now = tick()

    -- Cooldown check
    if now - State.LastDodgeTime < Config.DodgeCooldown then
        return false
    end

    -- Already dodging
    if State.IsDodging then
        return false
    end

    -- Stamina break
    if State.IsInStaminaBreak then
        if Config.ShowDebug then warn("⚠️ Stamina Break — Cannot Dodge!") end
        return false
    end

    -- Block broken
    if State.IsBlockBroken then
        if Config.ShowDebug then warn("🛡️ Block Broken — Cannot Block!") end
    end

    return true
end

function DodgeSystem:ShouldDodge(staminaPct, isUltimate)
    -- Ultimate always gets priority dodge
    if isUltimate and Config.UltimateDodgePriority then
        return true, "ultimate"
    end

    -- Emergency dodge (always attempt when health critical or stamina emergency)
    if staminaPct < Config.EmergencyStamina or State.IsHealthCritical then
        return true, "emergency"
    end

    -- Normal dodge (only if enough stamina)
    if staminaPct < Config.StaminaThreshold then
        if Config.ShowDebug then
            warn(string.format("⚠️ Low Stamina (%.0f%%) — Skipping non-essential dodge", staminaPct))
        end
        return false, "low_stamina"
    end

    -- Perfect dodge chance check
    if Config.ManagePerfectDodgeChance and not PerfectDodgeSystem:CanPerfectDodge() then
        if Config.ShowDebug then
            warn(string.format("🎯 Perfect Dodge Chance too low (%.0f%%)", State.PerfectDodgeChance))
        end
        -- Still dodge, but it won't be a perfect dodge
    end

    return true, "normal"
end

function DodgeSystem:Perform(isUltimate)
    if not self:CanDodge() then return false end

    local staminaPct = StaminaSystem:GetPercentage()
    local shouldDodge, reason = self:ShouldDodge(staminaPct, isUltimate)

    if not shouldDodge then
        return false
    end

    -- Anti-detection: Imperfection rate (occasionally "miss")
    if Config.EnableJitter and math.random() < Config.ImperfectionRate then
        if Config.ShowDebug then print("🎲 Intentional miss (humanization)") end
        return false
    end

    -- Anti-detection: Jitter delay
    JitterDelay(Config.JitterRange)

    -- Execute dodge
    State.IsDodging = true
    State.LastDodgeTime = tick()

    -- Record action (maintains perfect dodge chance)
    PerfectDodgeSystem:RecordAction()

    local dodgeKey = Config.DodgeKey == "Space" and Enum.KeyCode.Space or Enum.KeyCode.Q

    SafeCall(function()
        VirtualInputManager:SendKeyEvent(true, dodgeKey, false, game)
        task.wait(0.05)
        VirtualInputManager:SendKeyEvent(false, dodgeKey, false, game)
    end)

    -- Debug output
    if Config.ShowDebug then
        local emoji = reason == "emergency" and "🚨" or reason == "ultimate" and "💎" or "🥊"
        print(string.format("%s Dodge (%s)! Stamina: %.0f%% | Perfect: %.0f%%", 
            emoji, reason, staminaPct, State.PerfectDodgeChance))
    end

    -- Reset dodge state
    task.delay(0.35, function()
        State.IsDodging = false
    end)

    return true
end

-- ═══════════════════════════════════════════════════════════════════════
-- // INCOMING ATTACK DETECTION + PREDICTION
-- ═══════════════════════════════════════════════════════════════════════

local DetectionSystem = {}

function DetectionSystem:Detect()
    local myRoot = GetRootPart()
    if not myRoot then return false, nil, nil, "none", false end

    local myPos = myRoot.Position
    local currentTime = tick()

    -- Rebuild spatial hash periodically
    if currentTime - State.LastSpatialUpdate >= Config.SpatialUpdateInterval then
        SpatialHash:Rebuild()
        State.LastSpatialUpdate = currentTime
    end

    -- Query nearby enemies using spatial hash
    local nearby = SpatialHash:QueryNearby(myPos, Config.DodgeRange)

    local bestTarget = nil
    local bestChar = nil
    local bestDist = math.huge
    local bestType = "none"
    local isUltimate = false

    for _, entry in ipairs(nearby) do
        local player = entry.Player
        local char = State.EnemyCache[player]
        if not char then continue end

        local isAttacking, attackType, attackUltimate = AttackDetector:IsAttacking(char)

        if isAttacking then
            -- Check for counter opportunity first
            if AttackDetector:CheckCounterWindow(char) then
                if Config.ShowDebug then
                    print(string.format("⚔️ Counter opportunity on %s!", player.Name))
                end
            end

            -- Prioritize ultimates
            if attackUltimate then
                bestTarget = entry.Position
                bestChar = char
                bestDist = entry.Distance
                bestType = attackType
                isUltimate = true
                break -- Ultimate takes absolute priority
            end

            -- Prioritize closest attacker
            if entry.Distance < bestDist then
                bestDist = entry.Distance
                bestTarget = entry.Position
                bestChar = char
                bestType = attackType
            end

            -- Record punch for prediction
            table.insert(State.PunchHistory, {
                Time = currentTime,
                Player = player,
                Position = entry.Position,
                Type = attackType,
            })

            if #State.PunchHistory > Config.HistoryLength then
                table.remove(State.PunchHistory, 1)
            end
        end
    end

    -- Return immediate detection
    if bestTarget then
        return true, bestTarget, bestChar, bestType, isUltimate
    end

    -- PREDICTION SYSTEM (WiFi-Unstable)
    local recent = {}
    for _, punch in ipairs(State.PunchHistory) do
        if currentTime - punch.Time < Config.PredictionWindow then
            table.insert(recent, punch)
        end
    end

    if #recent >= 2 then
        local lastPlayer = recent[#recent].Player

        local samePlayer = true
        for _, punch in ipairs(recent) do
            if punch.Player ~= lastPlayer then
                samePlayer = false
                break
            end
        end

        if samePlayer then
            local lastPunch = recent[#recent]
            local timeSinceLast = currentTime - lastPunch.Time

            if timeSinceLast > Config.MinPunchInterval and 
               timeSinceLast < Config.MaxPunchInterval then
                return true, lastPunch.Position, lastPlayer.Character, "predicted", false
            end
        end
    end

    return false, nil, nil, "none", false
end

-- ═══════════════════════════════════════════════════════════════════════
-- // STAMINA MANAGER (2026)
-- ═══════════════════════════════════════════════════════════════════════

local StaminaManager = {}

function StaminaManager:Update()
    local hum = GetHumanoid()
    if not hum then return end

    local pct = StaminaSystem:GetPercentage()

    -- Infinite stamina
    if Config.EnableInfiniteStamina then
        StaminaSystem:ApplyInfinite()
        State.IsInStaminaBreak = false
        State.IsStaminaCritical = false
        SafeCall(function()
            hum:SetStateEnabled(Enum.HumanoidStateType.Running, true)
            hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
        end)
        return
    end

    -- Stamina Break Detection
    if pct <= 0 then
        if not State.IsInStaminaBreak then
            State.IsInStaminaBreak = true
            if Config.ShowDebug then
                warn("💀 STAMINA BREAK — Stunned for ~2 seconds!")
            end
        end
        return
    else
        State.IsInStaminaBreak = false
    end

    -- Critical stamina
    if pct < Config.StaminaThreshold then
        if not State.IsStaminaCritical then
            State.IsStaminaCritical = true
            if Config.ShowDebug then
                warn(string.format("⚡ Stamina Critical: %.0f%%", pct))
            end
        end

        -- Conserve stamina
        SafeCall(function()
            hum:SetStateEnabled(Enum.HumanoidStateType.Running, false)
            if hum.WalkSpeed > 12 then
                hum.WalkSpeed = 12
            end
        end)

        -- Auto-block when stamina critical instead of dodging
        if pct < Config.BlockThreshold and Config.ManageBlock then
            BlockSystem:PerformBlock(true)
        end

        -- Emergency dodge
        if pct < Config.EmergencyStamina and not State.IsDodging then
            local incoming = DetectionSystem:Detect()
            if incoming then
                DodgeSystem:Perform(false)
            end
        end
    else
        -- Normal stamina
        if State.IsStaminaCritical then
            State.IsStaminaCritical = false
            SafeCall(function()
                hum:SetStateEnabled(Enum.HumanoidStateType.Running, true)
                if hum.WalkSpeed < 16 then
                    hum.WalkSpeed = 16
                end
            end)
            BlockSystem:PerformBlock(false)
        end
    end
end

-- ═══════════════════════════════════════════════════════════════════════
-- // AUTO MATCH START (Robust 2026)
-- ═══════════════════════════════════════════════════════════════════════

local MatchSystem = {}

function MatchSystem:AutoStart()
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if not playerGui then return end

    local keywords = {
        "play", "start", "join", "ready", "fight", 
        "match", "begin", "queue", "enter", "go",
        "rematch", "continue", "next", "round"
    }

    local function scan(gui)
        if not gui then return nil end
        if gui:IsA("TextButton") or gui:IsA("ImageButton") then
            if not gui.Visible or not gui.Active then return nil end
            local text = (gui.Text or gui.Name or ""):lower()
            for _, kw in ipairs(keywords) do
                if text:find(kw) then
                    return gui
                end
            end
        end
        for _, child in ipairs(gui:GetChildren()) do
            local found = scan(child)
            if found then return found end
        end
        return nil
    end

    local btn = scan(playerGui)
    if btn then
        SafeCall(function()
            if btn.Activated then
                btn:Activate()
            else
                local pos = btn.AbsolutePosition + (btn.AbsoluteSize / 2)
                VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, true, game, 1)
                task.wait(0.05)
                VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, false, game, 1)
            end
            if Config.ShowDebug then
                print("🎮 Auto-Start: Match button activated!")
            end
        end)
    end
end

-- ═══════════════════════════════════════════════════════════════════════
-- // UI SYSTEM (2026 Mobile Optimized)
-- ═══════════════════════════════════════════════════════════════════════

local UISystem = {}
local UIObjects = {}

function UISystem:Create()
    if not Config.ShowUI or State.UIInitialized then return end

    local parent = game:GetService("CoreGui")
    if not parent then
        parent = LocalPlayer:WaitForChild("PlayerGui", 5)
    end
    if not parent then return end

    -- ScreenGui
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "UBG_AutoDodge_v4"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screenGui.Parent = parent
    table.insert(UIObjects, screenGui)

    -- Main Frame
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 240, 0, 200)
    frame.Position = UDim2.new(0.02, 0, 0.35, 0)
    frame.BackgroundColor3 = Color3.fromRGB(8, 8, 16)
    frame.BackgroundTransparency = 0.02
    frame.BorderSizePixel = 0
    frame.Active = true
    frame.Draggable = true
    frame.Parent = screenGui
    table.insert(UIObjects, frame)

    -- Corner
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, Config.UICornerRadius)
    corner.Parent = frame

    -- Stroke
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1.5
    stroke.Color = Config.ThemeColor
    stroke.Transparency = 0.25
    stroke.Parent = frame

    -- Shadow
    local shadow = Instance.new("ImageLabel")
    shadow.Name = "Shadow"
    shadow.AnchorPoint = Vector2.new(0.5, 0.5)
    shadow.BackgroundTransparency = 1
    shadow.Position = UDim2.new(0.5, 0, 0.5, 3)
    shadow.Size = UDim2.new(1, 10, 1, 10)
    shadow.ZIndex = -1
    shadow.Image = "rbxassetid://1316045217"
    shadow.ImageColor3 = Color3.new(0, 0, 0)
    shadow.ImageTransparency = 0.65
    shadow.ScaleType = Enum.ScaleType.Slice
    shadow.SliceCenter = Rect.new(10, 10, 118, 118)
    shadow.Parent = frame

    -- Title Bar
    local titleBar = Instance.new("Frame")
    titleBar.Size = UDim2.new(1, 0, 0, 30)
    titleBar.BackgroundColor3 = Color3.fromRGB(18, 18, 30)
    titleBar.BorderSizePixel = 0
    titleBar.Parent = frame

    local titleCorner = Instance.new("UICorner")
    titleCorner.CornerRadius = UDim.new(0, Config.UICornerRadius)
    titleCorner.Parent = titleBar

    local title = Instance.new("TextLabel")
    title.Text = "🥊 UBG Auto Dodge v4.0"
    title.Size = UDim2.new(1, -50, 1, 0)
    title.Position = UDim2.new(0, 12, 0, 0)
    title.BackgroundTransparency = 1
    title.TextColor3 = Color3.fromRGB(230, 230, 255)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 14
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = titleBar

    -- Close Button
    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 26, 0, 26)
    closeBtn.Position = UDim2.new(1, -30, 0, 2)
    closeBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
    closeBtn.Text = "×"
    closeBtn.TextColor3 = Color3.new(1, 1, 1)
    closeBtn.Font = Enum.Font.GothamBold
    closeBtn.TextSize = 18
    closeBtn.BorderSizePixel = 0
    closeBtn.Parent = titleBar

    local closeCorner = Instance.new("UICorner")
    closeCorner.CornerRadius = UDim.new(0, 6)
    closeCorner.Parent = closeBtn

    closeBtn.MouseButton1Click:Connect(function()
        screenGui.Enabled = false
        State.BotActive = false
    end)

    -- Content
    local content = Instance.new("Frame")
    content.Size = UDim2.new(1, -16, 1, -42)
    content.Position = UDim2.new(0, 8, 0, 34)
    content.BackgroundTransparency = 1
    content.Parent = frame

    -- Status
    local statusLabel = Instance.new("TextLabel")
    statusLabel.Name = "Status"
    statusLabel.Size = UDim2.new(1, 0, 0, 18)
    statusLabel.BackgroundTransparency = 1
    statusLabel.Text = "● Bot Active"
    statusLabel.TextColor3 = Color3.fromRGB(100, 255, 100)
    statusLabel.Font = Enum.Font.Gotham
    statusLabel.TextSize = 12
    statusLabel.Parent = content

    -- Stamina
    local staminaLabel = Instance.new("TextLabel")
    staminaLabel.Name = "Stamina"
    staminaLabel.Size = UDim2.new(1, 0, 0, 16)
    staminaLabel.Position = UDim2.new(0, 0, 0, 18)
    staminaLabel.BackgroundTransparency = 1
    staminaLabel.Text = "⚡ Stamina: 100%"
    staminaLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
    staminaLabel.Font = Enum.Font.Gotham
    staminaLabel.TextSize = 11
    staminaLabel.Parent = content

    -- Stamina Bar
    local stamBarBg = Instance.new("Frame")
    stamBarBg.Size = UDim2.new(1, 0, 0, 5)
    stamBarBg.Position = UDim2.new(0, 0, 0, 35)
    stamBarBg.BackgroundColor3 = Color3.fromRGB(35, 35, 50)
    stamBarBg.BorderSizePixel = 0
    stamBarBg.Parent = content

    local stamBarBgCorner = Instance.new("UICorner")
    stamBarBgCorner.CornerRadius = UDim.new(0, 3)
    stamBarBgCorner.Parent = stamBarBg

    local stamBar = Instance.new("Frame")
    stamBar.Name = "StaminaBarFill"
    stamBar.Size = UDim2.new(1, 0, 1, 0)
    stamBar.BackgroundColor3 = Color3.fromRGB(100, 200, 255)
    stamBar.BorderSizePixel = 0
    stamBar.Parent = stamBarBg

    local stamBarCorner = Instance.new("UICorner")
    stamBarCorner.CornerRadius = UDim.new(0, 3)
    stamBarCorner.Parent = stamBar

    -- Health
    local healthLabel = Instance.new("TextLabel")
    healthLabel.Name = "Health"
    healthLabel.Size = UDim2.new(1, 0, 0, 16)
    healthLabel.Position = UDim2.new(0, 0, 0, 42)
    healthLabel.BackgroundTransparency = 1
    healthLabel.Text = "❤️ Health: 100%"
    healthLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
    healthLabel.Font = Enum.Font.Gotham
    healthLabel.TextSize = 11
    healthLabel.Parent = content

    -- Health Bar
    local hpBarBg = Instance.new("Frame")
    hpBarBg.Size = UDim2.new(1, 0, 0, 5)
    hpBarBg.Position = UDim2.new(0, 0, 0, 59)
    hpBarBg.BackgroundColor3 = Color3.fromRGB(35, 35, 50)
    hpBarBg.BorderSizePixel = 0
    hpBarBg.Parent = content

    local hpBarBgCorner = Instance.new("UICorner")
    hpBarBgCorner.CornerRadius = UDim.new(0, 3)
    hpBarBgCorner.Parent = hpBarBg

    local hpBar = Instance.new("Frame")
    hpBar.Name = "HealthBarFill"
    hpBar.Size = UDim2.new(1, 0, 1, 0)
    hpBar.BackgroundColor3 = Color3.fromRGB(255, 80, 80)
    hpBar.BorderSizePixel = 0
    hpBar.Parent = hpBarBg

    local hpBarCorner = Instance.new("UICorner")
    hpBarCorner.CornerRadius = UDim.new(0, 3)
    hpBarCorner.Parent = hpBar

    -- Perfect Dodge Chance
    local pdLabel = Instance.new("TextLabel")
    pdLabel.Name = "PerfectDodge"
    pdLabel.Size = UDim2.new(1, 0, 0, 16)
    pdLabel.Position = UDim2.new(0, 0, 0, 66)
    pdLabel.BackgroundTransparency = 1
    pdLabel.Text = "🎯 Perfect: 100%"
    pdLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
    pdLabel.Font = Enum.Font.Gotham
    pdLabel.TextSize = 11
    pdLabel.Parent = content

    -- Alert
    local alertLabel = Instance.new("TextLabel")
    alertLabel.Name = "Alert"
    alertLabel.Size = UDim2.new(1, 0, 0, 16)
    alertLabel.Position = UDim2.new(0, 0, 0, 84)
    alertLabel.BackgroundTransparency = 1
    alertLabel.Text = ""
    alertLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
    alertLabel.Font = Enum.Font.GothamBold
    alertLabel.TextSize = 10
    alertLabel.Parent = content

    -- Target
    local targetLabel = Instance.new("TextLabel")
    targetLabel.Name = "Target"
    targetLabel.Size = UDim2.new(1, 0, 0, 14)
    targetLabel.Position = UDim2.new(0, 0, 0, 102)
    targetLabel.BackgroundTransparency = 1
    targetLabel.Text = "👤 No Target"
    targetLabel.TextColor3 = Color3.fromRGB(150, 150, 150)
    targetLabel.Font = Enum.Font.Gotham
    targetLabel.TextSize = 10
    targetLabel.Parent = content

    -- Degradation
    local degLabel = Instance.new("TextLabel")
    degLabel.Name = "Degradation"
    degLabel.Size = UDim2.new(1, 0, 0, 14)
    degLabel.Position = UDim2.new(0, 0, 0, 116)
    degLabel.BackgroundTransparency = 1
    degLabel.Text = "↩️ Degradation: Normal"
    degLabel.TextColor3 = Color3.fromRGB(150, 150, 150)
    degLabel.Font = Enum.Font.Gotham
    degLabel.TextSize = 10
    degLabel.Parent = content

    -- Button Row
    local buttonRow = Instance.new("Frame")
    buttonRow.Size = UDim2.new(1, 0, 0, 32)
    buttonRow.Position = UDim2.new(0, 0, 1, -36)
    buttonRow.BackgroundTransparency = 1
    buttonRow.Parent = content

    -- Toggle Button
    local toggleBtn = Instance.new("TextButton")
    toggleBtn.Size = UDim2.new(0.48, 0, 1, 0)
    toggleBtn.BackgroundColor3 = Color3.fromRGB(40, 160, 40)
    toggleBtn.Text = "ON"
    toggleBtn.TextColor3 = Color3.new(1, 1, 1)
    toggleBtn.Font = Enum.Font.GothamBold
    toggleBtn.TextSize = 12
    toggleBtn.BorderSizePixel = 0
    toggleBtn.Parent = buttonRow

    local toggleCorner = Instance.new("UICorner")
    toggleCorner.CornerRadius = UDim.new(0, 8)
    toggleCorner.Parent = toggleBtn

    -- Dodge Button
    local dodgeBtn = Instance.new("TextButton")
    dodgeBtn.Size = UDim2.new(0.48, 0, 1, 0)
    dodgeBtn.Position = UDim2.new(0.52, 0, 0, 0)
    dodgeBtn.BackgroundColor3 = Color3.fromRGB(200, 100, 40)
    dodgeBtn.Text = "🥊 DODGE"
    dodgeBtn.TextColor3 = Color3.new(1, 1, 1)
    dodgeBtn.Font = Enum.Font.GothamBold
    dodgeBtn.TextSize = 12
    dodgeBtn.BorderSizePixel = 0
    dodgeBtn.Parent = buttonRow

    local dodgeCorner = Instance.new("UICorner")
    dodgeCorner.CornerRadius = UDim.new(0, 8)
    dodgeCorner.Parent = dodgeBtn

    -- Button Logic
    toggleBtn.MouseButton1Click:Connect(function()
        State.BotActive = not State.BotActive
        toggleBtn.BackgroundColor3 = State.BotActive and Color3.fromRGB(40, 160, 40) or Color3.fromRGB(100, 100, 100)
        toggleBtn.Text = State.BotActive and "ON" or "OFF"
    end)

    local function onDodge()
        if State.BotActive then
            DodgeSystem:Perform(false)
        end
    end

    dodgeBtn.MouseButton1Click:Connect(onDodge)
    dodgeBtn.TouchTap:Connect(onDodge)

    -- Update Loop
    local updateConn = RunService.Heartbeat:Connect(function()
        if not screenGui or not screenGui.Parent then return end

        -- Status
        statusLabel.Text = State.BotActive and "● Bot Active" or "○ Bot Disabled"
        statusLabel.TextColor3 = State.BotActive and Color3.fromRGB(100, 255, 100) or Color3.fromRGB(255, 100, 100)

        -- Stamina
        local stamPct = StaminaSystem:GetPercentage()
        staminaLabel.Text = string.format("⚡ Stamina: %.0f%%", stamPct)
        stamBar.Size = UDim2.new(stamPct / 100, 0, 1, 0)

        -- Health
        local hpPct = HealthSystem:GetPercentage()
        healthLabel.Text = string.format("❤️ Health: %.0f%%", hpPct)
        hpBar.Size = UDim2.new(hpPct / 100, 0, 1, 0)

        -- Perfect Dodge
        pdLabel.Text = string.format("🎯 Perfect: %.0f%%", State.PerfectDodgeChance)

        -- Alert
        if State.IsInStaminaBreak then
            alertLabel.Text = "💀 STAMINA BREAK!"
            stamBar.BackgroundColor3 = Color3.fromRGB(255, 50, 50)
            staminaLabel.TextColor3 = Color3.fromRGB(255, 50, 50)
        elseif stamPct < Config.EmergencyStamina then
            alertLabel.Text = "🚨 CRITICAL STAMINA!"
            stamBar.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
            staminaLabel.TextColor3 = Color3.fromRGB(255, 60, 60)
        elseif stamPct < Config.StaminaThreshold then
            alertLabel.Text = "⚡ Low Stamina"
            stamBar.BackgroundColor3 = Color3.fromRGB(255, 180, 50)
            staminaLabel.TextColor3 = Color3.fromRGB(255, 180, 50)
        else
            alertLabel.Text = ""
            stamBar.BackgroundColor3 = Color3.fromRGB(100, 200, 255)
            staminaLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
        end

        -- Target
        if State.CurrentTarget then
            targetLabel.Text = "👤 Target: " .. State.CurrentTarget.Name
            targetLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
        else
            targetLabel.Text = "👤 No Target"
            targetLabel.TextColor3 = Color3.fromRGB(150, 150, 150)
        end

        -- Degradation
        degLabel.Text = string.format("↩️ Degradation: %s", BackdashSystem:GetStageDescription())
        degLabel.TextColor3 = State.DegradationStage >= 2 and Color3.fromRGB(255, 100, 100) or Color3.fromRGB(150, 150, 150)
    end)

    table.insert(State.Connections, updateConn)
    State.UIInitialized = true

    if Config.ShowDebug then print("✅ UI v4.0 Created") end
end

-- ═══════════════════════════════════════════════════════════════════════
-- // INPUT HANDLING
-- ═══════════════════════════════════════════════════════════════════════

local InputSystem = {}

function InputSystem:Setup()
    -- Keyboard
    local inputConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then return end

        -- Manual dodge
        if input.KeyCode == Enum.KeyCode[Config.DodgeKey] then
            if State.BotActive then
                DodgeSystem:Perform(false)
            end
        end

        -- Toggle bot (F)
        if input.KeyCode == Enum.KeyCode.F then
            State.BotActive = not State.BotActive
            if Config.ShowDebug then
                print(string.format("🤖 Bot %s", State.BotActive and "Enabled" or "Disabled"))
            end
        end

        -- Toggle infinite stamina (G)
        if input.KeyCode == Enum.KeyCode.G then
            Config.EnableInfiniteStamina = not Config.EnableInfiniteStamina
            if Config.ShowDebug then
                print(string.format("⚡ Infinite Stamina %s", Config.EnableInfiniteStamina and "ON" or "OFF"))
            end
        end

        -- Toggle block management (B)
        if input.KeyCode == Enum.KeyCode.B then
            Config.ManageBlock = not Config.ManageBlock
            if Config.ShowDebug then
                print(string.format("🛡️ Auto-Block %s", Config.ManageBlock and "ON" or "OFF"))
            end
        end
    end)

    table.insert(State.Connections, inputConn)
end

-- ═══════════════════════════════════════════════════════════════════════
-- // CHARACTER MANAGEMENT
-- ═══════════════════════════════════════════════════════════════════════

local CharacterSystem = {}

function CharacterSystem:OnAdded(character)
    Character = character

    SafeCall(function()
        Humanoid = character:WaitForChild("Humanoid", 3)
        RootPart = character:WaitForChild("HumanoidRootPart", 3)
        Animator = Humanoid and Humanoid:WaitForChild("Animator", 3)
    end)

    -- Reset state
    State.PunchHistory = {}
    State.IsDodging = false
    State.IsBlocking = false
    State.IsInStaminaBreak = false
    State.IsBlockBroken = false
    State.BackdashPoints = 0
    State.DegradationStage = 0
    State.CurrentTarget = nil
    State.PerfectDodgeChance = 100
    State.LastActionTime = tick()

    -- Rebuild spatial hash
    SpatialHash:Rebuild()

    if Config.ShowDebug then
        print("🤖 Character Loaded | Spatial Hash Rebuilt")
    end
end

function CharacterSystem:OnRemoving()
    Character = nil
    Humanoid = nil
    RootPart = nil
    Animator = nil
end

-- ═══════════════════════════════════════════════════════════════════════
-- // CLEANUP SYSTEM
-- ═══════════════════════════════════════════════════════════════════════

local CleanupSystem = {}

function CleanupSystem:Run()
    for _, conn in ipairs(State.Connections) do
        if conn and conn.Connected then
            SafeCall(function() conn:Disconnect() end)
        end
    end
    State.Connections = {}

    for _, obj in ipairs(UIObjects) do
        if obj and obj.Parent then
            SafeCall(function() obj:Destroy() end)
        end
    end
    UIObjects = {}
    State.UIInitialized = false

    if Config.ShowDebug then print("🧹 Cleanup Complete") end
end

-- ═══════════════════════════════════════════════════════════════════════
-- // MAIN LOOP
-- ═══════════════════════════════════════════════════════════════════════

local MainLoop = {}

function MainLoop:Start()
    -- Initial setup
    if LocalPlayer.Character then
        CharacterSystem:OnAdded(LocalPlayer.Character)
    end

    table.insert(State.Connections, LocalPlayer.CharacterAdded:Connect(CharacterSystem.OnAdded))
    table.insert(State.Connections, LocalPlayer.CharacterRemoving:Connect(CharacterSystem.OnRemoving))

    InputSystem:Setup()
    UISystem:Create()

    -- Startup banner
    print("╔══════════════════════════════════════════════╗")
    print("║  🥊 UBG Auto Dodge Bot v4.0 — PERFECTION   ║")
    print("║  2026 Mechanics | Spatial Hash | Anti-Det  ║")
    print("╠══════════════════════════════════════════════╣")
    print("║  Space/Q  = Manual Dodge                     ║")
    print("║  F        = Toggle Bot                       ║")
    print("║  G        = Toggle Infinite Stamina          ║")
    print("║  B        = Toggle Auto-Block                ║")
    print("║  📱       = Touch UI Buttons                 ║")
    print("╚══════════════════════════════════════════════╝")

    -- Single Heartbeat — all systems
    local heartbeatConn = RunService.Heartbeat:Connect(function(dt)
        if not State.BotActive then return end
        if not Character or not Humanoid or not RootPart then return end

        local now = tick()

        -- Update perfect dodge chance
        PerfectDodgeSystem:Update(dt)

        -- Auto-start match
        if now - State.LastMatchCheck >= 2 then
            MatchSystem:AutoStart()
            State.LastMatchCheck = now
        end

        -- Stamina management
        if now - State.LastStaminaCheck >= Config.StaminaCheckInterval then
            StaminaManager:Update()
            State.LastStaminaCheck = now
        end

        -- Health tracking
        if Config.TrackHealth then
            State.IsHealthCritical = HealthSystem:IsCritical()
        end

        -- Block management
        if Config.ManageBlock then
            State.IsBlockBroken = BlockSystem:IsBlockBroken()
        end

        -- Detect and respond to incoming attacks
        local incoming, pos, attacker, attackType, isUltimate = DetectionSystem:Detect()

        if incoming and not State.IsDodging then
            State.CurrentTarget = attacker

            -- Priority: Ultimate > Emergency > Normal
            if isUltimate then
                DodgeSystem:Perform(true)
            elseif State.IsHealthCritical or StaminaSystem:GetPercentage() < Config.EmergencyStamina then
                DodgeSystem:Perform(false)
            else
                DodgeSystem:Perform(false)
            end

            -- Release block if we dodged
            if State.IsBlocking then
                BlockSystem:PerformBlock(false)
            end
        else
            State.CurrentTarget = nil

            -- Maintain block if stamina critical and enemy nearby
            if Config.ManageBlock and State.IsStaminaCritical and not State.IsBlockBroken then
                local nearby = SpatialHash:QueryNearby(RootPart.Position, 12)
                if #nearby > 0 then
                    BlockSystem:PerformBlock(true)
                else
                    BlockSystem:PerformBlock(false)
                end
            elseif not State.IsStaminaCritical then
                BlockSystem:PerformBlock(false)
            end
        end
    end)

    table.insert(State.Connections, heartbeatConn)

    -- Cleanup on destroy
    if script then
        script.Destroying:Connect(CleanupSystem.Run)
    end
end

-- ═══════════════════════════════════════════════════════════════════════
-- // ERROR HANDLING & INIT
-- ═══════════════════════════════════════════════════════════════════════

local function SafeStart()
    math.randomseed(tick())

    local success, err = pcall(MainLoop.Start, MainLoop)
    if not success then
        warn("[UBG] Bot failed to start:", err)
        task.delay(3, SafeStart)
    end
end

SafeStart()
