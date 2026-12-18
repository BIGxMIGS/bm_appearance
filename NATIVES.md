# JDM Creator | Native and API reference

[Creator source at 51b7b17](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua) - [Pull request #7](https://github.com/BIGxMIGS/jdm_creator/pull/7)

The links to 51b7b17 describe the earlier baseline. The wardrobe API notes use VI:MP 0.3.5-beta.6 (21ac01f). The 0.1.7 resource was tested in a beta.7 server simulator. New calls below link to the working source.

## How to read this reference

- **Game** gives the GTA VI hash from the local VI:MP client table. **Direct hash** identifies the one raw invocation in Lua.
- **VI:MP wrapper** means the runtime provides its own implementation for a name also found in the game table. Use the Lua function shown. Calling the same-name game hash can change the result.
- Each source link opens the first reference or capability check in that file. The call column shows the arguments the creator supplies, with descriptive names for variable values.
- Coverage includes the standalone resource and its browser interface. It excludes Lua and JavaScript standard libraries, internal JDM functions, launcher code and engine calls made internally by VI:MP.

## Implementation notes

**Clothing.** The slot lookup answers which slot an item uses. A successful outfit read cannot prove that sleeves, arms or the torso render correctly. The creator uses single-piece writes and checks the reported outfit after a change. It does not call the full-outfit setter or a visual fit-test native.

**Textures.** Each arrow chooses another catalogue item ID for a matching style. It uses the same outfit writer. The counter is a position in that style's colour list. It is independent of the native variant field. [See texture selection](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/ui/app.js#L660).

**Body controls.** The offset implementation uses model-specific control IDs and a separate scale call. The older implementation sends 36 values and a size value as one array. Face Lab requires offset support. [See mode detection](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1009).

**Identifiers.** Ped model keys, clothing item hashes, slot IDs, body control IDs and native hashes serve different purposes. For example, the slot ID `0xB7174333` identifies T-shirts. It is not callable.

## Wardrobe and clothing slots

| Call in the creator | Binding | Purpose | Source |
|---|---|---|---|
| `Citizen.InvokeNative(0xDD880D8F2B9452E2, itemHash)` | Direct hash | Look up the item's category. A failed call, non-integer result or zero means unknown. Cache successful results as unsigned 32-bit slot IDs. | [client.lua:140](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L140) |
| `GetPlayerOutfit()` | VI:MP | Read the last reported outfit. Each record contains hash, variant and category. The creator resolves the slot from the item hash. | [client.lua:154](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L154) |
| `SetPlayerOutfit(hashes,variants)` | VI:MP | Replay variants in item order only on verified complete outfits up to 64 pieces. Reject unsafe slot changes and check readback. | [client.lua](client.lua) |
| `SetGameMouseBlocked` | VI:MP | Capability check only. Focus manages mouse blocking. | [client.lua](client.lua) |
| `SetPlayerOutfitPiece(hash, variant, remove)` | VI:MP | Preferred single-item writer. Pass true to remove. A busy response can be retried. An accepted request still needs a fresh outfit read. | [client.lua:166](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L166) |
| `JdmLabPiece(hash, variant, remove)` | Lab fallback | Optional lab fallback when the preferred writer is missing. Requires a client that provides this function. | [client.lua:166](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L166) |
| `SetPlayerOutfitItem(hash, variant)` | VI:MP | Legacy replacement only when enabled and no direct writer exists. Cannot remove a piece. | [client.lua:168](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L168) |

## Body sliders and Face Lab

| Call in the creator | Binding | Purpose | Source |
|---|---|---|---|
| `GetPedBodyControls(ped)` | VI:MP | List available control IDs and values. The offset editor uses these to filter controls for the current model. | [client.lua:987](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L987) |
| `GetPedBodyShape(ped)` | VI:MP | Save the current offsets before a Face Lab experiment so the preview can be restored. | [client.lua:1126](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1126) |
| `SetPedBodyShape(ped, values)` | VI:MP | Apply control offsets or the older 37-value array, depending on the detected API. Also applies remote body changes locally. | [client.lua:980](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L980) |
| `SetPedBodyScale(ped, factor)` | VI:MP | Apply overall scale separately in offset mode. The creator caps this call at 1.15. | [client.lua:1001](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1001) |
| `ResetPedBody(ped)` | VI:MP | Clear body edits in offset mode when the selection has no custom measurements. | [client.lua:986](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L986) |
| `SupportsBodyShape()` | Legacy probe | Optional capability probe for the older array implementation after checking for offset support. | [client.lua:1016](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1016) |

## Player identity and models

| Call in the creator | Binding | Purpose | Source |
|---|---|---|---|
| `PlayerId()` | VI:MP | Local player handle for model changes and server ID lookup. | [client.lua:861](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L861) |
| `PlayerPedId()` | Game `0x6471F11FF69D8A77` | Current local ped. Read it again after a model change because the handle can change. | [client.lua:47](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L47) |
| `IsPedMale(ped)` | `0x8B7745B99260A055` | Require the live model to match its catalogue group. |
| `IsPedHuman(ped)` | Game `0x566D8862467FF9E2` | Only remember a human starting ped. | [client.lua:3](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L3) |
| `IsPedMale(ped)` | Game `0x8B7745B99260A055` | Choose the starting Men or Women group. | [client.lua:6](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L6) |
| `IsModelAPed(modelKey)` | Game `0x292E82253C0F6216` | Validate each NPC candidate and the selected model before switching. | [client.lua:855](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L855) |
| `GetEntityModel(ped)` | VI:MP wrapper | Read the full 64-bit model key through VI:MP. Check that the preview still belongs to the intended model. | [client.lua:4](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L4) |
| `SetPlayerModel(PlayerId(), modelKey)` | VI:MP wrapper | Request a model change. A successful request starts the change. | [client.lua:861](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L861) |
| `GetPlayerModelChangeState()` | VI:MP | Check idle (0), pending (1) and completed (2). The creator verifies the resulting model too. | [client.lua:3](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L3) |
| `GetPlayerServerId(player)` | VI:MP | Identify the local player so remote body events skip the local ped. | [client.lua:1030](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1030) |
| `GetPlayerFromServerId(serverId)` | VI:MP | Resolve a remote player locally. Skip the update if the result is -1. | [client.lua:1040](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1040) |
| `GetPlayerPed(player)` | VI:MP wrapper | Resolve a player handle to its current ped for body updates. | [client.lua:1041](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1041) |
| `DoesEntityExist(ped)` | Game `0xD1F0E9882BD42914` | Confirm the ped is available before preview, placement or cleanup. | [client.lua:48](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L48) |
| `IsEntityDead(ped)` | Game `0x18AFB44582A4E077` | Prevent switching characters while dead. | [client.lua:1357](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1357) |

## Placement, streaming and vehicle exit

| Call in the creator | Binding | Purpose | Source |
|---|---|---|---|
| `FreezeEntityPosition(ped, enabled)` | Game `0x294E68AB82610485` | Hold the player during creation and release on exit. | [client.lua:31](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L31) |
| `SetEntityInvincible(ped, enabled)` | Game `0x3BD903475A3C78C9` | Protect the player during editing and remove protection on exit. | [client.lua:32](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L32) |
| `IsPedInAnyVehicle(ped, false, false, false)` | Game `0xE2DA35F466854298` | Check whether a vehicle exit is required or still pending. | [client.lua:70](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L70) |
| `TaskLeaveAnyVehicle(ped, 0, 16)` | Game `0xC090DDB8AFB2AB20` | Request an exit before moving the player. | [client.lua:72](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L72) |
| `ClearPedTasksImmediately(ped, false, false)` | Game `0x834CDF67555CB075` | Fallback if the ped is still in the vehicle after waiting. | [client.lua:75](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L75) |
| `SetFocusPosAndVel(position, zeroVelocity)` | Game `0x99BABF1DDA091077` | Focus world streaming on the destination. | [client.lua:84](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L84) |
| `RequestCollisionAtCoord(position)` | Game `0x9D5FCC36F5C8DF0E` | Request collision data around the target. | [client.lua:90](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L90) |
| `HasCollisionLoadedAroundEntity(ped)` | Game `0xAD4630A3414E9FF6` | Check placement readiness before returning control. | [client.lua:92](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L92) |
| `GetGroundZFor_3dCoord(x, y, hintZ + 35)` | VI:MP | VI:MP ground query. Returns a success flag and ground height. Outdoor placement adds 0.99 to a confirmed height. | [client.lua:99](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L99) |
| `SetEntityCoordsNoOffset(ped, position, false, false, false, -1.0)` | Game `0x53E25C7ADC65CCAE` | Move the ped to the room or spawn coordinates. | [client.lua:85](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L85) |
| `SetEntityHeading(ped, heading)` | Game `0xBA3B9AE430D463F9` | Apply the configured facing direction. | [client.lua:88](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L88) |
| `ClearFocus()` | Game `0x1B6C104179335083` | Release the world streaming focus after placement or cleanup. This does not manage mouse input. | [client.lua:46](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L46) |
| `GetEntityCoords(ped, false)` | Game `0x6C660BB25792A0F9` | Read the ped position for camera framing and the room configuration command. | [client.lua:894](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L894) |
| `GetEntityHeading(ped)` | Game `0x91D0AAF83DCF226A` | Read the facing angle for the jdmroom command. | [client.lua:1419](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1419) |

## Camera and lighting

The preview monitors `IsCamRendering(camera)` (0x3AC92C60BBEA0759) when available and updates its anchor when the ped moves or turns. Thumbnails use local sheets.

The preview measures the character position with `Citizen.InvokeNative(0x3374F13934AF2850, vector3(x,y,z), Citizen.PointerValueFloat(), Citizen.PointerValueFloat())` (GetScreenCoordFromWorldCoord). Two nearby samples give the horizontal and vertical screen scale. Correction stops after three attempts or when centred. Invalid samples leave the geometric camera placement in place.


| Call in the creator | Binding | Purpose | Source |
|---|---|---|---|
| `CreateCamera('DEFAULT_SCRIPTED_CAMERA', false)` | Game `0x15B993B9A8320786` | Create the preview camera in an inactive state. | [client.lua:883](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L883) |
| `DoesCamExist(camera)` | Game `0x89B028FBEAC52BA8` | Validate a camera handle before reuse or destruction. | [client.lua:39](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L39) |
| `IsCamActive(camera)` | Game `0xE7EF47199C103381` | Check whether to reuse the existing preview. | [client.lua:887](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L887) |
| `GetEntityForwardVector(ped)` | Game `0xA44F6468DBED263F` | Calculate camera offset relative to the ped's facing direction. | [client.lua:892](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L892) |
| `SetCamCoord(camera, x, y, z, false)` | Game `0x611B6219061182BE` | Position the camera for the selected region and zoom. | [client.lua:902](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L902) |
| `SetCamFov(camera, 42.0)` | Game `0x77262BD6D89991A6` | Set the preview field of view. | [client.lua:903](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L903) |
| `PointCamAtCoord(camera, x, y, z)` | Game `0xE3C5BF3D6B74C6CB` | Aim at the selected body region. | [client.lua:905](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L905) |
| `SetCamActive(camera, true)` | Game `0x9EC7FF3778D6A435` | Activate the preview camera. | [client.lua:907](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L907) |
| `RenderScriptCams(enabled, false, 0, true, false, 0)` | Game `0x1B6BD1B0CCD7EE98` | Switch between scripted and gameplay rendering. | [client.lua:38](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L38) |
| `DestroyCam(camera, false)` | Game `0x2802AEBAB1981F49` | Release the preview camera. | [client.lua:39](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L39) |
| `GetClockHours()`, `GetClockMinutes()` | Game | Remember the local time when entering daylight preview. | [client.lua](client.lua) |
| `SetClockTime(h,m,0,false)` | Game | Set preview daylight locally. Light at zero or closing restores world time. | [client.lua](client.lua) |
| `TriggerEvent('jdm_creator:studioClock',active)` | VI:MP | Let cooperating local clock scripts defer time resets for up to five seconds at a time. | [client.lua](client.lua) |

## Loading and browser interface

| Call in the creator | Binding | Purpose | Source |
|---|---|---|---|
| `GetIsLoadingScreenActive()` | Game `0x6F9A64F38E2B40A7` | Check whether the loading screen is still present. | [client.lua:927](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L927) |
| `IsScreenFadedIn()` | Game `0x0430B50DC8065BD9` | Check screen visibility before ending loading. | [client.lua:927](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L927) |
| `ShutdownLoadingScreen()` | Game `0x7779252003E86281` | Dismiss the loading screen during entry. | [client.lua:950](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L950) |
| `GetNumResources()` | VI:MP | Check resource readiness during startup. | [client.lua:923](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L923) |
| `SetNuiFocus(value, value)` | VI:MP | Give the editor keyboard focus and cursor together, then release both on exit or resource stop. | [client.lua:915](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L915) |
| `SendNUIMessage(payload)` | VI:MP | Deliver creator state and notifications to the browser. | [client.lua:435](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L435) |
| `RegisterNUICallback(name, handler)` | VI:MP | Receive wardrobeNotes, characterInterface, characterScene and characterRequest from the browser. | [client.lua:1062](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1062) |
| `GetParentResourceName()` | NUI browser | Browser helper that builds the callback URL for the current resource. | [ui/app.js:174](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/ui/app.js#L174) |

## Server sessions and storage

| Call in the creator | Binding | Purpose | Source |
|---|---|---|---|
| `GetPlayers()` | VI:MP | Initialise sessions for players already connected at resource start. | [server.lua:90](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L90) |
| `GetPlayerIdentifierByType(source, 'license')` | VI:MP | Resolve the persistent account owner for character operations. | [server.lua:174](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L174) |
| `GetPlayerRoutingBucket(source)` | VI:MP | Read the original world and determine who shares a bucket for body updates. | [server.lua:77](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L77) |
| `SetPlayerRoutingBucket(source, bucket)` | VI:MP | Isolate players during selection and restore their previous bucket on entry to play. | [server.lua:80](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L80) |
| `VimpDbQuery(sql, parameters)` | VI:MP | Local alias query. Create the SQLite tables and run individual queries. Parameters are supplied for bound values. | [server.lua:65](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L65) |
| `VimpDbTransaction(statements)` | VI:MP | Commit related character and account writes together. | [server.lua:207](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L207) |
| `exports('GetSelectedCharacter', handler)` | Server export | Register the server export. Returns a copy of the active character when one exists. | [server.lua:276](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L276) |

## Resources, data and scheduling

| Call in the creator | Binding | Purpose | Source |
|---|---|---|---|
| `GetCurrentResourceName()` | VI:MP | Resolve the creator resource for file reads and lifecycle checks. | [client.lua:175](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L175)<br>[server.lua:2](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L2)<br>[catalogue.lua:3](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/catalogue.lua#L3) |
| `LoadResourceFile(resource, path)` | VI:MP | Read NPC and wardrobe JSON from the resource. | [client.lua:175](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L175)<br>[server.lua:2](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L2)<br>[catalogue.lua:3](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/catalogue.lua#L3) |
| `GetResourceKvpString(key)` | VI:MP | Read server settings or local fit ratings and Face Lab notes. | [client.lua:1058](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1058)<br>[server.lua:7](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L7) |
| `SetResourceKvp(key, value)` | VI:MP | Save local notes and fit ratings. | [client.lua:1087](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1087) |
| `DeleteResourceKvp(key)` | VI:MP | Delete a cleared Face Lab note. | [client.lua:1165](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1165) |
| `json.decode(text)` | JSON | Parse stored appearance, configuration, catalogues and notes. | [client.lua:175](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L175)<br>[server.lua:2](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L2)<br>[catalogue.lua:3](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/catalogue.lua#L3) |
| `json.encode(value)` | JSON | Serialise appearance data and notes and copy exported character data. | [client.lua:1086](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1086)<br>[server.lua:201](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L201) |
| `vector3(x, y, z)` | Lua helper | Construct positions and zero velocity. | [client.lua:83](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L83) |
| `GetGameTimer()` | VI:MP wrapper | VI:MP clock in milliseconds for loading, retries, preview timing and timeouts. | [client.lua:73](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L73) |
| `CreateThread(handler)` | VI:MP | Run background loops for the editor, remote ped updates and server session checks. | [client.lua:67](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L67)<br>[server.lua:141](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L141) |
| `Wait(milliseconds)` | VI:MP | Yield a script thread for a frame or a timed delay. | [client.lua:64](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L64)<br>[server.lua:143](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L143) |
| `SetTimeout(milliseconds, handler)` | VI:MP | Schedule the character request timeout. | [client.lua:1283](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1283) |

## Events and commands

| Call in the creator | Binding | Purpose | Source |
|---|---|---|---|
| `AddEventHandler(name, handler)` | VI:MP | Listen for lifecycle, connection and respawn events. | [client.lua:1342](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1342)<br>[server.lua:82](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L82) |
| `RegisterNetEvent(name, handler)` | VI:MP | Register network listeners for character requests, responses, logout and appearance updates. | [client.lua:1029](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1029)<br>[server.lua:246](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L246) |
| `TriggerEvent(name, ...)` | VI:MP | Notify other resources of spawn, selection, deselection and departure. | [client.lua:1337](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1337)<br>[server.lua:241](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L241) |
| `TriggerServerEvent(name, ...)` | VI:MP | Send character requests and logout messages to the server. | [client.lua:1282](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1282) |
| `TriggerClientEvent(name, target, ...)` | VI:MP | Send results, logout checks and body updates to clients. | [server.lua:116](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L116) |
| `RegisterCommand(name, handler, restricted)` | VI:MP | Register switchcharacter and jdmroom on the client and logout on the server. | [client.lua:1317](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1317)<br>[server.lua:262](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/server.lua#L262) |
| `RegisterKeyMapping(command, description, device, key)` | VI:MP | Optional keyboard mapping for switchcharacter. | [client.lua:1320](https://github.com/BIGxMIGS/jdm_creator/blob/51b7b17c5fd6113e02f3a94bbad941506233896f/client.lua#L1320) |

## Verification and data credits

Checked against VI:MP 0.3.5-beta.6 for the updated preview and outfit APIs. The relevant files are client/natives_fivem.inc, server/src/prelude.lua and server/src/prelude_compat.lua. The Lua prelude implements player mapping, outfit access, ground lookup and model handling. Its GetEntityModel wrapper preserves the 64-bit model key. Availability of body and wardrobe functions depends on the client build.

The VI:MP native table credits the [ScriptHook VI NativeDB](https://github.com/modpapi/scripthook-vi) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), via ViceHook, with VI:MP naming changes. This reference selects the bindings used by JDM Creator, groups them by task and adds project-specific descriptions.

## NPC brawling style

| VI:MP Lua call | Hash | Use |
| --- | --- | --- |
| `GetPedBrawlingStyle(ped)` | `0xBBA013AE1394A641` | Capture from a known local lead and check the applied value. |
| `SetPedBrawlingStyle(ped, hash)` | `0xD7732A927457C33B` | Apply a captured style to the selected human NPC. |
| `IsPedMale(ped)` | `0x8B7745B99260A055` | Require the live model to match its catalogue group. |
| `IsPedHuman(ped)` | `0x566D8862467FF9E2` | Exclude nonhuman models. |

Bindings checked in VI:MP `client/natives_fivem.inc` and model keys in `client/gear.h`. See [Kerosene's melee research](https://kerosene.gg/research/peds/fighting-and-melee/) for the distinction between fighting moves and other player attributes.

## NPC ambient voice

| Native | Hash | Purpose |
| --- | --- | --- |
| `GetAmbientVoiceNameHash(ped)` | `0xAB0564C417F0A05F` | Sample the reference model and verify the selected NPC. |
| `N_0x86d46eae7127a875(ped, voice)` | `0x86D46EAE7127A875` | VI:MP beta.7 unnamed binding for the presumed SET_AMBIENT_VOICE_NAME. Pass the sampled 32-bit value. Verify speech in game. |

## NPC interaction trial

The reference ped supplies speech flags and interaction personality. Creator only tries to enable speech if the selected NPC reports it disabled and the reference reports it enabled. Interaction personality may affect responses without unlocking player prompts.

| Binding | Hash | Purpose |
| --- | --- | --- |
| IsAmbientSpeechDisabled | 0x95D3C0006CD3D2F6 | Read ambient speech flag |
| StopPedSpeaking | 0xAADF1C2C629B28BF | Clear ambient speech suppression |
| N_0xd7f9c3f341479e19 | 0xD7F9C3F341479E19 | Read presumed scripted speech flag |
| SetIsScriptedSpeechDisabled | 0x1CEEAF1D4D21C514 | Clear scripted speech suppression |
| GetPedInteractionPersonality | 0x4507736D2852C381 | Sample interaction personality |
| SetPedInteractionPersonality | 0xF8EFA055DB37D109 | Try matching interaction personality |
