--//======================================================
--// ELEMENT ESP / UI INSPECTOR
--//======================================================
--// V = ativar/desativar
--// Q = remover highlight
--// E = copiar informações do elemento
--//======================================================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local LocalPlayer = Players.LocalPlayer

--========================================================
-- CONFIG
--========================================================

local CONFIG = {
    Enabled = true,
    ScanInterval = 0.05,

    HighlightColor = Color3.fromRGB(255, 60, 60),
    HighlightTransparency = 0.15,

    TextColor = Color3.fromRGB(255, 255, 255),
    BackgroundColor = Color3.fromRGB(15, 15, 15),

    MaxTreeDepth = 8,
    MaxChildrenPerLevel = 40,
}

--========================================================
-- ESTADO
--========================================================

local inspectorEnabled = CONFIG.Enabled

local currentTarget: Instance? = nil
local currentHighlight: Highlight? = nil
local currentGuiHighlight: Frame? = nil

local playerGui: PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Não são opcionais.
-- São criados pela função createHUD().
local screenGui: ScreenGui
local hud: TextLabel
local targetLabel: TextLabel

--========================================================
-- CLIPBOARD
--========================================================

local setclipboard: ((string) -> ())? = nil
local toclipboard: ((string) -> ())? = nil
local set_clipboard: ((string) -> ())? = nil

pcall(function()
    local env = getfenv()

    local fn = env.setclipboard

    if type(fn) == "function" then
        setclipboard = fn
    end
end)

pcall(function()
    local env = getfenv()

    local fn = env.toclipboard

    if type(fn) == "function" then
        toclipboard = fn
    end
end)

pcall(function()
    local env = getfenv()

    local fn = env.set_clipboard

    if type(fn) == "function" then
        set_clipboard = fn
    end
end)

--========================================================
-- COPIAR
--========================================================

local function copiarParaClipboard(texto: string): boolean
    if setclipboard ~= nil then
        local sucesso = pcall(setclipboard, texto)

        if sucesso then
            return true
        end
    end

    if toclipboard ~= nil then
        local sucesso = pcall(toclipboard, texto)

        if sucesso then
            return true
        end
    end

    if set_clipboard ~= nil then
        local sucesso = pcall(set_clipboard, texto)

        if sucesso then
            return true
        end
    end

    return false
end

--========================================================
-- UTILIDADES
--========================================================

local function safeCall<T>(
    fn: () -> T,
    fallback: T
): T
    local sucesso, resultado = pcall(fn)

    if sucesso then
        return resultado
    end

    return fallback
end

local function safeString(value: any): string
    local sucesso, resultado = pcall(function()
        return tostring(value)
    end)

    if sucesso then
        return resultado
    end

    return "<erro>"
end

local function getFullName(obj: Instance): string
    return safeCall(
        function()
            return obj:GetFullName()
        end,
        obj.Name
    )
end

local function getClassName(obj: Instance): string
    return safeCall(
        function()
            return obj.ClassName
        end,
        "Unknown"
    )
end

local function isInspectorObject(
    obj: Instance
): boolean

    local sucesso, resultado = pcall(function()
        return obj:GetAttribute(
            "__ElementInspector"
        ) == true
    end)

    if sucesso then
        return resultado
    end

    return false
end

local function markInspectorObject(
    obj: Instance
)
    pcall(function()
        obj:SetAttribute(
            "__ElementInspector",
            true
        )
    end)
end

--========================================================
-- FORMATAÇÃO
--========================================================

local function formatVector2(
    value: Vector2
): string

    return string.format(
        "(%.2f, %.2f)",
        value.X,
        value.Y
    )
end

local function formatUDim2(
    value: UDim2
): string

    return string.format(
        "{X=%d+%.2f, Y=%d+%.2f}",
        value.X.Scale,
        value.X.Offset,
        value.Y.Scale,
        value.Y.Offset
    )
end

