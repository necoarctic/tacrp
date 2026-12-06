SWEP.StatCache = {}
SWEP.HookCache = {}
SWEP.StatScoreCache = {} -- used by cust menu
SWEP.MiscCache = {}

SWEP.ExcludeFromRawStats = {
    ["FullName"] = true,
    ["PrintName"] = true,
    ["Description"] = true,
}

SWEP.IntegerStats = {
    ["ClipSize"] = true,
    ["ClipSize2"] = true,
    ["Num"] = true,
}

SWEP.AllowNegativeStats = {
    ["RecoilKick"] = true,
}

-- Only exists on base table, can't be used in attachments or hooks
SWEP.BaseOnlyStats = {
    ["PrimaryMelee"] = true,
    ["PrimaryGrenade"] = true,
}

function SWEP:InvalidateCache()
    self.StatCache = {}
    self.HookCache = {}
    self.StatScoreCache = {}
    self.MiscCache = {}
    self.RecoilPatternCache = {}

    self.AutoSightPos = nil
    self.AutoSightAng = nil
end

function SWEP:RunHook(val, data)
    if !self.HookCache[val] then
        self.HookCache[val] = {}

        if self[val] then
            table.insert(self.HookCache[val], self[val])
        end

        for slot, slottbl in pairs(self.Attachments) do
            if !slottbl.Installed then continue end

            local atttbl = TacRP.GetAttTable(slottbl.Installed)

            if atttbl[val] then
                table.insert(self.HookCache[val], atttbl[val])
            end
        end
    end

    for _, chook in pairs(self.HookCache[val]) do
        local d = chook(self, data)
        if d != nil then
            data = d
        end
    end

    data = hook.Run("TacRP_" .. val, self, data) or data

    return data
end

local key_to_cvar_name = {
    ["AimDownSightsTime"] = "mult_aimdownsights",
    ["SprintToFireTime"] = "mult_sprinttofire",
    -- kick is omitted because takes place after the effects of bloom to recoil
    ["RecoilVisualKick"] = "mult_recoil_vis",
    ["ReloadTimeMult"] = "mult_reloadspeed",
    ["Spread"] = "mult_spread_ads",
    ["HipFireSpreadPenalty"] = "mult_spread_hip",
    ["ShotgunPelletSpread"] = "mult_spread_shotgun",
    ["RPM"] = "mult_rpm",
    ["ShootTimeMult"] = "mult_rpm",
    ["DeployTimeMult"] = "mult_deploytime",
    ["HolsterTimeMult"] = "mult_holstertime",
}
local key_to_cvar_inverse = {
	["ShootTimeMult"] = true,
}
local key_to_cvar = {}
for key, cvar_name in pairs( key_to_cvar_name ) do
    key_to_cvar[key] = TacRP.ConVars[cvar_name]
end

if SERVER then
    util.AddNetworkString("tacrp_invalidatecache")
    for _, cvar_name in pairs( key_to_cvar_name ) do
        cvars.AddChangeCallback("tacrp_" .. cvar_name, function(convar, oldValue, newValue)
            TacRP.InvalidateCache()
            net.Start("tacrp_invalidatecache")
            net.Broadcast()
        end, "TacRP_BaseValue_Multipliers")
    end
else
    net.Receive("tacrp_invalidatecache", function()
        TacRP.InvalidateCache()
    end)
end

function SWEP:GetBaseValue(key)
    local value = self[key]

    local cvar_modifier = key_to_cvar[key]
    if cvar_modifier then
        if key_to_cvar_inverse[key] then
            value = value / cvar_modifier:GetFloat()
        else
            value = value * cvar_modifier:GetFloat()
        end
    end

    if self.BaseOnlyStats[key] then
        return value
    end

    local b = TacRP.GetBalanceMode()
    if b > 0 and self.BalanceStats != nil then
        if TacRP.BalanceDefaults[b] and TacRP.BalanceDefaults[b][key] != nil then
            value = TacRP.BalanceDefaults[b][key]
        end
        for j = b, 1, -1 do
            if self.BalanceStats[b] and self.BalanceStats[b][key] != nil then
                value = self.BalanceStats[b][key]
                break
            end
        end
    end

    if isnumber(value) then
        if self.IntegerStats[key] then
            value = math.ceil(value)
        end
        if !self.AllowNegativeStats[key] then
            value = math.max(value, 0)
        end
    end

    return value
end

