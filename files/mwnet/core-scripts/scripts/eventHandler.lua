local eventHandler = {}
local pendingPlayerInventoryEvents = {}
local pendingPlayerEquipmentEvents = {}
local pendingPlayerSpellsActiveEvents = {}
local pendingPlayerCellChangeEvents = {}
local pendingActorSpellsActiveEvents = {}
local pendingActorEquipmentEvents = {}
local pendingActorListEvents = {}
local pendingActorCellChangeEvents = {}
local pendingActorAiEvents = {}
local pendingPlayerBountyEvents = {}
local pendingPlayerShapeshiftEvents = {}
local pendingPlayerAttributeEvents = {}
local pendingPlayerSkillEvents = {}
local pendingPlayerLevelEvents = {}
local pendingObjectPlaceEvents = {}
local pendingObjectMutationEvents = {}
local pendingContainerEvents = {}
local pendingContainerRestocks = {}

commandHandler = require("commandHandler")

local consoleKickMessage = " has been kicked for using the console despite not having the permission to do so.\n"

local sendKills = {}

eventHandler.InitializeDefaultValidators = function()

    -- Don't validate object deletions for currently unusable containers (such as
    -- dying actors whose corpses players try to dispose of too early)
    --
    -- Additionally, don't delete objects mentioned in config.disallowedDeleteRefIds
    customEventHooks.registerValidator("OnObjectDelete", function(eventStatus, pid, cellDescription, objects)

        local cell = LoadedCells[cellDescription]
        local unusableContainerUniqueIndexes = cell.unusableContainerUniqueIndexes

        for uniqueIndex, object in pairs(objects) do

            if tableHelper.containsValue(unusableContainerUniqueIndexes, uniqueIndex) then
                return customEventHooks.makeEventStatus(false, false)
            elseif tableHelper.containsValue(config.disallowedDeleteRefIds, object.refId) then
                mwnet.LogAppend(enumerations.log.INFO, "- Rejected attempt at deleting " .. object.refId ..
                    " " .. object.uniqueIndex .. " because it is disallowed in the server config")
                return customEventHooks.makeEventStatus(false, false)
            end
        end
    end)

    -- Don't create objects mentioned in config.disallowedCreateRefIds
    local defaultCreationValidator = function(eventStatus, pid, cellDescription, objects)

        for uniqueIndex, object in pairs(objects) do

            if tableHelper.containsValue(config.disallowedCreateRefIds, object.refId) then
                mwnet.LogAppend(enumerations.log.INFO, "- Rejected attempt at creating " .. object.refId ..
                    " " .. object.uniqueIndex .. " because it is disallowed in the server config")
                return customEventHooks.makeEventStatus(false, false)
            end
        end
    end

    customEventHooks.registerValidator("OnObjectPlace", defaultCreationValidator)
    customEventHooks.registerValidator("OnObjectSpawn", defaultCreationValidator)

    -- Don't validate scales larger than the maximum set in the config
    customEventHooks.registerValidator("OnObjectScale", function(eventStatus, pid, cellDescription, objects)

        for uniqueIndex, object in pairs(objects) do

            if object.scale >= config.maximumObjectScale then
                mwnet.LogAppend(enumerations.log.INFO, "- Rejected attempt at setting scale of " .. object.refId ..
                    " " .. object.uniqueIndex .. " to " .. object.scale .. " because it exceeds the server's " ..
                    "maximum of " .. config.maximumObjectScale)
                return customEventHooks.makeEventStatus(false, false)
            end
        end
    end)

    -- Don't change lock levels for objects mentioned in config.disallowedLockRefIds
    customEventHooks.registerValidator("OnObjectLock", function(eventStatus, pid, cellDescription, objects, targetPlayers)

        for uniqueIndex, object in pairs(objects) do

            if tableHelper.containsValue(config.disallowedLockRefIds, object.refId) then
                mwnet.LogAppend(enumerations.log.INFO, "- Rejected attempt at changing lock for " .. object.refId ..
                    " " .. object.uniqueIndex .. " because it is disallowed in the server config")
                return customEventHooks.makeEventStatus(false, false)
            end
        end
    end)

    -- Don't change traps for objects mentioned in config.disallowedTrapRefIds
    customEventHooks.registerValidator("OnObjectTrap", function(eventStatus, pid, cellDescription, objects, targetPlayers)

        for uniqueIndex, object in pairs(objects) do

            if tableHelper.containsValue(config.disallowedTrapRefIds, object.refId) then
                mwnet.LogAppend(enumerations.log.INFO, "- Rejected attempt at changing trap for " .. object.refId ..
                    " " .. object.uniqueIndex .. " because it is disallowed in the server config")
                return customEventHooks.makeEventStatus(false, false)
            end
        end
    end)

    -- Don't change states for objects mentioned in config.disallowedStateRefIds
    customEventHooks.registerValidator("OnObjectState", function(eventStatus, pid, cellDescription, objects, targetPlayers)

        for uniqueIndex, object in pairs(objects) do

            if tableHelper.containsValue(config.disallowedStateRefIds, object.refId) then
                mwnet.LogAppend(enumerations.log.INFO, "- Rejected attempt at changing state for " .. object.refId ..
                    " " .. object.uniqueIndex .. " because it is disallowed in the server config")
                return customEventHooks.makeEventStatus(false, false)
            end
        end
    end)

    -- Don't change door states for objects mentioned in config.disallowedDoorStateRefIds
    customEventHooks.registerValidator("OnDoorState", function(eventStatus, pid, cellDescription, objects, targetPlayers)

        for uniqueIndex, object in pairs(objects) do

            if tableHelper.containsValue(config.disallowedDoorStateRefIds, object.refId) then
                mwnet.LogAppend(enumerations.log.INFO, "- Rejected attempt at changing door state for " .. object.refId ..
                    " " .. object.uniqueIndex .. " because it is disallowed in the server config")
                return customEventHooks.makeEventStatus(false, false)
            end
        end
    end)

    -- Don't activate objects that are supposed to already be deleted according to the
    -- server, preventing item duping
    --
    -- Additionally, don't activate objects mentioned in config.disallowedActivateRefIds
    customEventHooks.registerValidator("OnObjectActivate", function(eventStatus, pid, cellDescription, objects, targetPlayers)

        for uniqueIndex, object in pairs(objects) do

            local debugMessage = "- Rejected attempt at activating " .. object.refId .. " " ..
                object.uniqueIndex .. " because it"
            local splitIndex = uniqueIndex:split("-")
            local refNum = tonumber(splitIndex[1])
            local mpNum = tonumber(splitIndex[2])

            -- If this is a preexisting object from the data files, make sure it doesn't
            -- have a Delete packet recorded for it
            if refNum ~= 0 and tableHelper.containsValue(LoadedCells[cellDescription].data.packets.delete, uniqueIndex) then
                mwnet.LogAppend(enumerations.log.INFO, debugMessage .. " is a preexisting object that is already "
                    .. "tracked as being deleted")
                return customEventHooks.makeEventStatus(false, false)
            elseif mpNum ~= 0 and LoadedCells[cellDescription].data.objectData[uniqueIndex] == nil then
                mwnet.LogAppend(enumerations.log.INFO, debugMessage .. " is a server-created object that is "
                    .. "no longer supposed to exist")
                return customEventHooks.makeEventStatus(false, false)
            elseif tableHelper.containsValue(config.disallowedActivateRefIds, object.refId) then
                mwnet.LogAppend(enumerations.log.INFO, debugMessage .. " is disallowed in the server config")
                return customEventHooks.makeEventStatus(false, false)
            end
        end
    end)

    -- Ignore packets with global variables that are listed under clientVariableScopes.globals.ignored
    customEventHooks.registerValidator("OnClientScriptGlobal", function(eventStatus, pid, variables)

        for id, variable in pairs(variables) do
            if tableHelper.containsValue(clientVariableScopes.globals.ignored, id) then
                mwnet.LogAppend(enumerations.log.INFO, "- Ignoring attempt at setting global variable " .. id ..
                    " because it is listed as an ignored variable in clientVariableScopes")
                return customEventHooks.makeEventStatus(false, false)
            end
        end
    end)

    -- Don't allow console commands from players who lack the permissions for them and haven't been asked
    -- to run the console commands by the server itself; kick them instead
    customEventHooks.registerValidator("OnConsoleCommand", function(eventStatus, pid, cellDescription, consoleCommand,
        objects, targetPlayers)

        local hasConsoleCommandQueued = tableHelper.containsValue(Players[pid].consoleCommandsQueued, consoleCommand)

        if not logicHandler.IsPlayerAllowedConsole(pid) and not hasConsoleCommandQueued then
            local debugMessage = "Rejected ConsoleCommand from " .. logicHandler.GetChatName(pid) ..
                " about " .. cellDescription .. " and kicked them due to them not being allowed to" ..
                " use the console"
            debugMessage = debugMessage .. "\n- consoleCommand: " .. consoleCommand
            mwnet.LogMessage(enumerations.log.INFO, debugMessage)
            mwnet.Kick(pid)
            return customEventHooks.makeEventStatus(false, false)
        end
    end)

end