local function formatColor3(
    value: Color3
): string

    return string.format(
        "(%.3f, %.3f, %.3f)",
        value.R,
        value.G,
        value.B
    )
end

local function formatValue(
    value: any
): string

    local valueType = typeof(value)

    if valueType == "Vector2" then
        return formatVector2(value)
    end

    if valueType == "UDim2" then
        return formatUDim2(value)
    end

    if valueType == "Color3" then
        return formatColor3(value)
    end

    if valueType == "Instance" then
        if value == nil then
            return "nil"
        end

        return getFullName(value)
    end

    if valueType == "string" then
        return string.format(
            "%q",
            value
        )
    end

    return safeString(value)
end

--========================================================
-- PROPRIEDADE SEGURA
--========================================================

local function tryGetProperty(
    obj: Instance,
    propertyName: string
): (boolean, any)

    local sucesso, valor = pcall(function()
        return (obj :: any)[propertyName]
    end)

    if sucesso then
        return true, valor
    end

    return false, nil
end

--========================================================
-- IDS
--========================================================

local function extractIds(
    texto: string
): {string}

    local ids = {}

    for id in string.gmatch(
        texto,
        "%d+"
    ) do

        if #id >= 3 then
            table.insert(
                ids,
                id
            )
        end
    end

    return ids
end

--========================================================
-- ASSETS
--========================================================

local function getAssetInfo(
    obj: Instance
): {string}

    local result = {}

    local properties = {
        "Image",
        "Texture",
        "TextureId",
        "MeshId",
        "SoundId",
        "AnimationId",
        "Video",
        "FontFace",
        "AssetId",
    }

    for _, propertyName in ipairs(
        properties
    ) do

        local existe, valor =
            tryGetProperty(
                obj,
                propertyName
            )

        if existe and valor ~= nil then
            local texto =
                safeString(valor)

            if texto ~= "" then

                table.insert(
                    result,
                    propertyName
                        .. " = "
                        .. texto
                )

                local ids =
                    extractIds(texto)

                for _, id in ipairs(ids) do
                    table.insert(
                        result,
                        "  Asset ID = "
                            .. id
                    )
                end
            end
        end
    end

    return result
end

--========================================================
-- PROPRIEDADES GUI
--========================================================

local function getGuiProperties(
    obj: Instance
): {string}

    local result = {}

    local properties = {
        "Visible",
        "Active",
        "Interactable",
        "Selectable",
        "Enabled",
        "ClipsDescendants",
        "ZIndex",
        "DisplayOrder",
        "LayoutOrder",
        "BackgroundTransparency",
        "BorderSizePixel",
        "Size",
        "Position",
        "AnchorPoint",
        "Rotation",
        "AutomaticSize",
        "ImageTransparency",
        "ImageColor3",
        "ImageRectOffset",
        "ImageRectSize",
        "AbsolutePosition",
        "AbsoluteSize",
    }

    for _, propertyName in ipairs(
        properties
    ) do

        local existe, valor =
            tryGetProperty(
                obj,
                propertyName
            )

        if existe then
            table.insert(
                result,
                propertyName
                    .. " = "
                    .. formatValue(valor)
            )
        end
    end

    return result
end

--========================================================
-- TEXTO / VALORES
--========================================================

local function getContentProperties(
    obj: Instance
): {string}

    local result = {}

    local properties = {
        "Text",
        "PlaceholderText",
        "ContentText",
        "DisplayName",
        "Value",
        "ToolTip",
        "Description",
    }

    for _, propertyName in ipairs(
        properties
    ) do

        local existe, valor =
            tryGetProperty(
                obj,
                propertyName
            )

        if existe then
            local texto =
                safeString(valor)

            if texto ~= "" then
                table.insert(
                    result,
                    propertyName
                        .. " = "
                        .. texto
                )
            end
        end
    end

    return result
end

--========================================================
-- IDENTIFIERS
--========================================================

