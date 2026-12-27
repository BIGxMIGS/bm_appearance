# BM Appearance 0.4.0 candidate

Use VI:MP 0.3.9 or newer on an isolated test server with a disposable copy of the character database. Keep 0.3.8 and its original database backup together. Do not run both resources at once.

## Appearance records

With the default creator settings, selection captures a local draft. Each readable outfit item retains its category, hash and variant. A matching component marks the row rendered. This flag records native evidence, not a screenshot or proof of visible pixels. An uncategorised item needs an unambiguous component match. Duplicate slots, missing mandatory anatomy and unavailable skin tone cannot safely be guessed. A garment edit first restores displaced parts individually. Conflicting full-body garments can intentionally replace other layers. Recovery uses the saved base and individual pieces.

Finish submits the appearance document including outfit.items, identity, styles, hair, wear and supported body controls through the existing revision-controlled storage path. Standalone storage uses creator_characters.appearance. No schema migration. Preview, Cancel and spawn repair do not commit an appearance. Shop purchases are separate. The appearance document can include model asset references. Old records cannot supply variants they never recorded. Check each wall actor against its saved outfit before and after switching slots.

## Acceptance run

1. Create a standard ped and a multi-variant ped. Record face, skin, torso, arms, legs, hair, shoes and accessories. Change only a tee. Compare the other hashes and variants. Try an incompatible garment, another model, Undo, Reset and Back.
2. Check the database before and after Cancel. Finish once and verify one new revision, all captured rows and matching body data. Repeat on an older character. Check the same account and Citizen ID survive.
3. Reconnect from another client without local asset references. Switch rapidly between the leaning characters, then enter via the map. Confirm camera focus, sky departure, landing, appearance after streaming, respawn and a second player's view.
4. Exercise a missing head, absent skin, disabled outfit editing and a refused piece. Verify another model can be selected and an incomplete save cannot overwrite the prior record. Check shops, saved outfits, inventory integration and permissions separately.

## API references

- [VI:MP client API](https://github.com/VI-MP/VI-MP/blob/db4485dab1cfb3d7ff5c3733cb47b53c697aa549/docs/CLIENT-API.md) and [component and reference restrictions](https://github.com/VI-MP/VI-MP/blob/db4485dab1cfb3d7ff5c3733cb47b53c697aa549/docs/NUI.md)
- [NPC changes](https://github.com/VI-MP/VI-MP/pull/523) and [rebuild support](https://github.com/VI-MP/VI-MP/pull/640)
- [Kerosene wardrobe research](https://kerosene.gg/research/peds/wardrobe/) and [Modmee editor](https://github.com/Modmee/modmee-character-editor). Other runtimes do not establish VI:MP support for permanent cross-model head swaps or face sliders.