eventHandler.InitializeDefaultHandlers = function()

    -- Upon receiving an actor death:
    -- 1) Add 1 to the kill count for its ID and send it to players
    -- 2) Add it to the cell's currently unusable containers
    -- 3) Request its container
    -- Note: points 2 and 3 are temporary and will be handled better when
    --       servers load up .esm data by default.
    customEventHooks.registerHandler("OnActorDeath", function(eventStatus, pid, cellDescription, actors)

        local cell = LoadedCells[cellDescription]

        mwnet.ClearKillChanges()
		
		if config.shareKills == true then

			for uniqueIndex, actor in pairs(actors) do
				if WorldInstance.data.kills[actor.refId] == nil then
					WorldInstance.data.kills[actor.refId] = 0
				end

				WorldInstance.data.kills[actor.refId] = WorldInstance.data.kills[actor.refId] + 1
				WorldInstance:QuicksaveToDrive()
				mwnet.AddKill(actor.refId, WorldInstance.data.kills[actor.refId])

				table.insert(cell.unusableContainerUniqueIndexes, uniqueIndex)
			end

			mwnet.SendWorldKillCount(pid, true)

		else
			
			if Players[pid].data.kills == nil then
				Players[pid].data.kills = {}
			end

			for uniqueIndex, actor in pairs(actors) do
			
				if Players[pid].data.kills[actor.refId] == nil then
					Players[pid].data.kills[actor.refId] = 0
				end

				Players[pid].data.kills[actor.refId] = Players[pid].data.kills[actor.refId] + 1
				Players[pid]:QuicksaveToDrive()
				
				if sendKills[uniqueIndex] == nil then
					sendKills[uniqueIndex] = {timestamp = os.time(), playersName = {}}
				end
				tableHelper.insertValueIfMissing(sendKills[uniqueIndex].playersName, string.lower(Players[pid].accountName))
				
				mwnet.AddKill(actor.refId, Players[pid].data.kills[actor.refId])
				
				for _, alliedName in ipairs(Players[pid].data.alliedPlayers) do	

					if logicHandler.GetPlayerByName(alliedName) then
					
						local alliedPid = logicHandler.GetPlayerByName(alliedName).pid
						
						if Players[alliedPid] ~= nil and Players[alliedPid]:IsLoggedIn() then	
						
							if Players[alliedPid].data.kills == nil then
								Players[alliedPid].data.kills = {}
							end
							
							if Players[alliedPid].data.kills[actor.refId] == nil then
								Players[alliedPid].data.kills[actor.refId] = 0
							end
							
							Players[alliedPid].data.kills[actor.refId] = Players[alliedPid].data.kills[actor.refId] + 1
							Players[alliedPid]:QuicksaveToDrive()
							tableHelper.insertValueIfMissing(sendKills[uniqueIndex].playersName, string.lower(Players[alliedPid].accountName))
							
						end
						
					end
					
				end

				table.insert(cell.unusableContainerUniqueIndexes, uniqueIndex)
				
			end		
			
			for targetIndex, actor in pairs(actors) do
			
				for _, targetName in ipairs(sendKills[targetIndex].playersName) do
				
					local targetPid = logicHandler.GetPlayerByName(targetName).pid
					
					if Players[targetPid] ~= nil and Players[targetPid]:IsLoggedIn() then
						mwnet.SendWorldKillCount(targetPid, false)
					end
					
				end
				
				sendKills[targetIndex] = nil
				
			end
			
		end

        cell:RequestContainers(pid, tableHelper.getArrayFromIndexes(actors))
    end)

    -- Upon accepting an object placement, request its container if it has one
    customEventHooks.registerHandler("OnObjectPlace", function(eventStatus, pid, cellDescription, objects)

        local containerUniqueIndexesRequested = {}
        local cell = LoadedCells[cellDescription]

        for uniqueIndex, object in pairs(objects) do
            if object.hasContainer == true then
                table.insert(containerUniqueIndexesRequested, uniqueIndex)
            end
        end

        if not tableHelper.isEmpty(containerUniqueIndexesRequested) then
            cell:RequestContainers(pid, containerUniqueIndexesRequested)
        end
    end)

    -- Upon accepting an object spawn, request its container
    customEventHooks.registerHandler("OnObjectSpawn", function(eventStatus, pid, cellDescription, objects)

        local cell = LoadedCells[cellDescription]
        cell:RequestContainers(pid, tableHelper.getArrayFromIndexes(objects))
    end)

    -- Don't allow state spam from clients
    customEventHooks.registerHandler("OnObjectState", function(eventStatus, pid, cellDescription, objects)

        local cell = LoadedCells[cellDescription]

        for uniqueIndex, object in pairs(objects) do

            if object.state == false then
                local player = Players[pid]

                if player.stateSpam == nil then player.stateSpam = {} end

                -- Track the number of ObjectState packets received from this player that have attempted
                -- to disable this object
                if player.stateSpam[uniqueIndex] == nil then
                    player.stateSpam[uniqueIndex] = 0
                else
                    player.stateSpam[uniqueIndex] = player.stateSpam[uniqueIndex] + 1
                    
                    -- Kick a player that continues the spam
                    if player.stateSpam[uniqueIndex] >= 25 then
                        player:Kick()
                        mwnet.LogAppend(enumerations.log.INFO, "- Kicked player " .. logicHandler.GetChatName(pid) ..
                            " for continuing state spam")
                    -- If the player has sent 5 false object states for the same uniqueIndex, delete the object
                    elseif player.stateSpam[uniqueIndex] >= 5 then
                        logicHandler.DeleteObjectForPlayer(pid, cellDescription, uniqueIndex)
                        mwnet.LogAppend(enumerations.log.INFO, "- Deleting state spam object")
                    end
                end
            end
        end
    end)

    -- Print object activations and send an ObjectActivate packet back to the player
    customEventHooks.registerHandler("OnObjectActivate", function(eventStatus, pid, cellDescription, objects, targetPlayers)

        if eventStatus.validDefaultHandler == false then return end

        local debugMessage = nil

        for uniqueIndex, object in pairs(objects) do
            debugMessage = "- "
            debugMessage = debugMessage .. uniqueIndex .. " has been activated by "

            if object.activatingPid == nil then
                debugMessage = debugMessage .. object.activatingRefId .. " " .. object.activatingUniqueIndex
            else
                debugMessage = debugMessage .. logicHandler.GetChatName(object.activatingPid)
            end

            mwnet.LogAppend(enumerations.log.INFO, debugMessage)
        end

        for targetPid, targetPlayer in pairs(targetPlayers) do
            debugMessage = "- "
            debugMessage = debugMessage .. logicHandler.GetChatName(targetPid) .. " has been activated by "

            if targetPlayer.activatingPid == nil then
                debugMessage = debugMessage .. targetPlayer.activatingRefId .. " " .. targetPlayer.activatingUniqueIndex
            else
                debugMessage = debugMessage .. logicHandler.GetChatName(targetPlayer.activatingPid)
            end

            mwnet.LogAppend(enumerations.log.INFO, debugMessage)
        end

        mwnet.CopyReceivedObjectListToStore()
        -- Objects can't be activated clientside without the server's approval, so we send
        -- the packet back to the player who sent it, but we avoid sending it to other
        -- players because OpenMW barely has any code for handling activations not from
        -- the local player
        -- i.e. sendToOtherPlayers is false and skipAttachedPlayer is false
        mwnet.SendObjectActivate(false, false)
    end)

    -- Print object hits
    customEventHooks.registerHandler("OnObjectHit", function(eventStatus, pid, cellDescription, objects, targetPlayers)

        if eventStatus.validDefaultHandler == false then return end

        local debugMessage = nil

        for uniqueIndex, object in pairs(objects) do
            debugMessage = "- "

            if object.hittingPid == nil then
                debugMessage = debugMessage .. object.hittingRefId .. " " .. object.hittingUniqueIndex
            else
                debugMessage = debugMessage .. logicHandler.GetChatName(object.hittingPid)
            end

            if object.hit.success == true then
                debugMessage = debugMessage .. " has successfully hit "
				
				if config.shareKills == false and object.hittingPid ~= nil then
				
					if sendKills[uniqueIndex] == nil then
						sendKills[uniqueIndex] = {timestamp = os.time(), playersName = {}}	
					else
						if os.time() - sendKills[uniqueIndex].timestamp >= 600 then
							sendKills[uniqueIndex] = {timestamp = os.time(), playersName = {}}
						else
							sendKills[uniqueIndex].timestamp = os.time()
						end
					end
					
					tableHelper.insertValueIfMissing(sendKills[uniqueIndex].playersName, string.lower(Players[object.hittingPid].accountName))
					
				end
				
            else
                debugMessage = debugMessage .. " has missed hitting "
            end

            debugMessage = debugMessage .. object.refId .. " " .. uniqueIndex

            mwnet.LogAppend(enumerations.log.INFO, debugMessage)
        end

        for targetPid, targetPlayer in pairs(targetPlayers) do
            debugMessage = "- "

            if targetPlayer.hittingPid == nil then
                debugMessage = debugMessage .. targetPlayer.hittingRefId .. " " .. targetPlayer.hittingUniqueIndex
            else
                debugMessage = debugMessage .. logicHandler.GetChatName(targetPlayer.hittingPid)
            end

            if targetPlayer.hit.success == true then
                debugMessage = debugMessage .. " has successfully hit "
            else
                debugMessage = debugMessage .. " has missed hitting "
            end

            debugMessage = debugMessage .. logicHandler.GetChatName(targetPid)

            mwnet.LogAppend(enumerations.log.VERBOSE, debugMessage)
        end
    end)

    -- Print object sounds and send an ObjectSound packet to other players
    customEventHooks.registerHandler("OnObjectSound", function(eventStatus, pid, cellDescription, objects, targetPlayers)

        if eventStatus.validDefaultHandler == false then return end

        local debugMessage = nil

        for uniqueIndex, object in pairs(objects) do
            debugMessage = "- " .. uniqueIndex .. " played sound " .. object.soundId

            mwnet.LogAppend(enumerations.log.INFO, debugMessage)
        end

        for targetPid, targetPlayer in pairs(targetPlayers) do
            debugMessage = "- " .. logicHandler.GetChatName(targetPid) .. " played sound " .. targetPlayer.soundId

            mwnet.LogAppend(enumerations.log.INFO, debugMessage)
        end

        mwnet.CopyReceivedObjectListToStore()
        -- Sounds are played unilaterally clientside before being sent to the server, so we
        -- send the packet to other players, but we avoid sending it to the original player
        -- i.e. sendToOtherPlayers is true and skipAttachedPlayer is true
        mwnet.SendObjectSound(true, true)
    end)

    -- Print object restocking and send an ObjectRestock packet back to the player
    customEventHooks.registerHandler("OnObjectRestock", function(eventStatus, pid, cellDescription, objects)

        if eventStatus.validDefaultHandler == false then return end

        local debugMessage = nil

        if pendingContainerRestocks[pid] == nil then
            pendingContainerRestocks[pid] = {}
        end
        if pendingContainerRestocks[pid][cellDescription] == nil then
            pendingContainerRestocks[pid][cellDescription] = {}
        end

        for uniqueIndex, object in pairs(objects) do
            mwnet.LogAppend(enumerations.log.INFO, "- Accepting restock request for " .. object.refId .. " " .. uniqueIndex)
            pendingContainerRestocks[pid][cellDescription][uniqueIndex] = true
        end

        mwnet.CopyReceivedObjectListToStore()
        -- Objects can't be restocked clientside without the server's approval, so we send
        -- the packet back to the player who sent it, but we avoid sending it to other
        -- players because the Container packet resulting from the restocking will get
        -- sent to them instead
        -- i.e. sendToOtherPlayers is false and skipAttachedPlayer is false
        mwnet.SendObjectRestock(false, false)
    end)

    -- Print object dialogue choice and send an ObjectDialogueChoice packet back to the player
    customEventHooks.registerHandler("OnObjectDialogueChoice", function(eventStatus, pid, cellDescription, objects)

        if eventStatus.validDefaultHandler == false then return end

        local debugMessage = nil

        for uniqueIndex, object in pairs(objects) do
            mwnet.LogAppend(enumerations.log.INFO, "- Accepting dialogue choice type " ..
                tableHelper.getIndexByValue(enumerations.dialogueChoice, object.dialogueChoiceType) ..
                " for " .. object.refId .. " " .. uniqueIndex)

            if object.dialogueChoiceType == enumerations.dialogueChoice.TOPIC then
                mwnet.LogAppend(enumerations.log.INFO, "- topic was " .. object.dialogueTopic)
            end
        end

        mwnet.CopyReceivedObjectListToStore()
        -- Dialogue choices cannot be triggered clientside without the server's approval,
        -- so we send the packet back to the player who sent it, but we avoid sending it to
        -- other players
        -- i.e. sendToOtherPlayers is false and skipAttachedPlayer is false
        mwnet.SendObjectDialogueChoice(false, false)
    end)

end

eventHandler.OnPlayerConnect = function(pid, playerName, nativeAuthentication)

    Players[pid] = Player(pid, playerName)
    Players[pid].name = playerName
    
    local eventStatus = customEventHooks.triggerValidators("OnPlayerConnect", {pid})
    
    if eventStatus.validDefaultHandler then 

        -- Send instanced spawn cell record now so it has time to arrive
        if config.useInstancedSpawn == true and config.instancedSpawn ~= nil then
            spawnUsed = tableHelper.shallowCopy(config.instancedSpawn)
            local originalCellDescription = spawnUsed.cellDescription
            spawnUsed.cellDescription = originalCellDescription .. " - Instance for " .. playerName

            mwnet.ClearRecords()
            mwnet.SetRecordType(enumerations.recordType["CELL"])
            packetBuilder.AddCellRecord(spawnUsed.cellDescription, {baseId = originalCellDescription})
            mwnet.SendRecordDynamic(pid, false, false)
        end

        -- Load high priority permanent records
        for _, storeType in ipairs(config.recordStoreLoadOrder[1]) do
            local recordStore = RecordStores[storeType]

            -- Load all the permanent records in this record store
            recordStore:LoadRecords(pid, recordStore.data.permanentRecords,
                tableHelper.getArrayFromIndexes(recordStore.data.permanentRecords))
        end

        mwnet.SetDifficulty(pid, config.difficulty)
        mwnet.SetConsoleAllowed(pid, config.allowConsole)
        mwnet.SetBedRestAllowed(pid, config.allowBedRest)
        mwnet.SetWildernessRestAllowed(pid, config.allowWildernessRest)
        mwnet.SetWaitAllowed(pid, config.allowWait)
        mwnet.SetPhysicsFramerate(pid, config.physicsFramerate)
        mwnet.SetEnforcedLogLevel(pid, config.enforcedLogLevel)
        mwnet.SendSettings(pid)

        logicHandler.SendClientScriptDisables(pid, false)
        logicHandler.SendClientScriptSettings(pid, false)

        mwnet.SetPlayerCollisionState(config.enablePlayerCollision)
        mwnet.SetActorCollisionState(config.enableActorCollision)
        mwnet.SetPlacedObjectCollisionState(config.enablePlacedObjectCollision)
        mwnet.UseActorCollisionForPlacedObjects(config.useActorCollisionForPlacedObjects)

        logicHandler.SendConfigCollisionOverrides(pid, false)

        WorldInstance:LoadTime(pid, false)

        local message = logicHandler.GetChatName(pid) .. " has joined the server"

        local ipAddress = mwnet.GetIP(pid)
        Players[pid].ipAddress = ipAddress

        if pidsByIpAddress[ipAddress] == nil then pidsByIpAddress[ipAddress] = {} end

        if not tableHelper.isEmpty(pidsByIpAddress[ipAddress]) then
            local otherPlayerNames = {}

            for _, otherPid in pairs(pidsByIpAddress[ipAddress]) do
                table.insert(otherPlayerNames, logicHandler.GetChatName(otherPid))
            end

            message = message .. ", from the same IP address as " .. tableHelper.concatenateArrayValues(otherPlayerNames, 1, ", ")
        end

        message = message .. ".\n"
        mwnet.SendMessage(pid, message, true)

        if tableHelper.getCount(pidsByIpAddress[ipAddress]) + 1 > config.maxClientsPerIP then
            message = logicHandler.GetChatName(pid) .. " has been kicked because this server allows a maximum of " ..
                config.maxClientsPerIP .. " clients from the same IP address.\n"
            mwnet.SendMessage(pid, message, true)
            mwnet.Kick(pid)
            Players[pid] = nil
            return
        else
            table.insert(pidsByIpAddress[ipAddress], pid)
        end

        if nativeAuthentication ~= nil then
            -- Native credentials are saved before character creation completes.
            -- A disconnected new player can therefore authenticate again without
            -- having a gameplay document yet. Resume chargen instead of loading
            -- a nonexistent file (which would stop the entire server).
            if nativeAuthentication.isNewAccount or not Players[pid]:HasAccount() then
                Players[pid]:RegisterAuthenticated()
                message = "You have successfully registered.\n" .. config.chatWindowInstructions
            else
                Players[pid]:LoadFromDrive()
                if tableHelper.containsValue(banList.playerNames,
                    string.lower(Players[pid].accountName)) then
                    Players[pid]:SaveIpAddress()
                    Players[pid]:Message(Players[pid].accountName .. " is banned from this server.\n")
                    mwnet.BanAddress(mwnet.GetIP(pid))
                    return
                else
                    Players[pid]:FinishLogin()
                    message = "You have successfully logged in.\n" .. config.chatWindowInstructions
                end
            end
            mwnet.SendMessage(pid, message, false)

            if WorldInstance:HasRunStartupScripts() == false then
                Players[pid]:Message(config.startupScriptsInstructions)
            end
        else
            message = "Welcome " .. playerName .. "\nYou have " .. tostring(config.loginTime) ..
                " seconds to"

            if Players[pid]:HasAccount() then
                message = message .. " log in.\n"
                guiHelper.ShowLogin(pid)
            else
                message = message .. " register.\n"
                guiHelper.ShowRegister(pid)
            end

            mwnet.SendMessage(pid, message, false)

            Players[pid].loginTimerId = mwnet.CreateTimerEx("OnLoginTimeExpiration",
                time.seconds(config.loginTime), "is", pid, Players[pid].accountName)
            mwnet.StartTimer(Players[pid].loginTimerId)
        end
    end
    
    customEventHooks.triggerHandlers("OnPlayerConnect", eventStatus, {pid})
end

eventHandler.OnPlayerDisconnect = function(pid)

    pendingObjectPlaceEvents[pid] = nil
    pendingObjectMutationEvents[pid] = nil

    local message = logicHandler.GetChatName(pid) .. " has left the server.\n"
    mwnet.SendMessage(pid, message, true)

    -- If this player has disconnected before properly logging in, remove their pid
    -- from the table tracking IP addresses
    if mwnet.GetIP(pid) == "" then
        for ipAddress, pids in pairs(pidsByIpAddress) do
            if tableHelper.containsValue(pids, pid) then
                tableHelper.removeValue(pids, pid)
            end
        end
    end

    if Players[pid] ~= nil then
        if Players[pid]:IsLoggedIn() then
            local eventStatus = customEventHooks.triggerValidators("OnPlayerDisconnect", {pid})
            
            if eventStatus.validDefaultHandler then

                local ipAddress = Players[pid].ipAddress

                if pidsByIpAddress[ipAddress] ~= nil and tableHelper.containsValue(pidsByIpAddress[ipAddress], pid) then
                    tableHelper.removeValue(pidsByIpAddress[ipAddress], pid)
                end

                Players[pid].data.timestamps.lastDisconnect = os.time()
                Players[pid].data.timestamps.lastSessionDuration = os.time() - Players[pid].data.timestamps.lastLogin

                -- Adjust the time left for this player's active spells
                Players[pid]:UpdateActiveSpellTimes()

                Players[pid]:DeleteSummons()

                -- Was this player confiscating from someone? If so, clear that
                if Players[pid].confiscationTargetName ~= nil then
                    local targetName = Players[pid].confiscationTargetName
                    local targetPlayer = logicHandler.GetPlayerByName(targetName)
                    targetPlayer:SetConfiscationState(false)
                end

                Players[pid]:SaveCell(packetReader.GetPlayerPacketTables(pid, "PlayerCellChange"))
                Players[pid]:SaveStatsDynamic(packetReader.GetPlayerPacketTables(pid, "PlayerStatsDynamic"))
                mwnet.LogMessage(enumerations.log.INFO, "Saving player " .. logicHandler.GetChatName(pid))
                Players[pid]:SaveToDrive()

                -- Unload every cell for this player
                for index, loadedCellDescription in pairs(Players[pid].cellsLoaded) do
                    local eventStatus = customEventHooks.triggerValidators("OnCellUnload", {pid, loadedCellDescription})
                    if eventStatus.validDefaultHandler then
                        logicHandler.UnloadCellForPlayer(pid, loadedCellDescription)
                    end
                    customEventHooks.triggerHandlers("OnCellUnload", eventStatus, {pid, loadedCellDescription})
                end

                if Players[pid].data.location.regionName ~= nil then
                    logicHandler.UnloadRegionForPlayer(pid, Players[pid].data.location.regionName)
                end
            end
            
            customEventHooks.triggerHandlers("OnPlayerDisconnect", eventStatus, {pid})
            
            Players[pid]:Destroy()
            Players[pid] = nil
        end
    end

    -- If the server is now empty, quick saving of data isn't important anymore, so do a slower save of
    -- the world and record store data to human-readable JSON
    if tableHelper.isEmpty(Players) then
        WorldInstance:SaveToDrive()

        for _, recordStore in pairs(RecordStores) do
            recordStore:DeleteUnlinkedRecords()
            recordStore:SaveToDrive()
        end
    end
