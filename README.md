# JDM Character Creator [WORK IN PROGRESS]
## Body sliders and Face Lab

The development version includes **36 body sliders plus overall size**, full-row dragging, undo, comparison and per-character saves. Choose **Body** in the editor on a compatible client. Other players need compatible clients to see the shape.

**Client requirements** — This repository contains the Lua resource and its UI. The native functions come from a compatible VI:MP client. The editor detects the available API and hides unsupported tools. See [client compatibility](#client-compatibility) before installing.

**Face Lab** is a local inspector for the model-specific API. Its 13 provisional labels for the male Yoga model are research leads. They include glasses and ear adjustments. They are not confirmed universal face sliders. Saved notes stay on the testing PC.

[Download the current source](https://github.com/BIGxMIGS/jdm_creator/archive/refs/heads/main.zip) and rename the extracted folder to `jdm_creator`. The older 0.1.5 release predates these changes.

## Roadmap

Hoping this will be a community built project for us all this is a good base.
Roadmap is:
- get the clothing attaching properly
- verify more model-specific face and body controls
- clothing snapshot system to auto show all clothing by picture even addon stuff in the future
- get all peds listed instead of just grouped ones (was easier right now for building around learning about metaped etc)
- snapshot system for peds aswell so its all automatic and clean

- spawn selector changeable in config
- maybe even debug in config that allows ace perms to add, remove and select locations on a map version interactive so its a lot easier 
- map build to show areas better rather than just ugly buttons
- UI wants full rework looks rubbish currently
- lots more 

Dont be a b*tch contribute and help build one good project rather than stealing for yourself, your AI doesnt have my permissions to take our contributed work and add it to your own

Standalone character creation and spawn selection for [VI:MP](https://github.com/VI-MP/VI-MP), by [BIGxMIGS](https://github.com/BIGxMIGS).

**Free to run on community and commercial servers.** Keep the credit visible and send people to [the official repository](https://github.com/BIGxMIGS/jdm_creator) for downloads. See the [community licence](LICENSE.md) before using or modifying the resource.

## Install

1. Back up your server configuration and SQLite database. Install while the server is empty because selection starts for connected players.
2. Download the [latest release](https://github.com/BIGxMIGS/jdm_creator/releases/latest) and extract the `jdm_creator` folder into `resources`. The manifest should be at `resources/jdm_creator/fxmanifest.lua`.
3. Disable any competing character selector or automatic spawn flow. Add the following line to `server.cfg` and start the server.

```cfg
ensure jdm_creator
```

The resource uses VI:MP's built-in SQLite database. No JDM Core, oxmysql or manual SQL import is needed. The standalone account and character IDs are independent of framework IDs. Existing characters, inventory and money are not imported.

## Playing

Choose a slot, enter a name, select a preset, preview clothing and pick a spawn point. Use **F7** or **/logout** to return to character selection when safe. Archiving a character keeps its slot reserved.

- Five slots per licence, with permanent Citizen IDs starting at 100.
- Saved appearances and named looks. The included catalogue contains 785 entries across 33 categories. Compatibility varies by model and client.
- Edit `entry_config.lua` to set the return key, preview studio, presets and spawn locations. Reserve routing buckets starting at 1800000 plus player ID.

## Client compatibility

The server resource does not install client patches. Preset selection can work without direct wardrobe editing. Individual changes depend on the outfit functions available in your VI:MP client. The editor checks for `GetPlayerOutfit` and supports `SetPlayerOutfitPiece` on compatible clients. Some builds require the corresponding outfit features to be enabled.

The faster wardrobe application from [RNGD-Development’s PR #3](https://github.com/BIGxMIGS/jdm_creator/pull/3) is included. Body sliders update independently of wardrobe changes.

### Experimental body editor

The **Body** tab supports two alternative client APIs. The model-specific path uses `GetPedBodyControls`, `SetPedBodyShape`, `SetPedBodyScale` and `ResetPedBody`. Face Lab also reads `GetPedBodyShape`. [VI-MP PR #233](https://github.com/VI-MP/VI-MP/pull/233) offers model-specific offsets and separate scale. Controls absent from the current ped are disabled. The editor offers whole percentages from 95 to 115 on this path, with the actual result limited by the model. Credits for body control research go to **KLVS and Z-ROX**, with control names by SixNG.

The other path requires the ordered-array API from [VI-MP PR #184 by T0YY](https://github.com/VI-MP/VI-MP/pull/184), also submitted in [#282](https://github.com/VI-MP/VI-MP/pull/282). This integration targets draft revision `023c48b` (game 1.0.2.1) with `body_shape=1` in the client's `vimp.ini`. The resource checks both the API and the actual setter. Installing the resource alone cannot enable this feature.

Use the region tabs for 36 shape adjustments and overall size (100–125% on #184). Reset body, undo, redo and Before work in the editor. Finish saves the measurements in the character's appearance. Named outfits affect clothing only. Clients without body support keep existing measurements when editing clothing. The original-player spawn option bypasses local morphs.

Only selected appearances are sent to other active characters in the same routing bucket at entry. Observers also need a compatible client. Live previews stay private. Test model changes, respawn, logout and visibility with two compatible clients before deployment. The server also refreshes saved body assignments when active players change routing buckets. On Finish, measurements are stored per character under appearance.body in creator_characters in server/vimp.db. Keep that database and the server keys when upgrading.

The optional legacy `SetPlayerOutfitItem` path replaces occupied slots only. It can drop other components or return an incomplete preview. Set `allowLegacyReplacement = false` to disable it. If a preview breaks, reset it or select another preset. A model swap can also affect voice and gameplay mechanics.

## Server integration

```lua
local character = exports.jdm_creator:GetSelectedCharacter(source)
if character then
    print(character.citizen_id)
end
```

The export returns nil until entry. The local events `jdm_creator:characterSelected` and `jdm_creator:characterDeselected` pass the server player ID and standalone Citizen ID.

## Community

[Open an issue](https://github.com/BIGxMIGS/jdm_creator/issues) with your VI:MP versions, preset, reproduction steps and expected result. Remove player identifiers and credentials before sharing logs. See [Contributing](CONTRIBUTING.md) for the pull request workflow and [wardrobe credits](NOTICE-wardrobe.md) for third-party notices.

### Face Lab (local tests only)

On the custom #233 client, load a character in the editor and choose Face Lab next to Part IDs. Unmapped means the ID is outside this creator's known body axes. It does not guarantee a facial feature. The client excludes head scale and age. Select All controls to compare a known body axis. Drag horizontally to test an offset from -0.50 to +0.50, rotate, reset and use Done to restore the previous preview. Switching controls discards the preceding offset.

Save note stores one observation per model and ID in client resource KVP. Clear the text and save to remove it. Save the note before switching controls. Expand Model report, choose Select all and press Ctrl+C to copy this model's IDs and saved observations. No experimental values are written to characters or sent to peers. Disable faceLab in entry_config.lua outside the local test kit.
