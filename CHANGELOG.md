# Changelog

All notable changes to Vaylora are recorded here.

## [0.11.9] — 2027-01-02

- **Modèle**: **Ajouter partie** opens a modal file-explorer window over the page, showing
  the current workspace folder tree (`workspace`, `parts` selected, other workspace folders
  read-only), `workspace / parts` breadcrumb, live search by file name/id/key, details list
  (`<id>.json` + stored translation key), double-click or selection with **Annuler** /
  **Ajouter la partie**. Synced from GVF **v0.52.10** (commit `c3f2700`).
- Tests: content **160**, creator **391** → **551 assertions** green. Captures:
  `docs/screenshots/vaylora_creator_v45/03_modele_explorateur.png`,
  `03b_modele_explorateur_recherche.png`.

## [0.11.8] — 2027-01-02

- **Modèle**:
  - Added the implicit **ancre centrale** (ancestral model root) shown only as a violet
    sphere (`#A78BFA`, no label); top-level cards show `ancre centrale`.
  - Removed the slot click menu: yellow slots are visual/snap targets only; clicking a part
    selects it and the **Suppr** key removes the selected part.
  - Removed the **Animation** play/stop bar from the model preview.
  - Part cards, **Ajouter partie** menu, model open menu and animation selector now show
    stored translation keys instead of resolved French/locale strings (they were coming
    from `content_display_name` resolving the pack locale catalog).
  - **Pivoter** now rotates only the selected part's local orientation relative to its
    slot; position, parent part and slot definition stay untouched (a weapon can be
    oriented inside a hand without rotating the hand).
  - Removed the redundant bottom **Supprimer la partie** button (each card already has a trash button).
  - Synced from GVF **v0.52.9** (commit `0dfd843`).
- Tests: content **160**, creator **391** → **551 assertions** green. Captures:
  `docs/screenshots/vaylora_creator_v44/` (`03_modele_final.png`,
  `03b_modele_ajouter_partie.png`, `03c_modele_selection.png`,
  `03d_modele_suppression_suppr.png`).

## [0.11.7] — 2027-01-02

- **Modèle**:
  - Inspector **Parties** redesigned as nested framed cards (children inside parent card,
    sub-list with guide line) plus centered light-blue **Ajouter partie** picker and
    per-card trash buttons; old parent/slot/add-node fields removed.
  - Added parts are unparented roots with a green anchor sphere; drag the anchor (or the
    unparented part) to move it, and bring it near a slot to snap it (world radius or
    screen proximity) with anchor aligned.
  - Clicking a yellow slot now opens a delete-only menu for its attached parts.
  - Deleting a part promotes its direct children to unparented roots preserving their
    model-space transform; multiple roots validate.
  - Synced from GVF **v0.52.8** (commit `a52e700`, including rebuilt native library).
- Tests: content **160**, creator **391** → **551 assertions** green. Captures:
  `docs/screenshots/vaylora_creator_v40/` (`03_modele_inspecteur_cartes.png`,
  `03b_modele_partie_ajoutee.png`, `03c_modele_ancre_snap.png`,
  `03d_modele_slot_menu_suppression.png`, `03e_modele_enfant_orphelin.png`).

## [0.11.6] — 2027-01-02

- **Modèle**: every row in the inspector **Hiérarchie des nœuds** is selectable (shows the
  part gizmo) and gains a trash button on the right that deletes that node and its
  descendants. Synced from GVF **v0.52.7** (commit `78cc6b3`).
- Tests: content **160**, creator **391** → **551 assertions** green. Captures:
  `docs/screenshots/vaylora_creator_v38/02_modele_inspecteur_liste.png`,
  `02b_modele_inspecteur_apres_suppression.png`.

## [0.11.5] — 2027-01-02

- **Modèle**:
  - The slot sphere selected while the **Attacher** menu is open is highlighted in light
    blue (label tinted too); closing the menu restores it to yellow.
  - The **Attacher** menu lists parts already attached to the slot at the end, each row with
    a trash icon to remove that node and its descendants.
  - The transform gizmo pivots on the slot anchor (root parts use the model anchor); rotation
    orbits the part around that slot anchor and the gizmo stays on the slot after moving the
    part. Keyboard shortcuts: **R** = Pivoter, **T** = Déplacer, **E** = Échelle.
  - Synced from GVF **v0.52.6** (commit `897cb4e`).
- Tests: content **160**, creator **391** → **551 assertions** green. Captures:
  `docs/screenshots/vaylora_creator_v37/02_modele_sphere_selectionnee.png`,
  `02b_modele_attacher_liste_suppression.png`, `02c_modele_gizmo_ancre_deplacer.png`,
  `02d_modele_rotation_slot.png`, `02e_modele_gizmo_reste_sur_ancre.png`, `02f_modele_echelle_slot.png`.

## [0.11.4] — 2027-01-02

- **Modèle**: yellow clickable slot spheres on the 3D preview; clicking a slot opens the
  **Attacher** menu and adds the chosen part anchored on that slot; clicking a part hides
  the spheres and shows a translate/rotate/scale gizmo with **Déplacer / Pivoter / Échelle**
  mode buttons (click-drag axes, rings or handles). Removed the model counter line,
  hierarchy placeholder messages and bottom descriptive paragraph. Synced from GVF
  **v0.52.5** (commit `c0f5d26`).
- Tests: content **160**, creator **391** → **551 assertions** green. Captures:
  `docs/screenshots/vaylora_creator_v35/` (`02_modele_slots.png`,
  `02b_modele_attacher.png`, `02c_modele_partie_attachee.png`,
  `02d_modele_deplacer.png`, `02e_modele_pivoter.png`, `02f_modele_echelle.png`,
  `02g_modele_deplace.png`).

