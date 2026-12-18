:- encoding(utf8).
:- initialization(main, main).
/*  swipl demo.pl
    Prérequis : swipl import_tree.pl 1.0.0   (écrit facts/1.0.0/)
*/
:- consult(model).

main :-
    load_tree('1.0.0'),

    % --- Warrior : 3 cibles, puis choix d'attributs par CLP(FD)
    plan_build("Warrior", [targets([1087, 52392, 14540])], W0),
    build_errors(W0, E0), length(E0, NE0),
    format("~nWarrior, avant choix : ~w erreurs (noeuds d'attribut à choisir)~n", [NE0]),
    solve_choices(W0, [str >= 40, dex >= 25], max(str), W),
    show_build(W),

    % --- Pathfinder : Traveller's Wisdom active les options Dégâts/Défenses/...
    start("Ranger", RS),
    nearest("Ranger", [RS], [I]>>node(I, attribute, _), P1),
    nearest("Ranger", P1, [I]>>node(I, attribute, _), P2),
    append(P1, P2, Main0),
    plan_build("Ranger", [asc("Ranger3"), asc_targets([46454])], build(_, _, AscAl, _)),
    append(Main0, AscAl, Al0), sort(Al0, Al),
    solve_choices(build("Ranger", "Ranger3", Al, []), [dex >= 20],
                  max(stat("#% increased Damage")), R),
    format("~nPathfinder avec Traveller's Wisdom, max % increased Damage, Dex >= 20~n"),
    show_build(R),

    % --- Knight : variante à choisir (Bannerlord)
    node(BL, _, "Bannerlord"),
    plan_build("Duelist", [asc("Duelist2"), asc_targets([BL])], K0),
    solve_choices(K0, [], none, K),
    format("~nKnight -> Bannerlord~n"),
    show_build(K),

    % --- Abyssal Lich : graphe du Lich, effets remplacés
    plan_build("Witch", [asc("Witch3b"), asc_targets([2516])], L0),
    solve_choices(L0, [], none, L),
    format("~nAbyssal Lich -> noeud 2516 (Price of Power remplacé)~n"),
    show_build(L).

show_build(B) :-
    B = build(_, Asc, _, Choices),
    build_errors(B, Es),
    build_points(B, MP, AP),
    build_attributes(B, At),
    format("  ascendance ~w, points ~w (+~w ascendance), Str/Dex/Int ~w, erreurs ~w~n",
           [Asc, MP, AP, At, Es]),
    forall(member(Id-O, Choices),
           ( node(Id, _, N), option_label(O, Lab), format("    choix ~w ~w -> ~w~n", [Id, N, Lab]) )),
    forall(( active(B, M), M \= choose_one(_), M \= unlocks(_) ),
           format("    effet actif ~q~n", [M])),
    build_summary(B, Lines),
    forall(member(S-T, Lines), format("    ~w  ~w~n", [S, T])).