local function getIdentifierProperties(
    obj: Instance
): {string}

    local result = {}

    local properties = {
        "Id",
        "ItemId",
        "AbilityId",
        "AssetId",
        "ObjectId",
        "UserId",
        "PlaceId",
        "ProductId",
        "ModelId",
    }

    for _, propertyName in ipairs(
        properties
    ) do

        local existe, valor =
            tryGetProperty(
                obj,
                propertyName
            )

        if existe then
            table.insert(
                result,
                propertyName
                    .. " = "
                    .. formatValue(valor)
            )
        end
    end

    return result
end

--========================================================
-- ATTRIBUTES
--========================================================

local function getAttributes(
    obj: Instance
): {string}

    local result = {}

    local sucesso, atributos =
        pcall(function()
            return obj:GetAttributes()
        end)

    if not sucesso then
        return result
    end

    for nome, valor in pairs(
        atributos
    ) do

        table.insert(
            result,
            nome
                .. " = "
                .. formatValue(valor)
        )
    end

    table.sort(result)

    return result
end

--========================================================
-- TAGS
--========================================================

local function getTags(
    obj: Instance
): {string}

    local result = {}

    local sucesso, tags =
        pcall(function()
            return CollectionService:GetTags(
                obj
            )
        end)

    if not sucesso then
        return result
    end

    for _, tag in ipairs(tags) do
        table.insert(
            result,
            tag
        )
    end

    table.sort(result)

    return result
end

--========================================================
-- VALUE OBJECT
--========================================================

local function getValueObjectInfo(
    obj: Instance
): {string}

    local result = {}

    local classes = {
        "StringValue",
        "IntValue",
        "NumberValue",
        "BoolValue",
        "ObjectValue",
        "Vector3Value",
        "Vector2Value",
        "CFrameValue",
        "Color3Value",
        "BrickColorValue",
    }

    local className =
        getClassName(obj)

    for _, class in ipairs(
        classes
    ) do

        if className == class then

            local existe, valor =
                tryGetProperty(
                    obj,
                    "Value"
                )

            if existe then
                table.insert(
                    result,
                    "ValueObject = "
                        .. formatValue(valor)
                )
            end

            break
        end
    end

    return result
end

--========================================================
-- ÁRVORE
--========================================================

local function buildTree(
    obj: Instance,
    depth: number,
    output: {string}
)

    if depth > CONFIG.MaxTreeDepth then
        table.insert(
            output,
            string.rep(
                "  ",
                depth
            ) .. "..."
        )

        return
    end

    local filhos =
        safeCall(
            function()
                return obj:GetChildren()
            end,
            {}
        )

    local quantidade = 0

    for _, child in ipairs(filhos) do

        if not isInspectorObject(
            child
        ) then

            quantidade += 1

            if quantidade >
                CONFIG.MaxChildrenPerLevel
            then

                table.insert(
                    output,
                    string.rep(
                        "  ",
                        depth
                    )
                        .. "... mais filhos"
                )

                break
            end

            table.insert(
                output,
                string.rep(
                    "  ",
                    depth
                )
                    .. "└─ "
                    .. child.Name
                    .. " ["
                    .. getClassName(child)
                    .. "]"
            )

            buildTree(
                child,
                depth + 1,
                output
            )
        end
    end
end

--========================================================
-- INFORMAÇÕES DO ELEMENTO
--========================================================

