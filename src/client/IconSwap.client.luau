-- Swaps emoji in all UI text (screen UI + world billboards) for the image icon pack.
-- Does nothing until tools/icons/upload-icons.ps1 has filled Shared/IconAssets with ids.
local Players = game:GetService("Players")

local Icons = require(script.Parent:WaitForChild("UI"):WaitForChild("Icons"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
Icons.AutoSwap(playerGui)
Icons.AutoSwap(workspace, true)