## [0.11.3] — 2027-01-02

- **Voxel slots**: removed the **Animation flipbook** checkbox; **Frames** (default 1),
  **Pas** and **Durée (ms)** are always visible and editable, single-frame slots are valid
  animations, and numeric input <= 0 is rejected/clamped to 1. Synced from GVF **v0.52.4**
  (commit `b34783f`).
- Tests: content **160**, creator **391** → **551 assertions** green. Captures:
  `docs/screenshots/vaylora_creator_v33/` (`01_voxel_animation.png`,
  `01b_voxel_animation_reglages.png`).

## [0.11.2] — 2027-01-02

- **Creator cleanup**:
  - Removed the left **Contenus** panel from every Vaylora content page (search, list,
    counter and panel new button); entries are now opened from the compact folder-icon
    **Ouvrir** menu in the entry header, like the built-in Voxel page. Prev/next, position,
    new/duplicate/delete and validation chrome stay in the header.
  - **Voxel page**: removed the two descriptive helper paragraphs and the **Étendue** row
    (slots stay single-tile sprites); **Tags** now use editable rows with a trash button each
    and a centered light-blue **Ajouter un tag** button; dynamic light settings remain
    available when enabled.
  - Framework sync: GVF **v0.52.3** (commit `4a346ad`).
- Tests: content **160**, creator **391** → **551 assertions** green. Captures:
  `docs/screenshots/vaylora_creator_v32/` (`01_voxel_haut.png`,
  `01b_voxel_bas_tags.png`, `01c_voxel_lumiere.png`).

## [0.11.1] — 2027-01-02

- **Accueil**: removed the entry counter badges from hub rows (Voxel, Modèle, etc.); rows now
  show only their label, validation warning when applicable, **Ouvrir** and **Nouveau**.
- Tests: content **160**, creator **395** → **555 assertions** green. Capture:
  `docs/screenshots/vaylora_creator_v28/00_accueil.png`.

## [0.11.0] — 2027-01-02

- **Accueil hub review fixes**:
  - **Configurable studio title/subtitle** (`VoxelStudio.studio_title`/`studio_subtitle`,
    `set_studio_header`, Vaylora project settings `vaylora/studio_title` and
    `vaylora/studio_subtitle` with defaults « Vaylora — Studio » / « Pack de contenu ·
    fichiers ouverts »); the « + Prefab » button is now « Nouveau prefab ».
  - Removed the duplicate « Accueil » title in the right header (active page title hidden
    when it duplicates the active group title); navigation group order is now Accueil /
    Visuels / Créatures / Combat / Monde.
  - Removed category total badges; hub category cards use natural heights in two columns.
  - All built-in 3D resource pages (Voxel, Modèle, Matériaux, Forme, Collision, Partie,
    Animation) and Entités are now standard hub rows with count, Ouvrir and Nouveau
    buttons (no more plain links).
  - Vocabulary: species page/row is **Espèce**, unique creature page/row is **Créature**
    (with unlocked Feat Board nodes + AI), IA page/row is **IA**; launcher labels align.
  - Hub category order: Visuels, Créatures, Combat, Monde (row order starts with Voxel then
    Modèle; no Effet visuel page — visual effects remain WIP/removed).
  - Framework sync: GVF **v0.52.2** (commit `fcc64fe`).
- Tests: content **160**, creator **394** → **554 assertions** green. Capture:
  `docs/screenshots/vaylora_creator_v26/00_accueil.png`.

## [0.10.1] — 2027-01-02

- **Espèces**: removed the meaningless species **Rôle** and **Rareté** fields from the
  creator inspector and species preview badges; legacy `role`/`rarity` data is ignored by
  validators and stripped by the species builder. Creature combat roles are unchanged.
- Tests: content **160**, creator **393** → **553 assertions** green. Capture:
  `docs/screenshots/vaylora_creator_v23/20_especes_sans_role_rarete.png`.

## [0.10.0] — 2027-01-02

- **Calculation sources for effects**: damage/heal/shield effects replace `power` + percent
  `ratios` with a `sources` list of `{type: "flat", value}` (integer 1–9999) and
  `{type: "ratio", value, stat}` (decimal coefficient × Force/Puissance, 0–999, max 8).
  The editor shows one row per source with a Flat/Ratio combo, decimal spin + stat combo for
  ratios, trash button, no « Ratios » label and a centered light-blue **Ajouter une source**
  primary button after the list. Legacy `power`/`ratios`/`scaling_stat` are migrated on read
  and stripped by builders. Formula = Σ flat + Σ(ratio × stat); descriptions show decimal
  multipliers and real-mode values as before.
- **Explicit shared effect list**: attacks and Passifs & Statuts use the same action-labelled
  type list: **Infliger des dégâts**, **Appliquer un soin**, **Appliquer un statut**,
  **Retirer un statut**, **Modifier la jauge de readiness**, **Donner un bouclier**,
  **Don de statistique**, **Malus de statistique**, **Repousser la cible**, **Attirer la
  cible**, **Échanger les positions**. `Retirer un statut` (`remove_status`) replaces
  `cleanse` and exposes the status list + duration/unit like `Appliquer un statut`.
- **Status descriptions & appearance**: status descriptions are no longer hand-written
  (`description_key` removed from page/data/builder); they are generated automatically from
  the effects + translations (with live damage values and formula/real modes), plus
  translated restriction flags when present. Appearance is now an **icon only** (color
  picker and `color` field removed from the page/builder/seed). Form label column narrowed
  (150 px) so « Clé du nom » / « Type » sit closer to their controls.