local function getElementInfo(
    obj: Instance
): string

    local linhas = {}

    table.insert(
        linhas,
        "=================================================="
    )

    table.insert(
        linhas,
        "ELEMENT INSPECTOR"
    )

    table.insert(
        linhas,
        "=================================================="
    )

    table.insert(
        linhas,
        "Name: "
            .. obj.Name
    )

    table.insert(
        linhas,
        "Class: "
            .. getClassName(obj)
    )

    table.insert(
        linhas,
        "FullName: "
            .. getFullName(obj)
    )

    table.insert(
        linhas,
        "Parent: "
            .. (
                obj.Parent ~= nil
                and getFullName(obj.Parent)
                or "nil"
            )
    )

    local archivableExists,
        archivable =
        tryGetProperty(
            obj,
            "Archivable"
        )

    if archivableExists then
        table.insert(
            linhas,
            "Archivable: "
                .. safeString(
                    archivable
                )
        )
    end

    -- TEXT / VALUE

    local content =
        getContentProperties(obj)

    if #content > 0 then

        table.insert(
            linhas,
            ""
        )

        table.insert(
            linhas,
            "[TEXT / VALUE]"
        )

        for _, linha in ipairs(
            content
        ) do
            table.insert(
                linhas,
                linha
            )
        end
    end

    -- ASSETS

    local assets =
        getAssetInfo(obj)

    if #assets > 0 then

        table.insert(
            linhas,
            ""
        )

        table.insert(
            linhas,
            "[ASSETS / IDs]"
        )

        for _, linha in ipairs(
            assets
        ) do
            table.insert(
                linhas,
                linha
            )
        end
    end

    -- GUI

    local guiProperties =
        getGuiProperties(obj)

    if #guiProperties > 0 then

        table.insert(
            linhas,
            ""
        )

        table.insert(
            linhas,
            "[GUI PROPERTIES]"
        )

        for _, linha in ipairs(
            guiProperties
        ) do
            table.insert(
                linhas,
                linha
            )
        end
    end

    -- IDENTIFIERS

    local identifiers =
        getIdentifierProperties(obj)

    if #identifiers > 0 then

        table.insert(
            linhas,
            ""
        )

        table.insert(
            linhas,
            "[IDENTIFIERS]"
        )

        for _, linha in ipairs(
            identifiers
        ) do
            table.insert(
                linhas,
                linha
            )
        end
    end

    -- ATTRIBUTES

    local attributes =
        getAttributes(obj)

    if #attributes > 0 then

        table.insert(
            linhas,
            ""
        )

        table.insert(
            linhas,
            "[ATTRIBUTES]"
        )

        for _, linha in ipairs(
            attributes
        ) do
            table.insert(
                linhas,
                linha
            )
        end
    end

    -- TAGS

    local tags =
        getTags(obj)

    if #tags > 0 then

        table.insert(
            linhas,
            ""
        )

        table.insert(
            linhas,
            "[COLLECTION SERVICE TAGS]"
        )

        for _, tag in ipairs(tags) do
            table.insert(
                linhas,
                "Tag = "
                    .. tag
            )
        end
    end

    -- VALUE OBJECT

    local valueInfo =
        getValueObjectInfo(obj)

    if #valueInfo > 0 then

        table.insert(
            linhas,
            ""
        )

        table.insert(
            linhas,
            "[VALUE OBJECT]"
        )

        for _, linha in ipairs(
            valueInfo
        ) do
            table.insert(
                linhas,
                linha
            )
        end
    end

    -- DIRECT CHILDREN

    local children =
        safeCall(
            function()
                return obj:GetChildren()
            end,
            {}
        )

    table.insert(
        linhas,
        ""
    )

    table.insert(
        linhas,
        "[DIRECT CHILDREN]"
    )

    if #children == 0 then

        table.insert(
            linhas,
            "(nenhum)"
        )

    else

        for _, child in ipairs(
            children
        ) do

            if not isInspectorObject(
                child
            ) then

                table.insert(
                    linhas,
                    "- "
                        .. child.Name
                        .. " ["
                        .. getClassName(child)
                        .. "]"
                )
            end
        end
    end

    -- TREE

    table.insert(
        linhas,
        ""
    )

    table.insert(
        linhas,
        "[DESCENDANT TREE]"
    )

    local tree = {}

    buildTree(
        obj,
        0,
        tree
    )

    for _, linha in ipairs(
        tree
    ) do
        table.insert(
            linhas,
            linha
        )
    end

    table.insert(
        linhas,
        ""
    )

    table.insert(
        linhas,
        "=================================================="
    )

    return table.concat(
        linhas,
        "\n"
    )
