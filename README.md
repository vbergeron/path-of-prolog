# poe2-passive-tree-prolog

A SWI-Prolog model of the Path of Exile 2 passive tree, built from Grinding Gear Games' official export ([grindinggear/poe2-skilltree-export](https://github.com/grindinggear/poe2-skilltree-export)).

## Getting started

```sh
swipl import_tree.pl 1.0.0              # (optional) regenerates facts/1.0.0/
swipl -g run_tests -t halt tests.pl     # tests (plunit)
swipl demo.pl                           # demo
```

The facts for version 1.0.0 are committed in `facts/1.0.0/`, so the tests and the demo work offline. `import_tree.pl` regenerates them or imports another version; it is the only step that reads the JSON. It honours `HTTPS_PROXY` and `SSL_CERT_FILE` when they are set. The model only loads the fact files.

## Files

| File | Role |
|---|---|
| `import_tree.pl` | JSON → `facts/<tag>/{graph,content,rules,classes,layout}.pl` |
| `tree.pl` | fact loading (`load_tree/1`), subsets (`restrict_to/2`) |
| `passives.pl` | graph, context (`ctx/3`), paths, greedy plan |
| `mechanics.pl` | mechanics as effects (`mechanic/2`), choice slots |
| `build.pl` | `build/4`: effective references, points, validity, stats, `plan_build/3` |
| `solver.pl` | CLP(FD) slot choices: `solve_choices/4` |
| `model.pl` | loads the whole model |
| `web/` | web interface (swipl-wasm), published on GitHub Pages |

## Web interface

`web/` contains an interface (TypeScript, Vite, React) that runs the model in the browser with [swipl-wasm](https://github.com/SWI-Prolog/npm-swipl-wasm). The `.pl` files are not bundled: on startup, a Web Worker downloads `model.pl`, the files it consults and `facts/<tag>/*.pl` from `raw.githubusercontent.com`, then calls `load_tree/1`.

- **Tree & build**: interactive tree (zoom, pan), search by name or by stat, targets, constraints and CLP(FD) objective. The plan (`plan_build/3`) and the choices (`solve_choices/4`) are recomputed on every change. Alt/Ctrl+click allocates or removes a node by hand. The equivalent Prolog query is shown.
- **Prolog editor** (tab in the left panel): a `scratch.pl` draft kept in the browser, and the model files, editable and reconsultable on the fly (errors and warnings shown). Consulted predicates can be used in the console and by the planner.
- **Prolog console**: free queries over the whole database.

```sh
cd web
npm install
npm run dev        # http://localhost:5173
npm run build      # web/dist
```

Database source: `VITE_PROLOG_REPO`, `VITE_PROLOG_REF` and `VITE_TREE_TAG` at build time (defaults: `vbergeron/path-of-prolog`, `main`, `1.0.0`), or the URL parameters `?repo=`, `?ref=` and `?tree=`.
`web/src/prolog/ui.pl` is the only Prolog code specific to the interface: it turns results into JSON.

The `.github/workflows/pages.yml` workflow publishes the site to GitHub Pages on every push to `main`. The deployed site reads the database at the very commit it was built from. *Settings → Pages → Source* must first be set to **GitHub Actions**.

## Example

```prolog
?- consult(model), load_tree('1.0.0'),
   plan_build("Warrior", [targets([1087, 52392, 14540])], B0),
   solve_choices(B0, [str >= 40, dex >= 25], max(str), B),
   build_attributes(B, Attrs).
Attrs = [40, 27, 7].
```

## Limitations

- Weapon sets are not modelled.
- Attributes do not take equipment into account.
- Only stat lines containing a single number are summed (`mod/3`).
- `plan/4` is greedy: good, but not always optimal.
