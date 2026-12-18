--==============================================================
--          YUMMER BAITOLA SCRIPT V3
--==============================================================
-- Objetivo:
--   Coletar o máximo possível de metadados do DataModel que
--   estejam acessíveis ao cliente, sem modificar o jogo.
--
-- Saída:
--   1) Resumo geral
--   2) Classes encontradas
--   3) Objetos especiais
--   4) Objetos detalhados
--   5) Busca por palavras-chave
--   6) Assets
--   7) Lights / Sounds / GUI / Physics / Values / Remotes
--
-- Compatibilidade:
--   Roblox Luau / executores que disponibilizem setclipboard,
--   writefile etc. O script usa apenas recursos opcionais quando
--   existirem.
--==============================================================

-- english version

--==============================================================
--          YUMMER BAITOLA SCRIPT V3
--==============================================================
-- Objective:
--   Collect as much DataModel metadata as possible that is
--   accessible to the client, without modifying the game.
--
-- Output:
--   1) General summary
--   2) Classes found
--   3) Special objects
--   4) Detailed objects
--   5) Keyword search
--   6) Assets
--   7) Lights / Sounds / GUI / Physics / Values ​​/ Remotes
--
-- Compatibility:
--   Roblox Luau / executors that provide setclipboard,
--   writefile, etc. The script uses optional features only
--   when available.
--==============================================================

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

--==============================================================
-- CONFIGURAÇÃO
--==============================================================

local CONFIG = {

    -- Arquivos
    FILE_NAME = "beatball v1.0.txt",

    -- Copiar automaticamente
    AUTO_CLIPBOARD = true,

    -- Tentar salvar arquivo
    AUTO_FILE = true,

    -- Informações gerais
    DUMP_ATTRIBUTES = true,
    DUMP_TAGS = true,
    DUMP_PARENT = true,

    -- Física
    DUMP_PHYSICS = true,
    DUMP_CFRAME = true,
    DUMP_VELOCITY = true,

    -- GUI
    DUMP_GUI = true,
    DUMP_GUI_TEXT = true,
    DUMP_GUI_IMAGES = true,

    -- Sons
    DUMP_SOUNDS = true,

    -- Lights
    DUMP_LIGHTS = true,

    -- Partículas / efeitos
    DUMP_EFFECTS = true,

    -- Values
    DUMP_VALUES = true,

    -- Remotes
    DUMP_REMOTES = true,

    -- Scripts como objetos
    DUMP_SCRIPTS = true,

    -- Assets
    DUMP_ASSETS = true,

    -- Modelos
    DUMP_MODELS = true,

    -- ProximityPrompt / ClickDetector
    DUMP_INTERACTIONS = true,

    -- Referências para outras Instances
    DUMP_REFERENCES = true,

    -- Objetos especiais
    DUMP_SPECIAL = true,

    -- Procurar palavras-chave
    SEARCH_KEYWORDS = true,

    -- Caminho máximo
    MAX_PATH_LENGTH = 800,

    -- Strings muito grandes
    MAX_STRING_LENGTH = 1200,
}

--==============================================================
-- ESTADO
--==============================================================

local Started = os.clock()

local Lines = {}
local Seen = {}

local ClassCounts = {}
local TypeCounts = {}

local TotalObjects = 0
local ErrorCount = 0

local AssetSet = {}
local KeywordHits = {}

local LightObjects = {}
local SoundObjects = {}
local RemoteObjects = {}
local ValueObjects = {}
local GUIObjects = {}
local PhysicsObjects = {}
local ScriptObjects = {}
local EffectObjects = {}
local InteractionObjects = {}
local SpecialObjects = {}

--==============================================================
-- UTILIDADES
--==============================================================