end

eventHandler.OnGUIAction = function(pid, idGui, data)

    if Players[pid] ~= nil then
        
        data = tostring(data) -- data can be numeric, but we should convert it to a string
        
        local eventStatus = customEventHooks.triggerValidators("OnGUIAction", {pid, idGui, data})
        
        if eventStatus.validDefaultHandler then
        
            if Players[pid]:IsLoggedIn() then

                if idGui == config.customMenuIds.confiscate and Players[pid].confiscationTargetName ~= nil then

                    local targetName = Players[pid].confiscationTargetName
                    local targetPlayer = logicHandler.GetPlayerByName(targetName)
                    local numericIndex = tonumber(data)

                    if targetPlayer == nil or numericIndex == nil then
                        if targetPlayer ~= nil then
                            targetPlayer:SetConfiscationState(false)
                        end
                        Players[pid].confiscationTargetName = nil
                        return
                    end

                    -- Because the window's item index starts from 0 while the Lua table for
                    -- inventories starts from 1, adjust the former here
                    local inventoryItemIndex = math.floor(numericIndex) + 1
                    local item = targetPlayer.data.inventory[inventoryItemIndex]

                    if item ~= nil then

                        inventoryHelper.addItem(Players[pid].data.inventory, item.refId, item.count, item.charge,
                            item.enchantmentCharge, item.soul)
                        Players[pid]:LoadItemChanges({item}, enumerations.inventory.ADD)

                        -- If the item is equipped by the target, unequip it first
                        if inventoryHelper.containsItem(targetPlayer.data.equipment, item.refId, item.charge) then
                            local equipmentItemIndex = inventoryHelper.getItemIndex(targetPlayer.data.equipment,
                                item.refId, item.charge)
                            targetPlayer.data.equipment[equipmentItemIndex] = nil
                        end

                        targetPlayer.data.inventory[inventoryItemIndex] = nil
                        tableHelper.cleanNils(targetPlayer.data.inventory)

                        Players[pid]:Message("You've confiscated " .. item.refId .. " from " ..
                            targetName .. "\n")

                        if targetPlayer:IsLoggedIn() then
                            targetPlayer:LoadItemChanges({item}, enumerations.inventory.REMOVE)
                        end
                    else
                        Players[pid]:Message("Invalid item index\n")
                    end

                    targetPlayer:SetConfiscationState(false)
                    targetPlayer:QuicksaveToDrive()

                    Players[pid].confiscationTargetName = nil

                elseif idGui == config.customMenuIds.menuHelper and Players[pid].currentCustomMenu ~= nil then

                    local numericButton = tonumber(data)
                    if numericButton == nil or Players[pid].displayedMenuButtons == nil then
                        Players[pid].currentCustomMenu = nil
                        return
                    end

                    local buttonIndex = math.floor(numericButton) + 1
                    local buttonPressed = Players[pid].displayedMenuButtons[buttonIndex]
                    if buttonPressed == nil then
                        Players[pid].currentCustomMenu = nil
                        return
                    end

                    local destination = menuHelper.GetButtonDestination(pid, buttonPressed)
                    if destination == nil then
                        Players[pid].currentCustomMenu = nil
                        return
                    end

                    Players[pid].previousCustomMenu = Players[pid].currentCustomMenu
                    menuHelper.ProcessEffects(pid, destination.effects)

                    if destination.targetMenu ~= nil then
                        menuHelper.DisplayMenu(pid, destination.targetMenu)
                        Players[pid].currentCustomMenu = destination.targetMenu
                    else
                        Players[pid].currentCustomMenu = nil
                    end
                end
            else
                if idGui == guiHelper.ID.LOGIN then
                    if data == nil then
                        Players[pid]:Message("Incorrect password!\n")
                        guiHelper.ShowLogin(pid)
                        return
                    end

                    Players[pid]:LoadFromDrive()
                    local passwordSalt = Players[pid].data.login.passwordSalt

                    if Players[pid].data.login.passwordHash ~= mwnet.GetSHA256Hash(data .. passwordSalt) then
                        Players[pid]:Message("Incorrect password!\n")
                        guiHelper.ShowLogin(pid)
                        return
                    end

                    -- Is this player on the banlist? If so, store their new IP and ban them
                    if tableHelper.containsValue(banList.playerNames, string.lower(Players[pid].accountName)) == true then
                        Players[pid]:SaveIpAddress()

                        Players[pid]:Message(Players[pid].accountName .. " is banned from this server.\n")
                        mwnet.BanAddress(mwnet.GetIP(pid))
                    else
                        Players[pid]:FinishLogin()
                        Players[pid]:Message("You have successfully logged in.\n" .. config.chatWindowInstructions)

                        if WorldInstance:HasRunStartupScripts() == false then
                            Players[pid]:Message(config.startupScriptsInstructions)
                        end
                    end
                elseif idGui == guiHelper.ID.REGISTER then
                    if Players[pid]:HasAccount() then
                        mwnet.LogMessage(enumerations.log.ERROR, "Warning! " .. logicHandler.GetChatName(pid) ..
                            " replied to login for existing account with registration attempt and has been banned")
                        table.insert(banList.ipAddresses, ipAddress)
                        SaveBanList()
                        mwnet.BanAddress(mwnet.GetIP(pid))
                        return
                    elseif data == nil then
                        Players[pid]:Message("Password can not be empty\n")
                        guiHelper.ShowRegister(pid)
                        return
                    end
                    Players[pid]:Register(data)
                    Players[pid]:Message("You have successfully registered.\n" .. config.chatWindowInstructions)

                    if WorldInstance:HasRunStartupScripts() == false then
                        Players[pid]:Message(config.startupScriptsInstructions)
                    end
                end
            end
        end
        
        customEventHooks.triggerHandlers("OnGUIAction", eventStatus, {pid, idGui, data})
    end

    return false
end

eventHandler.OnPlayerSendMessage = function(pid, message)

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        mwnet.LogMessage(enumerations.log.INFO, logicHandler.GetChatName(pid) .. ": " .. message)

        local eventStatus = customEventHooks.triggerValidators("OnPlayerSendMessage", {pid, message})
            
        if eventStatus.validDefaultHandler then
            -- Is this a chat command? If so, pass it over to the commandHandler
            if message:sub(1, 1) == '/' then

                local command = (message:sub(2, #message)):split(" ")
                commandHandler.ProcessCommand(pid, command)
            else
                local message = color.White .. logicHandler.GetChatName(pid) .. ": " .. message .. "\n"

                -- Check for chat overrides that add extra text
                if Players[pid]:IsServerStaff() then

                    if Players[pid]:IsServerOwner() then
                        message = config.rankColors.serverOwner .. "[Owner] " .. message
                    elseif Players[pid]:IsAdmin() then
                        message = config.rankColors.admin .. "[Admin] " .. message
                    elseif Players[pid]:IsModerator() then
                        message = config.rankColors.moderator .. "[Mod] " .. message
                    end
                end

                mwnet.SendMessage(pid, message, true)
            end
        end
        
        customEventHooks.triggerHandlers("OnPlayerSendMessage", eventStatus, {pid, message})
    end
end

eventHandler.OnPlayerEndCharGen = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local eventStatus = customEventHooks.triggerValidators("OnPlayerEndCharGen", {pid})
        if eventStatus.validDefaultHandler then
            Players[pid]:EndCharGen()
        end
        customEventHooks.triggerHandlers("OnPlayerEndCharGen", eventStatus, {pid})
        customEventHooks.triggerHandlers("OnPlayerAuthentified", eventStatus, {pid})
    end
end

eventHandler.OnGenericPlayerEvent = function(pid, packetType)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local playerPacket = packetReader.GetPlayerPacketTables(pid, packetType)

        local eventStatus = customEventHooks.triggerValidators("On" .. packetType, {pid, playerPacket})
        if eventStatus.validDefaultHandler then
            Players[pid]:SaveDataByPacketType(packetType, playerPacket)
        end
        customEventHooks.triggerHandlers("On" .. packetType, eventStatus, {pid, playerPacket})
    end
end

eventHandler.OnPlayerAttribute = function(pid)
    local pendingEvent = pendingPlayerAttributeEvents[pid]
    pendingPlayerAttributeEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        Players[pid]:SaveDataByPacketType("PlayerAttribute", pendingEvent.playerPacket)
        customEventHooks.triggerHandlers("OnPlayerAttribute", pendingEvent.eventStatus,
            {pid, pendingEvent.playerPacket})
    end
end

eventHandler.OnPlayerAttributeIntent = function(pid)
    pendingPlayerAttributeEvents[pid] = nil
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local playerPacket = packetReader.GetPlayerPacketTables(pid, "PlayerAttribute")
    local eventStatus = customEventHooks.triggerValidators("OnPlayerAttribute",
        {pid, playerPacket})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnPlayerAttribute", eventStatus,
            {pid, playerPacket})
        return false
    end
    pendingPlayerAttributeEvents[pid] = {
        eventStatus = eventStatus,
        playerPacket = playerPacket
    }
    return true
end

eventHandler.OnPlayerAttributeIntentRejected = function(pid)
    local pendingEvent = pendingPlayerAttributeEvents[pid]
    pendingPlayerAttributeEvents[pid] = nil
    if pendingEvent == nil then
        return
    end
    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnPlayerAttribute", eventStatus,
        {pid, pendingEvent.playerPacket})
end

eventHandler.OnPlayerSkill = function(pid)
    local pendingEvent = pendingPlayerSkillEvents[pid]
    pendingPlayerSkillEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        Players[pid]:SaveDataByPacketType("PlayerSkill", pendingEvent.playerPacket)
        customEventHooks.triggerHandlers("OnPlayerSkill", pendingEvent.eventStatus,
            {pid, pendingEvent.playerPacket})
    end
end

eventHandler.OnPlayerSkillIntent = function(pid)
    pendingPlayerSkillEvents[pid] = nil
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local playerPacket = packetReader.GetPlayerPacketTables(pid, "PlayerSkill")
    local eventStatus = customEventHooks.triggerValidators("OnPlayerSkill",
        {pid, playerPacket})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnPlayerSkill", eventStatus,
            {pid, playerPacket})
        return false
    end
    pendingPlayerSkillEvents[pid] = {
        eventStatus = eventStatus,
        playerPacket = playerPacket
    }
    return true
end

eventHandler.OnPlayerSkillIntentRejected = function(pid)
    local pendingEvent = pendingPlayerSkillEvents[pid]
    pendingPlayerSkillEvents[pid] = nil
    if pendingEvent == nil then
        return
    end
    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnPlayerSkill", eventStatus,
        {pid, pendingEvent.playerPacket})
end

eventHandler.OnPlayerLevel = function(pid)
    local pendingEvent = pendingPlayerLevelEvents[pid]
    pendingPlayerLevelEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        Players[pid]:SaveDataByPacketType("PlayerLevel", pendingEvent.playerPacket)
        customEventHooks.triggerHandlers("OnPlayerLevel", pendingEvent.eventStatus,
            {pid, pendingEvent.playerPacket})
    end
end

eventHandler.OnPlayerLevelIntent = function(pid)
    pendingPlayerLevelEvents[pid] = nil
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local playerPacket = packetReader.GetPlayerPacketTables(pid, "PlayerLevel")
    local eventStatus = customEventHooks.triggerValidators("OnPlayerLevel",
        {pid, playerPacket})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnPlayerLevel", eventStatus,
            {pid, playerPacket})
        return false
    end
    pendingPlayerLevelEvents[pid] = {
        eventStatus = eventStatus,
        playerPacket = playerPacket
    }
    return true
end

eventHandler.OnPlayerLevelIntentRejected = function(pid)
    local pendingEvent = pendingPlayerLevelEvents[pid]
    pendingPlayerLevelEvents[pid] = nil
    if pendingEvent == nil then
        return
    end
    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnPlayerLevel", eventStatus,
        {pid, pendingEvent.playerPacket})
end

eventHandler.OnPlayerShapeshift = function(pid)
    local pendingEvent = pendingPlayerShapeshiftEvents[pid]
    pendingPlayerShapeshiftEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        Players[pid]:SaveDataByPacketType("PlayerShapeshift", pendingEvent.playerPacket)
        customEventHooks.triggerHandlers("OnPlayerShapeshift", pendingEvent.eventStatus,
            {pid, pendingEvent.playerPacket})
    end
end

eventHandler.OnPlayerShapeshiftIntent = function(pid)
    pendingPlayerShapeshiftEvents[pid] = nil
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local playerPacket = packetReader.GetPlayerPacketTables(pid, "PlayerShapeshift")
    local eventStatus = customEventHooks.triggerValidators("OnPlayerShapeshift",
        {pid, playerPacket})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnPlayerShapeshift", eventStatus,
            {pid, playerPacket})
        return false
    end

    pendingPlayerShapeshiftEvents[pid] = {
        eventStatus = eventStatus,
        playerPacket = playerPacket
    }
    return true
end

eventHandler.OnPlayerShapeshiftIntentRejected = function(pid, reason)
    local pendingEvent = pendingPlayerShapeshiftEvents[pid]
    pendingPlayerShapeshiftEvents[pid] = nil
    if pendingEvent ~= nil then
        local eventStatus = customEventHooks.makeEventStatus(false,
            pendingEvent.eventStatus.validCustomHandlers)
        customEventHooks.triggerHandlers("OnPlayerShapeshift", eventStatus,
            {pid, pendingEvent.playerPacket})
    end
    local rejectionStatus = customEventHooks.makeEventStatus(false, true)
    customEventHooks.triggerHandlers("OnPlayerShapeshiftIntentRejected", rejectionStatus,
        {pid, reason})
end

eventHandler.OnPlayerEquipment = function(pid)
    local pendingEvent = pendingPlayerEquipmentEvents[pid]
    pendingPlayerEquipmentEvents[pid] = nil

    if pendingEvent == nil then
        eventHandler.OnGenericPlayerEvent(pid, "PlayerEquipment")
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        Players[pid]:SaveDataByPacketType("PlayerEquipment", pendingEvent.playerPacket)
        customEventHooks.triggerHandlers("OnPlayerEquipment", pendingEvent.eventStatus,
            {pid, pendingEvent.playerPacket})
    end
end

eventHandler.OnPlayerEquipmentIntent = function(pid)
    pendingPlayerEquipmentEvents[pid] = nil

    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local playerPacket = packetReader.GetPlayerPacketTables(pid, "PlayerEquipment")
    local eventStatus = customEventHooks.triggerValidators("OnPlayerEquipment",
        {pid, playerPacket})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnPlayerEquipment", eventStatus,
            {pid, playerPacket})
        return false
    end

    pendingPlayerEquipmentEvents[pid] = {
        eventStatus = eventStatus,
        playerPacket = playerPacket
    }
    return true
end

eventHandler.OnPlayerEquipmentIntentRejected = function(pid)
    local pendingEvent = pendingPlayerEquipmentEvents[pid]
    pendingPlayerEquipmentEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnPlayerEquipment", eventStatus,
        {pid, pendingEvent.playerPacket})
end

