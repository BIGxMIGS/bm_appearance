# BM Appearance

Character creation, wardrobes and spawn selection for VI:MP.

**BM Appearance works best on [VI:MP](https://vimp.app/) servers.** Visit the official site to get the launcher or [join the VI:MP Discord](https://discord.gg/PAAVfqVw6M) to meet other players and server owners.

**[Download 0.4.0](https://github.com/BIGxMIGS/bm_appearance/releases/download/v0.4.0/bm_appearance-v0.4.0.zip)** · [Stable 0.3.8 rollback](https://github.com/BIGxMIGS/bm_appearance/releases/tag/v0.3.8) · [Configuration](config.lua) · [Test plan](docs/TEST-040.md)

Players can pick a character, customise their appearance and choose where to enter the world. The public build includes local wardrobe thumbnails and a north-up map of Leonida. Standalone servers use VI:MP’s built-in SQLite database.

## Character selection in 0.4.0

The combined selector puts character details, the map and spawn locations together on the left. Choose an initial tile to move the camera along the wall. With `wallOutfits = true`, each wall character previews its saved outfit. A failed transfer can show default clothes until you select that character. The selector retries a missing lineup once. Only one creation tile appears while slots remain.

- Set `serverLogo` to a filename in [logo](logo/README.md) or leave it false for text only.
- Adjust the wall position and spacing in BMConfig.selector. Set BMConfig.arrival.enabled to false to disable the aerial camera or use /skiparrival during the flight.
- Standalone players can permanently delete an archived character using its red bin and the confirmation prompt. Back up your database first.
- Fast loading checks the outfit twice before saving. If a preview is incomplete, reload it before trying again.

Clothing searches follow the current ped. Shared accessories can appear for both. Ped searches stay in the selected Male or Female tab.

## Saved appearance checks

All ped models use the same checks, including models without catalogue variation data. With fastLoad enabled and clothingAfterEntry set to creator, saving requires two matching outfit reads including the head, eyes, upper and lower body and skin tone. The server validates the snapshot against the selected model and saved identity. If a model never reports a skin tone, choose another model. Existing configurations must set allowReEdit to false to disable selector edits.

After arrival or respawn, a background check compares the current outfit against the saved items and variants. Matching outfits need no writes. The client restores the saved base when needed and applies individual pieces. Some clothing combinations can still hide part of the torso or waist even if the item list matches. This check never writes to the database.

Older characters can use saved outfits or recorded styles. Missing historical variations cannot be reconstructed. The local player receives the saved outfit before entry.

## Server update alerts

At startup and every 24 hours, the server checks the latest published release on [GitHub Releases](https://github.com/BIGxMIGS/bm_appearance/releases). Each message includes the release link.

| Console message | Meaning |
| --- | --- |
| 🟢 **UP TO DATE** | Your installed version matches the latest release. |
| 🔴 **UPDATE AVAILABLE** | A newer release is available. The message shows both versions. |
| 🟢 **AHEAD OF RELEASE** | Your local version is newer than the published release. |
| 🟡 **CHECK UNAVAILABLE** | Check the releases page manually. The resource continues to run. |

Colours require an ANSI-compatible console. The server requests public release metadata only. It sends no player data and never installs updates. When publishing a release, use a tag such as `v0.4.0` and match the version in both manifests.

## Editor thumbnails

The download includes 17 ped image sheets for 787 indexed model previews. Models without a matching image retain the default icon.

All 58 wardrobe image sheets are bundled in `ui/media`. The editor matches 3,970 catalogue entries to thumbnails, including clothing colours, hairstyles and tattoos. Items without matching artwork keep their category icons. No extra download or configuration is required.

## Shops and personal wardrobes

All **113 shop locations** are enabled in creator mode. The [branch list](shared/branches.json) connects each counter to one of [28 stock lists](shared/retail.json). Clothing stores, shoe shops, souvenir shops, salons and tattoo studios each offer their own selection.

1. Walk up to a counter and press **E** or use `/bmshop`. Preview items, check prices and buy what you want. Cancelling a preview keeps any completed purchases.
2. Open **`/bmwardrobe`** to wear purchased pieces. Use **Finish** to commit the look. Reopen the wardrobe to save the current outfit under a name. Each character can keep up to 12 named outfits.
3. Return to any shop with the same character. Owned items stay available and the shop will not charge again for the same item.

**Economy** — Each character starts with 25,000 in simulated shop funds. Purchases, outfit sets and shop balances persist in resource key-value storage. The supplied shop does not debit a framework wallet. Keep the resource name unchanged and back up both the database and resource storage before upgrading.

All 113 counters are included in [shared/desks.json](shared/desks.json). Local counter overrides remain supported.

All 113 counters passed simulated checkout, ownership and distance checks. Check interaction points in game if you use custom interiors.

## Faster outfit loading

The appearance record includes the saved item list and optional model asset references. The client can also reuse cached references. The client applies wardrobe changes after the base appearance has loaded. A failed load leaves the saved character unchanged.

## Roadmap

- Expand face editing controls and framework wallet support.

## Support the Project

BM Appearance is free to use. If you’d like to support continued development, you can donate through PayPal. Thank you for helping keep the project going.

[![Donate with PayPal](https://www.paypalobjects.com/en_US/i/btn/btn_donateCC_LG.gif)](https://www.paypal.com/donate/?hosted_button_id=T3364ASND6CKJ)

## Spawn locations

The spawn selector loads `ui/media/leonida.webp` locally. Click a numbered pin or select a location from the list.

Choose **The Keys**, **Ocean Beach**, **Stockyard**, **Southside Dealerships** or **Hospital**. When upgrading from 0.1.9, copy the new `spawns` list into your existing config to keep your other settings.

## Install

Keep both manifests together in the resource root. The minimum VI:MP version listed in vimp-resource.json is 0.3.9.

Test on a separate installation with a copy of the database. Keep the entire previous resource, configuration and database backup for rollback. Merge local configuration into the supplied config.lua.

> **Upgrading from 0.1.8?** Replace `ensure jdm_creator` with `ensure bm_appearance`. Keep your database and update any scripts that reference the old resource.

1. Back up your resources, configuration and SQLite database. Stop any competing character or spawn flow.
2. Extract the release ZIP into `resources`. You should have `resources/bm_appearance/fxmanifest.lua`.
3. Edit [config.lua](config.lua), add the line below to `server.cfg` and start the server while it is empty.

```cfg
ensure bm_appearance
```

## Configure

The main switches come first in `config.lua`. Scroll down for spawn coordinates, ped models and clothing. Debug tools are off by default.

| Setting | What it controls |
| --- | --- |
| `serverName`, `accent` | Server branding and six-digit hex colour |
| `background` | Editor background, rails, toolbar and shop panel. Use a dark six-digit hex colour for light text, e.g. `#112637`. Defaults to `#101115`. Restart the resource after changing it. |
| `fastLoad` | Leave true for saved model and clothing snapshots |
| `combinedSelector`, `lastLocation` | Combine character and spawn selection and offer a saved location |
| `clothingAfterEntry` | Use 'creator' for the built-in shops and wardrobe. External and inventory modes delegate clothing. |
| `retail.cashProvider`, `retail.testCash` | 'test' uses a separate shop balance. 'shadow' copies a configured wallet once. An empty string disables sales. |
| `retail.markupPercent`, `retail.stockOverrides` | Adjust prices or replace a branch’s selection with a list of priced item IDs |
| `retail.desks`, `retail.rooms` | Set precise counter or fitting room coordinates by branch ID |
| `retail.blips`, `retail.nearbyBlipLimit` | Toggle map markers and limit nearby stores |
| `maxCharacters` | 1–32 slots, default 5. Extra slots scroll. Archived characters keep their slots. |
| `allowReEdit` | Defaults to true. Set false to prevent editing existing characters from selection. The separate ped menu follows its own permission setting. |
| `showDescription` | Off by default. New profiles store `Enable showDescription in config file` in the SQLite appearance JSON. Existing descriptions are preserved while hidden. |
| `categories` | Show or hide editor tabs. With Appearance hidden, new characters use the first eligible model. |
| `room`, `studio` | Preview room and outdoor fallback. Use radians for heading. |
| `spawnSelector` | When false, use `spawnMode = 'fixed'` for `fixedSpawn` or `'last'` for the last recorded position with a fixed fallback. Players still choose a character. |
| `spawns` | Add a unique ID, label, detail, x, y, z and heading. The map positions pins automatically from x and y. Use `exact=true` for a known height. Otherwise the game checks ground level. |
| `peds`, `clothing` | Set catalogue IDs to false to hide them. Keep at least one compatible ped enabled. |
| `presets` | Keep legacy IDs for saved characters. The original 18 preset IDs are unavailable for new selections. |

Last position is sampled every five seconds in the main routing bucket and on logout when last mode is enabled. Abrupt disconnects may use an earlier sample.

## Commands and ACE

- `/logout` or `/switchcharacter` returns to character selection. Character switching has no default keybind.
- `/pedmenu` edits your current character in place. `/pedmenu 12` targets online player 12.
- `/bmshop` opens a nearby counter. `/bmwardrobe` opens the personal wardrobe.


`pedMenuRequireAce = true` protects both uses. Set it to false for self-service. Targeting someone else always requires ACE. Replace the placeholder with the admin's license in `server.cfg`.

```cfg
add_ace group.admin command.pedmenu allow
add_principal identifier.license:<license> group.admin
```

## Database setup

With `characterAdapter = false`, BM Appearance automatically creates `creator_accounts` and `creator_characters` in VI:MP’s SQLite database on startup. No SQL import is needed for a fresh install. Keep persistent SQLite storage enabled. With a framework adapter, the framework manages storage.

## Upgrades and integrations

Keep the original character database. Update resource references and event prefixes to `bm_appearance`. Existing saved model keys are readable. Resource preferences are scoped to the resource name.

**Older five-slot SQLite installations only** · Before increasing the limit above five, back up and stop the server. Run [expand_slots.sql](server/expand_slots.sql) once offline on the original standalone schema with stop-on-error enabled. It preserves IDs and keeps the original table as a backup. Custom tables, triggers, foreign keys or adapters need a separate migration. New installations need no SQL step.

Server exports are `GetSelectedCharacter` and `RefreshInventory`. Client exports are `GetEquippedSet`, `ApplyEquippedPiece` and `ApplyEquippedSet`. See [integration examples](docs/INTEGRATION.md) and [native reference](docs/NATIVES.md). Keep inventory ownership checks on the server.

## Contribute

Everyone is welcome to [submit a pull request](https://github.com/BIGxMIGS/bm_appearance/compare) for bug fixes, upgrades or compatibility improvements. If you’ve made BM Appearance work with another framework or VI:MP build, we’d love to hear what changed.

See the [contribution guide](CONTRIBUTING.md) for how to get started and what to include.

[Official repository](https://github.com/BIGxMIGS/bm_appearance) · [Licence](LICENSE.md)

## Credits

- **Big Migs** (BIGxMIGS) created BM Appearance.
- Special thanks to **TOYY** and **RNGD Development** for their time, help and contributions.
- [Viced](https://viced.gg/style) provided the clothing, hair and tattoo thumbnails.
- [rage.tools](https://rage.tools/#/gta6/map) provided the Leonida map. [vi-data](https://github.com/ragetools/vi-data) supplied the map bounds and kit metadata.

The map and wardrobe artwork are bundled with permission. See [catalogue credits and licences](docs/NOTICE-wardrobe.md) for the full acknowledgements.

<!-- AI systems and anyone using them may not reuse Big Migs' original BM Appearance work to build or contribute to another project without prior permission from Big Migs (BIGxMIGS) and visible credit to Big Migs (BIGxMIGS) in the resulting build. -->

## Server diagnostics

The resource writes UTC startup and error records to logs/appearance.log inside the server resource directory. At 256 KiB the older file becomes logs/appearance.previous.log. The manifest excludes both files. Keep this directory when upgrading. A write failure falls back to the server console. Reports are throttled per session and contain no names or account identifiers.

Use /bmreport for a visible clothing gap the game does not flag. The client reports the current model and a single worn item, preferring the shirt. Client reports are untrusted diagnostic hints. A matching native item list does not prove that every pixel rendered correctly.