local function Push(text)
    Lines[#Lines + 1] = tostring(text)
end

local function Safe(fn, fallback)
    local ok, result = pcall(fn)

    if ok then
        return result
    end

    ErrorCount += 1

    return fallback
end

local function SafeString(value)
    if value == nil then
        return "nil"
    end

    local result

    local ok = pcall(function()
        result = tostring(value)
    end)

    if not ok then
        result = "<stringify error>"
    end

    if #result > CONFIG.MAX_STRING_LENGTH then
        result = result:sub(1, CONFIG.MAX_STRING_LENGTH) .. "...[TRUNCATED]"
    end

    return result
end

local function SafePath(obj)
    local path = Safe(function()
        return obj:GetFullName()
    end, "<unknown>")

    if #path > CONFIG.MAX_PATH_LENGTH then
        path = path:sub(1, CONFIG.MAX_PATH_LENGTH) .. "...[TRUNCATED]"
    end

    return path
end

local function SafeType(value)
    local ok, result = pcall(function()
        return typeof(value)
    end)

    if ok then
        return result
    end

    return "unknown"
end

local function Bool(value)
    if value == true then
        return "true"
    elseif value == false then
        return "false"
    end

    return SafeString(value)
end

local function Number(value)
    if type(value) == "number" then
        return string.format("%.6f", value)
    end

    return SafeString(value)
end

local function Vector(value)
    return Safe(function()
        return string.format(
            "%.4f, %.4f, %.4f",
            value.X,
            value.Y,
            value.Z
        )
    end, SafeString(value))
end

local function Color(value)
    return Safe(function()
        return string.format(
            "R=%.4f G=%.4f B=%.4f",
            value.R,
            value.G,
            value.B
        )
    end, SafeString(value))
end

local function CFrameToString(cf)
    return Safe(function()
        local components = {cf:GetComponents()}

        local out = {}

        for i, v in ipairs(components) do
            out[i] = string.format("%.5f", v)
        end

        return table.concat(out, ", ")
    end, SafeString(cf))
end

local function AddField(name, value)
    Push("   [" .. name .. "] -> " .. SafeString(value))
end

local function AddSection(name)
    Push("")
    Push("==============================================================")
    Push(name)
    Push("==============================================================")
end

local function AddObjectHeader(index, obj)
    Push("")
    Push("--------------------------------------------------------------")
    Push("OBJECT #" .. index)
    Push("--------------------------------------------------------------")

    AddField("Name", Safe(function()
        return obj.Name
    end, "?"))

    AddField("Class", Safe(function()
        return obj.ClassName
    end, "?"))

    AddField("Path", SafePath(obj))

    if CONFIG.DUMP_PARENT then
        AddField("Parent", Safe(function()
            return obj.Parent and obj.Parent:GetFullName() or "nil"
        end, "nil"))
    end

    AddField("Attributes Count", Safe(function()
        local attrs = obj:GetAttributes()
        local count = 0

        for _ in pairs(attrs) do
            count += 1
        end

        return count
    end, 0))
end

local function IsInstance(v)
    return SafeType(v) == "Instance"
end

--==============================================================
-- ATRIBUTOS
--==============================================================

local function DumpAttributes(obj)

    if not CONFIG.DUMP_ATTRIBUTES then
        return
    end

    local attributes = Safe(function()
        return obj:GetAttributes()
    end, {})

    local count = 0

    for name, value in pairs(attributes) do
        count += 1

        Push(
            "   [Attribute] -> " ..
            SafeString(name) ..
            " = " ..
            SafeString(value) ..
            " <" ..
            SafeType(value) ..
            ">"
        )
    end

    if count == 0 then
        AddField("Attributes", "none")
    end
end

--==============================================================
-- TAGS
--==============================================================

local function DumpTags(obj)

    if not CONFIG.DUMP_TAGS then
        return
    end

    local tags = Safe(function()
        return CollectionService:GetTags(obj)
    end, {})

    if #tags == 0 then
        AddField("Tags", "none")
        return
    end

    AddField("Tags", table.concat(tags, " | "))
end

--==============================================================
-- REFERÊNCIAS
--==============================================================

local function CheckReference(name, value)

    if not CONFIG.DUMP_REFERENCES then
        return
    end

    if not IsInstance(value) then
        return
    end

    local path = SafePath(value)

    Push(
        "   [Reference] -> " ..
        name ..
        " = " ..
        path
    )
end

--==============================================================
-- BASEPART
--==============================================================

local function DumpBasePart(obj)

    if not obj:IsA("BasePart") then
        return
    end

    PhysicsObjects[#PhysicsObjects + 1] = obj

    AddField("Size", Vector(obj.Size))
    AddField("Position", Vector(obj.Position))
    AddField("Orientation", Vector(obj.Orientation))

    if CONFIG.DUMP_CFRAME then
        AddField("CFrame", CFrameToString(obj.CFrame))
    end

    if CONFIG.DUMP_PHYSICS then

        AddField("Anchored", Bool(obj.Anchored))
        AddField("CanCollide", Bool(obj.CanCollide))
        AddField("CanTouch", Bool(obj.CanTouch))
        AddField("CanQuery", Bool(obj.CanQuery))
        AddField("Massless", Bool(obj.Massless))

        AddField("Material", SafeString(obj.Material))
        AddField("Transparency", Number(obj.Transparency))
        AddField("Reflectance", Number(obj.Reflectance))
        AddField("Color", Color(obj.Color))

        AddField("AssemblyMass", Number(Safe(function()
            return obj.AssemblyMass
        end, nil)))

        if CONFIG.DUMP_VELOCITY then

            AddField("AssemblyLinearVelocity",
                Vector(Safe(function()
                    return obj.AssemblyLinearVelocity
                end, Vector3.zero))
            )

            AddField("AssemblyAngularVelocity",
                Vector(Safe(function()
                    return obj.AssemblyAngularVelocity
                end, Vector3.zero))
            )

            AddField("Velocity",
                Vector(Safe(function()
                    return obj.Velocity
                end, Vector3.zero))
            )

            AddField("RotVelocity",
                Vector(Safe(function()
                    return obj.RotVelocity
                end, Vector3.zero))
            )
        end

        AddField("Shape", Safe(function()
            return obj.Shape
        end, nil))

        AddField("CastShadow", Bool(Safe(function()
            return obj.CastShadow
        end, nil)))

        AddField("CollisionGroup",
            Safe(function()
                return obj.CollisionGroup
            end, "<unavailable>")
        )

        AddField("Locked", Bool(Safe(function()
            return obj.Locked
        end, nil)))
    end
end

--==============================================================
-- MESH PART
--==============================================================

local function DumpMeshPart(obj)

    if not obj:IsA("MeshPart") then
        return
    end

    AddField("MeshId", Safe(function()
        return obj.MeshId
    end, ""))

    AddField("TextureID", Safe(function()
        return obj.TextureID
    end, ""))

    AddField("RenderFidelity", Safe(function()
        return obj.RenderFidelity
    end, "unknown"))

    AddField("DoubleSided", Bool(Safe(function()
        return obj.DoubleSided
    end, nil)))

    AddField("CollisionFidelity", Safe(function()
        return obj.CollisionFidelity
    end, "unknown"))

    local meshId = Safe(function()
        return obj.MeshId
    end, "")

    local textureId = Safe(function()
        return obj.TextureID
    end, "")

    if meshId ~= "" then
        AssetSet[SafeString(meshId)] = true
    end

    if textureId ~= "" then
        AssetSet[SafeString(textureId)] = true
    end
end

--==============================================================
-- MODEL
--==============================================================

local function DumpModel(obj)

    if not obj:IsA("Model") then
        return
    end

    if not CONFIG.DUMP_MODELS then
        return
    end

    local primary = Safe(function()
        return obj.PrimaryPart
    end, nil)

    AddField(
        "PrimaryPart",
        primary and SafePath(primary) or "nil"
    )

    local pivot = Safe(function()
        return obj:GetPivot()
    end, nil)

    if pivot then
        AddField("Pivot", CFrameToString(pivot))
    end

    AddField(
        "Children",
        Safe(function()
            return #obj:GetChildren()
        end, "?")
    )

    AddField(
        "Descendants",
        Safe(function()
            return #obj:GetDescendants()
        end, "?")
    )

    if primary then
        CheckReference("PrimaryPart", primary)
    end
end

--==============================================================
-- DECAL / TEXTURE
--==============================================================

local function DumpVisual(obj)

    if not obj:IsA("Decal") and not obj:IsA("Texture") then
        return
    end

    if not CONFIG.DUMP_ASSETS then
        return
    end

    local texture = Safe(function()
        return obj.Texture
    end, "")

    local transparency = Safe(function()
        return obj.Transparency
    end, nil)

    AddField("Texture/AssetId", texture)
    AddField("Transparency", transparency)
    AddField("Face", Safe(function()
        return obj.Face
    end, "unknown"))

    AddField("Color", Color(Safe(function()
        return obj.Color3
    end, nil)))

    if obj:IsA("Texture") then

        AddField("StudsPerTileU", Safe(function()
            return obj.StudsPerTileU
        end, nil))

        AddField("StudsPerTileV", Safe(function()
            return obj.StudsPerTileV
        end, nil))
    end

    AssetSet[SafeString(texture)] = true
end

--==============================================================
-- LIGHT
--==============================================================

local function DumpLight(obj)

    if not obj:IsA("Light") then
        return
    end

    if not CONFIG.DUMP_LIGHTS then
        return
    end

    LightObjects[#LightObjects + 1] = obj

    AddField("Enabled", Bool(obj.Enabled))
    AddField("Brightness", Number(obj.Brightness))
    AddField("Range", Number(obj.Range))
    AddField("Color", Color(obj.Color))
    AddField("Shadows", Bool(obj.Shadows))

    if obj:IsA("PointLight") then

        AddField("LightType", "PointLight")

    elseif obj:IsA("SpotLight") then

        AddField("LightType", "SpotLight")
        AddField("Angle", Number(obj.Angle))
        AddField("Face", SafeString(obj.Face))

    elseif obj:IsA("SurfaceLight") then

        AddField("LightType", "SurfaceLight")
        AddField("Angle", Number(obj.Angle))
        AddField("Face", SafeString(obj.Face))
    end
end

--==============================================================
-- SOUND
--==============================================================

local function DumpSound(obj)

    if not obj:IsA("Sound") then
        return
    end

    if not CONFIG.DUMP_SOUNDS then
        return
    end

    SoundObjects[#SoundObjects + 1] = obj

    local id = Safe(function()
        return obj.SoundId
    end, "")

    AddField("SoundId", id)
    AddField("Volume", Number(obj.Volume))
    AddField("PlaybackSpeed", Number(obj.PlaybackSpeed))
    AddField("TimeLength", Number(obj.TimeLength))
    AddField("TimePosition", Number(obj.TimePosition))
    AddField("Playing", Bool(obj.IsPlaying))

    AddField("Looped", Bool(obj.Looped))
    AddField("PlayOnRemove", Bool(obj.PlayOnRemove))
    AddField("RollOffMode", SafeString(obj.RollOffMode))
    AddField("RollOffMaxDistance", Number(obj.RollOffMaxDistance))
    AddField("RollOffMinDistance", Number(obj.RollOffMinDistance))

    if id ~= "" then
        AssetSet[SafeString(id)] = true
    end
end

--==============================================================
-- PARTICLES / EFFECTS
--==============================================================

local function DumpEffect(obj)

    if not CONFIG.DUMP_EFFECTS then
        return
    end

    local class = obj.ClassName

    local effectClass =
        class == "ParticleEmitter"
        or class == "Trail"
        or class == "Beam"
        or class == "Smoke"
        or class == "Fire"
        or class == "Sparkles"

    if not effectClass then
        return
    end

    EffectObjects[#EffectObjects + 1] = obj

    AddField("Enabled", Safe(function()
        return obj.Enabled
    end, nil))

    if obj:IsA("ParticleEmitter") then

        AddField("Texture", Safe(function()
            return obj.Texture
        end, ""))

        AddField("Rate", Number(Safe(function()
            return obj.Rate
        end, nil)))

        AddField("Lifetime", Safe(function()
            return obj.Lifetime
        end, nil))

        AddField("Speed", Safe(function()
            return obj.Speed
        end, nil))

        AddField("LightEmission", Number(Safe(function()
            return obj.LightEmission
        end, nil)))

        AddField("LightInfluence", Number(Safe(function()
            return obj.LightInfluence
        end, nil)))

    elseif obj:IsA("Trail") then

        AddField("Texture", Safe(function()
            return obj.Texture
        end, ""))

        AddField("Lifetime", Number(obj.Lifetime))

        AddField("MinLength", Number(obj.MinLength))

        CheckReference("Attachment0", obj.Attachment0)
        CheckReference("Attachment1", obj.Attachment1)

    elseif obj:IsA("Beam") then

        AddField("Texture", Safe(function()
            return obj.Texture
        end, ""))

        AddField("Width0", Number(obj.Width0))
        AddField("Width1", Number(obj.Width1))
        AddField("Brightness", Number(obj.Brightness))
        AddField("Segments", Number(obj.Segments))

        CheckReference("Attachment0", obj.Attachment0)
        CheckReference("Attachment1", obj.Attachment1)

    elseif obj:IsA("Smoke") then

        AddField("Color", Color(obj.Color))
        AddField("Opacity", Number(obj.Opacity))
        AddField("RiseVelocity", Number(obj.RiseVelocity))
        AddField("Size", Number(obj.Size))

    elseif obj:IsA("Fire") then

        AddField("Color", Color(obj.Color))
        AddField("SecondaryColor", Color(obj.SecondaryColor))
        AddField("Heat", Number(obj.Heat))
        AddField("Size", Number(obj.Size))

    elseif obj:IsA("Sparkles") then

        AddField("SparkleColor", Color(obj.SparkleColor))
    end
end

--==============================================================
-- ATTACHMENT
--==============================================================

local function DumpAttachment(obj)

    if not obj:IsA("Attachment") then
        return
    end

    AddField("Position", Vector(obj.Position))
    AddField("Orientation", Vector(obj.Orientation))
    AddField("WorldPosition", Vector(obj.WorldPosition))
    AddField("WorldOrientation", Vector(obj.WorldOrientation))
    AddField("Axis", Vector(obj.Axis))
    AddField("SecondaryAxis", Vector(obj.SecondaryAxis))
end

--==============================================================
-- VALUE
--==============================================================

local function DumpValue(obj)

    if not obj:IsA("ValueBase") then
        return
    end

    if not CONFIG.DUMP_VALUES then
        return
    end

    ValueObjects[#ValueObjects + 1] = obj

    local value = Safe(function()
        return obj.Value
    end, nil)

    AddField("ValueType", SafeType(value))
    AddField("Value", value)

    if IsInstance(value) then
        CheckReference("Value", value)
    end
end

--==============================================================
-- HUMANOID
--==============================================================

local function DumpHumanoid(obj)

    if not obj:IsA("Humanoid") then
        return
    end

    AddField("Health", Number(obj.Health))
    AddField("MaxHealth", Number(obj.MaxHealth))
    AddField("WalkSpeed", Number(obj.WalkSpeed))
    AddField("JumpPower", Number(obj.JumpPower))
    AddField("JumpHeight", Number(obj.JumpHeight))
    AddField("HipHeight", Number(obj.HipHeight))
    AddField("AutoRotate", Bool(obj.AutoRotate))
    AddField("RigType", SafeString(obj.RigType))
    AddField("State", SafeString(obj:GetState()))

    AddField("DisplayName", Safe(function()
        return obj.DisplayName
    end, ""))

    local root = Safe(function()
        return obj.RootPart
    end, nil)

    CheckReference("RootPart", root)
end

--==============================================================
-- TOOL
--==============================================================

local function DumpTool(obj)

    if not obj:IsA("Tool") then
        return
    end

    SpecialObjects[#SpecialObjects + 1] = obj

    AddField("ToolTip", Safe(function()
        return obj.ToolTip
    end, ""))

    AddField("Enabled", Bool(obj.Enabled))
    AddField("RequiresHandle", Bool(obj.RequiresHandle))
    AddField("CanBeDropped", Bool(obj.CanBeDropped))
    AddField("ManualActivationOnly", Bool(obj.ManualActivationOnly))

    local handle = Safe(function()
        return obj:FindFirstChild("Handle")
    end, nil)

    CheckReference("Handle", handle)
end

--==============================================================
-- PROXIMITY PROMPT
--==============================================================

local function DumpPrompt(obj)

    if not obj:IsA("ProximityPrompt") then
        return
    end

    InteractionObjects[#InteractionObjects + 1] = obj

    AddField("ActionText", obj.ActionText)
    AddField("ObjectText", obj.ObjectText)
    AddField("Enabled", Bool(obj.Enabled))
    AddField("HoldDuration", Number(obj.HoldDuration))
    AddField("MaxActivationDistance", Number(obj.MaxActivationDistance))
    AddField("RequiresLineOfSight", Bool(obj.RequiresLineOfSight))
    AddField("KeyboardKeyCode", SafeString(obj.KeyboardKeyCode))
    AddField("GamepadKeyCode", SafeString(obj.GamepadKeyCode))
    AddField("Style", SafeString(obj.Style))
end

--==============================================================
-- CLICK DETECTOR
--==============================================================

local function DumpClickDetector(obj)

    if not obj:IsA("ClickDetector") then
        return
    end

    InteractionObjects[#InteractionObjects + 1] = obj

    AddField("MaxActivationDistance",
        Number(obj.MaxActivationDistance)
    )
end

--==============================================================
-- GUI
--==============================================================

local function DumpGUI(obj)

    if not CONFIG.DUMP_GUI then
        return
    end

    if obj:IsA("GuiObject") then

        GUIObjects[#GUIObjects + 1] = obj

        AddField("Visible", Bool(obj.Visible))
        AddField("AbsolutePosition", Vector2ToStringSafe(obj.AbsolutePosition))
        AddField("AbsoluteSize", Vector2ToStringSafe(obj.AbsoluteSize))
        AddField("ZIndex", obj.ZIndex)
        AddField("LayoutOrder", obj.LayoutOrder)

    end

    if obj:IsA("ScreenGui") then

        GUIObjects[#GUIObjects + 1] = obj

        AddField("Enabled", Bool(obj.Enabled))
        AddField("DisplayOrder", obj.DisplayOrder)
        AddField("ResetOnSpawn", Bool(obj.ResetOnSpawn))
        AddField("IgnoreGuiInset", Bool(obj.IgnoreGuiInset))
        AddField("ZIndexBehavior", SafeString(obj.ZIndexBehavior))

    end

    if obj:IsA("TextLabel")
        or obj:IsA("TextButton")
        or obj:IsA("TextBox")
    then

        if CONFIG.DUMP_GUI_TEXT then

            AddField("Text", Safe(function()
                return obj.Text
            end, ""))

            AddField("PlaceholderText", Safe(function()
                return obj.PlaceholderText
            end, ""))

            AddField("Font", Safe(function()
                return obj.Font
            end, "unknown"))

            AddField("TextSize", Safe(function()
                return obj.TextSize
            end, nil))

            AddField("TextColor3",
                Color(Safe(function()
                    return obj.TextColor3
                end, nil))
            )

            AddField("TextTransparency",
                Safe(function()
                    return obj.TextTransparency
                end, nil)
            )
        end
    end

    if obj:IsA("ImageLabel")
        or obj:IsA("ImageButton")
    then

        if CONFIG.DUMP_GUI_IMAGES then

            local image = Safe(function()
                return obj.Image
            end, "")

            AddField("Image", image)

            AssetSet[SafeString(image)] = true
        end
    end

    if obj:IsA("ViewportFrame") then

        AddField(
            "CurrentCamera",
            Safe(function()
                return obj.CurrentCamera
                    and SafePath(obj.CurrentCamera)
                    or "nil"
            end, "nil")
        )
    end

    if obj:IsA("VideoFrame") then

        local video = Safe(function()
            return obj.Video
        end, "")

        AddField("Video", video)

        AssetSet[SafeString(video)] = true
    end

    if obj:IsA("UIStroke") then

        AddField("Color",
            Color(Safe(function()
                return obj.Color
            end, nil))
        )

        AddField("Thickness", obj.Thickness)
        AddField("Transparency", obj.Transparency)
        AddField("Enabled", obj.Enabled)
    end
end

function Vector2ToStringSafe(v)

    return Safe(function()
        return string.format(
            "%.2f, %.2f",
            v.X,
            v.Y
        )
    end, SafeString(v))
end

--==============================================================
-- REMOTES
--==============================================================

local function DumpRemote(obj)

    if not CONFIG.DUMP_REMOTES then
        return
    end

    if obj:IsA("RemoteEvent")
        or obj:IsA("RemoteFunction")
        or obj:IsA("BindableEvent")
        or obj:IsA("BindableFunction")
    then

        RemoteObjects[#RemoteObjects + 1] = obj

        AddField("RemoteType", obj.ClassName)
    end
end

--==============================================================
-- SCRIPTS
--==============================================================

local function DumpScript(obj)

    if not CONFIG.DUMP_SCRIPTS then
        return
    end

    if obj:IsA("Script")
        or obj:IsA("LocalScript")
        or obj:IsA("ModuleScript")
    then

        ScriptObjects[#ScriptObjects + 1] = obj

        AddField("ScriptType", obj.ClassName)

        AddField("Disabled", Safe(function()
            return obj.Disabled
        end, "n/a"))

        AddField("RunContext", Safe(function()
            return obj.RunContext
        end, "n/a"))

        -- Não tenta acessar Source.
        AddField(
            "Source",
            "<not read>"
        )
    end
end

--==============================================================
-- SPECIAL OBJECTS
--==============================================================

local function DumpSpecial(obj)

    local n = obj.Name:lower()

    local keywords = {

        "killer",
        "survivor",
        "player",
        "character",
        "generator",
        "gen",
        "hook",
        "pallet",
        "vault",
        "window",
        "door",
        "gate",
        "lever",
        "trap",
        "ability",
        "skill",
        "perk",
        "stamina",
        "health",
        "damage",
        "hitbox",
        "trigger",
        "spawn",
        "exit",
        "camera",
        "aura",
        "blood",
        "chase",
        "objective",
        "item",
        "weapon",
    }

    for _, keyword in ipairs(keywords) do

        if string.find(n, keyword, 1, true) then

            KeywordHits[#KeywordHits + 1] = {
                keyword = keyword,
                object = obj,
            }

            if CONFIG.DUMP_SPECIAL then
                SpecialObjects[#SpecialObjects + 1] = obj
            end

            break
        end
    end
end

--==============================================================
-- MATERIAL / SPECIAL PROPERTY TYPES
--==============================================================

local function DumpExtra(obj)

    -- Attributes
    DumpAttributes(obj)

    -- Tags
    DumpTags(obj)

    -- BasePart
    DumpBasePart(obj)

    -- MeshPart
    DumpMeshPart(obj)

    -- Model
    DumpModel(obj)

    -- Visual
    DumpVisual(obj)

    -- Light
    DumpLight(obj)

    -- Sound
    DumpSound(obj)

    -- Effects
    DumpEffect(obj)

    -- Attachment
    DumpAttachment(obj)

    -- Values
    DumpValue(obj)

    -- Humanoid
    DumpHumanoid(obj)

    -- Tool
    DumpTool(obj)

    -- Prompt
    if CONFIG.DUMP_INTERACTIONS then
        DumpPrompt(obj)
        DumpClickDetector(obj)
    end

    -- GUI
    DumpGUI(obj)

    -- Remotes
    DumpRemote(obj)

    -- Scripts
    DumpScript(obj)

    -- Especial
    DumpSpecial(obj)
end

--==============================================================
-- DATA MODEL SCAN
--==============================================================

AddSection("VIOLENCE DISTRICT - DATAMODEL DUMP V2")

Push("Generated: " .. os.date("%Y-%m-%d %H:%M:%S"))
Push("LocalPlayer: " .. Safe(function()
    return LocalPlayer and LocalPlayer.Name or "nil"
end, "nil"))

Push("UserId: " .. Safe(function()
    return LocalPlayer and LocalPlayer.UserId or "nil"
end, "nil"))

Push("PlaceId: " .. Safe(function()
    return game.PlaceId
end, "unknown"))

Push("GameId: " .. Safe(function()
    return game.GameId
end, "unknown"))

Push("JobId: " .. Safe(function()
    return game.JobId
end, "unknown"))

Push("CreatorId: " .. Safe(function()
    return game.CreatorId
end, "unknown"))

Push("CreatorType: " .. Safe(function()
    return tostring(game.CreatorType)
end, "unknown"))

Push("==============================================================")
Push("START SCAN")
Push("==============================================================")

--==============================================================
-- LISTA DE ROOTS
--==============================================================

local Roots = {
    game,
}

-- Adiciona explicitamente áreas importantes
local function AddRoot(root)

    if not root then
        return
    end

    for _, current in ipairs(Roots) do
        if current == root then
            return
        end
    end

    Roots[#Roots + 1] = root
end

local player = LocalPlayer

AddRoot(Workspace)

if player then

    AddRoot(player)
    AddRoot(player:FindFirstChild("PlayerGui"))
    AddRoot(player:FindFirstChild("PlayerScripts"))
    AddRoot(player:FindFirstChild("Backpack"))
    AddRoot(player.Character)
end

AddRoot(game:FindFirstChild("ReplicatedStorage"))
AddRoot(game:FindFirstChild("ReplicatedFirst"))
AddRoot(game:FindFirstChild("StarterGui"))
AddRoot(game:FindFirstChild("StarterPlayer"))
AddRoot(game:FindFirstChild("Lighting"))
AddRoot(game:FindFirstChild("SoundService"))
AddRoot(game:FindFirstChild("Teams"))
AddRoot(game:FindFirstChild("Chat"))
AddRoot(game:FindFirstChild("ServerStorage"))
AddRoot(game:FindFirstChild("ServerScriptService"))

--==============================================================
-- COLETA ÚNICA
--==============================================================

local Objects = {}

for _, root in ipairs(Roots) do

    if root then

        local descendants = Safe(function()
            return root:GetDescendants()
        end, {})

        -- inclui a própria root
        if not Seen[root] then
            Seen[root] = true
            Objects[#Objects + 1] = root
        end

        for _, obj in ipairs(descendants) do

            if not Seen[obj] then

                Seen[obj] = true
                Objects[#Objects + 1] = obj

            end
        end
    end
end

--==============================================================
-- SCAN DOS OBJETOS
--==============================================================

for index, obj in ipairs(Objects) do

    TotalObjects += 1

    local class = Safe(function()
        return obj.ClassName
    end, "Unknown")

    ClassCounts[class] = (ClassCounts[class] or 0) + 1

    TypeCounts[SafeType(obj)] =
        (TypeCounts[SafeType(obj)] or 0) + 1

    AddObjectHeader(index, obj)

    DumpExtra(obj)

    -- progresso
    if index % 500 == 0 then
        Push("")
        Push(
            "[SCAN PROGRESS] " ..
            tostring(index) ..
            "/" ..
            tostring(#Objects)
        )
    end
end

--==============================================================
-- RESUMO DE CLASSES
--==============================================================

AddSection("CLASS SUMMARY")

local SortedClasses = {}

for className, count in pairs(ClassCounts) do
    SortedClasses[#SortedClasses + 1] = {
        class = className,
        count = count,
    }
end

table.sort(SortedClasses, function(a, b)
    return a.count > b.count
end)

for _, item in ipairs(SortedClasses) do
    Push(
        string.format(
            "%-35s -> %d",
            item.class,
            item.count
        )
    )
end

--==============================================================
-- TYPE SUMMARY
--==============================================================

AddSection("TYPE SUMMARY")

for typeName, count in pairs(TypeCounts) do

    Push(
        string.format(
            "%-20s -> %d",
            typeName,
            count
        )
    )
end

--==============================================================
-- REMOTES
--==============================================================

AddSection("REMOTE / BINDABLE INDEX")

if #RemoteObjects == 0 then

    Push("No RemoteEvent / RemoteFunction / Bindable* found.")

else

    for i, obj in ipairs(RemoteObjects) do

        Push(
            string.format(
                "#%d [%s] %s",
                i,
                obj.ClassName,
                SafePath(obj)
            )
        )
    end
end

--==============================================================
-- VALUES
--==============================================================

AddSection("VALUE INDEX")

if #ValueObjects == 0 then

    Push("No ValueBase objects found.")

else

    for i, obj in ipairs(ValueObjects) do

        local value = Safe(function()
            return obj.Value
        end, nil)

        Push(
            string.format(
                "#%d [%s] %s = %s",
                i,
                obj.ClassName,
                SafePath(obj),
                SafeString(value)
            )
        )
    end
end

--==============================================================
-- LIGHTS
--==============================================================

AddSection("LIGHT INDEX")

for i, obj in ipairs(LightObjects) do

    Push(
        string.format(
            "#%d [%s] %s | Brightness=%s | Range=%s | Enabled=%s",
            i,
            obj.ClassName,
            SafePath(obj),
            Number(obj.Brightness),
            Number(obj.Range),
            Bool(obj.Enabled)
        )
    )
end

--==============================================================
-- SOUNDS
--==============================================================

AddSection("SOUND INDEX")

for i, obj in ipairs(SoundObjects) do

    Push(
        string.format(
            "#%d %s | ID=%s | Volume=%s | Playing=%s",
            i,
            SafePath(obj),
            SafeString(obj.SoundId),
            Number(obj.Volume),
            Bool(obj.IsPlaying)
        )
    )
end

--==============================================================
-- GUI
--==============================================================

AddSection("GUI INDEX")

for i, obj in ipairs(GUIObjects) do

    Push(
        string.format(
            "#%d [%s] %s",
            i,
            obj.ClassName,
            SafePath(obj)
        )
    )
end

--==============================================================
-- PHYSICS
--==============================================================

AddSection("PHYSICS INDEX")

for i, obj in ipairs(PhysicsObjects) do

    Push(
        string.format(
            "#%d [%s] %s | Pos=%s | Size=%s | Anchored=%s | CanCollide=%s",
            i,
            obj.ClassName,
            SafePath(obj),
            Vector(obj.Position),
            Vector(obj.Size),
            Bool(obj.Anchored),
            Bool(obj.CanCollide)
        )
    )
end

--==============================================================
-- EFFEiToS
--==============================================================

AddSection("EFFECT INDEX")

for i, obj in ipairs(EffectObjects) do

    Push(
        string.format(
            "#%d [%s] %s",
            i,
            obj.ClassName,
            SafePath(obj)
        )
    )
end

--==============================================================
-- INTERACTIONS
--==============================================================

AddSection("INTERACTION INDEX")

for i, obj in ipairs(InteractionObjects) do

    Push(
        string.format(
            "#%d [%s] %s",
            i,
            obj.ClassName,
            SafePath(obj)
        )
    )
end

--==============================================================
-- script
--==============================================================

AddSection("SCRIPT INDEX")

for i, obj in ipairs(ScriptObjects) do

    Push(
        string.format(
            "#%d [%s] %s",
            i,
            obj.ClassName,
            SafePath(obj)
        )
    )
end

--==============================================================
-- SPECIAL / KEYWORDS
--==============================================================

AddSection("KEYWORD SEARCH")

Push("Total keyword hits: " .. tostring(#KeywordHits))
Push("")

for i, item in ipairs(KeywordHits) do

    Push(
        string.format(
            "#%d [%s] %s",
            i,
            item.keyword,
            SafePath(item.object)
        )
    )
end

--==============================================================
-- ASSET INDEX XD
--==============================================================

AddSection("ASSET INDEX")

local Assets = {}

for asset, _ in pairs(AssetSet) do

    if asset ~= "" and asset ~= "nil" then
        Assets[#Assets + 1] = asset
    end
end

table.sort(Assets)

Push("Unique asset references: " .. tostring(#Assets))
Push("")

for i, asset in ipairs(Assets) do

    Push(
        string.format(
            "#%d %s",
            i,
            asset
        )
    )
end

--==============================================================
-- PLAYER INFO
--==============================================================

AddSection("PLAYER / CHARACTER INFO")

if LocalPlayer then

    AddField("Player Name", LocalPlayer.Name)
    AddField("DisplayName", LocalPlayer.DisplayName)
    AddField("UserId", LocalPlayer.UserId)
    AddField("AccountAge", LocalPlayer.AccountAge)
    AddField("Team",
        LocalPlayer.Team
        and LocalPlayer.Team.Name
        or "nil"
    )

    local character = LocalPlayer.Character

    if character then

        AddField(
            "Character",
            SafePath(character)
        )

        local humanoid =
            character:FindFirstChildOfClass("Humanoid")

        if humanoid then

            AddField("Humanoid Health", humanoid.Health)
            AddField("Humanoid MaxHealth", humanoid.MaxHealth)
            AddField("Humanoid WalkSpeed", humanoid.WalkSpeed)
            AddField("Humanoid JumpPower", humanoid.JumpPower)
            AddField("Humanoid State", humanoid:GetState())

        else

            AddField(
                "Humanoid",
                "not found"
            )
        end

        local root =
            character:FindFirstChild("HumanoidRootPart")

        if root and root:IsA("BasePart") then

            AddField(
                "Character Position",
                Vector(root.Position)
            )

            AddField(
                "Character CFrame",
                CFrameToString(root.CFrame)
            )
        end

    else

        AddField("Character", "nil")
    end

else

    Push("LocalPlayer unavailable.")
end

--==============================================================
-- STUFF COISINHAS
--==============================================================

AddSection("IMPORTANT CONTAINERS")

local ImportantContainers = {

    "Workspace",
    "ReplicatedStorage",
    "ReplicatedFirst",
    "Players",
    "Lighting",
    "SoundService",
    "StarterGui",
    "StarterPlayer",
    "Teams",
}

for _, name in ipairs(ImportantContainers) do

    local object = game:FindFirstChild(name)

    if object then

        Push(
            "[" ..
            name ..
            "] -> " ..
            SafePath(object) ..
            " | Children=" ..
            tostring(#object:GetChildren()) ..
            " | Descendants=" ..
            tostring(#object:GetDescendants())
        )

    else

        Push(
            "[" ..
            name ..
            "] -> NOT FOUND"
        )
    end
end

--==============================================================
-- SUMARIO FINAL
--==============================================================

local Elapsed = os.clock() - Started

AddSection("FINAL SUMMARY")

Push("Objects scanned: " .. tostring(TotalObjects))
Push("Unique classes: " .. tostring(#SortedClasses))
Push("Physics objects: " .. tostring(#PhysicsObjects))
Push("Lights: " .. tostring(#LightObjects))
Push("Sounds: " .. tostring(#SoundObjects))
Push("GUI objects: " .. tostring(#GUIObjects))
Push("Effects: " .. tostring(#EffectObjects))
Push("Interactions: " .. tostring(#InteractionObjects))
Push("Values: " .. tostring(#ValueObjects))
Push("Remotes/Bindables: " .. tostring(#RemoteObjects))
Push("Scripts: " .. tostring(#ScriptObjects))
Push("Keyword hits: " .. tostring(#KeywordHits))
Push("Unique assets: " .. tostring(#Assets))
Push("Errors caught: " .. tostring(ErrorCount))
Push("Scan time: " .. string.format("%.3f", Elapsed) .. " seconds")

Push("")
Push("==============================================================")
Push("END OF DATAMODEL DUMP V2")
Push("==============================================================")

--==============================================================
-- GERAR TEXTO FINAL
--==============================================================

local FinalDump = table.concat(Lines, "\n")

--==============================================================
-- CONTADOR FINAL
--==============================================================

local FinalLineCount = #Lines
local FinalCharCount = #FinalDump

--==============================================================
-- ARQUIVO
--==============================================================

local SavedFile = false

if CONFIG.AUTO_FILE then

    local writeFunction = nil

    if typeof(writefile) == "function" then
        writeFunction = writefile

    elseif typeof(write_file) == "function" then
        writeFunction = write_file

    end

    if writeFunction then

        local success = pcall(function()

            writeFunction(
                CONFIG.FILE_NAME,
                FinalDump
            )

        end)

        SavedFile = success
    end
end

--==============================================================
-- RANSFERENCIA
--==============================================================

local CopiedClipboard = false

if CONFIG.AUTO_CLIPBOARD then

    local copyFunction = nil

    if typeof(setclipboard) == "function" then
        copyFunction = setclipboard

    elseif typeof(toclipboard) == "function" then
        copyFunction = toclipboard

    elseif typeof(set_clipboard) == "function" then
        copyFunction = set_clipboard
    end

    if copyFunction then

        CopiedClipboard = pcall(function()
            copyFunction(FinalDump)
        end)

    end
end

--==============================================================
-- STATUS
--==============================================================

print("==============================================================")
print(" DATAMODEL DUMP V2 FINALIZADO")
print("==============================================================")
print("Objects :", TotalObjects)
print("Lines   :", FinalLineCount)
print("Chars   :", FinalCharCount)
print("Classes :", #SortedClasses)
print("Lights  :", #LightObjects)
print("Sounds  :", #SoundObjects)
print("GUI     :", #GUIObjects)
print("Effects :", #EffectObjects)
print("Values  :", #ValueObjects)
print("Remotes :", #RemoteObjects)
print("Scripts :", #ScriptObjects)
print("Assets  :", #Assets)
print("Keywords:", #KeywordHits)
print("Errors  :", ErrorCount)
print("Time    :", string.format("%.3f", Elapsed) .. "s")
print("File    :", SavedFile)
print("Clipboard:", CopiedClipboard)
print("==============================================================")

if SavedFile then
    print("Arquivo salvo como:", CONFIG.FILE_NAME)
end

if CopiedClipboard then
    print("Dump copiado para a área de transferência.")
end

-- retorna se der certo
return FinalDump