eventHandler.OnPlayerInventory = function(pid)
    local pendingEvent = pendingPlayerInventoryEvents[pid]
    pendingPlayerInventoryEvents[pid] = nil

    if pendingEvent == nil then
        eventHandler.OnGenericPlayerEvent(pid, "PlayerInventory")
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        Players[pid]:SaveDataByPacketType("PlayerInventory", pendingEvent.playerPacket)
        customEventHooks.triggerHandlers("OnPlayerInventory", pendingEvent.eventStatus,
            {pid, pendingEvent.playerPacket})
    end
end

eventHandler.OnPlayerInventoryIntent = function(pid)
    pendingPlayerInventoryEvents[pid] = nil

    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local playerPacket = packetReader.GetPlayerPacketTables(pid, "PlayerInventory")
    local eventStatus = customEventHooks.triggerValidators("OnPlayerInventory", {pid, playerPacket})

    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnPlayerInventory", eventStatus, {pid, playerPacket})
        return false
    end

    pendingPlayerInventoryEvents[pid] = {
        eventStatus = eventStatus,
        playerPacket = playerPacket
    }
    return true
end

eventHandler.OnPlayerInventoryIntentRejected = function(pid)
    local pendingEvent = pendingPlayerInventoryEvents[pid]
    pendingPlayerInventoryEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnPlayerInventory", eventStatus,
        {pid, pendingEvent.playerPacket})
end

eventHandler.OnPlayerAttackIntent = function(pid, isRanged, targetPid, refNum, mpNum, strength)
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local eventStatus = customEventHooks.triggerValidators("OnPlayerAttackIntent",
        {pid, isRanged, targetPid, refNum, mpNum, strength})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnPlayerAttackIntent", eventStatus,
            {pid, isRanged, targetPid, refNum, mpNum, strength})
        return false
    end
    return true
end

eventHandler.OnPlayerAttackIntentRejected = function(pid, reason)
    local eventStatus = customEventHooks.makeEventStatus(false, true)
    customEventHooks.triggerHandlers("OnPlayerAttackIntentRejected", eventStatus,
        {pid, reason})
end

eventHandler.OnPlayerCastIntent = function(pid, isItem, pressed, targetPid, refNum, mpNum)
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local eventStatus = customEventHooks.triggerValidators("OnPlayerCastIntent",
        {pid, isItem, pressed, targetPid, refNum, mpNum})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnPlayerCastIntent", eventStatus,
            {pid, isItem, pressed, targetPid, refNum, mpNum})
    end
    return eventStatus.validDefaultHandler
end

eventHandler.OnPlayerCastIntentRejected = function(pid, reason)
    local eventStatus = customEventHooks.makeEventStatus(false, true)
    customEventHooks.triggerHandlers("OnPlayerCastIntentRejected", eventStatus,
        {pid, reason})
end

eventHandler.OnPlayerSpellbook = function(pid)
    eventHandler.OnGenericPlayerEvent(pid, "PlayerSpellbook")
end

eventHandler.OnPlayerCooldowns = function(pid)
    eventHandler.OnGenericPlayerEvent(pid, "PlayerCooldowns")
end

eventHandler.OnPlayerQuickKeys = function(pid)
    eventHandler.OnGenericPlayerEvent(pid, "PlayerQuickKeys")
end

-- This notification follows a committed native recovery, not a client proposal.
eventHandler.OnActorRecovered = function(pid, cellDescription)
    local cell = LoadedCells[cellDescription]
    if cell ~= nil then
        cell:SaveActorPositions()
        cell:QuicksaveToDrive()
    end
    customEventHooks.triggerHandlers("OnActorRecovered", customEventHooks.makeEventStatus(true, true),
        {pid, cellDescription})
end

eventHandler.OnPlayerSpellsActive = function(pid)
    local pendingEvent = pendingPlayerSpellsActiveEvents[pid]
    pendingPlayerSpellsActiveEvents[pid] = nil
    if pendingEvent == nil then
        if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
            return
        end

        local playerPacket = packetReader.GetPlayerPacketTables(
            pid, "PlayerSpellsActive")
        Players[pid]:SaveSpellsActive(playerPacket)
        if playerPacket.action == enumerations.spellbook.SET and next(playerPacket.spellsActive) == nil then
            -- Native death/respawn clears must survive an immediate reconnect.
            Players[pid]:QuicksaveToDrive()
        end
        local eventStatus = customEventHooks.makeEventStatus(true, true)
        customEventHooks.triggerHandlers("OnPlayerSpellsActive", eventStatus,
            {pid, playerPacket})
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        Players[pid]:SaveSpellsActive(pendingEvent.playerPacket)

        -- Native validation has committed the complete change before this
        -- compatibility callback. Relay only that accepted change.
        mwnet.SendSpellsActiveChanges(pid, true, true)
        customEventHooks.triggerHandlers("OnPlayerSpellsActive", pendingEvent.eventStatus,
            {pid, pendingEvent.playerPacket})
    end
end

eventHandler.OnPlayerSpellsActiveIntent = function(pid)
    pendingPlayerSpellsActiveEvents[pid] = nil
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local playerPacket = packetReader.GetPlayerPacketTables(pid, "PlayerSpellsActive")
    local eventStatus = customEventHooks.triggerValidators("OnPlayerSpellsActive",
        {pid, playerPacket})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnPlayerSpellsActive", eventStatus,
            {pid, playerPacket})
        return false
    end

    pendingPlayerSpellsActiveEvents[pid] = {
        eventStatus = eventStatus,
        playerPacket = playerPacket
    }
    return true
end

eventHandler.OnPlayerSpellsActiveIntentRejected = function(pid, reason)
    local pendingEvent = pendingPlayerSpellsActiveEvents[pid]
    pendingPlayerSpellsActiveEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    mwnet.LogAppend(enumerations.log.WARN,
        "- Rejected PlayerSpellsActive after script validation: " .. reason)
    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnPlayerSpellsActive", eventStatus,
        {pid, pendingEvent.playerPacket})
end

eventHandler.OnPlayerCellChangeIntent = function(pid, destinationCell)
    pendingPlayerCellChangeEvents[pid] = nil
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local playerPacket = packetReader.GetPlayerPacketTables(pid, "PlayerCellChange")
    local currentCellDescription = playerPacket.location.cell
    local previousCellDescription = Players[pid].data.location.cell
    if currentCellDescription ~= destinationCell then
        return false
    end

    local forbidden = tableHelper.containsValue(config.forbiddenCells,
        currentCellDescription)
    local eventStatus
    if forbidden then
        eventStatus = customEventHooks.makeEventStatus(false, false)
    else
        eventStatus = customEventHooks.triggerValidators("OnPlayerCellChange",
            {pid, playerPacket, previousCellDescription})
    end
    pendingPlayerCellChangeEvents[pid] = {
        eventStatus = eventStatus,
        playerPacket = playerPacket,
        previousCellDescription = previousCellDescription,
        forbidden = forbidden
    }
    return not forbidden and eventStatus.validDefaultHandler
end

eventHandler.OnPlayerCellChangeIntentRejected = function(pid, destinationCell, reason)
    local pendingEvent = pendingPlayerCellChangeEvents[pid]
    pendingPlayerCellChangeEvents[pid] = nil
    if pendingEvent == nil or Players[pid] == nil then
        return
    end

    Players[pid].data.location.posX = mwnet.GetPosX(pid)
    Players[pid].data.location.posY = mwnet.GetPosY(pid)
    Players[pid].data.location.posZ = mwnet.GetPosZ(pid)
    Players[pid]:LoadCell()
    if pendingEvent.forbidden then
        mwnet.MessageBox(pid, -1, "You are forbidden from entering that area.")
    else
        mwnet.LogAppend(enumerations.log.WARN,
            "- Rejected PlayerCellChange to " .. destinationCell .. ": " .. reason)
        local eventStatus = customEventHooks.makeEventStatus(false,
            pendingEvent.eventStatus.validCustomHandlers)
        customEventHooks.triggerHandlers("OnPlayerCellChange", eventStatus,
            {pid, pendingEvent.playerPacket,
                pendingEvent.previousCellDescription})
    end
end

eventHandler.OnPlayerCellChange = function(pid)
    local pendingEvent = pendingPlayerCellChangeEvents[pid]
    pendingPlayerCellChangeEvents[pid] = nil
    if pendingEvent == nil or Players[pid] == nil or
        not Players[pid]:IsLoggedIn() then
        return
    end

    local currentCellDescription = pendingEvent.playerPacket.location.cell
    local previousCellDescription = pendingEvent.previousCellDescription
    -- If this player is changing their region, add them to the visitors of the new
    -- region while removing them from the visitors of their old region.
    if mwnet.IsChangingRegion(pid) then
        local regionName = string.lower(mwnet.GetRegion(pid))
        if regionName ~= "" then
            local debugMessage = logicHandler.GetChatName(pid) .. " has "
            local hasFinishedInitialTeleportation =
                Players[pid].hasFinishedInitialTeleportation
            local previousCellIsStillLoaded = tableHelper.containsValue(
                Players[pid].cellsLoaded, previousCellDescription)
            local isTeleported = not previousCellIsStillLoaded or
                not hasFinishedInitialTeleportation
            debugMessage = debugMessage ..
                (isTeleported and "teleported" or "walked") ..
                " to region " .. regionName .. "\n"
            mwnet.LogMessage(enumerations.log.INFO, debugMessage)
            logicHandler.LoadRegionForPlayer(pid, regionName, isTeleported)
        end

        local previousRegionName = Players[pid].data.location.regionName
        if previousRegionName ~= nil and previousRegionName ~= regionName then
            logicHandler.UnloadRegionForPlayer(pid, previousRegionName)
        end
        Players[pid].data.location.regionName = regionName
        Players[pid].hasFinishedInitialTeleportation = true
    end

    Players[pid]:SaveCell(pendingEvent.playerPacket)
    Players[pid]:SaveStatsDynamic(
        packetReader.GetPlayerPacketTables(pid, "PlayerStatsDynamic"))
    Players[pid]:QuicksaveToDrive()
    if LoadedCells[currentCellDescription] ~= nil then
        logicHandler.ExchangeGeneratedRecords(pid,
            LoadedCells[currentCellDescription].visitors)
    end
    if config.shareMapExploration == true then
        WorldInstance:SaveMapExploration(pid)
        WorldInstance:QuicksaveToDrive()
    end

    customEventHooks.triggerHandlers("OnPlayerCellChange",
        pendingEvent.eventStatus,
        {pid, pendingEvent.playerPacket, previousCellDescription})
end

eventHandler.OnPlayerDeath = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local eventStatus = customEventHooks.triggerValidators("OnPlayerDeath", {pid})
        if eventStatus.validDefaultHandler then
            Players[pid]:ProcessDeath()
        end
        customEventHooks.triggerHandlers("OnPlayerDeath", eventStatus, {pid})
    end
end

eventHandler.OnPlayerJournal = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then

        local playerPacket = packetReader.GetPlayerPacketTables(pid, "PlayerJournal")

        local eventStatus = customEventHooks.triggerValidators("OnPlayerJournal", {pid, playerPacket})
        if eventStatus.validDefaultHandler then
            if config.shareJournal == true then
                WorldInstance:SaveJournal(playerPacket)

                -- Send this PlayerJournal packet to other players (sendToOthersPlayers is true),
                -- but skip sending it to the player we got it from (skipAttachedPlayer is true)
                mwnet.SendJournalChanges(pid, true, true)
            else
                Players[pid]:SaveJournal(playerPacket)
            end
        end
        customEventHooks.triggerHandlers("OnPlayerJournal", eventStatus, {pid, playerPacket})
    end
end

eventHandler.OnPlayerFaction = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then

        local action = mwnet.GetFactionChangesAction(pid)
        
        local eventStatus = customEventHooks.triggerValidators("OnPlayerFaction", {pid, action})
        
        if eventStatus.validDefaultHandler then
            if action == enumerations.faction.RANK then
                if config.shareFactionRanks == true then

                    WorldInstance:SaveFactionRanks(pid)
                    -- Send this PlayerFaction packet to other players (sendToOthersPlayers is true),
                    -- but skip sending it to the player we got it from (skipAttachedPlayer is true)
                    mwnet.SendFactionChanges(pid, true, true)
                else
                    Players[pid]:SaveFactionRanks()
                end
            elseif action == enumerations.faction.EXPULSION then
                if config.shareFactionExpulsion == true then

                    WorldInstance:SaveFactionExpulsion(pid)
                    -- As above, send this to everyone other than the original sender
                    mwnet.SendFactionChanges(pid, true, true)
                else
                    Players[pid]:SaveFactionExpulsion()
                end
            elseif action == enumerations.faction.REPUTATION then
                if config.shareFactionReputation == true then
                    WorldInstance:SaveFactionReputation(pid)

                    -- As above, send this to everyone other than the original sender
                    mwnet.SendFactionChanges(pid, true, true)
                else
                    Players[pid]:SaveFactionReputation()
                end
            end
        end
        
        customEventHooks.triggerHandlers("OnPlayerFaction", eventStatus, {pid, action})
    end
end

eventHandler.OnPlayerTopic = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local eventStatus = customEventHooks.triggerValidators("OnPlayerTopic", {pid})
        
        if eventStatus.validDefaultHandler then
            if config.shareTopics == true then
                WorldInstance:SaveTopics(pid)
                -- Send this PlayerTopic packet to other players (sendToOthersPlayers is true),
                -- but skip sending it to the player we got it from (skipAttachedPlayer is true)
                mwnet.SendTopicChanges(pid, true, true)
            else
                Players[pid]:SaveTopics()
            end
        end
        
        customEventHooks.triggerHandlers("OnPlayerTopic", eventStatus, {pid})
    end
end

eventHandler.OnPlayerBounty = function(pid)
    local eventStatus = pendingPlayerBountyEvents[pid]
    pendingPlayerBountyEvents[pid] = nil
    if eventStatus == nil then
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        if config.shareBounty == true then
            WorldInstance:SaveBounty(pid)

            -- Bounty packets are special in that they are always sent
            -- to all players, but only affect their target player on
            -- any given client
            --
            -- To set the same bounty for each LocalPlayer, we need
            -- to separately set each player as the target and
            -- send the packet
            local bountyValue = mwnet.GetBounty(pid)

            for playerIndex, player in pairs(Players) do
                if player.pid ~= pid then
                    mwnet.SetBounty(player.pid, bountyValue)
                    mwnet.SendBounty(player.pid)
                end
            end
        else
            Players[pid]:SaveBounty()
        end

        customEventHooks.triggerHandlers("OnPlayerBounty", eventStatus, {pid})
    end
end

eventHandler.OnPlayerBountyIntent = function(pid)
    pendingPlayerBountyEvents[pid] = nil
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local eventStatus = customEventHooks.triggerValidators("OnPlayerBounty", {pid})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnPlayerBounty", eventStatus, {pid})
        return false
    end
    pendingPlayerBountyEvents[pid] = eventStatus
    return true
end

eventHandler.OnPlayerBountyIntentRejected = function(pid, reason)
    local eventStatus = pendingPlayerBountyEvents[pid]
    pendingPlayerBountyEvents[pid] = nil
    if eventStatus ~= nil then
        eventStatus = customEventHooks.makeEventStatus(false,
            eventStatus.validCustomHandlers)
        customEventHooks.triggerHandlers("OnPlayerBounty", eventStatus, {pid})
    end
    local rejectionStatus = customEventHooks.makeEventStatus(false, true)
    customEventHooks.triggerHandlers("OnPlayerBountyIntentRejected", rejectionStatus,
        {pid, reason})
