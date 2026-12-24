--[[
	클라이언트 시작점.
]]

local Hud = require(script.UI.Hud)
local Shop = require(script.UI.Shop)
local Minimap = require(script.UI.Minimap)
local ConveyorClient = require(script.ConveyorClient)
local Decorate = require(script.UI.Decorate)
local TintPicker = require(script.UI.TintPicker)
local MountPanel = require(script.UI.MountPanel)
local MountAnimator = require(script.MountAnimator)
local CarryController = require(script.CarryController)
local HideController = require(script.HideController)
local PromptFilter = require(script.PromptFilter)
local SecurityController = require(script.SecurityController)
local SeasonClient = require(script.SeasonClient)
local OwnerDoorClient = require(script.OwnerDoorClient)

-- 각자 기다리는 게 있어서 서로 막지 않게 따로 실행
task.spawn(PromptFilter.start)
task.spawn(Hud.start)
task.spawn(Shop.start)
task.spawn(Minimap.start)
task.spawn(ConveyorClient.start)
task.spawn(Decorate.start)
task.spawn(TintPicker.start)
task.spawn(MountPanel.start)
task.spawn(MountAnimator.start)
task.spawn(CarryController.start)
task.spawn(HideController.start)
task.spawn(SecurityController.start)
task.spawn(SeasonClient.start)
task.spawn(OwnerDoorClient.start)