- Tests: content **160** (+1), creator **393** (+4) → **553 assertions** green. Starter pack
  **3.0.0** (effect sources + status schema changed). Seed locale catalogs **282 keys**
  (status description keys removed; `effect.remove_status` and restriction keys added). New
  captures in `docs/screenshots/vaylora_creator_v22/`.

## [0.9.2] — 2027-01-02

- **Home hub row actions**: the « + » symbol on every content row is now a full
  **« Nouveau »** button next to **« Ouvrir »**.
- Tests: content **159**, creator **389** → **548 assertions** green. Capture:
  `docs/screenshots/vaylora_creator_v21/00_accueil_nouveau.png`.

## [0.9.1] — 2027-01-02

- **Screen-by-screen creator review fixes**:
  - **French UI**: launcher title is now « Vaylora — Créateur de contenu »; Feat Board
    counters/tooltips/empty states use « nœud(s) » instead of « feat(s) ».
  - **Translation display everywhere**: top-level `content_ref` fields (Espèces, Créatures,
    Combats, Arènes, Villes, Régions, …), built-in page selectors/menus (Voxel shape/
    collision/material, Modèle part/animation, Animation model, Matériau/Voxel/Modèle/
    Partie menus) and the Entité preview now resolve locale names instead of showing raw
    ids/keys. Nested list card headers resolve translation keys and content reference names
    (e.g. « Strate 1 — Humus », « Sous-biome 1 — Prairies communes », « Bloc de route 1 —
    Planches »).
  - **Key-mode consistency in generic pages**: new/duplicated built-in entries (voxels,
    materials, shapes, collision shapes, parts, models, animations) and visual entities
    auto-generate `content.<type>.<id>.name/.description` keys, ensure them in every locale
    file and copy translations on duplicate; built-in name fields are labelled « Clé du nom »
    in key mode. New nested species capture conditions, biome strata and sub-biomes
    auto-generate indexed/named keys instead of generic `content.new.*` keys.
  - **Layout/wording polish**: Biomes section nav fits without a horizontal scrollbar
    (« Sous-biomes et prefabs »); Partie uses « ancrage » / « EMPLACEMENTS D'ARTICULATION »
    labels (data ids remain `anchor_N`), its info line wraps cleanly; Voxel selector is
    labelled « Forme de rendu ».
  - Framework sync: Godot Voxel Framework **v0.52.1** (commit `97ff526`) with
    `content_display_name` / `make_content_display_key` / `ensure_display_name_key` helpers.
- Tests: content **159**, creator **372 → 388** → **547 assertions** green. Starter pack
  stays **2.0.0**. New captures in `docs/screenshots/vaylora_creator_v20/`.

## [0.9.0] — 2027-01-02

- **Translation-key content model (all displayed text is a key)**:
  - Added generic **VoxelTranslations** catalogs in the GVF addon (v0.52.0, commit
    `ce23137`): data-only locale files under `<pack>/locales/<locale>.json` (`fr.json`,
    `en.json`), `ensure_key(s)` auto-add, `resolve`, `format_key`/`format_template` with
    std::format-style positional parameters `{0}`, `{1}` and escaped `{{`/`}}`, seed merge,
    and key-mode pack save auto-collection.
  - Vaylora content definitions no longer store duplicated `Français`/`English` text:
    every content uses a single **translation key** field (`name_key`, `description_key`,
    `base_form_key`, `trainer_name_key`, `intro_text_key`, `badge_name_key`, feat node /
    stratum / sub-biome keys, ...). The creator exposes single key editors
    (`translation_key` field type) labelled « Clé du nom » / « Clé de description »; the
    browser, entry header and previews resolve translations from locale files with key
    fallback.
  - New entries and duplicated entries auto-generate `content.<type>.<id>.name` /
    `.description` keys (and nested species/biome/arena keys); every referenced key is
    auto-added with an empty value to all locale files. Missing/edited nested keys are
    auto-added on commit/save. Keys remain editable and `pack.save()` re-syncs referenced
    keys.
  - Locale files are seeded from `game/locales/fr.json` and `game/locales/en.json`
    (283 keys: Vaylora seed content, starter-pack built-in assets and description template
    phrases). Built-in framework top-level display names (voxels, materials, shapes,
    collision shapes, parts, models, animations, entities) are migrated to
    `content.<type>.<id>.name` keys on install and auto-added on save.
  - Automatic attack / passive descriptions are assembled from effects using catalog
    translation keys with positional parameters (e.g. `effect.damage` =
    `"inflige {0} dégâts {1}"`, `description.sentence` = `"{0} : {1}."`,
    `duration.turn` = `"{0} tour"`). No localized text or description formats/params are
    stored in content anymore; `VayloraDefs.render_description(data, locale, use_formula,
    stats, translations, status_labels)` renders formula or real caster stats from
    effects + locale files. Status manual descriptions resolve `description_key`.
- Tests: content **159**, creator **372** → **531 assertions** green. Starter pack **2.0.0**
  (pack semantics changed). New captures in `docs/screenshots/vaylora_creator_v19/`.

## [0.8.1] — 2027-01-02

- Effects editor: the centered light-blue ratio button is now labelled **« Ajouter un ratio »**
  instead of « + Ratio ».

## [0.8.0] — 2027-01-02