end

eventHandler.OnPlayerJailComplete = function(pid, sentenceId)
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return
    end

    local eventStatus = customEventHooks.makeEventStatus(true, true)
    customEventHooks.triggerHandlers("OnPlayerJailComplete", eventStatus,
        {pid, sentenceId})
end

eventHandler.OnPlayerReputation = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local eventStatus = customEventHooks.triggerValidators("OnPlayerReputation", {pid})
        
        if eventStatus.validDefaultHandler then
            if config.shareReputation == true then

                WorldInstance:SaveReputation(pid)
                -- Send this PlayerReputation packet to other players (sendToOthersPlayers is true),
                -- but skip sending it to the player we got it from (skipAttachedPlayer is true)
                mwnet.SendReputation(pid, true, true)
            else
                Players[pid]:SaveReputation()
            end
        
        end
        customEventHooks.triggerHandlers("OnPlayerReputation", eventStatus, {pid})
    end
end

eventHandler.OnPlayerBook = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local eventStatus = customEventHooks.triggerValidators("OnPlayerBook", {pid})
        if eventStatus.validDefaultHandler then
            Players[pid]:AddBooks()
        end
        customEventHooks.triggerHandlers("OnPlayerBook", eventStatus, {pid})
    end
end

eventHandler.OnPlayerItemUseIntent = function(pid)
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        return false
    end

    local itemRefId = mwnet.GetUsedItemRefId(pid)
    local eventStatus = customEventHooks.triggerValidators(
        "OnPlayerItemUseIntent", {pid, itemRefId})
    customEventHooks.triggerHandlers(
        "OnPlayerItemUseIntent", eventStatus, {pid, itemRefId})
    return eventStatus.validDefaultHandler
end

eventHandler.OnPlayerItemUseIntentRejected = function(pid, reason)
    local eventStatus = customEventHooks.makeEventStatus(false, true)
    customEventHooks.triggerHandlers(
        "OnPlayerItemUseIntentRejected", eventStatus, {pid, reason})
end

eventHandler.OnPlayerItemUse = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local itemRefId = mwnet.GetUsedItemRefId(pid)
        local eventStatus = customEventHooks.triggerValidators("OnPlayerItemUse", {pid, itemRefId})
        local serverResolved = mwnet.IsUsedItemServerResolved(pid)
        
        if eventStatus.validDefaultHandler or serverResolved then
            mwnet.LogMessage(enumerations.log.INFO, logicHandler.GetChatName(pid) .. " used inventory item " .. itemRefId)

            -- Server-resolved consumables are presentation-only on the client.
            -- Other item uses retain the 0.8.1 approval behavior.
            mwnet.SendItemUse(pid)
        end
        customEventHooks.triggerHandlers("OnPlayerItemUse", eventStatus, {pid, itemRefId})
    end
end

eventHandler.OnPlayerMiscellaneous = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local changeType = mwnet.GetMiscellaneousChangeType(pid)

        if changeType == enumerations.miscellaneous.MARK_LOCATION then
            local eventStatus = customEventHooks.triggerValidators("OnPlayerMarkLocation", {pid})
            if eventStatus.validDefaultHandler then
                Players[pid]:SaveMarkLocation()
            end
            customEventHooks.triggerHandlers("OnPlayerMarkLocation", eventStatus, {pid})
        elseif changeType == enumerations.miscellaneous.SELECTED_SPELL then
            local eventStatus = customEventHooks.triggerValidators("OnPlayerSelectedSpell", {pid})
            if eventStatus.validDefaultHandler then
                Players[pid]:SaveSelectedSpell()
            end
            customEventHooks.triggerHandlers("OnPlayerSelectedSpell", eventStatus, {pid})
        end
    end
end

eventHandler.OnCellLoad = function(pid, cellDescription)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local eventStatus = customEventHooks.triggerValidators("OnCellLoad", {pid, cellDescription})
        if eventStatus.validDefaultHandler then
            logicHandler.LoadCellForPlayer(pid, cellDescription)
        end
        customEventHooks.triggerHandlers("OnCellLoad", eventStatus, {pid, cellDescription})
    else
        mwnet.LogMessage(enumerations.log.WARN, "Undefined behavior: invalid player " .. pid ..
            " loaded cell " .. cellDescription)
    end
end

eventHandler.OnCellUnload = function(pid, cellDescription)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local eventStatus = customEventHooks.triggerValidators("OnCellUnload", {pid, cellDescription})
        if eventStatus.validDefaultHandler then
            logicHandler.UnloadCellForPlayer(pid, cellDescription)
        end
        customEventHooks.triggerHandlers("OnCellUnload", eventStatus, {pid, cellDescription})
    end
end

eventHandler.OnCellDeletion = function(cellDescription)
    local eventStatus = customEventHooks.triggerValidators("OnCellDeletion", {cellDescription})
    if eventStatus.validDefaultHandler then
        logicHandler.UnloadCell(cellDescription)
    end
    customEventHooks.triggerHandlers("OnCellDeletion", eventStatus, {cellDescription})
end

eventHandler.OnGenericActorEvent = function(pid, cellDescription, packetType)

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        if LoadedCells[cellDescription] ~= nil then

            mwnet.ReadReceivedActorList()
            local actors = packetReader.GetActorPacketTables(packetType).actors

            local eventStatus = customEventHooks.triggerValidators("On" .. packetType,
                {pid, cellDescription, actors})

            if eventStatus.validDefaultHandler then

                mwnet.LogMessage(enumerations.log.INFO, "Saving " .. packetType ..
                    " from " .. logicHandler.GetChatName(pid) .. " about " .. cellDescription)

                LoadedCells[cellDescription]:SaveActorsByPacketType(packetType, actors)
            end
            customEventHooks.triggerHandlers("On" .. packetType, eventStatus,
                {pid, cellDescription, actors})
        else
            mwnet.LogMessage(enumerations.log.WARN, "Undefined behavior: " .. logicHandler.GetChatName(pid) ..
                " sent " .. packetType .. " for unloaded " .. cellDescription)
        end
    else
        mwnet.Kick(pid)
    end
end

eventHandler.OnActorList = function(pid, cellDescription)
    local pendingByCell = pendingActorListEvents[pid]
    local pendingEvent = nil
    if pendingByCell ~= nil then
        pendingEvent = pendingByCell[cellDescription]
        pendingByCell[cellDescription] = nil
        if next(pendingByCell) == nil then
            pendingActorListEvents[pid] = nil
        end
    end
    if pendingEvent == nil then
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() and
        LoadedCells[cellDescription] ~= nil then
        LoadedCells[cellDescription]:SaveActorsByPacketType("ActorList",
            pendingEvent.actors)
        customEventHooks.triggerHandlers("OnActorList", pendingEvent.eventStatus,
            {pid, cellDescription, pendingEvent.actors})
    end
end

eventHandler.OnActorListIntent = function(pid, cellDescription)
    if pendingActorListEvents[pid] == nil then
        pendingActorListEvents[pid] = {}
    end
    pendingActorListEvents[pid][cellDescription] = nil

    if Players[pid] == nil or not Players[pid]:IsLoggedIn() or
        LoadedCells[cellDescription] == nil then
        if next(pendingActorListEvents[pid]) == nil then
            pendingActorListEvents[pid] = nil
        end
        return false
    end

    mwnet.ReadReceivedActorList()
    local actors = packetReader.GetActorPacketTables("ActorList").actors
    local eventStatus = customEventHooks.triggerValidators("OnActorList",
        {pid, cellDescription, actors})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnActorList", eventStatus,
            {pid, cellDescription, actors})
        if next(pendingActorListEvents[pid]) == nil then
            pendingActorListEvents[pid] = nil
        end
        return false
    end

    pendingActorListEvents[pid][cellDescription] = {
        eventStatus = eventStatus,
        actors = actors
    }
    return true
end

eventHandler.OnActorListIntentRejected = function(pid, cellDescription)
    local pendingByCell = pendingActorListEvents[pid]
    if pendingByCell == nil then
        return
    end
    local pendingEvent = pendingByCell[cellDescription]
    pendingByCell[cellDescription] = nil
    if next(pendingByCell) == nil then
        pendingActorListEvents[pid] = nil
    end
    if pendingEvent == nil then
        return
    end

    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnActorList", eventStatus,
        {pid, cellDescription, pendingEvent.actors})
end

eventHandler.OnActorEquipment = function(pid, cellDescription)
    local pendingByCell = pendingActorEquipmentEvents[pid]
    local pendingEvent = nil
    if pendingByCell ~= nil then
        pendingEvent = pendingByCell[cellDescription]
        pendingByCell[cellDescription] = nil
        if next(pendingByCell) == nil then
            pendingActorEquipmentEvents[pid] = nil
        end
    end
    if pendingEvent == nil then
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() and
        LoadedCells[cellDescription] ~= nil then
        LoadedCells[cellDescription]:SaveActorsByPacketType("ActorEquipment",
            pendingEvent.actors)
        customEventHooks.triggerHandlers("OnActorEquipment", pendingEvent.eventStatus,
            {pid, cellDescription, pendingEvent.actors})
    end
end

eventHandler.OnActorEquipmentIntent = function(pid, cellDescription)
    if pendingActorEquipmentEvents[pid] == nil then
        pendingActorEquipmentEvents[pid] = {}
    end
    pendingActorEquipmentEvents[pid][cellDescription] = nil

    if Players[pid] == nil or not Players[pid]:IsLoggedIn() or
        LoadedCells[cellDescription] == nil then
        if next(pendingActorEquipmentEvents[pid]) == nil then
            pendingActorEquipmentEvents[pid] = nil
        end
        return false
    end

    mwnet.ReadReceivedActorList()
    local actors = packetReader.GetActorPacketTables("ActorEquipment").actors
    local eventStatus = customEventHooks.triggerValidators("OnActorEquipment",
        {pid, cellDescription, actors})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnActorEquipment", eventStatus,
            {pid, cellDescription, actors})
        if next(pendingActorEquipmentEvents[pid]) == nil then
            pendingActorEquipmentEvents[pid] = nil
        end
        return false
    end

    pendingActorEquipmentEvents[pid][cellDescription] = {
        eventStatus = eventStatus,
        actors = actors
    }
    return true
end

eventHandler.OnActorEquipmentIntentRejected = function(pid, cellDescription)
    local pendingByCell = pendingActorEquipmentEvents[pid]
    if pendingByCell == nil then
        return
    end
    local pendingEvent = pendingByCell[cellDescription]
    pendingByCell[cellDescription] = nil
    if next(pendingByCell) == nil then
        pendingActorEquipmentEvents[pid] = nil
    end
    if pendingEvent == nil then
        return
    end

    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnActorEquipment", eventStatus,
        {pid, cellDescription, pendingEvent.actors})
end

eventHandler.OnActorSpellsActive = function(pid, cellDescription)
    local pendingByCell = pendingActorSpellsActiveEvents[pid]
    local pendingEvent = nil
    if pendingByCell ~= nil then
        pendingEvent = pendingByCell[cellDescription]
        pendingByCell[cellDescription] = nil
        if next(pendingByCell) == nil then
            pendingActorSpellsActiveEvents[pid] = nil
        end
    end
    if pendingEvent == nil then
        if Players[pid] == nil or not Players[pid]:IsLoggedIn() or
            LoadedCells[cellDescription] == nil then
            return
        end

        mwnet.ReadReceivedActorList()
        local actors = packetReader.GetActorPacketTables(
            "ActorSpellsActive").actors
        LoadedCells[cellDescription]:SaveActorsByPacketType(
            "ActorSpellsActive", actors)
        local eventStatus = customEventHooks.makeEventStatus(true, true)
        customEventHooks.triggerHandlers("OnActorSpellsActive", eventStatus,
            {pid, cellDescription, actors})
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() and
        LoadedCells[cellDescription] ~= nil then
        LoadedCells[cellDescription]:SaveActorsByPacketType("ActorSpellsActive",
            pendingEvent.actors)
        customEventHooks.triggerHandlers("OnActorSpellsActive", pendingEvent.eventStatus,
            {pid, cellDescription, pendingEvent.actors})
    end
end

eventHandler.OnActorSpellsActiveIntent = function(pid, cellDescription)
    if pendingActorSpellsActiveEvents[pid] == nil then
        pendingActorSpellsActiveEvents[pid] = {}
    end
    pendingActorSpellsActiveEvents[pid][cellDescription] = nil

    if Players[pid] == nil or not Players[pid]:IsLoggedIn() or
        LoadedCells[cellDescription] == nil then
        if next(pendingActorSpellsActiveEvents[pid]) == nil then
            pendingActorSpellsActiveEvents[pid] = nil
        end
        return false
    end

    mwnet.ReadReceivedActorList()
    local actors = packetReader.GetActorPacketTables("ActorSpellsActive").actors
    local eventStatus = customEventHooks.triggerValidators("OnActorSpellsActive",
        {pid, cellDescription, actors})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnActorSpellsActive", eventStatus,
            {pid, cellDescription, actors})
        if next(pendingActorSpellsActiveEvents[pid]) == nil then
            pendingActorSpellsActiveEvents[pid] = nil
        end
        return false
    end

    pendingActorSpellsActiveEvents[pid][cellDescription] = {
        eventStatus = eventStatus,
        actors = actors
    }
    return true
end

eventHandler.OnActorSpellsActiveIntentRejected = function(pid, cellDescription, reason)
    local pendingByCell = pendingActorSpellsActiveEvents[pid]
    if pendingByCell == nil then
        return
    end
    local pendingEvent = pendingByCell[cellDescription]
    pendingByCell[cellDescription] = nil
    if next(pendingByCell) == nil then
        pendingActorSpellsActiveEvents[pid] = nil
    end
    if pendingEvent == nil then
        return
    end

    mwnet.LogAppend(enumerations.log.WARN,
        "- Rejected ActorSpellsActive after script validation: " .. reason)
    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnActorSpellsActive", eventStatus,
        {pid, cellDescription, pendingEvent.actors})
end

eventHandler.OnActorAI = function(pid, cellDescription)
    local pendingByCell = pendingActorAiEvents[pid]
    local pendingEvent = nil
    if pendingByCell ~= nil then
        pendingEvent = pendingByCell[cellDescription]
        pendingByCell[cellDescription] = nil
        if next(pendingByCell) == nil then
            pendingActorAiEvents[pid] = nil
        end
    end
    if pendingEvent == nil then
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() and
        LoadedCells[cellDescription] ~= nil then
        mwnet.ReadReceivedActorList()
        mwnet.CopyReceivedActorListToStore()

        -- The canonical commit has already accepted this package. Relay it to
        -- the other visitors while retaining the legacy OnActorAI boundary.
        mwnet.SendActorAI(true, true)
        customEventHooks.triggerHandlers("OnActorAI", pendingEvent,
            {pid, cellDescription})
    end
end