end

--========================================================
-- REMOVER HIGHLIGHT
--========================================================

local function removeHighlight()

    if currentHighlight ~= nil then

        pcall(function()
            currentHighlight:Destroy()
        end)

        currentHighlight = nil
    end

    if currentGuiHighlight ~= nil then

        pcall(function()
            currentGuiHighlight:Destroy()
        end)

        currentGuiHighlight = nil
    end

    currentTarget = nil
end

--========================================================
-- HIGHLIGHT GUI
--========================================================

local function createGuiHighlight(
    obj: GuiObject
): boolean

    if currentGuiHighlight ~= nil then

        pcall(function()
            currentGuiHighlight:Destroy()
        end)

        currentGuiHighlight = nil
    end

    local sucesso, resultado =
        pcall(function()

            local frame =
                Instance.new("Frame")

            frame.Name =
                "ElementESPBox"

            frame.BackgroundTransparency =
                1

            frame.BorderSizePixel =
                2

            frame.BorderColor3 =
                CONFIG.HighlightColor

            frame.Position =
                UDim2.fromOffset(
                    obj.AbsolutePosition.X,
                    obj.AbsolutePosition.Y
                )

            frame.Size =
                UDim2.fromOffset(
                    obj.AbsoluteSize.X,
                    obj.AbsoluteSize.Y
                )

            frame.ZIndex =
                2147483647

            markInspectorObject(
                frame
            )

            frame.Parent =
                screenGui

            currentGuiHighlight =
                frame
        end)

    return sucesso and resultado == nil
end

--========================================================
-- HIGHLIGHT 3D
--========================================================

local function create3DHighlight(
    obj: Instance
): boolean

    if currentHighlight ~= nil then

        pcall(function()
            currentHighlight:Destroy()
        end)

        currentHighlight = nil
    end

    local sucesso =
        pcall(function()

            local highlight =
                Instance.new("Highlight")

            highlight.Name =
                "ElementESPHighlight"

            highlight.Adornee =
                obj

            highlight.FillColor =
                CONFIG.HighlightColor

            highlight.OutlineColor =
                CONFIG.HighlightColor

            highlight.FillTransparency =
                CONFIG.HighlightTransparency

            highlight.OutlineTransparency =
                0

            markInspectorObject(
                highlight
            )

            highlight.Parent =
                screenGui

            currentHighlight =
                highlight
        end)

    return sucesso
end

--========================================================
-- HIGHLIGHT TARGET
--========================================================

local function highlightTarget(
    obj: Instance
)

    if obj == currentTarget then

        if currentGuiHighlight ~= nil
            and obj:IsA("GuiObject")
        then

            currentGuiHighlight.Position =
                UDim2.fromOffset(
                    obj.AbsolutePosition.X,
                    obj.AbsolutePosition.Y
                )

            currentGuiHighlight.Size =
                UDim2.fromOffset(
                    obj.AbsoluteSize.X,
                    obj.AbsoluteSize.Y
                )
        end

        return
    end

    removeHighlight()

    currentTarget =
        obj

    if obj:IsA("GuiObject") then
        createGuiHighlight(obj)
    else
        create3DHighlight(obj)
    end

    targetLabel.Text =
        "TARGET: "
        .. obj.Name
        .. " ["
        .. getClassName(obj)
        .. "]"
end

--========================================================
-- POSIÇÃO DO MOUSE
--========================================================

local function getMousePosition(): Vector2

    local mouseLocation =
        UserInputService:GetMouseLocation()

    return Vector2.new(
        mouseLocation.X,
        mouseLocation.Y
    )
end

--========================================================
-- GUI TARGET
--========================================================