- **Unified Passifs & Statuts content type**:
  - Passives and statuses are now the same content (`status` / `statuses/`); the separate
    `passive` content type, page and `passives/` folder are removed. Each entry carries a
    `kind`: `passive` (infinite duration, permanent, never dispensable) or `status`
    (temporary duration in turns or seconds).
  - Single Studio page **Passifs & Statuts** (Combat group, hub row, browser) replaces the
    separate Passifs and Statuts pages. A **Type** row after the names offers a
    `Passif` / `Statut` combo; choosing `Statut` reveals **Durée : [value]
    [Tours/Secondes]** on the same row. `Tours` only accepts integers (1–20, rounded on
    entry), `Secondes` accepts decimals (0.1–999, step 0.1). Choosing `Passif` hides the
    duration controls and stores `duration_unit: "infinite"`, `default_duration: 0`.
  - Statuses keep manual FR/EN descriptions and status-only fields (stacking, max stacks,
    tick phase, cleansable) hidden for passives; passives keep automatic effect-driven
    descriptions. Effects use the unified timing list (including `on_apply` and
    `before_attack_received`) and per-effect targets for both kinds. Restrictions and
    appearance are shared. Entry header tag shows `Passif` or `Statut`.
  - Cross-references enforce kind: status effects and capture `has_status` require
    `kind = status`; Feat Board passive rewards require `kind = passive`. The unified
    builder exposes `kind`, `permanent`, `duration_unit` (`infinite` for passives) and
    normalized values; seed holds 7 entries (5 statuses + 2 passives) in `statuses/`.
- **Effects editor buttons**: `+ Ratio` and `Ajouter un effet` are now centered, larger
  light-blue primary buttons placed after their lists (attacks, passives & statuses).
- **Capture tool**: `tools/capture.gd` accepts repeatable `--set-field key=value` to set
  fields before taking a screenshot (e.g. seconds duration).
- Tests: content **159**, creator **371** → **530 assertions** green. Starter pack **1.9.0**.

## [0.7.0] — 2027-01-02

- **Passives are permanent (no cooldown)**:
  - Removed the passive `cooldown` field from the Passifs page, seed, validators and
    builder. Passives are always active in every combat and cannot be dispelled; a
    `Permanent` tag now appears in the Passifs entry header. Triggered effects (buff,
    debuff, shield, status) keep their own duration.
  - Builders expose `permanent: true`, ignore legacy `cooldown` data and strip it from
    built passive dictionaries; validators ignore legacy `cooldown`.
- **Statuses last a limited time, in turns or seconds**:
  - New `duration_unit` field on statuses (`turns` default / `seconds`) with
    `default_duration` validated accordingly (integer 1–20 turns or number 0.1–999
    seconds); the Statuts page updates the duration spin bounds, step and suffix when the
    unit changes.
  - Timed effects (`status`, `shield`, `buff`, `debuff`) now carry their own
    `duration_unit` (`turns`/`seconds`) with a unit combo in the effects editor; builders,
    validators and FR/EN automatic descriptions handle both units (e.g. « pendant 2,5
    secondes », "for 2.5 seconds").
  - New status timing `before_attack_received` (« Avant de subir une attaque ») for
    reactive statuses such as a shield applied before being attacked; statuses remain
    temporary and dispellable (`cleansable`), unlike permanent passives.
  - Seeded statuses declare `duration_unit: "turns"`; seeded timed effects declare
    `duration_unit: "turns"`.
- **Effects editor ergonomics**: the `+ Ratio` button is now a light-blue primary button
  placed after the ratio list (instead of a ghost button before it) on damage, heal and
  shield effects, and the `Ajouter un effet` button is a light-blue primary button placed
  after the effects list on the attack, passive and status pages.
- Tests: content **158**, creator **377** → **535 assertions** green. Starter pack **1.8.0**.

## [0.6.0] — 2027-01-02

- **Max-precision attacks (« Précision maximale (ne rate jamais) »)**:
  - Every attack (`ability`) gains a `max_precision` boolean (default false), edited in
    the Attaques **Général** section, validated and exposed by the builder. A max-precision
    attack ignores the target's Esquive and always hits.
  - Seeded `light_pulse` (Impulsion lumineuse) uses `max_precision: true`.
- **Guaranteed-evasion statuses (« Fantomatique »)**:
  - New status restriction flag `guaranteed_evasion` (« Esquive garantie (esquive toutes
    les attaques) ») in `STATUS_RESTRICTION_CHOICES`, the Statuts restriction flags editor,
    validators and builders.
  - New seeded status `phantom` (FR « Fantomatique », EN « Phantom », no declarative
    effects) with `guaranteed_evasion: true`; seed now holds 5 statuses.
  - Precedence: a `guaranteed_evasion` target dodges every attack, including
    `max_precision` ones. `VayloraDefs.attack_hits(attacker_precision, attack_precision,
    target_esquive, max_precision = false, target_guaranteed_evasion = false)` implements
    this order: guaranteed evasion → max precision → `attacker + attack precision > esquive`.
- Tests: content **155**, creator **366** → **521 assertions** green. Starter pack **1.7.0**.

## [0.5.0] — 2027-01-02

- **Attack precision stat + deterministic hit rule**:
  - Every attack (`ability`) now has a `precision` integer field (0–999, default 10, edited
    in the Attaques **Général** section, validated, exposed by the builder).
  - Hit resolution is deterministic: an attack hits when
    `creature precision + attack precision > target esquive` (strict `>`; equality is
    dodged). Added `VayloraDefs.attack_hits(attacker_precision, attack_precision,
    target_esquive)`. No RNG outside critical hits; buffs/debuffs/passifs on Esquive and
    Précision (and future « Ne rate jamais » / « Esquive garantie » traits) drive dodging
    and accuracy.
  - Seed balance: basic `strike` precision 10 (Flamillon precision 6 → 16 total), while
    species Esquive starts slightly below (Flamillon 10, Solarion 12, Ondin 9, Moussillon 4):
    a small Esquive investment starts dodging basic attacks, while advanced attacks keep
    hitting (e.g. `cinder_lash` precision 26 → 32 total vs Flamillon). Species Précision
    values are 6 / 8 / 5 / 2.