eventHandler.OnActorAIIntent = function(pid, cellDescription)
    if pendingActorAiEvents[pid] == nil then
        pendingActorAiEvents[pid] = {}
    end
    pendingActorAiEvents[pid][cellDescription] = nil

    if Players[pid] == nil or not Players[pid]:IsLoggedIn() or
        LoadedCells[cellDescription] == nil then
        if next(pendingActorAiEvents[pid]) == nil then
            pendingActorAiEvents[pid] = nil
        end
        return false
    end

    local eventStatus = customEventHooks.triggerValidators("OnActorAI",
        {pid, cellDescription})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnActorAI", eventStatus,
            {pid, cellDescription})
        if next(pendingActorAiEvents[pid]) == nil then
            pendingActorAiEvents[pid] = nil
        end
        return false
    end

    pendingActorAiEvents[pid][cellDescription] = eventStatus
    return true
end

eventHandler.OnActorAIIntentRejected = function(pid, cellDescription, reason)
    local pendingByCell = pendingActorAiEvents[pid]
    if pendingByCell == nil then
        return
    end
    local pendingEvent = pendingByCell[cellDescription]
    pendingByCell[cellDescription] = nil
    if next(pendingByCell) == nil then
        pendingActorAiEvents[pid] = nil
    end
    if pendingEvent == nil then
        return
    end

    mwnet.LogAppend(enumerations.log.WARN,
        "- Rejected ActorAI after script validation: " .. reason)
    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.validCustomHandlers)
    customEventHooks.triggerHandlers("OnActorAI", eventStatus,
        {pid, cellDescription})
end

eventHandler.OnActorAttackIntent = function(pid, cellDescription, actorIndex, isRanged,
    targetPid, refNum, mpNum, strength)

    if Players[pid] == nil or not Players[pid]:IsLoggedIn() or
        LoadedCells[cellDescription] == nil then
        return false
    end

    mwnet.ReadReceivedActorList()
    local eventStatus = customEventHooks.triggerValidators("OnActorAttackIntent",
        {pid, cellDescription, actorIndex, isRanged, targetPid, refNum, mpNum, strength})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnActorAttackIntent", eventStatus,
            {pid, cellDescription, actorIndex, isRanged, targetPid, refNum, mpNum, strength})
        return false
    end
    return true
end

eventHandler.OnActorAttackIntentRejected = function(pid, cellDescription, actorIndex, reason)
    local eventStatus = customEventHooks.makeEventStatus(false, true)
    customEventHooks.triggerHandlers("OnActorAttackIntentRejected", eventStatus,
        {pid, cellDescription, actorIndex, reason})
end

eventHandler.OnActorCastIntent = function(pid, cellDescription, actorIndex, isItem,
    pressed, targetPid, refNum, mpNum)
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() or
        LoadedCells[cellDescription] == nil then
        return false
    end

    local eventStatus = customEventHooks.triggerValidators("OnActorCastIntent",
        {pid, cellDescription, actorIndex, isItem, pressed, targetPid, refNum, mpNum})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnActorCastIntent", eventStatus,
            {pid, cellDescription, actorIndex, isItem, pressed, targetPid, refNum, mpNum})
    end
    return eventStatus.validDefaultHandler
end

eventHandler.OnActorCastIntentRejected = function(pid, cellDescription, actorIndex, reason)
    local eventStatus = customEventHooks.makeEventStatus(false, true)
    customEventHooks.triggerHandlers("OnActorCastIntentRejected", eventStatus,
        {pid, cellDescription, actorIndex, reason})
end

eventHandler.OnActorDeath = function(pid, cellDescription)

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        if LoadedCells[cellDescription] ~= nil then

            mwnet.ReadReceivedActorList()
            local actors = packetReader.GetActorPacketTables("ActorDeath").actors

            local eventStatus = customEventHooks.triggerValidators("OnActorDeath", {pid, cellDescription, actors})

            if eventStatus.validDefaultHandler then

                mwnet.LogMessage(enumerations.log.INFO, "Saving ActorDeath from " .. logicHandler.GetChatName(pid) ..
                    " about " .. cellDescription)

                for uniqueIndex, actor in pairs(actors) do
                    local deathReason = "committed suicide"
                    local debugMessage = "- " .. uniqueIndex .. ", deathReason: "

                    if actor.killer.pid ~= nil then
                        deathReason = "killed by player " .. logicHandler.GetChatName(actor.killer.pid)
                    elseif actor.killer.name ~= "" then
                        deathReason = "killed by actor " .. actor.killer.refId .. " " .. actor.killer.uniqueIndex
                    end

                    mwnet.LogAppend(enumerations.log.INFO, debugMessage .. deathReason)
                end

                LoadedCells[cellDescription]:SaveActorsByPacketType("ActorDeath", actors)
            end
            customEventHooks.triggerHandlers("OnActorDeath", eventStatus, {pid, cellDescription, actors})
        else
            mwnet.LogMessage(enumerations.log.WARN, "Undefined behavior: " .. logicHandler.GetChatName(pid) ..
                " sent ActorDeath for unloaded " .. cellDescription)
        end
    end
end

eventHandler.OnActorCellChangeIntent = function(pid, cellDescription)
    if pendingActorCellChangeEvents[pid] == nil then
        pendingActorCellChangeEvents[pid] = {}
    end
    pendingActorCellChangeEvents[pid][cellDescription] = nil

    if Players[pid] == nil or not Players[pid]:IsLoggedIn() or
        LoadedCells[cellDescription] == nil then
        if next(pendingActorCellChangeEvents[pid]) == nil then
            pendingActorCellChangeEvents[pid] = nil
        end
        return false
    end

    local eventStatus = customEventHooks.triggerValidators("OnActorCellChange",
        {pid, cellDescription})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnActorCellChange", eventStatus,
            {pid, cellDescription})
        if next(pendingActorCellChangeEvents[pid]) == nil then
            pendingActorCellChangeEvents[pid] = nil
        end
        return false
    end

    pendingActorCellChangeEvents[pid][cellDescription] = eventStatus
    return true
end

eventHandler.OnActorCellChangeIntentRejected = function(pid, cellDescription, reason)
    local pendingByCell = pendingActorCellChangeEvents[pid]
    if pendingByCell == nil then
        return
    end
    local eventStatus = pendingByCell[cellDescription]
    pendingByCell[cellDescription] = nil
    if next(pendingByCell) == nil then
        pendingActorCellChangeEvents[pid] = nil
    end
    if eventStatus == nil then
        return
    end

    mwnet.LogAppend(enumerations.log.WARN,
        "- Rejected ActorCellChange: " .. reason)
    eventStatus = customEventHooks.makeEventStatus(false,
        eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnActorCellChange", eventStatus,
        {pid, cellDescription})
end

eventHandler.OnActorCellChange = function(pid, cellDescription)
    local pendingByCell = pendingActorCellChangeEvents[pid]
    local eventStatus = nil
    if pendingByCell ~= nil then
        eventStatus = pendingByCell[cellDescription]
        pendingByCell[cellDescription] = nil
        if next(pendingByCell) == nil then
            pendingActorCellChangeEvents[pid] = nil
        end
    end
    if eventStatus == nil then
        return
    end

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() and
        LoadedCells[cellDescription] ~= nil then
        LoadedCells[cellDescription]:SaveActorCellChanges(pid)
        customEventHooks.triggerHandlers("OnActorCellChange", eventStatus,
            {pid, cellDescription})
    end
end

eventHandler.OnGenericObjectEvent = function(pid, cellDescription, packetType)

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then

        mwnet.ReadReceivedObjectList()
        local packetOrigin = mwnet.GetObjectListOrigin()
        local clientScript
        mwnet.LogAppend(enumerations.log.INFO, "- packetOrigin was " ..
            tableHelper.getIndexByValue(enumerations.packetOrigin, packetOrigin))

        if logicHandler.IsPacketFromConsole(packetOrigin) and not logicHandler.IsPlayerAllowedConsole(pid) then
            mwnet.Kick(pid)
            mwnet.SendMessage(pid, logicHandler.GetChatName(pid) .. consoleKickMessage, true)
            return
        elseif logicHandler.IsPacketFromClientScript(packetOrigin) then
            clientScript = mwnet.GetObjectListClientScript()
            mwnet.LogAppend(enumerations.log.INFO, "- clientScript was " .. clientScript)
        end

        local isCellLoaded = LoadedCells[cellDescription] ~= nil

        if not isCellLoaded and logicHandler.DoesPacketOriginRequireLoadedCell(packetOrigin) then
            mwnet.LogMessage(enumerations.log.WARN, "Invalid " .. packetType ..
                logicHandler.GetChatName(pid) .. " used impossible packetOrigin for unloaded " .. cellDescription)
            return
        end

        local packetTables = packetReader.GetObjectPacketTables(packetType)
        local objects = packetTables.objects
        local targetPlayers = packetTables.players

        if not tableHelper.isEmpty(objects) or not tableHelper.isEmpty(targetPlayers) then

            if not isCellLoaded then
                logicHandler.LoadCell(cellDescription)
            end

            local eventStatus = customEventHooks.triggerValidators("On" .. packetType,
                {pid, cellDescription, objects, targetPlayers})

            if eventStatus.validDefaultHandler then

                local debugMessage = "Accepted " .. packetType .. " from " .. logicHandler.GetChatName(pid) ..
                    " about " .. cellDescription .. " for "

                if not tableHelper.isEmpty(objects) then
                    debugMessage = debugMessage .. "objects: "
                    local includeComma = false

                    for uniqueIndex, object in pairs(objects) do
                        if includeComma then debugMessage = debugMessage .. ", " end
                        debugMessage = debugMessage .. object.refId .. " " .. uniqueIndex
                        includeComma = true
                    end
                end

                if not tableHelper.isEmpty(targetPlayers) then
                    local chatNames = logicHandler.GetChatNames(tableHelper.getArrayFromIndexes(targetPlayers))
                    debugMessage = debugMessage .. "players: " .. tableHelper.concatenateArrayValues(chatNames, 1, ", ")
                end

                mwnet.LogMessage(enumerations.log.INFO, debugMessage)
                
                LoadedCells[cellDescription]:SaveObjectsByPacketType(packetType, objects)
                LoadedCells[cellDescription]:LoadObjectsByPacketType(packetType, pid, objects,
                    tableHelper.getArrayFromIndexes(objects), true)
            end

            customEventHooks.triggerHandlers("On" .. packetType, eventStatus,
                {pid, cellDescription, objects, targetPlayers})

            if not isCellLoaded then
                logicHandler.UnloadCell(cellDescription)
            end
        end
    else
        mwnet.Kick(pid)
    end
end

eventHandler.OnObjectActivate = function(pid, cellDescription)
    eventHandler.OnObjectMutationCommitted(pid, cellDescription, "ObjectActivate")
end

eventHandler.OnObjectHit = function(pid, cellDescription)
    eventHandler.OnGenericObjectEvent(pid, cellDescription, "ObjectHit")
end

eventHandler.OnObjectSound = function(pid, cellDescription)
    eventHandler.OnGenericObjectEvent(pid, cellDescription, "ObjectSound")
end

eventHandler.OnObjectPlace = function(pid, cellDescription)
    local pendingEvent = pendingObjectPlaceEvents[pid]
    pendingObjectPlaceEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    local objects = pendingEvent.objects
    local targetPlayers = pendingEvent.targetPlayers
    local debugMessage = "Accepted ObjectPlace from " ..
        logicHandler.GetChatName(pid) .. " about " .. cellDescription .. " for objects: "
    local includeComma = false
    for uniqueIndex, object in pairs(objects) do
        if includeComma then debugMessage = debugMessage .. ", " end
        debugMessage = debugMessage .. object.refId .. " " .. uniqueIndex
        includeComma = true
    end
    mwnet.LogMessage(enumerations.log.INFO, debugMessage)

    LoadedCells[cellDescription]:SaveObjectsByPacketType("ObjectPlace", objects)
    LoadedCells[cellDescription]:LoadObjectsByPacketType("ObjectPlace", pid, objects,
        tableHelper.getArrayFromIndexes(objects), true)
    customEventHooks.triggerHandlers("OnObjectPlace", pendingEvent.eventStatus,
        {pid, cellDescription, objects, targetPlayers})

    if not pendingEvent.wasCellLoaded then
        logicHandler.UnloadCell(cellDescription)
    end
end

eventHandler.OnObjectPlaceIntent = function(pid, cellDescription)
    pendingObjectPlaceEvents[pid] = nil
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        mwnet.Kick(pid)
        return false
    end

    mwnet.ReadReceivedObjectList()
    local packetOrigin = mwnet.GetObjectListOrigin()
    mwnet.LogAppend(enumerations.log.INFO, "- packetOrigin was " ..
        tableHelper.getIndexByValue(enumerations.packetOrigin, packetOrigin))
    if logicHandler.IsPacketFromConsole(packetOrigin) and
        not logicHandler.IsPlayerAllowedConsole(pid) then
        mwnet.Kick(pid)
        mwnet.SendMessage(pid, logicHandler.GetChatName(pid) .. consoleKickMessage, true)
        return false
    elseif logicHandler.IsPacketFromClientScript(packetOrigin) then
        mwnet.LogAppend(enumerations.log.INFO, "- clientScript was " ..
            mwnet.GetObjectListClientScript())
    end

    local wasCellLoaded = LoadedCells[cellDescription] ~= nil
    if not wasCellLoaded and logicHandler.DoesPacketOriginRequireLoadedCell(packetOrigin) then
        mwnet.LogMessage(enumerations.log.WARN, "Invalid ObjectPlace" ..
            logicHandler.GetChatName(pid) .. " used impossible packetOrigin for unloaded " ..
            cellDescription)
        return false
    end

    local packetTables = packetReader.GetObjectPacketTables("ObjectPlace")
    local objects = packetTables.objects
    local targetPlayers = packetTables.players
    if tableHelper.isEmpty(objects) and tableHelper.isEmpty(targetPlayers) then
        return false
    end
    if not wasCellLoaded then
        logicHandler.LoadCell(cellDescription)
    end

    local eventStatus = customEventHooks.triggerValidators("OnObjectPlace",
        {pid, cellDescription, objects, targetPlayers})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("OnObjectPlace", eventStatus,
            {pid, cellDescription, objects, targetPlayers})
        if not wasCellLoaded then
            logicHandler.UnloadCell(cellDescription)
        end
        return false
    end

    pendingObjectPlaceEvents[pid] = {
        eventStatus = eventStatus,
        objects = objects,
        targetPlayers = targetPlayers,
        wasCellLoaded = wasCellLoaded
    }
    return true
end

eventHandler.OnObjectPlaceIntentRejected = function(pid, cellDescription, reason)
    local pendingEvent = pendingObjectPlaceEvents[pid]
    pendingObjectPlaceEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    mwnet.LogAppend(enumerations.log.WARN,
        "- Rejected ObjectPlace after script validation: " .. reason)
    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnObjectPlace", eventStatus,
        {pid, cellDescription, pendingEvent.objects, pendingEvent.targetPlayers})
    if not pendingEvent.wasCellLoaded then
        logicHandler.UnloadCell(cellDescription)
    end
end

