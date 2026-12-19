# poe2-passive-tree-prolog

Modèle en SWI-Prolog de l'arbre des passifs de Path of Exile 2, construit à partir de l'export officiel de Grinding Gear Games ([grindinggear/poe2-skilltree-export](https://github.com/grindinggear/poe2-skilltree-export)).

## Démarrage

```sh
swipl import_tree.pl 1.0.0              # (optionnel) régénère facts/1.0.0/
swipl -g run_tests -t halt tests.pl     # tests (plunit)
swipl demo.pl                           # démonstration
```

Les faits de la version 1.0.0 sont versionnés dans `facts/1.0.0/` : les tests et la démo marchent sans réseau. `import_tree.pl` sert à les régénérer ou à importer une autre version ; c'est la seule étape qui lit le JSON. Il respecte `HTTPS_PROXY` et `SSL_CERT_FILE` s'ils sont définis. Le modèle ne charge que les fichiers de faits.

## Fichiers

| Fichier | Rôle |
|---|---|
| `import_tree.pl` | JSON → `facts/<tag>/{graph,content,rules,classes,layout}.pl` |
| `tree.pl` | chargement des faits (`load_tree/1`), sous-ensembles (`restrict_to/2`) |
| `passives.pl` | graphe, contexte (`ctx/3`), chemins, plan glouton |
| `mechanics.pl` | mécaniques comme effets (`mechanic/2`), slots de choix |
| `build.pl` | `build/4` : références effectives, points, validité, stats, `plan_build/3` |
| `solver.pl` | choix des slots en CLP(FD) : `solve_choices/4` |
| `model.pl` | charge tout le modèle |
| `web/` | interface web (swipl-wasm), publiée sur GitHub Pages |

## Interface web

`web/` contient une interface en anglais (TypeScript, Vite, React) qui exécute le modèle dans le navigateur avec [swipl-wasm](https://github.com/SWI-Prolog/npm-swipl-wasm). Les fichiers `.pl` ne sont pas embarqués : au démarrage, un Web Worker télécharge `model.pl`, les fichiers qu'il consulte et `facts/<tag>/*.pl` depuis `raw.githubusercontent.com`, puis appelle `load_tree/1`.

- **Tree & build** : arbre interactif (zoom, déplacement), recherche par nom ou par stat, cibles, contraintes et objectif CLP(FD). Le plan (`plan_build/3`) et les choix (`solve_choices/4`) sont recalculés à chaque changement. Alt/Ctrl+clic alloue ou retire un nœud à la main. La requête Prolog équivalente est affichée.
- **Prolog editor** (onglet du panneau gauche) : un brouillon `scratch.pl` gardé dans le navigateur, et les fichiers du modèle, modifiables et reconsultables à chaud (erreurs et warnings affichés). Les prédicats consultés sont utilisables dans la console et par le planificateur.
- **Prolog console** : requêtes libres sur toute la base.

```sh
cd web
npm install
npm run dev        # http://localhost:5173
npm run build      # web/dist
```

Source de la base : `VITE_PROLOG_REPO`, `VITE_PROLOG_REF` et `VITE_TREE_TAG` au build (par défaut `vbergeron/path-of-prolog`, `main`, `1.0.0`), ou les paramètres d'URL `?repo=`, `?ref=` et `?tree=`.
`web/src/prolog/ui.pl` est la seule partie Prolog propre à l'interface : il met les résultats en JSON.

Le workflow `.github/workflows/pages.yml` publie le site sur GitHub Pages à chaque push sur `main`. Le site déployé lit la base au commit même qu'il a été construit. Il faut d'abord régler *Settings → Pages → Source* sur **GitHub Actions**.

## Exemple

```prolog
?- consult(model), load_tree('1.0.0'),
   plan_build("Warrior", [targets([1087, 52392, 14540])], B0),
   solve_choices(B0, [str >= 40, dex >= 25], max(str), B),
   build_attributes(B, Attrs).
Attrs = [40, 27, 7].
```

## Limites

- Les sets d'armes ne sont pas modélisés.
- Les attributs ne tiennent pas compte de l'équipement.
- Seules les lignes de stat contenant un seul nombre sont additionnées (`mod/3`).
- `plan/4` est glouton : bon, mais pas toujours optimal.