- Tests: content **151**, creator **363** → **514 assertions** green. Starter pack **1.6.0**.

## [0.4.0] — 2027-01-02

- **Formula display uses decimal multipliers**: scaled formulas now render like
  `(30 + 1 × Puissance)` / `(24 + 0,8 × Puissance + 0,3 × Force)` (FR decimal comma,
  `0.8` in English) instead of percentages. `description_params` keep ratio percentages
  for real-value computation (`base + Σ(ratio % × stat)`), and real rendering is unchanged.
- **No application RNG**: application `chance` removed from `status`, `buff` and `debuff`
  effects (data, validators, builders, editor fields, templates/params, descriptions, seed
  and docs). Effects always apply; legacy `chance` keys are ignored and stripped. The
  `random` AI target policy is removed too. Critical hits keep `crit_chance` / `crit_allowed`.
- **New stats `esquive` (Esquive / Evasion) and `precision` (Précision / Precision)**:
  species base stats (0–999, creator fields), creature modifiers (`mod_esquive`,
  `mod_precision`), Feat Board stat rewards, buff/debuff stats, builder base/effective
  stats, species preview tiles, localized descriptions, validators and seed values. They
  are available for future hit/dodge resolution (combat formula still to be decided).
- Tests: content **149**, creator **362** → **511 assertions** green. Starter pack **1.5.0**.

## [0.3.0] — 2027-01-02

- **Parameterizable automatic descriptions (format templates + params)**:
  - Attack/passive automatic descriptions are now generated as localized format templates
    with `{key}` placeholders (`description_formats: {fr, en}`) plus per-value descriptors
    (`description_params`). Scaled values (damage/heal/shield base + ratios) are `kind:
    "scaled"` (`base`, `ratios`, `damage_type`, localized formula text); fixed numbers
    (durations, chances, gauge seconds/percent, modifiers, distances, cleanse counts, hits)
    are `kind: "fixed"` with `value` + localized text.
  - `description` / `descriptions` remain the formula-rendered text (e.g. `inflige (30 +
    100 % de la Puissance) dégâts magiques`) and the creator displays that formula only, as
    requested. The single template can be rendered with real values in the future runtime:
    `VayloraDefs.render_description(data, locale, use_formula = false, stats)` computes
    `base + Σ(ratio × stat)` rounded from caster stats; `format_description` and
    `description_data` expose the primitive helpers.
  - Attack and passive builders, seed content and the creator's live description sync all
    store templates + params alongside descriptions.
- Tests: content **145**, creator **362** → **507 assertions** green. Starter pack **1.4.0**.

## [0.2.1] — 2027-01-02

- **Attaques page inline layout**:
  - **Ligne de vue (LoS) requise** checkbox moved to the end of the **Type de portée** row,
    right after its combo box.
  - **Portée** min/max spin boxes merged into one row: `Portée : [min] - [max]`.
  - **Zone d'effet** combo and **Taille** spin box share one row; Taille is only shown when
    the selected area shape is not `Aucune`.
  - Added reusable Vaylora form-field inline metadata (`inline_with`, `inline_pair`,
    `inline_extra`, `hidden_when`) to merge/lock field rows.
- Tests: creator **361**, content **138** → **499 assertions** green. Fresh layout captures
  in `docs/screenshots/vaylora_creator_v13/` (Attaques top and effects).

## [0.2.0] — 2027-01-02

- **Content model refonte (spec chapter 4 / 9.2)** — starting page-by-page creator review with
  the **Attaques** page:
  - **Elements removed** everywhere (`ability.element`, `species.element`, element choices,
    capture `damaged_by_element` → **`damaged_by_damage_type`** `physical`/`magical`, element
    labels in descriptions, seeds, previews, tests).
  - **New stats**: `force` (Force, physical offense), `puissance` (Puissance, magical
    offense), `defense` (Défense, physical mitigation), `resistance` (Résistance, magical
    mitigation); `crit_chance` stored as 0–100 %. Applied to species, creature modifiers
    (`mod_force`, `mod_puissance`, `mod_defense`, `mod_resistance`, `mod_crit_chance`),
    Feat Board stat rewards, buff/debuff stats, generated descriptions, previews, seeds,
    validators and builders.
  - **Damage/heal/shield effects**: `damage_type` is `physical` or `magical` only; base
    `power` + multiple **`ratios`** `{stat, ratio %}` on Force/Puissance replace the single
    `scaling_stat`; damage keeps `crit_allowed` and `hits` (1–10). The effects editor exposes
    a Physique/Magique dropdown, base power labels, and a multi-row Ratios editor
    (add stat/value/remove, max one ratio per stat, 0–999 %). Legacy single-kind ability
    fields migrate automatically (attack scaling → 100 % Force, elemental/true → magical).
  - **Statuts content type & page** (`status` / `statuses/`, Combat group): FR/EN
    `names`/`descriptions` (new `localized` field type), default duration, stacking
    (refresh/stack/independent), max stacks, tick phase, cleansable, optional color/icon,
    declarative effects with status timings (`on_apply`, turn/damage/attack/heal/KO…) and
    `restrictions` boolean flags (`prevents_move`, `prevents_action`, new `flags` field
    type). Status effects and capture `has_status` reference existing statuses; generated
    descriptions use authored FR/EN status labels. The 4 existing statuses (`burn`, `guard`,
    `rooted`, `chilled`) are seeded as editable content.
  - **Attaques page**: no element/identity section (Ciblage in Général), status effect uses a
    dropdown of existing statuses, automatic FR/EN descriptions cover ratios, physical/magical
    types and status names.
  - **Species/Créatures pages & previews** updated to the new stats, percent crit chance,
    `damaged_by_damage_type` and status labels.