eventHandler.OnObjectMutationIntent = function(pid, cellDescription, packetType)
    pendingObjectMutationEvents[pid] = nil
    if Players[pid] == nil or not Players[pid]:IsLoggedIn() then
        mwnet.Kick(pid)
        return false
    end

    mwnet.ReadReceivedObjectList()
    local packetOrigin = mwnet.GetObjectListOrigin()
    mwnet.LogAppend(enumerations.log.INFO, "- packetOrigin was " ..
        tableHelper.getIndexByValue(enumerations.packetOrigin, packetOrigin))
    if logicHandler.IsPacketFromConsole(packetOrigin) and
        not logicHandler.IsPlayerAllowedConsole(pid) then
        mwnet.Kick(pid)
        mwnet.SendMessage(pid, logicHandler.GetChatName(pid) .. consoleKickMessage, true)
        return false
    elseif logicHandler.IsPacketFromClientScript(packetOrigin) then
        mwnet.LogAppend(enumerations.log.INFO, "- clientScript was " ..
            mwnet.GetObjectListClientScript())
    end

    local wasCellLoaded = LoadedCells[cellDescription] ~= nil
    if not wasCellLoaded and logicHandler.DoesPacketOriginRequireLoadedCell(packetOrigin) then
        mwnet.LogMessage(enumerations.log.WARN, "Invalid " .. packetType .. " from " ..
            logicHandler.GetChatName(pid) .. " used impossible packetOrigin for unloaded " ..
            cellDescription)
        return false
    end

    local packetTables = packetReader.GetObjectPacketTables(packetType)
    local objects = packetTables.objects
    local targetPlayers = packetTables.players
    if tableHelper.isEmpty(objects) then
        return false
    end
    if not wasCellLoaded then
        logicHandler.LoadCell(cellDescription)
    end

    local eventStatus = customEventHooks.triggerValidators("On" .. packetType,
        {pid, cellDescription, objects, targetPlayers})
    if not eventStatus.validDefaultHandler then
        customEventHooks.triggerHandlers("On" .. packetType, eventStatus,
            {pid, cellDescription, objects, targetPlayers})
        if not wasCellLoaded then
            logicHandler.UnloadCell(cellDescription)
        end
        return false
    end

    pendingObjectMutationEvents[pid] = {
        eventStatus = eventStatus,
        objects = objects,
        targetPlayers = targetPlayers,
        packetType = packetType,
        cellDescription = cellDescription,
        wasCellLoaded = wasCellLoaded
    }
    return true
end

eventHandler.OnObjectMutationCommitted = function(pid, cellDescription, packetType)
    local pendingEvent = pendingObjectMutationEvents[pid]
    pendingObjectMutationEvents[pid] = nil
    if pendingEvent == nil then
        return
    end
    if pendingEvent.cellDescription ~= cellDescription or
        pendingEvent.packetType ~= packetType then
        if not pendingEvent.wasCellLoaded then
            logicHandler.UnloadCell(pendingEvent.cellDescription)
        end
        return
    end

    local objects = pendingEvent.objects
    local targetPlayers = pendingEvent.targetPlayers
    local debugMessage = "Accepted " .. packetType .. " from " ..
        logicHandler.GetChatName(pid) .. " about " .. cellDescription .. " for objects: "
    local includeComma = false
    for uniqueIndex, object in pairs(objects) do
        if includeComma then debugMessage = debugMessage .. ", " end
        debugMessage = debugMessage .. object.refId .. " " .. uniqueIndex
        includeComma = true
    end
    mwnet.LogMessage(enumerations.log.INFO, debugMessage)

    if packetType ~= "ObjectMove" and packetType ~= "ObjectRotate" then
        LoadedCells[cellDescription]:SaveObjectsByPacketType(packetType, objects)
        LoadedCells[cellDescription]:LoadObjectsByPacketType(packetType, pid, objects,
            tableHelper.getArrayFromIndexes(objects), true)
    end
    customEventHooks.triggerHandlers("On" .. packetType, pendingEvent.eventStatus,
        {pid, cellDescription, objects, targetPlayers})

    if not pendingEvent.wasCellLoaded then
        logicHandler.UnloadCell(cellDescription)
    end
end

eventHandler.OnObjectMutationIntentRejected = function(pid, cellDescription, packetType, reason)
    local pendingEvent = pendingObjectMutationEvents[pid]
    pendingObjectMutationEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    mwnet.LogAppend(enumerations.log.WARN,
        "- Rejected " .. packetType .. " after script validation: " .. reason)
    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("On" .. packetType, eventStatus,
        {pid, cellDescription, pendingEvent.objects, pendingEvent.targetPlayers})
    if not pendingEvent.wasCellLoaded then
        logicHandler.UnloadCell(pendingEvent.cellDescription)
    end
end

eventHandler.OnObjectSpawn = function(pid, cellDescription)
    eventHandler.OnObjectMutationCommitted(pid, cellDescription, "ObjectSpawn")
end

eventHandler.OnObjectDelete = function(pid, cellDescription)
    eventHandler.OnObjectMutationCommitted(pid, cellDescription, "ObjectDelete")
end

eventHandler.OnObjectLock = function(pid, cellDescription)
    eventHandler.OnObjectMutationCommitted(pid, cellDescription, "ObjectLock")
end

eventHandler.OnObjectDialogueChoice = function(pid, cellDescription)
    eventHandler.OnGenericObjectEvent(pid, cellDescription, "ObjectDialogueChoice")
end

eventHandler.OnObjectMiscellaneous = function(pid, cellDescription)
    eventHandler.OnGenericObjectEvent(pid, cellDescription, "ObjectMiscellaneous")
end

eventHandler.OnObjectRestock = function(pid, cellDescription)
    eventHandler.OnGenericObjectEvent(pid, cellDescription, "ObjectRestock")
end

eventHandler.OnObjectTrap = function(pid, cellDescription)
    eventHandler.OnGenericObjectEvent(pid, cellDescription, "ObjectTrap")
end

eventHandler.OnObjectScale = function(pid, cellDescription)
    eventHandler.OnObjectMutationCommitted(pid, cellDescription, "ObjectScale")
end

eventHandler.OnObjectState = function(pid, cellDescription)
    eventHandler.OnObjectMutationCommitted(pid, cellDescription, "ObjectState")
end

eventHandler.OnDoorState = function(pid, cellDescription)
    eventHandler.OnObjectMutationCommitted(pid, cellDescription, "DoorState")
end

eventHandler.OnClientScriptLocal = function(pid, cellDescription)
    eventHandler.OnGenericObjectEvent(pid, cellDescription, "ClientScriptLocal")
end

eventHandler.OnConsoleCommand = function(pid, cellDescription)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then

        mwnet.ReadReceivedObjectList()

        local packetTables = packetReader.GetObjectPacketTables("ConsoleCommand")
        local objects = packetTables.objects
        local targetPlayers = packetTables.players
        local consoleCommand = mwnet.GetObjectListConsoleCommand()

        local eventStatus = customEventHooks.triggerValidators("OnConsoleCommand", {pid, cellDescription, consoleCommand,
            objects, targetPlayers})

        if eventStatus.validDefaultHandler then

            local debugMessage = "Accepted ConsoleCommand from " .. logicHandler.GetChatName(pid) ..
                " about " .. cellDescription

            debugMessage = debugMessage .. "\n- consoleCommand: " .. consoleCommand

            for uniqueIndex, object in pairs(objects) do
                debugMessage = debugMessage .. "\n- object target: " .. object.refId .. " " .. uniqueIndex
            end

            for targetPid, targetPlayer in pairs(targetPlayers) do
                debugMessage = debugMessage .. "\n- player target: " .. logicHandler.GetChatName(targetPid)
            end

            local isQueuedConsoleCommand = false

            -- Clear this only once from the console commands queued for this player, if found in that table
            for arrayIndex, consoleCommandQueued in pairs(Players[pid].consoleCommandsQueued) do
                if consoleCommandQueued == consoleCommand then
                    Players[pid].consoleCommandsQueued[arrayIndex] = nil
                    isQueuedConsoleCommand = true
                    debugMessage = debugMessage .. "\n- was a console command executed at the server's request"
                    break
                end
            end

            if not isQueuedConsoleCommand then
                debugMessage = debugMessage .. "\n- was a console command executed unilaterally from the client"
            end

            mwnet.LogMessage(enumerations.log.INFO, debugMessage)
        end

        customEventHooks.triggerHandlers("OnConsoleCommand", eventStatus, {pid, cellDescription, consoleCommand,
            objects, targetPlayers})
    else
        mwnet.Kick(pid)
    end
end

eventHandler.OnContainerIntent = function(pid, cellDescription)
    pendingContainerEvents[pid] = nil

    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then

        mwnet.ReadReceivedObjectList()
        local packetOrigin = mwnet.GetObjectListOrigin()
        mwnet.LogAppend(enumerations.log.INFO, "- packetOrigin was " ..
            tableHelper.getIndexByValue(enumerations.packetOrigin, packetOrigin))

        if logicHandler.IsPacketFromConsole(packetOrigin) and not logicHandler.IsPlayerAllowedConsole(pid) then
            mwnet.Kick(pid)
            mwnet.SendMessage(pid, logicHandler.GetChatName(pid) .. consoleKickMessage, true)
            return
        end

        local isCellLoaded = LoadedCells[cellDescription] ~= nil

        if not config.allowOnContainerForUnloadedCells and  not isCellLoaded and logicHandler.DoesPacketOriginRequireLoadedCell(packetOrigin) then
            mwnet.LogMessage(enumerations.log.WARN, "Invalid Container: " .. logicHandler.GetChatName(pid) ..
                " used impossible packetOrigin for unloaded " .. cellDescription)
            return
        end

        -- Iterate through the objects in the Container packet and only sync and save the
        -- ones whose refIds are valid
        --local objects = packetReader.GetObjectPacketTables("container").objects
        --local acceptedObjects, rejectedObjects = {}, {}
        local isAllowed = true
        local rejectedObjects = {}

        -- Don't allow container changes in currently dying actors
        local unusableContainerUniqueIndexes = {}

        if isCellLoaded then
            unusableContainerUniqueIndexes = LoadedCells[cellDescription].unusableContainerUniqueIndexes
        end

        local subAction = mwnet.GetObjectListContainerSubAction()
        local action = mwnet.GetObjectListAction()
        
        local objects = {}

        for index = 0, mwnet.GetObjectListSize() - 1 do
            local object = {}
            object.refId = mwnet.GetObjectRefId(index)
            object.uniqueIndex = mwnet.GetObjectRefNum(index) .. "-" .. mwnet.GetObjectMpNum(index)

            if tableHelper.containsValue(unusableContainerUniqueIndexes, object.uniqueIndex) then

                if subAction == enumerations.containerSub.REPLY_TO_REQUEST then
                    tableHelper.removeValue(unusableContainerUniqueIndexes, object.uniqueIndex)
                    mwnet.LogMessage(enumerations.log.INFO, "Making container " .. object.uniqueIndex ..
                        " usable as a result of request reply")
                    table.insert(objects, object)
                else
                    table.insert(rejectedObjects, object.refId .. " " .. object.uniqueIndex)
                    isAllowed = false

                    Players[pid]:Message("That container is currently unusable for synchronization reasons.\n")
                end
            else
                table.insert(objects, object)
            end
        end

        if isAllowed then
            if action == enumerations.container.SET and
                subAction == enumerations.containerSub.REPLY_TO_REQUEST and
                (not isCellLoaded or not LoadedCells[cellDescription].isRequestingContainerData or
                    LoadedCells[cellDescription].containerRequestPid ~= pid) then
                mwnet.LogMessage(enumerations.log.WARN, "Rejected unsolicited container state reply from " ..
                    logicHandler.GetChatName(pid) .. " for " .. cellDescription)
                return false
            elseif action == enumerations.container.SET and
                subAction == enumerations.containerSub.RESTOCK_RESULT then
                local restocksForCell = nil
                if pendingContainerRestocks[pid] ~= nil then
                    restocksForCell = pendingContainerRestocks[pid][cellDescription]
                end
                for _, object in pairs(objects) do
                    if restocksForCell == nil or restocksForCell[object.uniqueIndex] ~= true then
                        mwnet.LogMessage(enumerations.log.WARN, "Rejected unsolicited container restock result from " ..
                            logicHandler.GetChatName(pid) .. " for " .. object.uniqueIndex)
                        return false
                    end
                end
            end

            local eventStatus = customEventHooks.triggerValidators("OnContainer", {pid, cellDescription, objects})
            if eventStatus.validDefaultHandler then
                pendingContainerEvents[pid] = {
                    eventStatus = eventStatus,
                    objects = objects,
                    subAction = subAction
                }
                return true
            end
            customEventHooks.triggerHandlers("OnContainer", eventStatus, {pid, cellDescription, objects})
        else
            mwnet.LogMessage(enumerations.log.INFO, "Rejected Container from " .. logicHandler.GetChatName(pid) ..
                " about " .. tableHelper.concatenateArrayValues(rejectedObjects, 1, ", "))
        end
    else
        mwnet.Kick(pid)
    end
    return false
end

eventHandler.OnContainer = function(pid, cellDescription)
    local pendingEvent = pendingContainerEvents[pid]
    pendingContainerEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    local useTemporaryLoad = false
    if LoadedCells[cellDescription] == nil then
        logicHandler.LoadCell(cellDescription)
        useTemporaryLoad = true
    end

    -- Native validation has committed the complete packet transactionally. Preserve
    -- the 0.8.1 callback as the post-commit persistence and synchronization boundary.
    LoadedCells[cellDescription]:SaveContainers(pid)

    if pendingEvent.subAction == enumerations.containerSub.REPLY_TO_REQUEST then
        LoadedCells[cellDescription].isRequestingContainerData = false
        LoadedCells[cellDescription].containerRequestPid = nil
    elseif pendingEvent.subAction == enumerations.containerSub.RESTOCK_RESULT and
        pendingContainerRestocks[pid] ~= nil and
        pendingContainerRestocks[pid][cellDescription] ~= nil then
        for _, object in pairs(pendingEvent.objects) do
            pendingContainerRestocks[pid][cellDescription][object.uniqueIndex] = nil
        end
    end

    if useTemporaryLoad then
        logicHandler.UnloadCell(cellDescription)
    end

    customEventHooks.triggerHandlers("OnContainer", pendingEvent.eventStatus,
        {pid, cellDescription, pendingEvent.objects})
end

eventHandler.OnContainerIntentRejected = function(pid, cellDescription, reason)
    local pendingEvent = pendingContainerEvents[pid]
    pendingContainerEvents[pid] = nil
    if pendingEvent == nil then
        return
    end

    mwnet.LogAppend(enumerations.log.WARN, "- Rejected Container after script validation: " .. reason)
    local eventStatus = customEventHooks.makeEventStatus(false,
        pendingEvent.eventStatus.validCustomHandlers)
    customEventHooks.triggerHandlers("OnContainer", eventStatus,
        {pid, cellDescription, pendingEvent.objects})
end