local function getGuiTargetAtPosition(
    position: Vector2
): GuiObject?

    local candidates = {}

    local descendants =
        safeCall(
            function()
                return playerGui:GetDescendants()
            end,
            {}
        )

    for _, obj in ipairs(
        descendants
    ) do

        if obj:IsA("GuiObject")
            and not isInspectorObject(obj)
            and obj.Visible
            and obj.AbsoluteSize.X > 0
            and obj.AbsoluteSize.Y > 0
        then

            local pos =
                obj.AbsolutePosition

            local size =
                obj.AbsoluteSize

            local dentroX =
                position.X >= pos.X
                and position.X <=
                    pos.X + size.X

            local dentroY =
                position.Y >= pos.Y
                and position.Y <=
                    pos.Y + size.Y

            if dentroX and dentroY then

                table.insert(
                    candidates,
                    obj
                )
            end
        end
    end

    if #candidates == 0 then
        return nil
    end

    local melhor =
        candidates[1]

    local function getDepth(
        obj: Instance
    ): number

        local depth = 0
        local cursor:
            Instance? = obj

        while cursor ~= nil do

            depth += 1

            cursor =
                cursor.Parent
        end

        return depth
    end

    for i = 2, #candidates do

        local candidato =
            candidates[i]

        local melhorDepth =
            getDepth(melhor)

        local candidatoDepth =
            getDepth(candidato)

        if candidatoDepth >
            melhorDepth
        then

            melhor =
                candidato

        elseif candidatoDepth ==
            melhorDepth
        then

            local existeMelhor,
                melhorZ =
                tryGetProperty(
                    melhor,
                    "ZIndex"
                )

            local existeCandidato,
                candidatoZ =
                tryGetProperty(
                    candidato,
                    "ZIndex"
                )

            if existeMelhor
                and existeCandidato
                and type(melhorZ) == "number"
                and type(candidatoZ) == "number"
                and candidatoZ >= melhorZ
            then

                melhor =
                    candidato
            end
        end
    end

    return melhor
end

--========================================================
-- UPDATE
--========================================================

local function updateTarget()

    if not inspectorEnabled then
        return
    end

    local mousePosition =
        getMousePosition()

    local target =
        getGuiTargetAtPosition(
            mousePosition
        )

    if target ~= nil then

        highlightTarget(
            target
        )

    else

        if currentTarget ~= nil then

            removeHighlight()

            targetLabel.Text =
                "TARGET: nenhum"
        end
    end
end

--========================================================
-- HUD
--========================================================

local function createHUD()

    if screenGui ~= nil then

        pcall(function()
            screenGui:Destroy()
        end)
    end

    screenGui =
        Instance.new("ScreenGui")

    screenGui.Name =
        "ElementESPInspector"

    screenGui.ResetOnSpawn =
        false

    screenGui.IgnoreGuiInset =
        true

    markInspectorObject(
        screenGui
    )

    screenGui.Parent =
        playerGui

    hud =
        Instance.new("TextLabel")

    hud.Name =
        "MainHUD"

    hud.BackgroundColor3 =
        CONFIG.BackgroundColor

    hud.BackgroundTransparency =
        0.15

    hud.BorderSizePixel =
        0

    hud.Position =
        UDim2.fromOffset(
            10,
            10
        )

    hud.Size =
        UDim2.fromOffset(
            330,
            70
        )

    hud.Font =
        Enum.Font.Code

    hud.TextColor3 =
        CONFIG.TextColor

    hud.TextSize =
        14

    hud.TextXAlignment =
        Enum.TextXAlignment.Left

    hud.TextYAlignment =
        Enum.TextYAlignment.Top

    hud.Text =
        "ELEMENT ESP\n"
        .. "V: ON | Q: remover | E: copiar"

    hud.ZIndex =
        2147483646

    markInspectorObject(
        hud
    )

    hud.Parent =
        screenGui

    targetLabel =
        Instance.new("TextLabel")

    targetLabel.Name =
        "TargetLabel"

    targetLabel.BackgroundTransparency =
        1

    targetLabel.Position =
        UDim2.fromOffset(
            10,
            52
        )

    targetLabel.Size =
        UDim2.fromOffset(
            310,
            20
        )

    targetLabel.Font =
        Enum.Font.Code

    targetLabel.TextColor3 =
        CONFIG.TextColor

    targetLabel.TextSize =
        12

    targetLabel.TextXAlignment =
        Enum.TextXAlignment.Left

    targetLabel.Text =
        "TARGET: nenhum"

    targetLabel.ZIndex =
        2147483647

    markInspectorObject(
        targetLabel
    )

    targetLabel.Parent =
        screenGui