- Tests: content **138**, creator **354** → **492 assertions** green. Starter pack manifest
  **1.3.0**. Fresh v12 screenshots (`docs/screenshots/vaylora_creator_v12/`, incl. Attaques
  ratios and Statuts page).

## [0.1.9] — 2027-01-02

- **Simplified content creation menus (private authoring tool)**:
  - **Accueil** hub stripped of descriptive copy: no hero panel, no category subtitles, no
    page summaries, no "Que voulez-vous créer ?" intro. The hub shows compact category cards
    (Combat, Créatures, Monde, Visuels) with page rows (name, entry count, validation warning,
    **Ouvrir**, **`+`**) and the validation errors card only when the pack is invalid.
  - Removed visible onboarding/description paragraphs from the launcher, the effects editor
    footer, the swap effect card, the Feat Board inspector/preview instructions, the node
    reward/condition notes and the 9-team legend. Field tooltips (`?`) and empty-state
    messages stay.
- Tests: creator **320**, content **126** → **446 assertions** green. Fresh v11 screenshots
  (`docs/screenshots/vaylora_creator_v11/`).

## [0.1.8] — 2027-01-01

- **Creator navigation overhaul (ergonomic content creation menus)**:
  - New **Accueil** hub page (`VayloraHubPage`), opened by default: hero + pack validation
    badge/entry count, validation errors list, and category cards (**Combat**, **Créatures**,
    **Monde**, **Visuels**) listing every page with entry count, validation warning, summary
    and **Ouvrir** / **`+`** (new entry) actions.
  - **Grouped navigation bar** from the framework addon v0.51.0: Accueil, Combat ▾, Créatures ▾,
    Monde ▾, Visuels ▾ (single-page group = direct button, multi-page group = radio menu,
    active page title next to it, clear active accent style). No more truncated tab strip.
  - **Visible content browser** on every content page: collapsible **Contenus** panel with
    name/id search, sorted entry rows (display name, id, live valid ✓ / warning ⚠ badge),
    selected row highlight and « + Nouveau ».
  - **Entry header** above each workspace: display name, ID, compact validation badge,
    position (`3 / 10`), previous/next arrows, list toggle and new/duplicate/delete icon
    buttons; invalid entries also show an **error banner** under the header. The old
    document-bar popup is removed from Vaylora pages. Creating/duplicating clears the search
    filter so the new entry is visible.
  - Launcher: **Accueil du Studio** (hub) / **Reprendre l'édition** buttons and updated
    description.
  - Cleanup: stale visual-effect mentions removed from Attaques/Passifs tooltips.
- Framework sync: Godot Voxel Framework **v0.51.0** (grouped creator navigation,
  `get_page_groups()`, `VoxelStudio.open_content_document()`; 1102 assertions green upstream).
- Tests: creator **319** (+35), content **126** → **445 assertions** green. Fresh v10
  screenshots (`docs/screenshots/vaylora_creator_v10/`).

## [0.1.7] — 2027-01-01

- **Visual effects moved back to work in progress**: removed the `visual_effect` content type,
  **Effets visuels** page, seed entries, bundled flipbook PNGs and the visual slots on attacks
  and passives. Legacy `visual_*` keys and stray `visual_effects/` files in old packs are
  ignored by validators and stripped by builders; the active creator no longer exposes or
  validates visual effects. WIP notes kept in docs.
- **Attacks & passives continued**:
  - Effects editor now supports **↑ / ↓ reorder** and **duplicate** per effect card (order is
    significant and regenerates the auto description in the new order).
  - Passive effects now carry a **target**: `self` (porteur, default), `trigger_target`
    (cible du déclencheur), `event_source`, `all_allies` or `all_enemies`; validated, normalized
    by the passive builder and reflected in FR/EN automatic descriptions for non-self targets
    (`(sur la cible du déclencheur)` / `(on the trigger target)`). Attack effects stay
    target-agnostic.
  - Seed passives updated: `ember_instinct` targets `self`, `tide_ward` targets
    `trigger_target`. Starter pack bumped to 1.2.0 to refresh working packs.
- Tests: content **126**, creator **284**; full suite **410 assertions** green.
  Fresh v09 screenshots (`docs/screenshots/vaylora_creator_v09/`, 21 captures).

## [0.1.6] — 2027-01-01

- **Attacks always hit**: removed the `accuracy` (chance to hit / précision) field from damage
  effects across the attack editor, seed data, validators, builders and automatic FR/EN
  descriptions. Legacy `accuracy` keys on abilities/effects are ignored by validators and
  stripped by builders so existing packs keep working without any hit-chance percentage.
  Status/buff/debuff application chances remain separate.
- **Flipbook visual effects instead of colorization**: visual_effect definitions now describe
  flipbook sprite sheets — `texture` (pack-relative PNG), `columns`, `rows`, `frames`, `fps`,
  `loop`, `scale`, `blend` (additive/alpha/mix) and `billboard` — replacing the tint,
  model/animation and fixed duration fields. The **Effets visuels** form offers a
  `flipbook_texture` path field with an icon-only PNG import button (copies into
  `textures/effects/<id>.png`), and builders compute `duration_seconds = frames / fps`.
  Validation checks the PNG path, file existence/readability, grid divisibility and frame
  bounds. 11 bundled 4×4 16-frame placeholder sheets seed the effects; starter pack bumped to
  1.1.0 so fresh assets reach working packs.