eventHandler.OnVideoPlay = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then

        mwnet.ReadReceivedObjectList()
        local packetOrigin = mwnet.GetObjectListOrigin()
        mwnet.LogAppend(enumerations.log.INFO, "- packetOrigin was " ..
            tableHelper.getIndexByValue(enumerations.packetOrigin, packetOrigin))

        local consoleCommand = mwnet.GetObjectListConsoleCommand()
        local hasConsoleVideoQueued = tableHelper.containsValue(Players[pid].consoleVideosQueued, consoleCommand)
        
        if logicHandler.IsPacketFromConsole(packetOrigin) and not logicHandler.IsPlayerAllowedConsole(pid) and not hasConsoleVideoQueued then
            mwnet.Kick(pid)
            mwnet.SendMessage(pid, logicHandler.GetChatName(pid) .. consoleKickMessage, true)
            return
        end

        if hasConsoleVideoQueued then
            Players[pid].consoleVideosQueued = {}
        end

        if config.shareVideos == true then
            mwnet.LogMessage(enumerations.log.INFO, "Sharing VideoPlay from " .. logicHandler.GetChatName(pid))
            
            local videos = {}

            for i = 0, mwnet.GetObjectListSize() - 1 do
                local videoFilename = mwnet.GetVideoFilename(i)
                table.insert(videos, videoFilename)
                mwnet.LogAppend(enumerations.log.WARN, "- videoFilename " .. videoFilename)
            end
            local eventStatus = customEventHooks.triggerValidators("OnVideoPlay", {pid, videos})
            if eventStatus.validDefaultHandler then
                mwnet.CopyReceivedObjectListToStore()
                -- Send this VideoPlay packet to other players (sendToOthersPlayers is true),
                -- but skip sending it to the player we got it from (skipAttachedPlayer is true)
                mwnet.SendVideoPlay(true, true)
            end
            customEventHooks.triggerHandlers("OnVideoPlay", eventStatus, {pid, videos})
        end
    end
end

eventHandler.OnRecordDynamic = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        mwnet.ReadReceivedWorldstate()

        local recordNumericalType = mwnet.GetRecordType(pid)
        local rawRecordTypeName = tableHelper.getIndexByValue(enumerations.recordType, recordNumericalType)
        if rawRecordTypeName == nil then
            mwnet.LogMessage(enumerations.log.WARN, "Rejected RecordDynamic for unknown recordNumericalType " ..
                tostring(recordNumericalType))
            return
        end

        local storeType = string.lower(rawRecordTypeName)
        local recordStore = RecordStores[storeType]
        local isEnchantable = tableHelper.containsValue(config.enchantableRecordTypes, storeType)
        local isCraftableType = storeType == "spell" or storeType == "potion" or storeType == "enchantment" or isEnchantable

        if recordStore == nil or not isCraftableType then
            mwnet.LogMessage(enumerations.log.WARN, "Rejected client RecordDynamic for disallowed store type " ..
                tostring(storeType))
            return
        end

        -- Iterate through the records in the RecordDynamic packet and only sync and save them
        -- if all their names and crafting preconditions are allowed
        local isAllowed = true
        local rejectedRecords = {}

        local recordArray = packetReader.GetRecordDynamicArray(pid)
        if #recordArray == 0 then
            return
        end
        local recordTable = {}

        for _, record in ipairs(recordArray) do
            if recordNumericalType ~= enumerations.recordType.ENCHANTMENT then
                if type(record.name) ~= "string" or record.name == "" or not logicHandler.IsNameAllowed(record.name) then
                    isAllowed = false
                    table.insert(rejectedRecords, tostring(record.name))
                    Players[pid]:Message("You are not allowed to create a record called " .. tostring(record.name) .. "\n")
                end
            end

            if storeType == "potion" then
                if (record.script ~= nil and record.script ~= "")
                    or type(record.quantity) ~= "number" or record.quantity < 1 or record.quantity > 100
                    or record.effects == nil or #record.effects < 1 or #record.effects > 8 then
                    isAllowed = false
                    table.insert(rejectedRecords, tostring(record.name))
                end
            elseif storeType == "spell" then
                if type(record.cost) ~= "number" or record.cost <= 0
                    or record.effects == nil or #record.effects < 1 or #record.effects > 8 then
                    isAllowed = false
                    table.insert(rejectedRecords, tostring(record.name))
                end
            elseif storeType == "enchantment" then
                if type(record.clientsideEnchantmentId) ~= "string" or record.clientsideEnchantmentId == ""
                    or record.effects == nil or #record.effects < 1 or #record.effects > 8 then
                    isAllowed = false
                    table.insert(rejectedRecords, "enchantment")
                end
            elseif isEnchantable then
                if record.enchantmentId == nil
                    or type(record.baseId) ~= "string" or record.baseId == ""
                    or type(record.quantity) ~= "number" or record.quantity < 1 or record.quantity > 100
                    or not inventoryHelper.containsItem(Players[pid].data.inventory, record.baseId) then
                    isAllowed = false
                    table.insert(rejectedRecords, tostring(record.name))
                end
            end
        end

        if not isAllowed then
            mwnet.LogMessage(enumerations.log.INFO, "Rejected RecordDynamic from " .. logicHandler.GetChatName(pid) ..
                " about " .. tableHelper.concatenateArrayValues(rejectedRecords, 1, ", "))
            return
        end
        
        local eventStatus = customEventHooks.triggerValidators("OnRecordDynamic", {pid, recordArray, storeType})
        
        if eventStatus.validDefaultHandler then

            for _, record in ipairs(recordArray) do

                local recordId

                -- Is there already a record exactly like this one, icon and model aside?
                -- If so, we'll just reuse it the way OpenMW would
                if storeType == "potion" then

                    recordId = recordStore:GetMatchingRecordId(record, recordStore.data.generatedRecords,
                        Players[pid].data.recordLinks[storeType], {"icon", "model", "quantity"}, true, 25)
                end

                if recordId == nil then
                    recordId = recordStore:GenerateRecordId()
                end

                if storeType == "enchantment" then
                    -- We need to store this enchantment's original client-generated id
                    -- on this player so we can match it with its server-generated correct
                    -- id once the player sends the record of the enchanted item they've
                    -- used it on
                    Players[pid].unresolvedEnchantments[record.clientsideEnchantmentId] = recordId
                    record.clientsideEnchantmentId = nil
                end

                recordTable[recordId] = record
            end

            recordStore:SaveGeneratedRecords(recordTable)
            recordStore:LoadGeneratedRecords(pid, recordTable, tableHelper.getArrayFromIndexes(recordTable), true)

            for _, player in pairs(Players) do
                for recordId, record in pairs(recordTable) do
                    table.insert(player.generatedRecordsReceived, recordId)
                end
            end

            -- Add the final spell to the player's spellbook
            if storeType == "spell" then

                mwnet.ClearSpellbookChanges(pid)
                mwnet.SetSpellbookChangesAction(pid, enumerations.spellbook.ADD)

                for recordId, record in pairs(recordTable) do
                    table.insert(Players[pid].data.spellbook, recordId)
                    mwnet.AddSpell(pid, recordId)

                    Players[pid]:AddLinkToRecord(storeType, recordId)
                end

                recordStore:QuicksaveToDrive()
                Players[pid]:QuicksaveToDrive()
                mwnet.SendSpellbookChanges(pid)

            -- Add the final items to the player's inventory
            elseif storeType == "potion" or isEnchantable then

                local enchantmentStore

                if isEnchantable then enchantmentStore = RecordStores["enchantment"] end

                local itemArray = {}

                for recordId, record in pairs(recordTable) do

                    local item = { refId = recordId, count = record.quantity, charge = -1, enchantmentCharge = -1, soul = "" }
                    inventoryHelper.addItem(Players[pid].data.inventory, item.refId, item.count, item.charge,
                        item.enchantmentCharge, item.soul)
                    table.insert(itemArray, item)

                    Players[pid]:AddLinkToRecord(storeType, recordId)

                    -- If this is an enchantable item record, add a link to it from its associated
                    -- enchantment record
                    if isEnchantable then
                        enchantmentStore:AddLinkToRecord(record.enchantmentId,
                            recordId, storeType)
                    end
                end

                if isEnchantable then enchantmentStore:QuicksaveToDrive() end

                recordStore:QuicksaveToDrive()
                Players[pid]:QuicksaveToDrive()
                Players[pid]:LoadItemChanges(itemArray, enumerations.inventory.ADD)
            end
            
        end
        customEventHooks.triggerHandlers("OnRecordDynamic", eventStatus, {pid, recordTable, storeType})
    end
end

eventHandler.OnWorldKillCount = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local eventStatus = customEventHooks.triggerValidators("OnWorldKillCount", {pid})
        if eventStatus.validDefaultHandler then
            WorldInstance:SaveKills(pid)
            mwnet.CopyReceivedWorldstateToStore()

            -- Send this WorldKillCount packet to other players (sendToOthersPlayers is true),
            -- but skip sending it to the player we got it from (skipAttachedPlayer is true)
            mwnet.SendWorldKillCount(pid, true, true)
        end
        customEventHooks.triggerHandlers("OnWorldKillCount", eventStatus, {pid})
        
    end
end

eventHandler.OnWorldMap = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then

        mwnet.ReadReceivedWorldstate()
        local mapTileArray = packetReader.GetWorldMapTileArray()

        local eventStatus = customEventHooks.triggerValidators("OnWorldMap", {pid, mapTileArray})
        if eventStatus.validDefaultHandler then
            if config.shareMapExploration == true then
                WorldInstance:SaveMapTiles(mapTileArray)
                mwnet.CopyReceivedWorldstateToStore()

                -- Send this WorldMap packet to other players (sendToOthersPlayers is true),
                -- but skip sending it to the player we got it from (skipAttachedPlayer is true)
                mwnet.SendWorldMap(pid, true, true)
            end
        end
        customEventHooks.triggerHandlers("OnWorldMap", eventStatus, {pid, mapTileArray})
    end
end

eventHandler.OnWorldWeather = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then
        local eventStatus = customEventHooks.triggerValidators("OnWorldWeather", {pid})
        if eventStatus.validDefaultHandler then
            mwnet.ReadReceivedWorldstate()

            local regionName = string.lower(mwnet.GetWeatherRegion())

            -- Track current weather in each region
            if WorldInstance.storedRegions[regionName] ~= nil then
                WorldInstance:SaveRegionWeather(regionName)
            end

            -- Go through the other players on the server and send them this weather update
            for _, otherPlayer in pairs(Players) do

                local otherPid = otherPlayer.pid

                -- Ignore the player we got the weather from
                if otherPid ~= pid then

                    -- If this player has been marked as requiring a force weather update for
                    -- this region, provide them with one
                    if WorldInstance:IsForcedWeatherUpdatePid(otherPid, regionName) then
                        WorldInstance:LoadRegionWeather(regionName, otherPid, false, true)
                        WorldInstance:RemoveForcedWeatherUpdatePid(otherPid, regionName)
                    else
                        WorldInstance:LoadRegionWeather(regionName, otherPid, false, false)
                    end
                end
            end
        end
        customEventHooks.triggerHandlers("OnWorldWeather", eventStatus, {pid})
    end
end

eventHandler.OnClientScriptGlobal = function(pid)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() then

        mwnet.ReadReceivedWorldstate()

        local variables = packetReader.GetClientScriptGlobalPacketTable()
        local eventStatus = customEventHooks.triggerValidators("OnClientScriptGlobal", {pid, variables})
        
        if eventStatus.validDefaultHandler then

            local shouldSync = false

            -- Iterate through the global IDs in the ClientScriptGlobal packet and only sync and save them
            -- when applicable
            for id, variable in pairs(variables) do

                local isKillSync, isQuestSync, isFactionRanksSync, isFactionExpulsionSync, isWorldwideSync =
                    false, false, false, false, false

                isKillSync = tableHelper.containsCaseInsensitiveString(clientVariableScopes.globals.kills, id)

                if not isKillSync then
                    isQuestSync = config.shareJournal == true and
                        tableHelper.containsCaseInsensitiveString(clientVariableScopes.globals.quest, id)
                end

                if not isQuestSync then
                    isFactionRanksSync = config.shareFactionRanks == true and
                        tableHelper.containsCaseInsensitiveString(clientVariableScopes.globals.factionRanks, id)
                end

                if not isFactionRanksSync then
                    isFactionExpulsionSync = config.shareFactionExpulsion == true and
                        tableHelper.containsCaseInsensitiveString(clientVariableScopes.globals.factionExpulsion, id)
                end

                if not isFactionExpulsionSync then
                    isWorldwideSync = tableHelper.containsCaseInsensitiveString(clientVariableScopes.globals.worldwide, id)
                end

                if isKillSync or isQuestSync or isFactionRanksSync or isFactionExpulsionSync or isWorldwideSync then
                    WorldInstance:SaveClientScriptGlobal(variables)
                    shouldSync = true
                else
                    Players[pid]:SaveClientScriptGlobal(variables)
                end
            end

            if shouldSync then
                mwnet.CopyReceivedWorldstateToStore()
                -- The client already has this global value on their client, so we
                -- only send it to other players
                -- i.e. sendToOtherPlayers is true and skipAttachedPlayer is true
                mwnet.SendClientScriptGlobal(pid, true, true)
                mwnet.LogMessage(enumerations.log.INFO, "Synchronized ClientScriptGlobal from " ..
                    logicHandler.GetChatName(pid) .. " about " .. tableHelper.concatenateTableIndexes(variables, ", "))
            end
        end
        
        customEventHooks.triggerHandlers("OnClientScriptGlobal", eventStatus, {pid, variables})
    else
        mwnet.Kick(pid)
    end
end

eventHandler.OnMpNumIncrement = function(currentMpNum)
    WorldInstance:SetCurrentMpNum(currentMpNum)
end

eventHandler.OnLoginTimeExpiration = function(pid, accountName)
    if Players[pid] ~= nil and Players[pid].accountName == accountName then
        local eventStatus = customEventHooks.triggerValidators("OnLoginTimeExpiration", {pid})
        if eventStatus.validDefaultHandler then
            logicHandler.AuthCheck(pid)
        end
        customEventHooks.triggerHandlers("OnLoginTimeExpiration", eventStatus, {pid})
    end
end

eventHandler.OnDeathTimeExpiration = function(pid, accountName)
    if Players[pid] ~= nil and Players[pid]:IsLoggedIn() and Players[pid].accountName == accountName then
        local eventStatus = customEventHooks.triggerValidators("OnDeathTimeExpiration", {pid})
        if eventStatus.validDefaultHandler then
            Players[pid]:Resurrect()
        end
        customEventHooks.triggerHandlers("OnDeathTimeExpiration", eventStatus, {pid})
    end
end

eventHandler.OnObjectLoopTimeExpiration = function(loopIndex)
    if ObjectLoops[loopIndex] ~= nil then

        local loop = ObjectLoops[loopIndex]
        local pid = loop.targetPid
        local loopEnded = false

        if Players[pid] ~= nil and Players[pid]:IsLoggedIn() and
            Players[pid].accountName == loop.targetName then
            
            local eventStatus = customEventHooks.triggerValidators("OnObjectLoopTimeExpiration", {pid, loopIndex})
            if eventStatus.validDefaultHandler then

                if loop.packetType == "place" or loop.packetType == "spawn" then
                    logicHandler.CreateObjectAtPlayer(pid, dataTableBuilder.BuildObjectData(loop.refId), loop.packetType)
                elseif loop.packetType == "console" then
                    logicHandler.RunConsoleCommandOnPlayer(pid, loop.consoleCommand)
                end

                loop.count = loop.count - 1

                if loop.count > 0 then
                    ObjectLoops[loopIndex] = loop
                    mwnet.RestartTimer(loop.timerId, loop.interval)
                else
                    loopEnded = true
                end
            end
            customEventHooks.triggerHandlers("OnObjectLoopTimeExpiration", eventStatus, {pid, loopIndex})
        else
            loopEnded = true
        end

        if loopEnded == true then
            ObjectLoops[loopIndex] = nil
        end
    end
end

return eventHandler
