:- encoding(utf8).
/*  Tests du modèle sur les faits figés de facts/1.0.0/
        swipl -g run_tests -t halt tests.pl
*/
:- use_module(library(plunit)).
:- consult(model).

:- initialization(load_tree('1.0.0')).

:- begin_tests(facts).

test(counts) :-
    aggregate_all(count, node(_,_,_), 5592),
    aggregate_all(count, link(_,_), 6568),
    aggregate_all(count, effect(_,_,_), 324).
test(shared_start) :-
    start("Marauder", S), start("Warrior", S), S == 47175.
test(override_is_effect) :-
    asc_override("Witch3b", 2516, effect(11705)),
    effect(11705, _, "Steward of Kulemak").

:- end_tests(facts).

:- begin_tests(paths).

test(warrior_shockwaves) :-
    points_to("Warrior", 1087, 12, _).
test(other_class_start_blocked, [fail]) :-
    points_to("Warrior", 50986, _, _).            % départ du Duelist
test(oracle_hidden_needs_unseen_path, [fail]) :-
    once(unlock_constraint(H, _, "Druid1")),
    points_to("Druid", H, _, _).
test(oracle_hidden_with_unseen_path) :-
    once(unlock_constraint(H, [5571], "Druid1")),
    points_to(ctx("Druid", "Druid1", [5571]), H, P, _), P > 0.
test(free_node) :-
    node(I, _, "Smith's Masterwork"),
    asc_points_to("Warrior3", I, 0, _).

:- end_tests(paths).

:- begin_tests(mechanics).

test(passive_point_effect, [nondet]) :-
    mechanic(11335, passive_points(1)).
test(unseen_path_unlocks) :-
    aggregate_all(count, mechanic(5571, unlocks(_)), N), N >= 190.
test(travellers_wisdom_enables) :-
    findall(O, mechanic(46454, enables_attribute_option(O)), Os), msort(Os, S),
    S == [cost_efficiency, damage, defences].
test(bannerlord_slot, [true(N == 5), nondet]) :-
    node(I, _, "Bannerlord"),
    mechanic(I, choose_one(Ls)), length(Ls, N).
test(traditions_of_combat, [true(N == 3), nondet]) :-
    mechanic(34566, choose_one(Ls)), length(Ls, N).

:- end_tests(mechanics).

:- begin_tests(builds).

warrior_b0(B0) :- plan_build("Warrior", [targets([1087, 52392, 14540])], B0).

test(missing_choices) :-
    warrior_b0(B0), build_errors(B0, Es), Es = [missing_choice(_)|_].
test(attributes_solved, [true(At == [40, 27, 7])]) :-
    warrior_b0(B0),
    solve_choices(B0, [str >= 40, dex >= 25], max(str), B),
    valid_build(B), build_attributes(B, At).
test(attributes_infeasible, [fail]) :-
    warrior_b0(B0),
    solve_choices(B0, [str >= 40, dex >= 30], none, _).
test(pathfinder_option_without_enabler) :-
    warrior_b0(build(C, A, Al, _)),
    include([I]>>node(I, attribute, _), Al, [I1|Is]),
    maplist([I, I-strength]>>true, Is, Ch0),
    build_errors(build(C, A, Al, [I1-damage|Ch0]), Es),
    memberchk(invalid_choice(I1-damage), Es).
test(pathfinder_damage) :-
    plan_build("Ranger", [asc("Ranger3"), asc_targets([46454])], B0),
    B0 = build(_, _, Al0, _),
    start("Ranger", S),
    nearest("Ranger", [S], [I]>>node(I, attribute, _), P1),        % 1er noeud d'attribut
    nearest("Ranger", P1, [I]>>node(I, attribute, _), P2),         % 2e
    append(P1, P2, Main),
    append(Al0, Main, Al1), sort(Al1, Al),
    solve_choices(build("Ranger", "Ranger3", Al, []), [], max(stat("#% increased Damage")), B),
    valid_build(B),
    build_total(B, "#% increased Damage", Dmg), Dmg >= 10,
    memberchk(S, Al).
test(abyssal_lich_override) :-
    plan_build("Witch", [asc("Witch3b"), asc_targets([2516])], B0),
    solve_choices(B0, [], none, B),
    valid_build(B),
    build_refs(B, Refs), memberchk(effect(11705), Refs).
test(knight_bannerlord) :-
    node(I, _, "Bannerlord"),
    plan_build("Duelist", [asc("Duelist2"), asc_targets([I])], B0),
    \+ valid_build(B0),
    solve_choices(B0, [], none, B), valid_build(B).
test(oracle_budget) :-
    plan_build("Druid", [asc("Druid1"), asc_targets([11335, 5571])], B0),
    solve_choices(B0, [], none, B),
    valid_build(B),
    build_budget(B, 100, 101).
test(wrong_ascendancy) :-
    plan_build("Warrior", [], build(_, _, Al, Ch)),
    build_errors(build("Warrior", "Witch1", Al, Ch), Es),
    memberchk(wrong_ascendancy("Witch1"), Es).

:- end_tests(builds).
