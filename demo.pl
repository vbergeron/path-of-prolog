:- encoding(utf8).
:- initialization(main, main).
/*  swipl demo.pl
    Prerequisite: swipl import_tree.pl 1.0.0   (writes facts/1.0.0/)
*/
:- consult(model).

main :-
    load_tree('1.0.0'),

    % --- Warrior: 3 targets, then attribute choices with CLP(FD)
    plan_build("Warrior", [targets([1087, 52392, 14540])], W0),
    build_errors(W0, E0), length(E0, NE0),
    format("~nWarrior, before choices: ~w errors (attribute nodes to choose)~n", [NE0]),
    solve_choices(W0, [str >= 40, dex >= 25], max(str), W),
    show_build(W),

    % --- Pathfinder: Traveller's Wisdom enables the Damage/Defences/... options
    start("Ranger", RS),
    nearest("Ranger", [RS], [I]>>node(I, attribute, _), P1),
    nearest("Ranger", P1, [I]>>node(I, attribute, _), P2),
    append(P1, P2, Main0),
    plan_build("Ranger", [asc("Ranger3"), asc_targets([46454])], build(_, _, AscAl, _)),
    append(Main0, AscAl, Al0), sort(Al0, Al),
    solve_choices(build("Ranger", "Ranger3", Al, []), [dex >= 20],
                  max(stat("#% increased Damage")), R),
    format("~nPathfinder with Traveller's Wisdom, max % increased Damage, Dex >= 20~n"),
    show_build(R),

    % --- Knight: variant to choose (Bannerlord)
    node(BL, _, "Bannerlord"),
    plan_build("Duelist", [asc("Duelist2"), asc_targets([BL])], K0),
    solve_choices(K0, [], none, K),
    format("~nKnight -> Bannerlord~n"),
    show_build(K),

    % --- Abyssal Lich: the Lich's graph, overridden effects
    plan_build("Witch", [asc("Witch3b"), asc_targets([2516])], L0),
    solve_choices(L0, [], none, L),
    format("~nAbyssal Lich -> node 2516 (Price of Power overridden)~n"),
    show_build(L).

show_build(B) :-
    B = build(_, Asc, _, Choices),
    build_errors(B, Es),
    build_points(B, MP, AP),
    build_attributes(B, At),
    format("  ascendancy ~w, points ~w (+~w ascendancy), Str/Dex/Int ~w, errors ~w~n",
           [Asc, MP, AP, At, Es]),
    forall(member(Id-O, Choices),
           ( node(Id, _, N), option_label(O, Lab), format("    choice ~w ~w -> ~w~n", [Id, N, Lab]) )),
    forall(( active(B, M), M \= choose_one(_), M \= unlocks(_), M \= replaces(_, _) ),
           format("    active effect ~q~n", [M])),
    build_summary(B, Lines),
    forall(member(S-T, Lines), format("    ~w  ~w~n", [S, T])),
    build_skills(B, Skills),
    forall(member(granted(G, Name, Lv, _), Skills),
           ( format("    skill ~w (level ~w, gem ~w)~n", [Name, Lv, G]),
             forall(gem_skill(G, _, Sk),
                    ( findall(P, skill_is(Sk, P), Ps), skill_keywords(Sk, Ks),
                      format("      ~w: ~w, keywords ~w~n", [Sk, Ps, Ks]) )) )).
