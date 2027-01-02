# Cahier des charges — Vaylora

> **Statut** : document de référence co-construit (vision complète + jalon 1 détaillé).
> **Date** : 2027-01-01.
> **Base** : dépôt Vaylora `v0.1.7` (couche content creator, 410 assertions headless).
> **Langue** : ce document de conception est en français ; le code, les commentaires, les
> commits et les docs techniques existantes restent en anglais.
> **Légende** : les éléments marqués **(proposition)** sont des choix par défaut cohérents à
> valider à l'implémentation ; tout le reste provient des décisions prises ensemble
> (journal complet en § 14).

---

## 0. Résumé exécutif

Vaylora est un **RPG tactique solo de collection de créatures** sur un **continent voxel
fini et continu**, construit sur Godot 4.8 et Godot Voxel Framework (GVF). Le joueur incarne
un dresseur, explore un monde sans chargement, déclenche des **combats tactiques sur les
tuiles réelles du terrain**, capture des créatures sauvages en remplissant leurs **conditions
de capture**, les fait progresser sur leur **Feat Board** (sans XP ni niveaux), puis affronte
les **8 champions** dans l'ordre qu'il souhaite avant la **Ligue**.

Le projet possède déjà sa **couche d'authoring** (content creator complet en `v0.1.7`) :
types de contenu, pages Studio, validateurs, builders, seed, tests headless. Le **runtime
jouable** reste à construire. Le premier jalon jouable est **l'exploration seule** (§ 11).

Décisions structurantes :

- **Pilier** : combat tactique d'abord.
- **Monde** : un seul continent continu, **9 régions** (8 régions-champions + 1 région de
  départ contenant la Ligue), **9 biomes** (1 par région), **600 × 600 tuiles** par région,
  pas de chargement entre régions, génération procédurale guidée par les régions.
- **Combat** : grille 3D héritée du terrain, jauge de **readiness** en secondes, **AP/MP**,
  déplacement orthogonal, hauteur comptant dans la portée et la ligne de vue, attaques
  toujours touchantes, **Force / Puissance / Défense / Résistance** (plus de types
  élémentaires), critiques ×2.
- **Capture** : créatures **sauvages uniquement** ; conditions validées → retrait du combat
  → proposition de capture à la fin, victoire ou défaite ; individus conservés tels quels.
- **Progression** : Feat Boards sans XP, nœuds éligibles choisis librement hors combat ;
  formes permanentes et définitives.
- **Collection** : 6 créatures actives + réserve illimitée ; gestion en ville ; pas
  d'inventaire, pas de monnaie, pas d'objets.
- **Jalon 1** : exploration seule (monde, déplacement, caméra, villes/arènes, sauvegarde).

---

## 1. Vision et piliers

### 1.1 Pitch

> *Sur Vaylora, un continent voxel sans frontières dures se parcourt à pied, case par case.
> Chaque combat se joue là où l'on marche, sur les tuiles du terrain. On ne capture pas avec
> des objets : on capture en comprenant chaque espèce et en créant les conditions tactiques
> de sa capture. Chaque créature progresse par ses faits, pas par son niveau, et les
> champions se débloquent par les badges — pas par les murs.*

### 1.2 Piliers directeurs

1. **Combat tactique d'abord** — le combat sur les tuiles du monde, la capture à conditions
   et les Feat Boards sont le cœur ; l'exploration et la collecte alimentent et varient les
   combats.
2. **Capture tactique** — chaque espèce a une liste de conditions (ET) à réunir pendant le
   combat ; les remplir est un problème tactique, pas une barre de vie à vider.
3. **Progression par les actes (sans XP ni niveaux)** — les événements vécus en combat
   remplissent les conditions des nœuds du Feat Board ; le joueur choisit les nœuds à
   débloquer. Les formes sont des choix définitifs.
4. **Monde voxel continu et lisible** — un continent unique, 9 régions/thèmes sans murs ni
   chargements, exploration en temps réel case par case, caméra orbitale.
5. **Collection sans inventaire** — 6 actives + réserve illimitée ; pas d'objets, pas
   d'argent ; les villes offrent le soin et la réserve, les combats se préparent par
   l'escouade, les Feat Boards et la lecture du terrain.

### 1.3 Expérience visée

- Partie solo, 25–30 h pour terrasser la Ligue, rejouabilité par les builds de Feat Boards,
  les formations (6 actives, réserve) et les captures.
- Rythme : marcher, lire le terrain, déclencher, capturer, progresser, recommencer.
- Difficulté lisible par le **nombre de badges** (voir § 6) ; aucune narration longue.

---

## 2. Boucle de jeu et flux de partie

### 2.1 Boucle principale

```
Création (avatar + nom puis créature de départ parmi 3)
        ↓
Exploration du continent (case par case, caméra orbitale)
        ↓
Déclencheur : herbes/buissons = sauvages · contact = dresseur · arène = champion
        ↓
Combat tactique sur les tuiles du terrain (readiness + AP/MP, hauteur, portée/LoS)
        ↓
Conditions de capture validées → la créature sauvage se retire → capture proposée en fin de combat
        ↓
Hors combat : choix libre des nœuds de Feat Board éligibles · en ville : soin + réserve (escouade)
        ↓
8 badges → Ligue (élites puis champion de la Ligue, soin entre chaque duel) → fin du scénario
```

### 2.2 Flux complet d'une nouvelle partie

