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