end

--========================================================
-- COPY TARGET
--========================================================

local function copyCurrentTarget()

    if currentTarget == nil then

        hud.Text =
            "ELEMENT ESP\n"
            .. "Nenhum elemento selecionado."

        return
    end

    local texto =
        getElementInfo(
            currentTarget
        )

    local sucesso =
        copiarParaClipboard(
            texto
        )

    if sucesso then

        hud.Text =
            "ELEMENT ESP\n"
            .. "Informações copiadas!"

    else

        hud.Text =
            "ELEMENT ESP\n"
            .. "Clipboard indisponível."
    end

    task.delay(
        1.5,
        function()

            if hud ~= nil then

                hud.Text =
                    "ELEMENT ESP\n"
                    .. "V: ON | Q: remover | E: copiar"
            end
        end
    )
end

--========================================================
-- INPUT
--========================================================

UserInputService.InputBegan:Connect(
    function(
        input: InputObject,
        gameProcessed: boolean
    )

        if gameProcessed then
            return
        end

        if input.UserInputType
            ~= Enum.UserInputType.Keyboard
        then
            return
        end

        -- V
        if input.KeyCode ==
            Enum.KeyCode.V
        then

            inspectorEnabled =
                not inspectorEnabled

            if not inspectorEnabled then

                removeHighlight()

                targetLabel.Text =
                    "TARGET: desativado"

                hud.Text =
                    "ELEMENT ESP\n"
                    .. "V: OFF | V para ativar"

            else

                hud.Text =
                    "ELEMENT ESP\n"
                    .. "V: ON | Q: remover | E: copiar"
            end

            return
        end

        -- Q
        if input.KeyCode ==
            Enum.KeyCode.Q
        then

            removeHighlight()

            targetLabel.Text =
                "TARGET: removido"

            return
        end

        -- E
        if input.KeyCode ==
            Enum.KeyCode.E
        then

            copyCurrentTarget()

            return
        end
    end
)

--========================================================
-- RESPAWN
--========================================================

LocalPlayer.CharacterAdded:Connect(
    function()

        task.wait(1)

        playerGui =
            LocalPlayer:WaitForChild(
                "PlayerGui"
            )

        createHUD()

        removeHighlight()
    end
)

--========================================================
-- INICIALIZAÇÃO
--========================================================

createHUD()

--========================================================
-- LOOP
--========================================================

task.spawn(
    function()

        while true do

            if playerGui.Parent == nil then

                playerGui =
                    LocalPlayer:WaitForChild(
                        "PlayerGui"
                    )

                createHUD()
            end

            if inspectorEnabled then

                pcall(
                    updateTarget
                )
            end

            task.wait(
                CONFIG.ScanInterval
            )
        end
    end
)

--========================================================
-- STATUS
--========================================================

print(
    "[Element ESP] Inspector iniciado."
)

print(
    "[Element ESP] V = ON/OFF"
)

print(
    "[Element ESP] Q = remover highlight"
)

print(
    "[Element ESP] E = copiar informações"
)

print(
    "[Element ESP] Clipboard: "
        .. (
            setclipboard ~= nil
                and "setclipboard"
            or toclipboard ~= nil
                and "toclipboard"
            or set_clipboard ~= nil
                and "set_clipboard"
            or "indisponível"
        )
)