# JDM Character Creator 0.1.8

Choose one of five characters, edit their appearance and select a spawn point on a north-up coordinate grid. This standalone resource uses VI:MP’s built-in SQLite storage.

[Download the latest release](https://github.com/BIGxMIGS/jdm_creator/releases/latest) · [Installation](#install) · [Native reference](NATIVES.md)

## What changed in 0.1.8

- Clothing Lab offers **Retry top** for missing arms or torso. Normal previews still use individual pieces.
- Complete outfit replays pair items with their variants, apply anatomy last and verify the result.
- An optional inventory handoff lets another resource manage clothing after character entry. Existing servers keep Creator ownership by default.

## What changed in 0.1.7

- Browse human NPCs by age and role, switch categories with the sidebars and choose a destination from the grid or list.
- Rotate the character in a fixed studio. Switch between face, body, legs and feet views.
- Use the ACE-protected `/pedmenu [id]` to edit a character where they’re standing.
- Restore saved hair and outfit variants and switch clothing layers with fewer redundant preview steps.

Back up your database and merge any custom presets or spawn locations from `entry_config.lua` before upgrading. See [image credits](NOTICE-wardrobe.md) and the [community licence](LICENSE.md).

## NPC ambient voice

Voice matching is experimental. The current client has returned changing values, so Creator skips unstable readings. Creator samples the matching ambient voice during the same private model load used for melee. After spawn, check `[jdm_creator] Voice` in vimp.log for the reference hash and NPC readback. Matching values confirm the voice assignment only. Dialogue availability and map prompts still depend on the game scripts.

## NPC fighting style

Men use the male reference style and women use the female reference style. Creator reads the matching brawling style during private selection, including sessions that start on an NPC. A covered model switch may take an extra load the first time each group is selected. The cache lasts for this resource session. A missing, generic or mismatched style leaves the NPC unchanged. In-place editing and respawn only reuse cached styles.

For testing, start a fresh game session and check the `[jdm_creator] Brawl` entries in `vimp.log`. A matching readback confirms the style value. Verify punches, kicks and lock-on in gameplay separately. The Creator leaves weapons, health, faction relationships and combat attributes alone.

## Body sliders and Face Lab

The editor includes **36 body sliders plus overall size**, full-row dragging, undo, comparison and per-character saves. Choose **Body** in the editor on a compatible client. Other players need compatible clients to see the shape.

**Client requirements** — This repository contains the Lua resource and its UI. The native functions come from a compatible VI:MP client. The editor detects the available API and hides unsupported tools. See [client compatibility](#client-compatibility) before installing.

**Face Lab** is a local inspector for the model-specific API. Its 13 provisional labels for the male Yoga model are research leads. They include glasses and ear adjustments. They are not confirmed universal face sliders. Saved notes stay on the testing PC.

[Download the current source](https://github.com/BIGxMIGS/jdm_creator/archive/refs/heads/main.zip) and rename the extracted folder to `jdm_creator`.

## Roadmap

Hoping this will be a community built project for us all this is a good base.
Roadmap is:
- get the clothing attaching properly
- verify more model-specific face and body controls

- spawn selector changeable in config
- maybe even debug in config that allows ace perms to add, remove and select locations on a map version interactive so its a lot easier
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
- Saved character appearances. The included catalogue contains 5,046 entries across 33 categories.
- Female and Male tabs include 18 original presets and up to 2,147 extra human NPCs. The client checks new keys with IsModelAPed before listing them. Search by role, name, model code or hex key. Hover to see the code. Each page contains up to 60 choices.
- Set Women and Men in the first table in catalogue.lua to preferred preset IDs, for example 'woman-sport' and 'man-yoga'. Leave them empty for the standard order. Keep these IDs stable for saved characters. Compatibility varies by model and client.
- Edit `entry_config.lua` to set the return key, preview studio, presets and spawn locations. Reserve routing buckets starting at 1800000 plus player ID.

## Character editor and arrivals

Use the category rail to browse Character, Body, Hair, Details, Clothing and Accessories. Character filters combine age band, role and search. Age bands use available kit tags, then the young, middle and old model naming codes. Mixed and unclassified models have separate filters. The catalogue keeps models with no verified picture available.

Use `/pedmenu` for yourself or `/pedmenu 12` for player 12. The issuer needs the `command.pedmenu` ACE. The target must be playing an active slot, alive and on foot. Finish saves in place. Cancel restores the saved character. Saved looks are hidden and previous records are retained on character edits.

The spawn panel uses the coordinates in `entry_config.lua` for both the numbered pins and the destination list. Either control selects the same destination. Enter city loads the saved appearance. The public build uses category icons and a coordinate grid. The supplied indexes support 787 portraits and 3,970 wardrobe entries with optional local artwork.

### Optional local artwork

If you already have permission and the matching artwork, keep a backup of your existing `ui/media` folder when upgrading. Copy the folder into the new resource. Add the filenames below as individual quoted entries in the manifest's `files` table, then change `<html lang="en">` to `<html lang="en" data-media>` in `ui/index.html` to enable artwork and the photo filter.

- `ui/media/leonida.webp` supplies the map background.
- `ui/media/peds-0.webp` through `ui/media/peds-16.webp` supply portraits.
- `ui/media/style-0.webp` through `ui/media/style-57.webp` supply wardrobe thumbnails.

Each sheet holds 64 cells in an 8 by 8 grid. Indexes are zero-based. See [asset credits](NOTICE-wardrobe.md).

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

### Inventory handoff

Set `clothingAfterEntry = 'external'` in `entry_config.lua` only if another resource manages garments and accessories. The default `'creator'` keeps the original flow.

Creator applies the saved look at entry to each session. After respawn or `jdm_creator:restoreLook` it restores the model, body and supported cosmetic pieces. The inventory must reapply equipped items after model changes and after leaving an in-place preview, including cancellation. The editor still previews the Creator look. A routing change alone does not trigger a refresh.

Listen locally on the client after Creator finishes. The reason is `entry`, `restore`, `edit` or `cancel`. The event is available in both modes.

```lua
AddEventHandler('jdm_creator:appearanceApplied', function(citizenId, reason)
    -- Ask your inventory to refresh equipped items for the active character.
end)
```

On the server, use `exports.jdm_creator:GetSelectedCharacter(source)` and check the returned `citizen_id`. The saved Creator choices are in `appearance.wear` and the variant data in `appearance.styles`. These include cosmetic choices and removal markers. Map only known garments to inventory items. Never trust a client event to grant items. If you issue starting clothing, record the grant once per Citizen ID in the same transaction as the items. Creator does not create inventory items.

## Community

[Open an issue](https://github.com/BIGxMIGS/jdm_creator/issues) with your VI:MP versions, preset, reproduction steps and expected result. Remove player identifiers and credentials before sharing logs. See [Contributing](CONTRIBUTING.md) for the pull request workflow and [wardrobe credits](NOTICE-wardrobe.md) for third-party notices.

### Face Lab (local tests only)

On the custom #233 client, load a character in the editor and choose Face Lab next to Part IDs. Unmapped means the ID is outside this creator's known body axes. It does not guarantee a facial feature. The client excludes head scale and age. Select All controls to compare a known body axis. Drag horizontally to test an offset from -0.50 to +0.50, rotate, reset and use Done to restore the previous preview. Switching controls discards the preceding offset.

Save note stores one observation per model and ID in client resource KVP. Clear the text and save to remove it. Save the note before switching controls. Expand Model report, choose Select all and press Ctrl+C to copy this model's IDs and saved observations. No experimental values are written to characters or sent to peers. Disable faceLab in entry_config.lua outside the local test kit.

## Clothing Lab and favourites

In Clothing, Accessories, Hair or Details, pick a style and an approximate colour family, or type words in any order or an item hash. Search spans the current section. Pick a group to clear filters. Star a card to save a local favourite without wearing it.

Open Clothing Lab, try a piece, check the equipped item selected in the dropdown and rotate the character. If arms or torso disappear, choose the worn upper garment and click **Retry top** before rating. This requires a compatible client with a complete, unambiguous outfit. The retry sends clothing before anatomy, keeps variants aligned and checks subsequent reads. It attempts up to four individual slot repairs before trying to restore the original outfit. Reset the preview if restoration cannot be verified.

Check the character visually. Slot checks cannot confirm that skin renders correctly. Use Fits, Missing body, Clipping or Unsure. Use Clipping for layers showing through each other. Clear removes the rating. Report shows your local observations for copying. Nothing is uploaded. Ratings use the configured loader build (1.0.2.1), sex, item ID and default variant. The latest observation replaces the previous one and records the last preset. Ratings are shared across same-sex models. Update wardrobeBuild in client.lua when targeting another game build.

On female models the Clothing filters include 17 contributor reports and five untested Hawaiian shirt colours. These are review prompts. Individual selections and existing character outfits remain available. Shuffle skips the 17 reported pieces and any local missing-body or clipping ratings. No automatic layering is enabled. Without local VI:MP storage, favourites and ratings are unavailable.

Wardrobe navigation and favourites were inspired by [Modmee's character editor](https://github.com/Modmee/modmee-character-editor). This resource uses its own UI and existing VI:MP clothing path.

## Wearing

Open Clothing or Accessories to see the right-hand Wearing panel. The list uses the current game outfit, including native garments supplied with the model. Use × beside a layer to take it off, Remove all to clear the listed removable layers, or Undo to reverse the last edit. Refresh rereads the outfit. The minus button collapses the panel. Reset outfit returns to the model defaults. The client waits for the game to confirm each edit. During a change, another selection on the same layer replaces that layer’s queued choice.

Finish saves empty clothing slots with the appearance. Equipping a new item in an empty slot clears its removal flag. Install the matching server and client resource files together. Only recognised wardrobe slots from wear_slots.lua are eligible. Anatomy, built-in body components, unidentified and duplicate slots are protected. A single mesh may include more than one visible garment. Slot checks cannot verify the rendered result on every ped.

## Outfit layers

Pick one Base garment (Tops or Shirts) and one Outer garment (Sweatshirts, Hoodies, Jackets or Vests). A new selection replaces the previous choice in its layer. If the game drops the other selected garment, the creator attempts to put it back once. In older saves with competing choices, Shirts take precedence over Tops and the outer priority is Jackets, Vests, Hoodies, then Sweatshirts. Hats and helmets also have separate keys, as do trousers, shorts, skirts and leggings. Previously saved outfits are translated while loading. T-shirts and tanks retain their verified swap behaviour. The game can still reject specific combinations. Use Part IDs after a rejection for the most recent error, requested item IDs and current outfit.

## Textures

Clothing and Accessories show one card for matching colourways of a named style. Grouping requires a matching group, slot, sex and exact base name. Optional styleType separates differing item subcategories and duplicate colour labels. Items without a named variant keep their own card.

In Clothing or Accessories, choose a category from the icon sidebar. The Textures row stays visible above the grid. Select a style with a colour count to enable the arrows. A single colour shows 1 / 1 with both arrows disabled. Each step previews the actual colour item and can be undone. Search, favourites and fit ratings still refer to individual item IDs. Switching to a colour outside the active filter clears that filter.

If the game rejects two selected garments together, the creator tries to restore the previous look. After a successful restore you can choose to wear the requested garment without the conflicting layer. Undo restores both previous choices.