1. **Création de l'avatar** : choix entre **2 modèles** (femme / homme) + **nom du joueur**
   (pas de palette de couleurs pour l'instant).
2. **Créature de départ** : choix parmi **3 espèces de départ** complémentaires définies
   dans le contenu ; elle rejoint l'escouade active (6 max) et commence avec la racine de
   son Feat Board.
3. Le joueur apparaît dans la **ville de départ** de la **région de départ** (qui contient
   aussi la Ligue).
4. Exploration libre des 9 régions ; les 8 champions peuvent être affrontés dans n'importe
   quel ordre.
5. **Ligue** ouverte avec les 8 badges (§ 6.3).
6. Après la Ligue : fin du scénario principal (**détail de l'écran de fin à définir**),
   exploration libre possible **(proposition)**.

### 2.3 Narration et quêtes

- **Pour l'instant : aucune narration, aucun dialogue, aucune quête.** Les champs
  narratifs déjà présents (`intro_text`, descriptions, etc.) restent des données de contenu
  utilisées ou non plus tard.
- **Vision future** : un système de quêtes et des dialogues/PNJ seront définis dans un
  cahier des charges ultérieur. Les emplacements de contenu (POI, villes, régions) sont
  prévus pour les accueillir.

---

## 3. Monde et exploration

### 3.1 Continent et régions

| Élément | Décision |
| --- | --- |
| Monde | **1 seul continent voxel continu**, **sans chargement** entre régions, sans murs ni frontières dures |
| Régions | **9 régions** : 8 régions-champions + 1 région de départ (qui contient aussi la Ligue) |
| Biomes | **9 biomes**, un propre par région, **3 à 4 sous-biomes** par biome |
| Taille | **600 × 600 tuiles par région** (1 tuile = 1 voxel au sol) ; continent de l'ordre de **1800 × 1800 tuiles** |
| Frontières | Transition naturelle entre biomes/régions (mosaïque lissée), aucune porte, aucun mur de progression |
| Accès | Toutes les régions sont accessibles dès le départ ; la difficulté est calée sur les **badges**, pas sur des verrous géographiques |

Les « régions » sont donc à la fois des **zones naturelles du continent** (générées à partir
de leur biome) et des **groupes de progression** (ville, arène/champion, voisinage,
peuplement). Le joueur peut marcher d'une région à l'autre sans écran de chargement.

### 3.2 Génération du continent

- Génération **procédurale guidée par le contenu** : le générateur construit un continent
  unique à partir des régions du pack, de leurs **liens de voisinage**, de leurs seeds et de
  leurs biomes.
- Zone de départ autour de la ville de départ ; les zones des régions voisines sont disposées
  selon les liens ; chaque région reçoit son biome (strates, couches Perlin, paliers de
  5 voxels, `base_height`, `height_levels`, escaliers/pentes, paliers de hauteur, palette de
  surface, teinte d'herbe, densité d'arbres) et ses sous-biomes en mosaïque lissée.
- Aucune carte du continent à peindre (pas d'éditeur de carte) ; pas de placement manuel
  tuile par tuile.
- Les villes, arènes et points d'intérêt sont **posés par le générateur** dans leurs
  régions/biomes respectifs (la région d'appartenance vient du contenu).
- Le monde est **fini** : il s'arrête aux limites du continent (océan / bord du monde).
- **Déterminisme** : même seed de monde + même contenu (hash) → même continent.

### 3.3 Villes, arènes, Ligue et points d'intérêt

- **Régions-champions (8)** : chacune possède **au moins une ville obligatoire** avec son
  **arène de champion** (badge, encounter de champion, prefab intérieur obligatoire +
  marqueur d'entrée, préfab extérieur optionnel) ; elle peut aussi contenir des **petites
  villes secondaires** et des **points d'intérêt**.
- **Région de départ** : ville de départ (soin, réserve), **emplacement de la Ligue**,
  points d'intérêt et sous-biomes ; pas de champion d'arène : les 8 champions vivent dans
  les 8 régions-champions.
- **Villes** : traversables à pied dans le monde (prefab de place/ville posé dans le
  continent). Services existants : `heal` (soin complet) et `reserve` (réserve de créatures
  accessible). Les petites villes sont optionnelles et définies dans le contenu.
- **Arènes** : bâtiment dans le monde ; le marqueur d'entrée charge le **prefab intérieur**
  (explorable à pied, marqueur de champion), le marqueur de sortie ramène sur le continent.
- **Ligue** : lieu dédié dans la région de départ (bâtiment/prefab ou zone côtière),
  ouvert avec 8 badges ; contient les élites et le champion de la Ligue (§ 6.3).
- **Points d'intérêt (POI)** : lieux **optionnels remarquables** (ruines, sanctuaires,
  clairières rares, grottes, points de vue…), **sans quête ni objet pour l'instant** ;
  destinations des routes générées ; peuvent porter des rencontres particulières (sauvages ou
  dresseurs) ; accueilleront les quêtes plus tard.

### 3.4 Routes et prefabs routiers (dresseurs)

- Le générateur **trace des routes** entre les villes et les points d'intérêt du continent
  (largeur `road_width`, blocs pondérés `road_blocks` déjà dans le contenu des biomes).
- Un **nouveau type de prefab « routier »** est placé le long des routes générées ; il
  contient des **points de spawn de dresseurs** (marqueurs taggés, ex. `trainer_spawn`).
- Les **dresseurs** sont donc placés via ces prefabs routiers ; ils sont **visibles** sur la
  carte (avatar), et le **contact déclenche un combat** de type `trainer`.
- Les **champions** restent placés via le marqueur de leur arène (§ 3.3).
- Le contenu devra associer à ces prefabs routiers / marqueurs les rencontres de dresseurs
  correspondantes (`encounter` de type `trainer`), ce qui ajoute des champs/listes au
  contenu des biomes, sous-biomes ou régions (voir § 9).

### 3.5 Prefabs de décor et déclenchement des rencontres sauvages

- Chaque **biome et sous-biome** dispose de **prefabs de décor (scenery)** contenant des
  **voxels traversables taggés** « herbe / buisson » (ex. tag `grass` / `bush` sur des
  voxels ou des volumes du prefab).
- Chaque biome/sous-biome déclare un **pourcentage de chance de déclencher un combat**
  (`encounter_rate`).
- **À chaque fois que le joueur marche sur une nouvelle case d'herbe/buisson**, le jeu tire
  ce pourcentage pour déclencher une **rencontre sauvage** issue de la table sauvage du
  sous-biome.
  - **Chaque pas qui amène le joueur sur une case d'herbe** déclenche le tirage (une seule
    fois par entrée ; on ne retire pas tant qu'on reste sur la même case ; pas de mémoire
    des cases déjà visitées lors des passages précédents).
  - Les tables sauvages sont filtrées par **tranche de badges** (`min_badges`/`max_badges`) ;
    plus tard aussi par **heure** et **météo** (déjà dans le modèle de contenu).
  - Les prefabs de buissons existants (`has_wild_bushes`, `bush_marker`,
    `bush_wild_encounters`) sont conservés/étendus par ce système de décor.
- **Proposition d'implémentation** : cooldown minimal après un combat pour éviter les
  enchaînements immédiats ; pas de déclenchement pendant une transition ni en ville.

### 3.6 Caméra et contrôles d'exploration

- **Caméra orbitale libre centrée sur le joueur** en exploration (focus sur le joueur),
  zoom à la molette / gâchette.
- **Rotation par pas de 90°** avec **A / E** (clavier), équivalent stick/épaules à la
  manette. Pas de rotation libre à la souris en exploration (elle est libre en combat,
  bornée à la zone de combat, § 4.1).
- **Déplacement case par case** avec **ZQSD** (relatif à l'orientation de la caméra : une
  touche = une direction de l'écran), équivalent stick/D-pad à la manette. Pas de
  déplacement libre continu, pas de clic-pour-se-déplacer.
- Les déplacements sont « logiques » : la rotation par 90° garde les axes de la grille
  alignés sur l'écran.
- Vitesse de pas et temps d'animation à définir **(proposition : ~0,2 s par case)**.

### 3.7 Jour/nuit et météo

- **Vision long terme** : cycle jour/nuit et **météo dynamique** (dégagé, pluie, neige,
  tempête, brouillard) évoluant par périodes selon le climat du biome ; ils filtrent les
  tables de rencontres sauvages (`time`, `weather`) et influencent l'ambiance
  visuelle/sonore.
- **Pas nécessaires pour le jalon 1** ni pour la première ébauche du runtime ; les champs
  `time`, `weather`, `temperature`, `humidity`, `weather` des biomes sont déjà dans le
  contenu et seront branchés plus tard.

### 3.8 Entrer dans les lieux et transitions

- **Ville** : posée dans le monde, traversée à pied, sans chargement.
- **Arène** : le marqueur d'entrée du bâtiment dans le monde charge le **prefab intérieur** ;
  on s'y déplace librement ; le marqueur de sortie ramène sur le continent à l'emplacement
  de l'entrée.
- **Ligue / POI** : même principe (prefab ou zone) **(proposition)**.
- **Aucun écran de chargement entre régions** (contiguïté du continent) ; seules les
  intérieurs de prefabs (arènes, Ligue) peuvent charger une scène locale.

---

## 4. Combat tactique

### 4.1 Déclenchement, zone et retour

- Un combat démarre :
  - **rencontre sauvage** : pas sur une case d'herbe/buisson (tirage `encounter_rate`) ;
  - **dresseur** : contact avec un dresseur visible placé par un prefab routier ;
  - **champion / Ligue / élite** : marqueur dédié dans l'arène ou la Ligue.
- **Zone de combat** : le combat se joue sur les **tuiles réelles du terrain** autour du
  déclencheur, dans une **zone bornée** (rayon/dimension à définir, **(proposition : 16×16
  tuiles centrées sur le joueur)**).
- L'exploration est mise en pause ; la caméra devient **libre** (orbite/zoom) mais **bornée
  à l'intérieur de la zone de combat**.
- **Fin du combat** : retour à l'exploration sur la **tuile d'origine** du joueur (ou retour
  en ville si défaite, § 4.11).
- **Déploiement (proposition)** : les créatures debout de l'escouade active (jusqu'à 6) sont
  déployées sur des tuiles libres du côté du joueur ; les ennemis (équipe résolue par le
  nombre de badges) sur des tuiles libres du côté opposé ; les créatures K.O. ne sont pas
  déployées.

### 4.2 Grille, déplacement, hauteur et ligne de vue

| Règle | Décision |
| --- | --- |
| Grille | Grille carrée sur les tuiles du monde (1 case = 1 colonne de voxels), **3D via la hauteur** |
| Déplacement | **4 directions orthogonales** (N/S/E/O), **1 MP par pas** |
| Distance | **Manhattan** (somme des écarts X et Y en valeur absolue) pour portées, zones et adjacence |
| Adjacence | **4 voisins** orthogonaux (conditions de capture : ennemis adjacents, isolé, alliés adjacents) |
| Hauteur | Paliers de **5 voxels** ; **distance de portée = Manhattan + écart absolu de palier** (chaque palier = 1 case) |
| Ligne de vue (LoS) | Segment 3D entre lanceur et cible, **bloqué par les voxels pleins** ; un combattant plus haut voit par-dessus les obstacles bas ; requise seulement si l'attaque a `line_of_sight = true` |
| Paliers | Un pas ne change la hauteur que d'**un palier au plus**, via pente/escalier ; **pas de saut de falaise** (une différence > 1 palier bloque le déplacement) |
| Occupation | 1 créature par tuile **(proposition)** ; pas de traversée des ennemis ; traversée des alliés autorisée sans s'y arrêter **(proposition)** |
| Orientation | **Pas de facing, pas de dos, pas de flanc, pas de zones de contrôle** |
| Formes | `single`, `line`, `diagonal`, `circle`, `cone`, `cross` pour la portée et `none`, `circle`, `line`, `diagonal`, `cone`, `cross` pour la zone (définitions géométriques exactes à figer à l'implémentation — proposition ci-dessous) |

**Géométrie des formes (proposition)** : toutes les formes se projettent depuis le lanceur
dans les 8 directions ; `circle` = tous les pas de Manhattan ≤ rayon ; `line` = rayon de
Manhattan dans 1 direction cardinale ; `diagonal` = pas en diagonale (1,1),(2,2)… ;
`cone` = triangle de 90° dans une direction cardinale ; `cross` = ligne + colonne de rayon
donné ; `single` = une seule tuile.

**Effets de poussée/attirance/échange (proposition)** : une poussée déplace la cible d'une
tuile par case dans la direction du lanceur ; une case occupée, un mur ou un dénivelé > 1
palier bloquent le déplacement restant ; pas de dégâts de chute ; `swap` échange les
positions du lanceur et de la cible uniquement sur des tuiles libres/valides.

### 4.3 Temps, readiness, AP et MP

- **Pas de rounds fixes.** Chaque créature possède une **jauge de readiness** qui se
  remplit en **secondes**.
- `readiness_seconds` (stat de la créature) est le **délai de recharge** de sa jauge : plus
  il est bas, plus la créature agit souvent.
- **Files d'attente déterministes** : on avance le temps (en secondes) jusqu'à ce que la
  prochaine créature soit prête ; en cas d'égalité, ordre fixe déterministe (ex. initiative
  de contenu / ordre de déploiement) **(proposition)**.
- **Tour d'une créature** : elle dispose de ses **AP** (points d'action, pour les attaques
  et capacités) et de ses **MP** (points de mouvement, pour se déplacer), dans **n'importe
  quel ordre** (déplacer puis attaquer, attaquer puis se déplacer, etc.).
- **Fin de tour** : manuelle à tout moment, ou automatique quand AP et MP sont à 0
  (ou qu'il n'y a plus d'action possible).
- **AP/MP non dépensés perdus** ; la jauge repart de **zéro** après le tour.
- **Effets sur la jauge** : les effets `gauge` (`seconds` / `percent`) et les bonus/malus de
  `readiness_seconds` modifient la jauge ou le délai de recharge.
- **Début de combat (proposition)** : toutes les jauges démarrent à 0 ; la créature avec le
  plus petit `readiness_seconds` agit en premier.
- **Pas de temps réel** : les jauges peuvent s'animer entre les tours pour la lisibilité,
  mais la résolution est déterministe.

### 4.4 Statistiques des créatures

**Plus de types élémentaires.** Les statistiques cibles sont :

| Stat | Rôle | Plage cible |
| --- | --- | --- |
| `hp` | Points de vie | 1–9999 |
| `ap` | Points d'action par tour | 1–10 |
| `mp` | Points de mouvement par tour | 0–20 |
| `readiness_seconds` | Délai de recharge de la jauge | 0.5–999 |
| `force` | **Force** : statistique offensive physique | 0–999 |
| `puissance` | **Puissance** : statistique offensive magique | 0–999 |
| `defense` | **Défense** : réduit les dégâts **physiques** reçus | 0–999 |
| `resistance` | **Résistance** : réduit les dégâts **magiques** reçus | 0–999 |
| `esquive` | **Esquive** : seuil défensif pour esquiver les attaques | 0–999 |
| `precision` | **Précision** : stat offensive pour toucher (s'ajoute à la Précision de l'attaque) | 0–999 |
| `crit_chance` | Chance de coup critique | 0–100 % |

- **Aucun niveau, aucun XP.** Les stats effectives = stats de base de l'espèce + modificateurs
  de la créature unique + bonus de Feat Board débloqués + bonus/malus de combat actifs.
- `esquive` et `precision` sont implémentées dans le créateur (espèces, modificateurs de
  créature, Feat Board, buffs/debuffs) et alimentent la règle de touche déterministe (§ 4.5).
- Les stats `attack` et `defense` actuelles sont remplacées : `attack` → `force`, `defense`
  → `defense` (physique), ajout de `puissance` et `resistance` ; `crit_chance` passe d'une
  fraction 0–1 à un pourcentage 0–100 dans le créateur cible (migration à faire).
- **Aucun type de créature** ni faiblesse élémentaire : uniquement deux types de
  dégâts/tankyness, **physique** et **magique**.

### 4.5 Calcul des dégâts, soins, boucliers et critiques

- **Dégâts** : un effet de dégâts est **physique** ou **magique**.
  - Dégâts bruts = `Σ (sources flat) + Σ (ratio_i × stat_i)` à partir d'une **liste de
    sources de calcul** : sources `flat` (valeur entière 1–9999) et sources `ratio`
    (coefficient décimal × Force/Puissance, ex. `0,8 × Puissance` + `0,3 × Force`).
  - **Critique** : si `crit_allowed` est vrai, jet de `crit_chance` de la créature
    attaquante ; en cas de critique, **dégâts bruts × 2** (appliqué avant mitigation).
  - **Mitigation** : dégâts finaux = dégâts bruts × `100 / (100 + stat défensive)`, avec
    `Défense` pour le physique et `Résistance` pour le magique.
  - Arrondi à l'entier le plus proche, **minimum 1 dégât** par touche.
  - **Touche déterministe, sans RNG** : une attaque touche si
    `Précision de la créature + Précision de l'attaque > Esquive de la cible` (comparaison
    stricte : l'égalité est esquivée).
  - **Précision maximale** (`max_precision`, option « ne rate jamais ») : ignore l'Esquive
    et touche toujours.
  - **Esquive garantie** (restriction de statut `guaranteed_evasion`, ex. statut
    « Fantomatique ») : la cible esquive **toutes** les attaques, y compris celles à
    Précision maximale (l'Esquive garantie est prioritaire).
  - `hits` (1–10) : chaque touche applique le calcul séparément (jet de critique par touche
    **(proposition)**). Seuls les coups critiques utilisent un tirage aléatoire
    (`crit_chance`) ; aucune autre chance de RNG (application de statut/buff, ciblage IA).
- **Soins / boucliers** : mêmes sources de calcul (`flat` + `ratio × stat`), sans critique
  ni mitigation adverse ; le bouclier absorbe les dégâts avant les PV et expire après
  `duration` tours.
- **Pas de dégâts « purs »** ni de type « élémentaire » : seuls `physical` et `magical`
  existent.
- Les **soins** ne sont pas réduits par la Défense/Résistance ; la **Résistance** ne réduit
  que les dégâts magiques, la **Défense** que les dégâts physiques.

### 4.6 Effets (attaques et passifs)

Vocabulaire cible des effets (chaque effet porte un `timing`, voir la liste ci-dessous) :

| Effet | Valeurs cibles |
| --- | --- |
| `damage` | `sources` (liste ≤ 8 de `{type:"flat", value}` 1–9999 et/ou `{type:"ratio", value, stat}` décimal 0–999 × Force/Puissance), `damage_type` (`physical`/`magical`), `crit_allowed`, `hits` 1–10 (« Infliger des dégâts ») |
| `heal` | `sources` (même principe que damage) (« Appliquer un soin ») |
| `status` | `status_id` (statut existant, § 4.7), `duration` + unité tours/secondes (application garantie, sans `chance`) (« Appliquer un statut ») |
| `remove_status` | `status_id` (statut existant), `duration` + unité tours/secondes (« Retirer un statut ») |
| `gauge` | `seconds` −30…30, `percent` −100…100 (pas les deux à zéro) (« Modifier la jauge de readiness ») |
| `shield` | `sources`, `duration` + unité tours/secondes (« Donner un bouclier ») |
| `buff` / `debuff` | `stat` (hp, force, puissance, defense, resistance, esquive, precision, ap, mp, readiness_seconds, crit_chance), `modifier` non nul, `duration` + unité tours/secondes (application garantie, sans `chance`) (« Don de statistique » / « Malus de statistique ») |
| `push` / `pull` | `distance` 1–6 (« Repousser la cible » / « Attirer la cible ») |
| `swap` | aucune valeur (« Échanger les positions ») |

- **Timings** : `on_cast`, `on_hit`, `on_attack_cast`, `on_attack_received`,
  `on_turn_start`, `on_turn_end`, `on_spend_ap`, `on_spend_mp`, `on_damage_dealt`,
  `on_damage_taken`, `on_heal_done`, `on_status_applied`, `on_enemy_ko`, `on_ally_damaged`,
  `on_low_hp`, `on_capture_ready` (mêmes ids que l'existant).
- **Attaques** : liste ordonnée d'effets (≤ 16, ≥ 1), réordonnancement ↑/↓ et duplication
  dans le créateur ; l'ordre pilote la résolution et la description ; les effets d'attaque
  n'ont pas de cible propre (la cible vient du ciblage de l'attaque).
- **Passifs** : permanents (toujours actifs dans tous les combats, non dissipables, sans
  cooldown ni durée propre) ; liste ordonnée de couples `timing + cible + effet` ; les effets
  déclenchés gardent leur propre durée (tours ou secondes). Cible = `self` (porteur, défaut),
  `trigger_target`, `event_source`, `all_allies`, `all_enemies` ; les cibles non-`self` sont
  mentionnées dans la description.
- **Descriptions automatiques** : générées en **FR et EN** depuis les effets pour les
  attaques et les passifs (aucune description manuelle) ; les statuts conservent des
  descriptions manuelles FR/EN. Les libellés tiennent compte des nouvelles stats (Force,
  Puissance, Défense, Résistance, Esquive, Précision), des types physique/magique, des
  statuts du créateur et des sources flat/ratio multiples.
- **Coefficients/portée** : `precision` 0–999 (défaut 10), `max_precision` booléen (défaut
  faux), `ap_cost` 0–10, `cooldown` 0–20, portée `range_min`/`range_max`
  0–12, `area_radius` 0–6 (≥ 1 si zone ≠ `none`), `target_type` ennemi/allié/soi/tuile/tout,
  `line_of_sight` booléen.

### 4.7 Passifs & Statuts (type de contenu unifié)

Un passif et un statut sont **le même type de contenu éditable** (`status` / `statuses/`,
page unique « Passifs & Statuts »), distingué par un champ `kind` :

- **Ligne Type** : après les noms, une combo box `Type` propose `Passif` ou `Statut`.
  - Si `Statut` est choisi, la **même ligne** affiche `Durée : [valeur] [Tours/Secondes]`.
    `Tours` n'accepte que des **nombres entiers** (1–20) ; `Secondes` accepte des **nombres à
    virgule** (0,1–999, pas de 0,1). Changer d'unité convertit/arrondit la valeur.
  - Si `Passif` est choisi, le contrôle de durée est masqué et la durée vaut **infinie**
    (`duration_unit: "infinite"`, `default_duration: 0`).
- Champs communs : `id`, `kind` (`passive` / `status`), clé de nom, `icon` seule (pas de
  couleur), `effects` (liste ordonnée d'effets déclaratifs, ≤ 16, pouvant être vide) et
  `restrictions` (`prevents_move`, `prevents_action`, `guaranteed_evasion` = « Esquive
  garantie (esquive toutes les attaques) », prioritaire sur `max_precision`).
- **Effets déclaratifs** : mêmes types que § 4.6 (dégâts, soin, jauge, bouclier,
  bonus/malus, statut, poussée, etc.) avec leur moment d'application parmi
  `TRAIT_EFFECT_TIMING_CHOICES` (union des timings : `on_apply`, `before_attack_received`,
  `on_attack_received`, `on_attack_cast`, `on_cast`, `on_hit`, `on_turn_start`,
  `on_turn_end`, `on_spend_ap`, `on_spend_mp`, `on_damage_dealt`, `on_damage_taken`,
  `on_heal_done`, `on_status_applied`, `on_enemy_ko`, `on_ally_damaged`, `on_low_hp`,
  `on_capture_ready`), une cible par effet (`self` par défaut, `trigger_target`,
  `event_source`, `all_allies`, `all_enemies`) et, pour les effets à durée (`status`,
  `shield`, `buff`, `debuff`), leur propre `duration_unit` (`turns`/`seconds`).
- **Kind `status` (Statut)** — temporaire et dissipable (`cleansable`) :
  - **Description automatique** générée depuis les effets + traductions (mêmes formats que
    les attaques/passifs, avec calcul des valeurs de dégâts), jamais écrite à la main ;
    `duration_unit` (`turns` par défaut / `seconds`) et `default_duration` (entier 1–20
    tours ou nombre 0,1–999 secondes) ; `stacking` (`refresh` / `stack` / `independent`),
    `max_stacks` (1–10), `tick_phase` (`turn_start` / `turn_end`), `cleansable` (bool).
  - Les champs de comportement (empilement, max, tick, dissipable) ne s'affichent que pour
    un statut.
- **Kind `passive` (Passif)** — permanent, durée infinie :
  - Toujours actif dans tous les combats, non dissipable (`cleansable` forcé à `false`),
    sans cooldown ni durée propre ; les champs durée/comportement sont ignorés et normalisés.
  - Description **automatique** générée depuis les effets (formules paramétrables FR/EN),
    le champ de descriptions manuelles étant masqué.
- **Règles de durée** : en **tours** (1–20, comptés sur les tours de la créature porteuse,
  tick au moment `tick_phase`) **ou en secondes** (0,1–999, temps de combat) ; les deux
  unités sont possibles pour un statut et pour chaque effet à durée. Empilement : `refresh`
  rafraîchit la durée, `stack` ajoute puis plafonne à `max_stacks`, `independent` autorise
  plusieurs instances distinctes **(proposition)**.
- **Références croisées** : les effets `status` et les conditions de capture
  `has_status`/`no_status` exigent une entrée `kind = status` ; les récompenses de Feat Board
  `passive` exigent une entrée `kind = passive`.
- Seed : `burn`, `guard`, `rooted`, `phantom` (Fantomatique), `chilled` (statuts) +
  `ember_instinct`, `tide_ward` (passifs) — 7 entrées dans `statuses/`. Les statuts sans
  effet (Enracinement, Fantomatique) tirent leur description de leurs restrictions
  traduites.

### 4.8 Passifs (kind = passive)

- Un passif est une entrée `kind = passive` du type unifié Passifs & Statuts : **permanent**,
  actif dans tous les combats, non dissipable (sauf cas particulier), **durée infinie**, sans
  cooldown propre ; liste d'effets `timing + cible + effet` (≤ 16, pouvant être vide).
- Les conséquences déclenchées (bonus/malus, bouclier, statut) gardent leur propre durée en
  tours ou en secondes.
- Les timings couvrent les événements de combat (application, tour, AP/MP, attaque, dégâts,
  soin, statut, K.O., allié blessé, PV bas, capture prête…).
- Les passifs sont référencés comme récompenses de nœuds de Feat Board (`rewards[]` de type
  `passive`, cible `kind = passive`).
- Les effets de passif ciblent `self` par défaut ; `trigger_target`, `event_source`,
  `all_allies`, `all_enemies` sont disponibles et décrits.

### 4.9 IA

- Les profils IA existants (`ai_profile`) sont conservés : archétype (agressif, défensif,
  soutien, contrôleur, opportuniste, scripté), politiques de ciblage et de déplacement,
  distance préférée, réserves d'AP/MP, agressivité/prudence, focus, usage du terrain,
  comportement de fin de tour, readiness, capture, fuite, action de repli, règles d'attaques
  priorisées (attaque, priorité, condition, seuil).
- L'IA joue les créatures ennemies selon les tours de readiness, avec les mêmes règles que
  le joueur (AP/MP, hauteur, portée/LoS, effets).
- La difficulté vient des **équipes à 9 paliers par badges** et des profils IA, pas de
  coefficients cachés **(proposition)**.
- `capture_behavior` de l'IA s'applique aux créatures sauvages (l'IA ne capture pas le
  joueur ; le champ sert à sa gestion du retrait/capture) **(proposition)**.

### 4.10 Capture

| Règle | Décision |
| --- | --- |
| Cibles | **Créatures sauvages uniquement** (pas de capture chez les dresseurs, champions, Ligue) |
| Conditions | Liste de conditions **ET** de l'espèce ; toutes doivent être vraies **au même instant** pendant le combat |
| Validation | Dès que toutes les conditions d'une créature sauvage sont validées, elle **se retire immédiatement du combat** (elle n'est pas K.O. ; elle compte comme retirée pour la victoire) |
| Proposition | À la **fin du combat**, **victoire, défaite ou fuite**, chaque créature retirée est **proposée à la capture** ; le joueur **accepte ou refuse** chacune |
| Résultat | Acceptée : elle rejoint la **réserve** **telle quelle** (espèce, **nœuds de Feat Board déjà débloqués**, modificateurs) ; les **doublons d'espèce sont autorisés** ; chaque individu a sa propre progression |
| Coût / hasard | Aucun objet, aucun coût, aucune chance de capture |

- Types de conditions existants : `hp_below`, `hp_above`, `has_status`, `no_status`,
  `survived_turns`, `adjacent_enemies_max`, `adjacent_allies_min`, `used_ability`, `alone`
  (+ `damaged_by_element` à remplacer, voir ci-dessous).
- **Conséquence de la suppression des éléments** : la condition `damaged_by_element`
  devient **`damaged_by_damage_type`** (`physical` / `magical`) **(proposition)** ;
  `has_status`/`no_status` référencent les statuts du créateur.
- **Compteurs** : les compteurs d'événements d'une créature sauvage capturée
  (statistiques cumulées pour les Feat Boards) démarrent à zéro, seuls ses nœuds déjà
  débloqués sont conservés **(proposition)**.
- **Refus** : une créature proposée et refusée repart ; les créatures retirées et non
  capturées ne sont pas K.O. et ne donnent rien d'autre.

### 4.11 Victoire, défaite, fuite et état après combat

| Situation | Règle |
| --- | --- |
| **Victoire** | Toutes les créatures ennemies sont **K.O. ou retirées par capture validée** |
| **Défaite** | Toutes les créatures du joueur sont **K.O.** → retour dans la **dernière ville visitée** avec **soin complet**, **pas de game over** ; les captures validées restent proposées (écran de fin avant/après retour) |
| **Fuite** | Uniquement si `can_flee = true` (sauvages, certains dresseurs ; interdit pour champions/Ligue) : **fuite par éloignement** — pas de bouton Fuir ; des tuiles de sortie sont matérialisées sur la bordure de la zone de combat ; amener toutes les créatures du joueur encore debout sur ces tuiles met fin au combat (fuite) ; retour sur la tuile d'origine ; les captures déjà validées restent proposées |
| **Soin après combat** | **Soin complet automatique après chaque combat** : PV, statuts et K.O. restaurés à la fin du combat (victoire, défaite ou fuite) ; les PV/statuts ne persistent pas entre deux combats |
| **Ville** | Le service `heal` reste un soin complet sur place ; le service `reserve` permet de gérer l'escouade |
| **Écran de fin** | Récapitulatif + créatures proposées à la capture (accepter/refuser chacune) + retour à l'exploration (ou ville en cas de défaite) |

> Le soin complet automatique après chaque combat (décision Q43) remplace la première
> formulation où PV/statuts persistaient jusqu'à la ville (Q11). La ville reste le lieu de
> **défaite/respawn**, de **gestion de l'escouade** et de **soin manuel**.

### 4.12 Escouade et réserve

- **Escouade active** : jusqu'à **6 créatures** déployées en combat.
- **Réserve** : **illimitée** (toutes les créatures capturées y entrent).
- **Gestion** (changer les 6 actives, consulter la réserve) : **uniquement dans les villes**
  disposant du service `reserve`.
- **Feat Board** : consultable et déblocable **partout hors combat via le menu** (jamais
  pendant un combat) ; choix libre des nœuds éligibles, gratuits, sans points.
- **Créature de départ** : choix parmi 3 espèces au début de la partie (§ 2.2).

---

## 5. Progression : Feat Boards et formes

### 5.1 Principes

- **Aucun XP, aucun niveau.** La progression d'une créature se fait par sa **Feat Board**
  (arbre/graphe acyclique stocké dans son espèce, `feat_nodes`).
- Chaque nœud a : `id`, `name`, `circle` (0–8), `kind` (`passive`, `ability`, `stat`,
  `form`), `tier` (1–8, pour les formes), `description`, `requires` (prérequis),
  `feat_conditions` (conditions de déblocage), `rewards` (≤ 16, plusieurs par nœud), `pos`
  optionnel.
- **Racine** : un nœud de `circle` 0 est obligatoire et débloqué d'office.
- **Récompenses** :
  - `passive` : passif existant (unique par nœud) ;
  - `ability` : attaque existante (unique par nœud) ;
  - `stat` : `force`, `puissance`, `defense`, `resistance`, `hp`, `ap`, `mp`,
    `readiness_seconds` (et `crit_chance` **(proposition)**), un modificateur par stat ;
  - `form` : espèce cible existante et différente de l'espèce courante (unique par nœud).
- **Conditions de déblocage** : `event` (`damage_dealt`, `damage_taken`, `healing_done`,
  `status_applied`, `enemies_affected`, `turns_survived`, `battles_won`, `captures`,
  `ko_enemies`), `count` ≥ 1, `scope` (`cumulative`, `battle`, `turn`, `action`), `target`
  (`single`, `multi`, `any`), `optional`.

### 5.2 Déblocage des nœuds

1. Les **événements vécus en combat** remplissent les compteurs/conditions des nœuds.
2. Un nœud devient **éligible** quand **tous ses prérequis sont débloqués** et **toutes ses
   conditions sont remplies**.
3. **Hors combat**, le joueur choisit **librement** les nœuds éligibles à débloquer (écran
   Feat Board de la créature, depuis le menu), **gratuitement et sans points**.
4. Un nœud éligible non choisi **reste disponible** indéfiniment.
5. Le déblocage est instantané et s'applique aux stats/attaques/passifs/formes de la
   créature.

### 5.3 Formes

- Débloquer un nœud `form` **transforme définitivement** la créature en l'**espèce cible** :
  elle adopte les stats de base et l'attaque de base de la forme, **conserve ses acquis**
  (nœuds déjà débloqués : passifs, attaques, bonus de stats) et poursuit sa progression sur
  le **Feat Board de la nouvelle espèce** (racine + nœuds à venir ; les nœuds acquis restent
  actifs) **(précision d'implémentation à figer)**.
- **Verrouillage définitif** : débloquer une forme de palier N verrouille **toutes les
  autres formes de palier ≤ N** de l'espèce d'origine ; le choix est définitif.
- Les formes ont `tier` 1–8 ; le créateur interdit déjà deux nœuds de forme débloqués de
  même palier.

### 5.4 Individus et spécimens

- Chaque créature (starter, capturée, etc.) est un **individu unique** avec son espèce, son
  profil IA, ses nœuds débloqués et ses modificateurs.
- Une créature sauvage capturée arrive avec ses nœuds déjà débloqués et ses modificateurs
  (§ 4.10) ; les doublons d'espèce sont des individus distincts (progression propre).

---

## 6. Champions, arènes et Ligue

### 6.1 Les 8 champions

- **8 champions**, un par **région-champion** ; chacun possède une **arène** dans la ville
  obligatoire de sa région (prefab intérieur obligatoire + marqueur d'entrée ; préfab
  extérieur optionnel ; `badge_id`/`badge_name`).
- Le joueur peut affronter les champions **dans n'importe quel ordre** ; chaque victoire
  donne le **badge** de l'arène.
- **Aucun verrou géographique** : toutes les régions sont accessibles ; les équipes
  adverses sont résolues par le **nombre de badges** courant via les **9 équipes** de chaque
  encounter (index 0..8 = 0..7 badges, 8+ badges).
- Règles d'encounter déjà en place : champions et Ligue = **9 équipes non vides**,
  `can_flee = false` ; sauvages = `can_flee = true`, équipe 1 requise et repli sur le palier
  inférieur le plus proche ; dresseurs = équipe 1 requise, même repli.
- **Revanche (proposition)** : un champion déjà battu peut être réaffronté avec l'équipe
  correspondant au nombre de badges actuel ; le badge n'est pas redonné.
- **Après la Ligue** : exploration libre **(proposition)**.

### 6.2 Arènes et villes

- L'arène est un **bâtiment du monde** ; son marqueur d'entrée charge le prefab intérieur ;
  le marqueur `champion` dans l'intérieur déclenche le combat de champion.
- Les **villes** ont les services `heal` (soin complet) et `reserve` (réserve de créatures) ;
  la ville de départ et les villes secondaires sont définies dans le contenu.
- Les **prefabs réutilisés** : pour le premier jet du contenu, les prefabs existants
  (Braiseval, Halle de Braise, buisson) peuvent être réutilisés/réadaptés avant d'être
  personnalisés par région.

### 6.3 La Ligue

- Située dans la **région de départ** (lieu dédié).
- **Ouverte avec les 8 badges**.
- **Format** : suite d'**élites de la Ligue** (`league_elite`) puis **champion de la Ligue**
  (`league_champion`) ; **soin complet et réorganisation de l'escouade entre chaque duel**
  (chaque duel se prépare séparément).
- Une défaite en Ligue suit la règle commune : retour en ville + soin complet, pas de game
  over ; la Ligue se retente **(proposition : reprise au début de la Ligue)**.
- **Victoire contre le champion de la Ligue = fin du scénario principal**.
- Nombre d'élites et ordre : définis dans le contenu (plusieurs élites + le champion).

---

## 7. Sauvegarde, langues, plateformes, audio, direction artistique

### 7.1 Sauvegarde

- **Sauvegardes multiples illimitées** : le joueur peut **créer autant de fichiers de
  sauvegarde qu'il veut**, en **écraser** un ancien ou en créer un nouveau, **sans limite
  de nombre**.
- Sauvegarde manuelle possible **en tout lieu hors combat** (menu pause), jamais pendant un
  combat.
- **Sauvegarde automatique de confort** en complément (fin de combat, entrée en ville,
  fermeture du jeu) **(proposition)** ; elle ne remplace pas les sauvegardes manuelles.
- **Contenu sauvegardé** : nom et modèle d'avatar, position (tuile/région), progression
  (badges, Ligue), escouade active + réserve (créatures, nœuds débloqués, modificateurs,
  compteurs), état du monde (seed + contenu), rencontres/dresseurs vaincus, réglages
  (langue, contrôles…) **(proposition)**.
- Reprise : restaure exactement l'état (position, escouade, réserve, progression).
- **Pas de perte en cas de défaite** (pas de game over, nouvelle sauvegarde possible).

### 7.2 Langues

- **Français + anglais pour tout le jeu** : interface, textes, noms et descriptions de
  contenu, descriptions d'effets (déjà générées en FR/EN).
- **Sélecteur de langue** dans les options du jeu.
- Le **créateur** permet de saisir les noms/descriptions FR et EN pour chaque contenu ;
  l'interface du Studio reste en français.
- Les descriptions d'attaques/passifs restent **générées automatiquement** dans les deux
  langues à partir des effets.

### 7.3 Plateformes et entrées

- **PC de bureau** (Windows et Linux), **Godot 4.8 (Forward+)**.
- **Souris/clavier + manette** (les deux schémas dès que possible).
- Résolution de base 1400×900 (adaptable) ; cible **60 FPS** sur configuration modeste.
- Pas de mobile ni de console pour l'instant.

### 7.4 Direction artistique et audio

- **Voxel coloré et lisible** type diorama : teintes par biome, entités voxel animées
  simplement, interface soignée ; lisibilité prioritaire en vue tactique.
- **Musique** par biome / ville / arène (les champs `music` existent déjà dans le contenu)
  et **bruitages** (pas, attaques, impacts, interface).
- **Pas de voix** : textes uniquement.
- **Effets visuels = WIP** : le type/page/emplacements d'effets visuels restent retirés tant
  que leur approche de lecture (flipbooks, shaders, etc.) n'est pas décidée ; hors périmètre
  actuel.

---

## 8. Contenu cible — volumétrie

| Contenu | Cible |
| --- | --- |
| Continent | 1 continent continu, ~1800 × 1800 tuiles |
| Régions | **9** : 8 champion + 1 départ/Ligue (600 × 600 tuiles chacune) |
| Biomes | **9** (1 par région), **3 à 4 sous-biomes** chacun (~27–36 sous-biomes) |
| Villes | 1 ville obligatoire par région-champion (avec arène) + ville de départ + villes secondaires optionnelles |
| Arènes | **8** (une par champion), avec prefab intérieur et marqueur d'entrée |
| Ligue | 1 lieu dans la région de départ : plusieurs élites + 1 champion de la Ligue |
| Champions | **8** + Ligue ; badges **8** |
| Espèces | **~100** (formes comprises), dont **3 espèces de départ** |
| Créatures uniques | définies par encounter/team (9 équipes par encounter) |
| Attaques / passifs / statuts | volumes détaillés à fixer en production de contenu (J3–J5) ; les 4 statuts existants migrent en contenu |
| IA | profils existants (4 dans le seed) à étoffer |
| Prefabs | villes, arènes (intérieurs), Ligue, POI remarquables, prefabs routiers (spawns de dresseurs), prefabs de décor (voxels herbe/buisson) par biome/sous-biome |
| Dresseurs | placés via prefabs routiers le long des routes générées |
| POI | optionnels, sans quête pour l'instant |

---

## 9. Outils : content creator et pipeline

### 9.1 Principes

- **Clés de traduction** : tout texte affiché au joueur est une **clé** stockée dans le
  contenu (`name_key`, `description_key`, clés imbriquées…), jamais une chaîne FR/EN en
  double. Les traductions vivent dans `<pack>/locales/<locale>.json` (`fr.json`, `en.json`,
  seed `game/locales/`) ; la clé est **ajoutée automatiquement** (valeur vide) dans chaque
  fichier de langue. Le créateur ne traduit pas : il saisit uniquement des clés (clé
  suggérée automatiquement `content.<type>.<id>.name/.description`, modifiable). Les
  descriptions d'attaque/passif sont composées depuis les effets et les clés de traduction
  avec des paramètres positionnels façon `std::format` (`{0}`, `{1}`, `{{`/`}}`). Les noms
  affichés des contenus génériques du framework (voxels, matériaux, formes, collision,
  parties, modèles, animations, entités) sont également migrés en clés
  `content.<type>.<id>.name`. Les menus, sélecteurs de références, en-têtes de listes et
  aperçus affichent les traductions résolues (repli sur la clé) ; les nouvelles entrées et
  copies (y compris les contenus génériques du framework) génèrent automatiquement leurs
  clés `content.<type>.<id>.name/.description`, ajoutées vides dans chaque langue.
- `addons/voxel_framework/` reste **strictement générique** ; Vaylora vit dans
  `game/content/` et `game/creator/` (et `game/runtime/` pour le runtime à venir).
- Contenu **data-only JSON** dans le pack (`user://pack/`), sauvegarde/hash/zip via le flux
  GVF ; prefabs Studio dans `user://prefabs/` ; seeds dans `game/seed_prefabs/`.
- Pages Studio Vaylora : formulaire unique pleine largeur (sections repliables, barre de
  raccourcis, lignes compactes, infobulles `?`) ; **Espèces** garde le graphe Feat Board et
  l'inspecteur nœud.
- Toute évolution du runtime qui touche au générique se fait **d'abord dans
  `GodotVoxelFramework`** (tests, docs, version, commit/push), puis l'addon est synchronisé
  dans Vaylora.

### 9.2 Évolutions du contenu et du créateur à prévoir

1. **Refonte des stats et suppression des éléments**
   - Retirer les éléments (`ELEMENT_CHOICES`, `species.element`, `ability.element`,
     condition `damaged_by_element`, libellés d'éléments dans `VayloraI18n`, seeds, tests).
   - Remplacer `attack`/`defense` par `force`/`puissance`/`defense`/`resistance` ;
     `crit_chance` en % (0–100).
   - Adapter la condition de capture `damaged_by_element` → `damaged_by_damage_type`
     (physique/magique) **(proposition)**.
   - Adapter les récompenses de Feat Board, les buffs/debuffs et les descriptions
     automatiques aux nouvelles stats.
2. **Effets de dégâts/soin/bouclier**
   - `damage_type` : `physical` | `magical` uniquement ; liste de sources `flat`/`ratio`
     (`ratio` = coefficient décimal × Force/Puissance) au lieu de `power` + `ratios %` ;
     `crit_allowed` ; suppression de `true`/`elemental` ; libellés d'effets explicites
     partagés attaques/passifs/statuts (`Infliger des dégâts`, `Appliquer/Retirer un
     statut`, `Don de statistique`, etc.).
   - Mettre à jour l'éditeur d'effets (sources flat/ratio, bouton `Ajouter une source`),
     les validateurs, les builders, les descriptions FR/EN, les tests.
3. **Statuts comme type de contenu**
   - Nouveau type `status` (dossier `statuses/`), page « Statuts » dans Studio, schéma
     § 4.7, validation croisée des `status_id` dans les effets et conditions de capture,
     builder runtime, seed des statuts existants, descriptions FR/EN.
4. **Localisation FR/EN de tous les contenus**
   - Champs `names` / `descriptions` `{fr, en}` pour chaque type (espèces, attaques,
     passifs, statuts, IA, créatures, encounters, arènes, villes, biomes, régions) ;
     migration des champs `name`/`description` actuels ; sélecteur de langue dans le
     créateur ; libellés d'UI du jeu en FR/EN.
5. **Prefabs de décor et prefabs routiers**
   - Tags de **voxels traversables** herbe/buisson dans les prefabs de décor ; listes de
     prefabs de décor par biome/sous-biome ; taux de déclenchement par biome/sous-biome.
   - **Prefabs routiers** avec marqueurs `trainer_spawn` (ou tag équivalent) et association
     aux encounters de dresseurs ; le générateur trace les routes et pose ces prefabs.
   - Points d'intérêt (prefabs remarquables, rencontres associées).
   - Si l'éditeur de prefabs GVF doit supporter de nouveaux tags/marqueurs : évolution
     générique GVF d'abord.
6. **Monde**
   - Contenu des **9 régions / 9 biomes / 3–4 sous-biomes**, villes (départ + secondaires),
     8 arènes, Ligue, POI, prefabs initiaux réutilisés.
   - Champs de région/voisinage nécessaires au générateur (liens, biome, ville de départ,
     emplacement de la Ligue) ; taille 600 × 600 par région.
7. **Créatures, espèces, encounters**
   - Modificateurs de créature : `force`, `puissance`, `defense`, `resistance`,
     `crit_chance` (en plus de hp/ap/mp/readiness).
   - Espèces : stats cibles, condition de capture adaptée, 3 espèces de départ (liste ou
     marqueur `starter`), Feat Board (stat choices mises à jour).
   - Encounters : conserver les 9 équipes, `can_flee`, kinds (`wild`, `trainer`,
     `champion`, `league_elite`, `league_champion`), `intro_text` (non utilisé pour
     l'instant), références arène/ville.
8. **Visual effects**
   - Restent **WIP** : aucun type/page/slot actif ; ne pas les réintroduire sans décision.
9. **Validation et tests**
   - Validateurs négatifs et croisés mis à jour (ratios, statuts, tags de prefabs,
     marqueurs, régions, starters, conditions) ; suites headless (`content_test.gd`,
     `creator_test.gd`) à faire évoluer avec chaque étape ; seed et starter pack versionnés.
10. **Runtime (nouveau)**
    - Couche `game/runtime/` consommant le snapshot du pack (`VayloraContent`,
      `VayloraDefs`, builders) ; voir § 10.

### 9.3 Pages Studio — état cible

| Page | Type / dossier | Statut cible |
| --- | --- | --- |
| **Attaques** | `ability` / `abilities/` | Effets avec sources de calcul `flat`/`ratio`, `physical`/`magical`, critique, timings, réordonnancement/duplication, descriptions auto FR/EN |
| **Passifs & Statuts** | `status` / `statuses/` | Type unifié : ligne Type `Passif`/`Statut` ; Passif = durée infinie Permanent + description auto ; Statut = durée en tours (entiers) ou secondes (décimaux), description auto depuis les effets + traductions, empilement, tick, icône seule, effets déclaratifs, restrictions |
| **Espèces** | `species` / `species/` | Stats Force/Puissance/Défense/Résistance, pas d'élément, conditions de capture adaptées, Feat Board (graphe + inspecteur nœud), formes, `starter` éventuel |
| **Créatures** | `creature` / `creatures/` | Espèce, IA, nœuds débloqués, modificateurs (nouvelles stats), rôle, échelle/teinte |
| **IA** | `ai_profile` / `ai_profiles/` | Inchangé + libellés mis à jour |
| **Combats** | `encounter` / `encounters/` | 9 équipes, kinds, `can_flee`, dresseurs/champions/Ligue |
| **Arènes** | `arena` / `arenas/` | Badge, champion, ville, biome, prefab intérieur + marqueur d'entrée, extérieur optionnel |
| **Villes** | `town` / `towns/` | Biome, arène, prefab, spawn, services heal/reserve, connexions |
| **Biomes** | `biome` / `biomes/` | Strates, Perlin, paliers 5 voxels, escaliers/pentes, routes, sous-biomes, tables sauvages, **prefabs de décor (herbes/buissons) et prefabs routiers** |
| **Régions** | `region` / `regions/` | 9 régions : ville de départ, villes, biomes, arènes, voisins, Ligue |
| **Entités** (framework) | `entity` | Visuels (modèles, échelle, animations) |

---

## 10. Architecture technique du runtime (exigences)

- **Godot 4.8**, projet existant `Vaylora`, addon GVF générique synchronisé.
- **Nouvelle couche `game/runtime/`** (Vaylora) :
  - **Monde** : générateur de continent Vaylora s'appuyant sur les passes/colonnes du
    générateur GVF (`VoxelGenerator`, `VoxelGenerationContext`, `VoxelGenerationPass`,
    `VoxelPrefabBuffer`) ; découpage en **chunks** chargés/déchargés autour du joueur ;
    rognage/meshing des chunks ; placement des prefabs (villes, arènes, POI, prefabs
    routiers, décor) ; routes ; herbes/buissons taggés ; collisions.
  - **Joueur & caméra** : avatar voxel (2 modèles), déplacement case par case, caméra
    orbitale (focus en exploration, libre bornée en combat), rotation 90° (A/E), zoom,
    entrées clavier/souris + manette.
  - **Transitions** : entrée/sortie des prefabs intérieurs (arènes, Ligue), position de
    retour, pas de chargement entre régions.
  - **Systèmes de jeu** (jalons suivants) : combat (readiness/AP/MP, grille, hauteur/LoS,
    effets, statuts, IA), capture, Feat Boards, rencontres, sauvegarde.
  - **UI** : menu principal, création de partie (avatar + nom + starter), HUD d'exploration
    minimal, menu pause, options (langue, contrôles, audio), écrans d'équipe/réserve,
    Feat Board, combat, fin de combat/capture, sauvegardes.
  - **Sauvegarde** : stockage JSON (via `VoxelSaveStore` ou équivalent) avec fichiers
    multiples illimités, seed + contenu + état.
  - **Localisation** : catalogues FR/EN pour l'UI et le contenu.
  - **Performance** : 60 FPS visés sur configuration modeste ; génération de chunks
    asynchrone/étalée **(proposition)** ; le monde continu ne doit pas charger tout le
    continent d'un coup.
- **Tests** : logique pure testée en headless (génération, coordonnées, sauvegarde,
  résolution de rencontres, etc.), scènes smoke testées, captures versionnées ; suites
  existantes maintenues vertes.
- **Contenu** : jamais de contenu codé en dur dans le runtime ; tout passe par le pack et
  les builders (`pack.build_content`, snapshot custom).

---

## 11. Jalon 1 — Exploration seule (détaillé)

### 11.1 Objectif

Livrer la **première version jouable** : un joueur crée sa partie, apparaît dans la ville de
départ du **continent généré** à partir du contenu, se déplace **case par case** avec
caméra orbitale, explore les **9 régions** sans chargement, entre dans les **villes**, les
**arènes** (prefabs intérieurs) et les **POI**, et peut **sauvegarder/reprendre** sa
position. **Aucun combat n'est encore jouable.**

### 11.2 Périmètre inclus

**Contenu (pack + seed)**

- **9 régions** dans le pack : 8 régions-champions (1 ville obligatoire + arène de champion,
  éventuellement villes secondaires et POI) + **1 région de départ** (ville de départ +
  emplacement de la Ligue), avec voisinages et seeds.
- **9 biomes** (1 par région) avec **3 à 4 sous-biomes** chacun : strates, couches Perlin,
  `height_step = 5`, `base_height`, `height_levels`, escaliers/pentes, blocs de route,
  sous-biomes, tables sauvages (même si non jouées), prefabs de décor/herbes.
- **Prefabs** : place de ville, arènes intérieures, Ligue, POI, **prefabs routiers**
  (marqueurs de spawn de dresseurs), **prefabs de décor** avec voxels traversables taggés
  herbe/buisson. **Réutilisation initiale** des prefabs existants (Braiseval, Halle de
  Braise, buisson) avant personnalisation.
- Noms, descriptions et identités des 9 régions/biomes/villes à rédiger pendant le jalon ;
  la région de départ peut reprendre la ville de Braiseval ; le champion Ignis / la Halle de
  Braise sont à re-répartir dans une région-champion cohérente (la Ligue occupe la région de
  départ).
- Les rencontres/dresseurs/champions sont **déclarés dans le contenu** (mêmes types
  existants) mais leur gameplay n'est pas branché.

**Fonctionnalités**

1. **Menu principal** : Nouvelle partie, Continuer (dernière sauvegarde), Charger une
   sauvegarde (liste illimitée), Options (langue FR/EN, contrôles, audio basique
   éventuellement), Quitter.
2. **Nouvelle partie** : choix du **modèle d'avatar** (femme/homme) + **nom** ; entrée dans
   la ville de départ. (Le choix de la créature de départ appartient au jalon 2.)
3. **Génération du continent** à partir du contenu (régions, voisinages, biomes,
   sous-biomes, seeds) : un seul terrain continu, **9 régions de 600 × 600 tuiles**,
   mosaïque lissée sans murs, paliers de 5 voxels, strates, Perlin, escaliers/pentes,
   routes tracées entre villes et POI, placement des prefabs (villes, arènes, Ligue, POI,
   prefabs routiers, décor). Monde fini, déterministe (seed + contenu).
4. **Streaming par chunks** autour du joueur ; aucune coupure entre régions ; collisions
   propres ; 60 FPS visés.
5. **Joueur** : avatar voxel (2 modèles), **déplacement case par case ZQSD** relatif à la
   caméra + **manette** (stick/D-pad), collisions, montée/descente d'un palier via
   pente/escalier (pas de saut de falaise), pas d'entrée dans les zones bloquantes.
6. **Caméra orbitale** centrée sur le joueur en exploration, **A/E = rotation par 90°**,
   zoom molette/gâchette, équivalents manette.
7. **Villes** : traversées à pied dans le monde (prefab posé) ; marqueurs de spawn.
8. **Arènes et Ligue** : entrée par marqueur dans le monde → chargement du **prefab
   intérieur** explorable à pied → marqueur de sortie → retour au monde à l'entrée.
9. **Routes et prefabs routiers** : posés par le générateur ; les marqueurs de dresseurs
   sont visibles/placés (dresseurs simples ou marqueurs) ; **pas de combat** (message
   « combat à venir » au contact, ou NPC passif).
10. **Herbes/buissons** : les voxels taggés sont traversables ; entrer sur une nouvelle case
    d'herbe peut afficher un message **« combat à venir »** (aucune rencontre déclenchée).
11. **POI** : visibles et visitables (prefab/zone), sans quête ni objet.
12. **Sauvegarde / reprise** : sauvegardes **multiples illimitées** (créer/écraser) hors
    combat ; contenu minimal : nom, modèle d'avatar, position (tuile/région), seed/contenu,
    état de progression vide le cas échéant, réglages ; reprise exacte de la position et de
    la caméra **(proposition)** ; sauvegarde automatique de confort à la fermeture
    **(proposition)**.
13. **Menu pause** minimal (Reprendre, Sauvegarder, Charger, Options, Retour au menu
    principal) ; **HUD** minimal (nom de la région/biome/ville courante, aide aux contrôles
    discrète).
14. **Journalisation/outils** : captures d'écran versionnées, tests headless, doc, changelog,
    version.

### 11.3 Hors périmètre du jalon 1

- Combat, attaques, passifs, statuts, IA, rencontres jouables, capture, Feat Board, formes.
- Choix de la créature de départ et gestion de l'escouade (J2+).
- Jour/nuit et météo dynamiques (vision long terme).
- Narration, dialogues, quêtes.
- Effets visuels (WIP).
- Audio/DA finale (placeholders acceptables ; un silence complet est acceptable au J1).
- Optimisation extrême, packaging final, support manette avancé (remapping fin).

### 11.4 Contraintes et qualité

- Le runtime ne code **aucun contenu en dur** : les 9 régions, 9 biomes, sous-biomes,
  villes, arènes, POI, prefabs proviennent du pack ; le générateur lit les données via les
  builders/snapshot.
- Addon GVF générique respecté (`scripts/test.sh` le vérifie) ; toute évolution générique
  passe d'abord par `GodotVoxelFramework`.
- Tests headless : génération déterministe (seed + contenu), tailles 600 × 600 / 9 régions,
  continents sans trous majeurs **(à définir)**, placement des prefabs, sauvegarde/relecture
  de position, contrôle du voxel taggé, entrée/sortie de prefab intérieur simulée.
- Tests manuels/scènes : déplacement clavier + manette, caméra, collisions, entrée
  ville/arène, absence de chargement entre régions.
- Performance : cible 60 FPS en 1400×900 sur configuration modeste ; temps de génération de
  chunk maîtrisé.
- Workflow : `scripts/test.sh` vert, docs/changelog/version mis à jour, **nouvelles captures
  dans un dossier versionné** (`docs/screenshots/...`), commit/push sur `main`
  (`EreliaStudio/Vaylora`), messages de commit en anglais.

### 11.5 Critères d'acceptation

1. Une nouvelle partie permet de choisir le modèle d'avatar (femme/homme) et le nom, puis
   d'apparaître dans la ville de départ.
2. Le continent complet (9 régions, 9 biomes, 3–4 sous-biomes, villes, arènes, Ligue, POI,
   routes, prefabs de décor) est généré depuis le pack, sans chargement entre régions.
3. Le joueur se déplace case par case (ZQSD + manette), avec collisions, paliers via
   rampes/escaliers, caméra orbitale centrée + rotation 90° (A/E) + zoom.
4. Les villes se traversent à pied ; les arènes et la Ligue chargent leur prefab intérieur et
   reviennent au monde par le marqueur de sortie.
5. Les prefabs routiers sont le long des routes avec leurs marqueurs de dresseurs ; les
   cases d'herbe/buisson taggées sont traversables (message « combat à venir »).
6. Les sauvegardes multiples illimitées fonctionnent (créer/écraser/reprendre) ; la reprise
   restaure position et état.
7. 60 FPS visés ; aucune régression des suites headless ; addon générique intact.
8. Documentation, changelog, version et nouvelles captures livrées ; commit poussé.

### 11.6 Plan d'implémentation indicatif (J1)

1. **Données monde** : rédiger/ajuster le contenu des 9 régions (noms, biomes, sous-biomes,
   villes, arènes, Ligue, POI) + prefabs réutilisés + premiers prefabs routiers/décor ;
   mettre à jour les validations.
2. **Générateur de continent** : placement procédural guidé par régions/voisinages, mosaïque
   de biomes, routes, placement des prefabs, déterminisme ; tests headless.
3. **Chunks & rendu** : chargement autour du joueur, maillage, collisions, flux sans
   chargement entre régions.
4. **Joueur & caméra** : avatar (2 modèles), déplacement case par case ZQSD/manette,
   rotation 90° A/E, zoom, collisions, paliers.
5. **Lieux & transitions** : villes traversables, entrée/sortie d'arènes/Ligue/POI, prefabs
   routiers + marqueurs, herbes/buissons taggés + message placeholder.
6. **Flux de jeu & sauvegarde** : menu principal, nouvelle partie (avatar + nom), pause,
   sauvegardes illimitées (créer/écraser/charger), options langue/contrôles.
7. **Qualité & livraison** : tests, captures versionnées, docs/changelog/version, commit/push.

---

## 12. Jalons suivants (ordre validé)

> Le détail de chaque jalon sera précisé dans un cahier de jalon dédié au moment de
> l'attaquer.

| Jalon | Contenu | Critère de sortie |
| --- | --- | --- |
| **J1 — Exploration seule** | § 11 | § 11.5 |
| **J2 — Combat de base** | Refonte stats/éléments dans le contenu (Force/Puissance/Défense/Résistance, dégâts physiques/magiques, ratios, critique ×2, mitigation) ; déclenchement des rencontres (herbes/buissons, dresseurs, champions) ; zone de combat bornée + caméra libre bornée ; grille 3D, hauteur/LoS, déplacement 4 directions/1 MP/Manhattan ; readiness + AP/MP ; attaque de base ; IA simple ; victoire/défaite/fuite par éloignement ; soin complet après combat ; retour à la tuile d'origine | Un combat sauvage et un combat de dresseur jouables de bout en bout sur le terrain, sans capture ni Feat Board |
| **J3 — Attaques, passifs, statuts, IA** | Effets complets (damage/heal/status/remove_status/gauge/shield/buff/debuff/push/pull/swap), éditeur d'effets à sources flat/ratio, statuts (type de contenu + page + règles), passifs timing+cible, IA avancée, descriptions auto FR/EN, contenu enrichi | Tous les effets et statuts validés/fonctionnels en combat ; tests contenu + creator verts |
| **J4 — Capture, Feat Board, réserve, progression** | Validation des conditions de capture, retrait, écran de capture en fin de combat (victoire/défaite/fuite), réserve illimitée, gestion 6 actives en ville, choix des nœuds de Feat Board hors combat partout, formes permanentes, créature de départ parmi 3, doublons | Boucle complète : capturer → réserve → Feat Board → forme, progression individuelle fonctionnelle |
| **J5 — Champions, Ligue et contenu complet** | 8 champions/arènes/badges, Ligue (élites + champion, soin entre duels), contenu final : 9 régions/9 biomes/3–4 sous-biomes, ~100 espèces, attaques/passifs/statuts/IA, dresseurs, prefabs, POI, équilibrage, musique/bruitages | Partie complète jusqu'à la fin de la Ligue ; contenu seed complet validé |
| **J6 — Finition** | Sauvegardes multiples/autosave, options (langue, contrôles, audio), polissage manette, performance, accessibilité, packaging Windows/Linux, reprise des effets visuels si décidé, jour/nuit et météo, quêtes/narration (plus tard) | Build PC stable, contenu et finitions validés |

---

## 13. Points ouverts et propositions par défaut

### 13.1 Hors périmètre tant que non décidé

- **Effets visuels (WIP)** : approche de lecture (flipbooks, shaders, etc.) à trancher plus
  tard ; ne rien réintroduire dans le créateur sans décision explicite.
- **Quêtes, narration, dialogues, PNJ** : système à définir dans un futur cahier des
  charges ; aucune narration pour l'instant.
- **Jour/nuit et météo dynamiques** : dans la vision, pas au J1 ; à brancher plus tard.
- **Détails de l'écran de fin après la Ligue** et de l'après-victoire (exploration libre).

### 13.2 Propositions par défaut (à valider ou ajuster)

- Condition `damaged_by_element` → `damaged_by_damage_type` (physique/magique) ;
  `crit_chance` en % (0–100) ; `crit_chance` ajoutée aux stats de Feat Board/buff.
- Géométrie exacte des formes (`circle` Manhattan, `cone` 90°, `cross`, `line`,
  `diagonal`) ; LoS 3D et paliers (§ 4.2).
- Poussée/attirance/échange : blocage par obstacles/occupation, pas de dégâts de chute.
- Déploiement en début de combat (6 actives debout ; placements sur tuiles libres) ;
  1 créature par tuile, pas de traversée des ennemis, traversée des alliés autorisée.
- Jauges à 0 au début du combat ; égalités d'ordre de readiness départagées de façon fixe.
- Tirage de rencontre à chaque entrée sur une case d'herbe ; cooldown minimal après combat.
- Passifs & Statuts : type unifié `kind = passive|status` ; statut temporaire en tours
  (entiers) ou secondes (décimaux), tick `turn_start`/`turn_end`, empilement
  `refresh`/`stack`/`independent`, `max_stacks`, `cleansable` ; passif permanent à durée
  infinie.
- Capture : acceptation/refus individuel ; compteurs d'événements des sauvages capturés à
  zéro ; les créatures retirées et non capturées ne sont pas K.O.
- Fuite : tuiles de sortie sur la bordure ; toutes les créatures debout doivent sortir.
- Défaite en Ligue : retour en ville + soin, Ligue retentable depuis le début.
- Revanche de champion possible (équipe selon badges actuels).
- Autosave de confort en plus des sauvegardes manuelles illimitées (hors combat) ; état
  sauvegardé (position, caméra, escouade, réserve, progression, badges, réglages).
- Écran de fin : récapitulatif de combat + captures proposées (accepter/refuser) avant le
  retour à l'exploration/ville.
- Rythme d'exploration (~0,2 s/case), taille de zone de combat (16×16), génération de chunks
  asynchrone, nombre d'élites de Ligue à fixer en contenu.
- `region` de départ sans champion d'arène (décision Q53) ; les 8 champions vivent dans les
  8 régions-champions ; la Ligue occupe un lieu dédié de la région de départ.

---

## 14. Journal des décisions

| # | Sujet | Décision |
| --- | --- | --- |
| 1 | Horizon | Cahier des charges = vision complète + jalon 1 détaillé |
| 2 | Cœur de l'expérience | **Combat tactique d'abord** |
| 3 | Progression | Régions interconnectées, 8 champions dans l'ordre libre, puis Ligue |
| 4 | Exploration & rencontres | Temps réel sur grille + zones de rencontre (herbes/buissons, dresseurs/champions visibles, contact) ; précisé en 48 et 55 |
| 5 | Tours | Jauge de readiness (secondes) + AP/MP, pas de rounds fixes |
| 6 | Escouade | **6 créatures actives** + réserve illimitée |
| 7 | Capture | Conditions validées → la créature se retire → capture proposée en fin de combat, victoire ou défaite |
| 8 | Capturables | **Créatures sauvages uniquement** |
| 9 | Capturé | Rejoint la réserve tel quel (nœuds de Feat Board + modificateurs conservés), acceptation/refus, doublons autorisés, progression propre |
| 10 | Feat Board | Choix libre des nœuds éligibles hors combat, gratuits, sans points ; conditions remplies en combat ; éligible non choisi toujours disponible |
| 11 | Défaite & soins | Retour dernière ville + soin complet, pas de game over, captures maintenues ; complété par 43 (soin auto après chaque combat) |
| 12 | Caméra | Libre orbitale, focus sur le joueur en exploration, libre et bornée à la zone de combat en combat |
| 13 | Contrôles exploration | ZQSD + rotation **A/E par 90°** ; précisé en 48 (case par case + manette) |
| 14 | Jour/nuit & météo | Pas en première ébauche/J1 ; cycle jour/nuit et météo dynamiques prévus à long terme |
| 15 | Positionnement | Grille 3D avec hauteur, sans orientation ni flancs, pas de zones de contrôle |
| 16 | Statuts | **Type de contenu éditable** dans le créateur (page « Statuts »), effets déclaratifs |
| 17 | Éléments | **Supprimés** : 2 stats offensives (Force, Puissance) et 2 défensives (Défense, Résistance) ; 2 types de dégâts/tankyness (physique, magique) ; pas de type de créature |
| 18 | Dégâts | **Base + ratios sur une ou plusieurs stats** ; physique → Défense, magique → Résistance |
| 19 | Mitigation | **Hyperbolique `100 / (100 + stat)`** |
| 20 | Critiques | **×2**, chance de la créature (`crit_chance`), `crit_allowed` par effet |
| 21 | Déroulement des tours | **Files d'attente déterministes en secondes** ; `readiness_seconds` = délai de recharge ; AP/MP dans n'importe quel ordre ; fin de tour, non dépensés perdus, jauge à zéro |
| 22 | Structure du monde | **Monde voxel continu sans chargement** |
| 23 | Taille | **8 régions, ~100 espèces, 25–30 h** ; précisé en 46/53 → 9 régions au total |
| 24 | Avatar | Dresseur **personnalisable** (précisé en 36 : 2 modèles + nom) |
| 25 | Zone de combat | **Zone bornée autour du déclencheur**, tuiles réelles, retour tuile d'origine ; victoire = ennemis K.O. ou retirés ; défaite = tous alliés K.O. |
| 26 | Fuite | **Fuite par éloignement** (bordures de la zone), pas de bouton |
| 27 | Formes | **Transformation permanente**, choix définitif, autres formes de palier ≤ verrouillées |
| 28 | Ligue | **Élites puis champion de la Ligue, avec soin entre chaque duel** |
| 29 | Sauvegarde | **Autant de sauvegardes que voulu**, écraser ou créer, **pas de limite de fichiers** |
| 30 | Langues | **Français + anglais pour tout le jeu** |
| 31 | DA & audio | **Voxel coloré lisible**, musique par biome/ville/arène + bruitages, pas de voix |
| 32 | Jalon 1 | **Exploration seule** |
| 33 | Monde du J1 | **Toutes les régions** dès le jalon 1 |
| 34 | Contenu des régions | Définir les 8 (→ 9) régions dans le pack, **prefabs réutilisés au départ** |
| 35 | Villes/arènes | **Ville traversable dans le monde**, arène en **intérieur chargé** via marqueur ; buissons posés sans combat |
| 36 | Avatar (détail) | **2 modèles (femme/homme) + nom** ; pas plus pour l'instant |
| 37 | Plateformes | **PC bureau souris/clavier + manette** |
| 38 | Continent | **Un seul grand continent**, biomes placés dessus, régions interconnectées sans murs |
| 39 | Génération du continent | **Placement procédural guidé par les régions et leur voisinage** |
| 40 | Narration | **Rien pour l'instant** ; système de quêtes plus tard |
| 41 | Économie | **Aucune monnaie ni objet** (pas d'inventaire) |
| 42 | Dresseurs | Placés via **nouveaux prefabs routiers** à marqueurs de spawn, le long des **routes générées** entre villes et POI |
| 43 | État après combat | **Soin complet automatique après chaque combat** |
| 44 | Échelle | **600 × 600 tuiles par région** |
| 45 | Biomes | **1 biome propre par région** (8 → 9 biomes), **3–4 sous-biomes** chacun |
| 46 | Villes & Ligue | 8 régions-champions (1 ville obligatoire + petites villes/POI possibles) + **1 région de départ contenant la Ligue** |
| 47 | Ordre des jalons | **Combat de base → attaques/passifs/statuts/IA → capture/Feat Board → champions/Ligue/contenu → finition** |
| 48 | Déclenchement sauvage & mouvement | **Prefabs de décor** avec voxels traversables taggés herbe/buisson ; chance par biome/sous-biome à chaque **nouvelle case d'herbe** ; déplacement **case par case** ZQSD/manette |
| 49 | POI | **Lieux optionnels remarquables, sans quête pour l'instant** |
| 50 | Starter | **Choix parmi 3 créatures de départ** |
| 51 | Gestion d'escouade | **Uniquement dans les villes** (service réserve) |
| 52 | Feat Boards | Déblocage **partout hors combat via le menu** |
| 53 | Régions & biomes | **9 régions** (8 champion + 1 départ/Ligue), **9 biomes** (1 par région) |
| 54 | Langue du présent document | **Français**, dans `docs/CAHIER_DES_CHARGES.md` |
| 55 | Déplacement tactique | **4 directions, 1 MP/pas, Manhattan, adjacence 4 voisins** |
| 56 | Hauteur en combat | **Palier ajouté à la portée** + **LoS 3D**, pas de saut de falaise |
| 57 | Touche & Esquive | **Déterministe** : `Précision créature + Précision attaque > Esquive cible` (strict, égalité esquivée), sans RNG hors critiques |
| 58 | Précision maximale | Case `max_precision` (« ne rate jamais ») sur les attaques : ignore l'Esquive et touche toujours |
| 59 | Fantomatique | Restriction de statut `guaranteed_evasion` : la cible esquive toutes les attaques ; statut seed `phantom` (Fantomatique) |
| 60 | Priorité Fantomatique | L'Esquive garantie (**Fantomatique**) est prioritaire sur la Précision maximale : même une attaque « ne rate jamais » est esquivée |
| 61 | RNG d'application | **Supprimé** : aucun `chance` sur statut/buff/debuff, aucun ciblage IA `random` ; seuls les coups critiques restent aléatoires |
| 62 | Passifs | **Permanents** : actifs dans tous les combats, non dissipables (sauf cas particulier), sans cooldown ni durée propre ; les effets déclenchés gardent leur propre durée |
| 63 | Durée des statuts | **Temporaire** : en **tours** (1–20) ou en **secondes** (0,1–999), les deux unités possibles pour le statut et pour chaque effet à durée ; un statut se distingue d'un passif permanent |
| 64 | Type unifié Passifs & Statuts | **Même contenu** (`status` / `statuses/`, page « Passifs & Statuts ») avec `kind` : ligne **Type** `Passif`/`Statut` après le nom ; si `Statut`, la même ligne affiche `Durée : [valeur] [Tours/Secondes]` (tours = entiers uniquement, secondes = décimaux autorisés) ; si `Passif`, durée **infinie** et contrôle masqué |
| 65 | Clés de traduction | **Tout texte affiché est une clé** (`name_key`, `description_key`, clés imbriquées) ; traductions dans `<pack>/locales/{fr,en}.json` seedés depuis `game/locales/` ; clé auto-ajoutée (vide) si absente, clé suggérée automatiquement et modifiable ; le créateur ne traduit pas ; descriptions d'attaque/passif/statut composées avec des paramètres positionnels `{0}`, `{1}` façon `std::format` ; noms des contenus génériques du framework (voxels, matériaux, etc.) aussi en clés |
| 66 | Sources de calcul | Effets damage/heal/shield : liste `sources` de type `flat` (valeur entière 1–9999) ou `ratio` (coefficient décimal × Force/Puissance), ≤ 8, sans libellé « Ratios », bouton « Ajouter une source » ; anciens `power`/`ratios %` migrés |
| 67 | Effets explicites | Liste d'effets unique et libellés d'action explicites pour attaques et passifs/statuts : `Infliger des dégâts`, `Appliquer un soin`, `Appliquer un statut`, `Retirer un statut`, `Don de statistique`, etc. ; `remove_status` remplace `cleanse` |
| 68 | Description & apparence des statuts | Description de statut **automatique** depuis les effets + traductions (plus de clé manuelle) ; apparence = **icône seule** (plus de color picker) |