function SWEP:GetValue(key, static, invert)

    local cachei = invert and 2 or 1

    if static == nil then
        static = self.StaticStats
    end

    if self.BaseOnlyStats[key] then
        return self:GetTable()[key]
    end

    local value = nil

    -- Generate a cache if it doesn't exist already
    if !self.StatCache[key] or !self.StatCache[key][cachei] then

        self.StatCache[key] = self.StatCache[key] or {}

        value = self:GetBaseValue(key)

        local modifiers = {
            ["stat"] = nil, -- return this unless hook is set
            ["hook"] = nil, -- if set, always call hook and use the following values
            ["func"] = {}, -- modifying functions
            ["set"] = value, -- override and no prefix
            ["prio"] = 0, -- override priority
            ["add"] = 0,
            ["mul"] = 1,
        }

        -- local priority = 0

        if !self.ExcludeFromRawStats[key] then
            for slot, slottbl in pairs(self.Attachments) do
                if !slottbl.Installed then continue end

                local atttbl = TacRP.GetAttTable(slottbl.Installed)

                local att_priority = atttbl["Priority_" .. key] or 1

                if atttbl[key] != nil and att_priority > modifiers.prio then
                    -- stat = atttbl[val]
                    -- priority = att_priority
                    modifiers.set = atttbl[key]
                    modifiers.prio = att_priority
                end
            end
        end

        for slot, slottbl in pairs(self.Attachments) do
            if !slottbl.Installed then continue end

            local atttbl = TacRP.GetAttTable(slottbl.Installed)

            local att_priority = atttbl["Override_Priority_" .. key] or 1

            if atttbl["Override_" .. key] != nil and att_priority > modifiers.prio then
                -- stat = atttbl["Override_" .. val]
                -- priority = att_priority
                modifiers.set = atttbl["Override_" .. key]
                modifiers.prio = att_priority
            end

            if atttbl["Add_" .. key] then -- isnumber(stat) and
                -- stat = stat + atttbl["Add_" .. val] * (invert and -1 or 1)
                modifiers.add = modifiers.add + atttbl["Add_" .. key] * (invert and -1 or 1)
            end

            if atttbl["Mult_" .. key] then -- isnumber(stat) and
                if invert then
                    -- stat = stat / atttbl["Mult_" .. val]
                    modifiers.mul = modifiers.mul / atttbl["Mult_" .. key]
                else
                    -- stat = stat * atttbl["Mult_" .. val]
                    modifiers.mul = modifiers.mul * atttbl["Mult_" .. key]
                end
            end

            if atttbl["Func_" .. key] then
                table.insert(modifiers.func, atttbl["Func_" .. key])
            end
        end

        if isfunction(self["Func_" .. key]) then
            table.insert(modifiers.func, self["Func_" .. key])
        end

        -- Check for stat hooks. If any exist, we must call it whenever we try to get the stat.
        -- Cache this check so we don't unnecessarily call hook.Run a million times when nobody wants to hook us.
        if table.Count(hook.GetTable()["TacRP_Stat_" .. key] or {}) > 0 then
            modifiers.hook = true
        end

        -- Calculate the final value
        if isnumber(modifiers.set) then
            modifiers.stat = (modifiers.set + modifiers.add) * modifiers.mul
            if self.IntegerStats[key] then
                modifiers.stat = math.ceil(modifiers.stat)
            end
            if !self.AllowNegativeStats[key] then
                modifiers.stat = math.max(modifiers.stat, 0)
            end
        else
            modifiers.stat = modifiers.set
        end

        -- Cache our final value, presence of hooks, and summed modifiers
        self.StatCache[key][cachei] = modifiers
    end

    local cache = self.StatCache[key][cachei]
    if !static and (cache.hook or #cache.func > 0) then
        -- Run the hook
        -- Hooks are expected to modify "set", "prio", "add" and "mul", so we can do all calculations in the right order.
        local modifiers = {set = nil, prio = 0, add = 0, mul = 1}

        if #cache.func > 0 then
            for _, f in ipairs(cache.func) do
                f(self, modifiers)
            end
        end
        if cache.hook then
            hook.Run("TacRP_Stat_" .. key, self, modifiers)
            if !istable(modifiers) then modifiers = {set = nil, prio = 0, add = 0, mul = 1} end -- some hook isn't cooperating!
        end

        if modifiers.prio > cache.prio then
            value = modifiers.set
        else
            value = cache.set
        end

        if isnumber(value) then
            if invert then
                value = (value - modifiers.add - cache.add) / modifiers.mul / cache.mul
            else
                value = (value + modifiers.add + cache.add) * modifiers.mul * cache.mul
            end

            if self.IntegerStats[key] then
                value = math.ceil(value)
            end
            if !self.AllowNegativeStats[key] then
                value = math.max(value, 0)
            end
        end
    else
        value = cache.stat
    end

    return value
end