- Tests: content **136** (+3 vs 0.1.5), creator **310** (+10); full suite **446 assertions**
  green. Fresh v08 screenshots (`docs/screenshots/vaylora_creator_v08/`, 23 captures).

## [0.1.5] — 2027-01-01

- **Natural, localized automatic descriptions**: new `VayloraI18n` module (FR/EN) groups
  consecutive effects sharing a timing into one natural sentence per group, with proper
  pluralization/agreement, localized status/stat/damage labels, decimal comma in French,
  readable gauge phrasing and buff/reduction verbs. `VayloraDefs.describe_effects` supports a
  locale and `localized_descriptions()` returns `{fr, en}`; attack/passive builders now emit
  `description` (default French) plus `descriptions`. The auto-description card gains a
  `Langue` selector (Français / English) and refreshes both translations live while editing.
- **Ergonomic creator forms (inspired by Modèle / Forme)**: every non-species page now groups
  fields into collapsible section cards with a sticky page bar of section shortcuts and a
  « Tout replier » toggle; simple fields use compact label-left rows, nested editors remain
  full-width, field hints move to `?` tooltip indicators (no long inline paragraphs), color
  pickers shrink instead of stretching, and the form column is wider (940 px). Document bar
  icon actions remain unchanged.
- Tests: content **132** (+2), creator **300** (+21); full suite **432 assertions** green.
  Fresh v07 screenshots (`docs/screenshots/vaylora_creator_v07/`, 23 captures).

## [0.1.4] — 2027-01-01

- **Visual effect definitions + attack/passive slots**: new `visual_effect` content type and
  **Effets visuels** page (`name`, `description`, optional `model` and `animation`, RGBA
  `tint`, `scale`, `duration_seconds`, `loop`; model/animation must exist when set). Attacks
  now expose five optional visual slots: `visual_casting` (caster while the attack is chosen
  before targets are picked), `visual_cast` (caster once targets are chosen and casting
  starts), `visual_projectile` (between caster and targets), `visual_target_hit` (target at
  projectile impact) and `visual_target_instant` (target directly, without projectile).
  Passives expose two optional slots: `visual_caster` and `visual_target`. Empty slots mean
  no visual effect; non-empty references must exist and are validated. 11 starter visual
  effects and seeded slot assignments were added.
- **Automatic descriptions from effects**: attacks and passives no longer edit a manual
  description. `VayloraDefs.describe_effect` / `describe_effects` build a French description
  by iterating the ordered effects list (one sentence per effect prefixed by its timing);
  builders regenerate `description` (legacy manual text ignored) and the forms show a
  read-only `auto_description` box that refreshes live when effects/timings/values change.
- Tests: content **130** (+16), creator **279** (+29); full suite **409 assertions** green.
  Fresh v06 screenshots (`docs/screenshots/vaylora_creator_v06/`, 23 captures).

## [0.1.3] — 2027-01-01

- **Single-view forms for attacks, passives and all non-species pages**: removed the preview
  panes and right inspector from Attaques, Passifs, Créatures, IA, Combats, Arènes, Villes,
  Biomes and Régions. Every definition field, nested list and effect now lives in the main
  view as one full-width form (definition, name/description, range/LoS/area, effects with
  timing/type combo boxes and value spinboxes/inputs), giving the controls the whole page. **Espèces**
  keeps its interactive Feat Board graph workspace and node-mode inspector.
- **Preview cleanup**: removed the tactical targeting grid, top-down prefab map and Perlin
  height-map preview controls (`vaylora_targeting_preview.gd`, `vaylora_prefab_map.gd`,
  `vaylora_biome_height_map.gd`); `VayloraPreviews` now only renders the species Feat Board
  workspace. Height sampling helpers and tests remain unchanged.
- Tests: content **114**, creator **250**; full suite **364 assertions** green.
  Fresh v05 screenshots (`docs/screenshots/vaylora_creator_v05/`).

## [0.1.2] — 2027-01-01

- **Feat Board node-mode inspector + 4 display types + rewards list**: selecting a node in
  the species graph switches the right inspector to node mode. Top fields: name text input,
  combo box with the 4 types Passif / Capacité / Statistique / Nouvelle forme (graph color
  and glyph only), form tier, prerequisite links, unlock conditions and a multi-reward list
  (passive reference, attack, stat + modifier with one reward per stat, new form species).
  Form nodes use a `tier` (1–8): unlocking a form tier locks all form nodes with tier <=
  (`VayloraContent.locked_form_node_ids`); two unlocked form nodes of the same tier are
  rejected. Legacy `ability/stat/modifier/evolution_species` nodes migrate automatically.
- **Passifs page + timing/effects system**: new `passive` content type/page. A passive is a
  list of `timing + effect` pairs, each effect carrying its own application moment
  (`on_turn_start`, `on_turn_end`, `on_spend_ap`, `on_spend_mp`, `on_attack_cast`,
  `on_attack_received`, `on_cast`, `on_hit`, `on_damage_dealt`, `on_damage_taken`,
  `on_heal_done`, `on_status_applied`, `on_enemy_ko`, `on_ally_damaged`, `on_low_hp`,
  `on_capture_ready`). Seed passives `ember_instinct` and `tide_ward` feed Feat Board passive
  rewards (now content references).
- **Attack design UI + range/LoS/area**: attacks now use an ordered effects list
  (damage, heal, status, gauge readiness, shield, buff/debuff, push, pull, swap, cleanse)
  edited through a dedicated add/remove/type-change effects editor with per-type value
  controls. Targeting adds `range_shape` (single/line/diagonal/circle/cone/cross),
  `line_of_sight`, `area_shape` and `area_radius`, with a tactical targeting-grid preview
  showing range tiles, LoS and AoE. Starter attacks were rewritten as multi-effect examples
  with timings.
