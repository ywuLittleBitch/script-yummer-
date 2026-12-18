-- [[ yummer bigger ]] --

if _G.XenoOptimizerLoaded then 
    print("xxecute.")
    return 
end
_G.XenoOptimizerLoaded = true


local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local UserInputService = game:GetService("UserInputService")
local Stats = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer

-- Configurações Globais de Performance
local CONFIG = {
    RenderDistance = 150,     
    CleanInterval = 15,       
    DisableShadows = true,    
    LowCpuMode = true         
}


local settings = settings()
if settings then
    pcall(function()
        settings.Rendering.QualityLevel = Enum.QualityLevel.Level01
        settings.Rendering.MeshPartDetailLevel = Enum.MeshPartDetailLevel.Level01
        settings.Network.IncomingReplicationLag = -1 
    end)
end


local Terrain = workspace:FindFirstChildOfClass("Terrain")
if Terrain then
    Terrain.WaterWaveSize = 0
    Terrain.WaterWaveSpeed = 0
    Terrain.WaterReflectance = 0
    Terrain.WaterTransparency = 0
    
    
    if sethiddenproperty then
        pcall(function() sethiddenproperty(Terrain, "Decoration", false) end)
    elseif setfflag then
        pcall(function() setfflag("UserHideGrassDynamicRendering", "true") end)
    end
end


if CONFIG.DisableShadows then
    Lighting.GlobalShadows = false
end
Lighting.FogEnd = 9e9
Lighting.Brightness = 1


local function disablePostEffects(parent)
    for _, effect in ipairs(parent:GetChildren()) do
        if effect:IsA("PostEffect") or effect:IsA("BloomEffect") or effect:IsA("BlurEffect") 
        or effect:IsA("DepthOfFieldEffect") or effect:IsA("SunRaysEffect") or effect:IsA("ColorCorrectionEffect") then
            effect.Enabled = false
        end
    end
end
disablePostEffects(Lighting)
if LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui") then
    disablePostEffects(LocalPlayer.PlayerGui)
end


local function optimizeObject(object)
    
    if object:IsA("Decal") or object:IsA("Texture") then
        object:Destroy()
        
    
    elseif object:IsA("ParticleEmitter") or object:IsA("Trail") or object:IsA("Smoke") 
    or object:IsA("Fire") or object:IsA("Sparkles") or object:IsA("Explosion") then
        object.Enabled = false
        
    
    elseif object:IsA("MeshPart") or object:IsA("BasePart") or object:IsA("CornerWedgePart") or object:IsA("WedgePart") then
        object.Material = Enum.Material.SmoothPlastic
        object.Reflectance = 0
        if CONFIG.DisableShadows then
            object.CastShadow = false
        end
        
    
    elseif object:IsA("ShirtGraphic") or object:IsA("Pants") or object:IsA("Shirt") then
        object:Destroy()
    end
end

-- Otimização massiva inicial do mapa inteiro
local allDescendants = workspace:GetDescendants()
for i = 1, #allDescendants do
    optimizeObject(allDescendants[i])
    
    if i % 500 == 0 then task.wait() end 
end

workspace.DescendantAdded:Connect(function(descendant)
    task.wait() 
    if descendant and descendant.Parent then
        optimizeObject(descendant)
    end
end)

RunService.Heartbeat:Connect(function()
    local char = LocalPlayer.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return end
    local myPos = char.HumanoidRootPart.Position

    for _, obj in ipairs(workspace:GetChildren()) do
        if obj:IsA("BasePart") and not obj.Anchored and obj.Name ~= "HumanoidRootPart" then
            local dist = (obj.Position - myPos).Magnitude
            if dist > CONFIG.RenderDistance then
                obj.CanCollide = false -- Reduz cálculo de colisões desnecessárias à distância
            end
        end
    end
end)

if CONFIG.LowCpuMode then
    UserInputService.WindowFocusReleased:Connect(function()
        if setfpscap then setfpscap(15) end 
    end)
    UserInputService.WindowFocused:Connect(function()
        if setfpscap then setfpscap(360) end 
    end)
end

task.spawn(function()
    while task.wait(CONFIG.CleanInterval) do
        
        for _ = 1, 3 do
            gcinfo()
            if collectgarbage then collectgarbage("count") end
        end
        
    
        pcall(function()
            Debris:MaxItems(100)
        end)
    end
end)

-- print
local currentMem = Stats:GetTotalMemoryUsageMb()
print(string.format("[yummer bigger]: Ativado! Memória Atual: %.2f MB.", currentMem))