- Tests: content **114** (+12), creator **251** (+37); full suite **365 assertions** green.
  Fresh v04 screenshots (`docs/screenshots/vaylora_creator_v04/`, 18 captures).

## [0.1.1] — 2027-01-01

- **Explicit Attaques page + richer attacks**: the former « Capacités » page/type is now
  presented as **Attaques** (internal content id/folder stays `ability`/`abilities/` for
  compatibility) and adds attack-specific fields: `damage_type` (physical/elemental/true),
  `pattern` (single/line/cone/circle/cross), `accuracy` (0–100), `crit_allowed`, multi-hit
  `hits` (1–10) and `status_chance` (0–100), with validators, builder defaults, preview rows
  and updated starter attacks (cone/line patterns, accuracy/status chances).
- **Feat Board as an embedded PoE-style graph**: species definitions keep `feat_nodes`
  directly with `requires` links and optional `pos` [x, y]. The species preview hosts an
  interactive `VayloraFeatBoardGraph`: radial tree auto-layout (circle 0 center, outer rings
  ordered by parent angle), click to select, drag to move (bakes positions), Shift+click to
  add/remove prerequisite links (cycles refused), toolbar add/delete/auto-layout, and an
  inspector editing the selected node with prerequisite dropdown rows. Validators now reject
  prerequisite cycles and invalid positions; adding a node creates a valid linked stat feat.
- **Biome generation authoring**: ordered geological `strata` (name/voxel/thickness, 0 =
  infinite last layer), multiple **Perlin height layers** (seed offset, frequency, octaves,
  persistence, lacunarity, weight, offset), 5-voxel-tall height tiers
  (`height_step` = 5, `base_height`, `height_levels`, resolved `level_heights`), stairs and
  slope voxel palettes for level transitions, and weighted `road_blocks` + `road_width`.
  Runtime helpers sample deterministic Perlin levels/heights/grids and pick stairs/slope
  transition voxels. Preview draws a top-down 5-voxel height map with transition edges,
  strata column and road block shares.
- **Sub-biome prefabs + wild bushes**: prefab placement lists exist **only on sub-biomes**
  (`prefab`, `weight`, `has_wild_bushes`, `bush_marker`, `bush_wild_encounters`). Wild-bush
  prefabs require an existing prefab containing the marker tag and a non-empty wild-only bush
  encounter table; a new seed prefab `wild_bush_thicket` (bush markers) is bundled and used
  in Verdant sub-biomes. `VayloraContent.bush_prefabs_for()` resolves bush prefabs per badge.
- **Arena interior prefab shortcut**: the required interior prefab picker now has a `+`
  button that opens a new blank Studio Prefab document (plus refresh); validation still
  rejects arenas without an existing interior prefab. Town/exterior/sub-biome prefabs also
  get the create shortcut.
- Tests: content **102** (+16), creator **214** (+35); full suite **316 assertions** green.
  Fresh v03 screenshots (`docs/screenshots/vaylora_creator_v03/`, 14 captures).

## [0.1.0] — 2027-01-01

- **Repository reset onto Godot Voxel Framework**: removed the Sparkle/CMake placeholder
  README/AGENTS, added the Godot 4.8 project (`game/main.tscn`), copied the generic
  `addons/voxel_framework/` addon (GVF 0.50.1, data-only pack + Voxel Studio) and the
  framework starter assets, and added the content creator launcher.
- **Vaylora content types + validators + builders** (`game/content/`):
  - `ability`, `species` (base stats, capture conditions, Feat Boards with circles,
    prerequisites, feat conditions and evolutions), `ai_profile` (policies + prioritized
    ability rules), `creature` (unique individual: species + AI + unlocked feats + modifiers),
    `encounter` (wild/trainer/champion/League with 9 badge tiers × up to 6 creatures),
    `arena` (badge/champion/town/interior prefab + entry marker), `town` (services, prefab,
    connections), `biome` (climate + sub-biomes with per-sub-biome wild encounter tables),
    `region` (start town, towns, biomes, arenas, neighbors).
  - Cross-reference validation, runtime builders (merged creature stats + feat bonuses,
    per-badge team resolution, prefab summaries/bounds, normalized sub-biome weights),
    pack save/reload/hash/zip support.
- **Starter content seed**: 10 abilities, 4 species, 4 AI profiles, 10 unique creatures,
  7 encounters (wild, trainer, champion, League elite/champion), 1 arena, 1 town, 2 biomes
  with 4 sub-biomes, 1 region, 3 visual entities, and 2 bundled prefabs (arena interior +
  town square) copied to `user://prefabs`.
- **Vaylora creator pages** (`game/creator/`): Capacités, Espèces, Créatures, IA, Combats,
  Arènes, Villes, Biomes, Régions, plus the generic Entités page. Extended schema page with
  nested list editors (Feat nodes/conditions, sub-biomes/wild tables), reference lists,
  string lists, prefab picker with refresh, 9-team encounter composer (add/remove/clear/copy
  team 1, copy to all 9), live validation, and dedicated previews with top-down prefab maps.
- **Framework sync**: GVF 0.50.1 (`8f834ec`) — Voxel Creator tabs now live in a horizontal
  scroll container so many custom pages no longer push the inspector outside the viewport.
- **Tests/tools/docs**: `tests/content_test.gd` (86), `tests/creator_test.gd` (179),
  `tools/validate.gd`, `tools/capture.gd`, `scripts/test.sh`, English README/AGENTS/content
  creator reference, fresh screenshots in `docs/screenshots/vaylora_creator_v02/`.
