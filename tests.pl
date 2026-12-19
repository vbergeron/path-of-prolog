:- encoding(utf8).
/*  Model tests on the frozen facts in facts/1.0.0/
        swipl -g run_tests -t halt tests.pl
*/
:- use_module(library(plunit)).
:- consult(model).

:- initialization(load_tree('1.0.0')).

:- begin_tests(facts).

test(counts) :-
    aggregate_all(count, node(_,_,_), 5592),
    aggregate_all(count, link(_,_), 6568),
    aggregate_all(count, effect(_,_,_), 324),
    aggregate_all(count, keyword(_,_,_), 922).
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
    points_to("Warrior", 50986, _, _).            % Duelist start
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
    nearest("Ranger", [S], [I]>>node(I, attribute, _), P1),        % 1st attribute node
    nearest("Ranger", P1, [I]>>node(I, attribute, _), P2),         % 2nd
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

:- begin_tests(conditions).

test(class_overrides_imported) :-
    aggregate_all(count, class_override(_, _, _), 223).
test(start_is_gated) :-
    once(gate(47175, any(Cs))), msort(Cs, [class("Marauder"), class("Warrior")]).
test(unseen_path_gate) :-
    once(unlock_constraint(H, [5571], "Druid1")),
    gate(H, all([ascendancy("Druid1"), allocated(5571)])).
test(raw_power_for_witch) :-
    node(I, _, "Raw Power"),
    base_ref("Witch", I, effect(E)), effect(E, _, "Raw Destruction"),
    base_ref("Sorceress", I, I).
test(witch_build_uses_override) :-
    node(I, _, "Raw Power"),
    plan_build("Witch", [targets([I])], B0), solve_choices(B0, [], none, B),
    build_refs(B, Refs), \+ memberchk(I, Refs),
    build_total(B, "#% increased Spell Damage", 36),
    build_total(B, "Minions deal #% increased Damage", 36).

:- end_tests(conditions).

:- begin_tests(stats).

test(multi_number_line_kept_whole, [nondet]) :-
    mod(_, 15, "#% increased Melee Damage with Hits on targets within 2 metres").
test(per_line_tags, [nondet]) :-
    mod_tag(R, "#% increased Attack Damage", "Attack"),
    stat_scope(R, "#% increased Attack Damage", ["Attack"]).

:- end_tests(stats).

:- begin_tests(gems).

test(counts) :-
    aggregate_all(count, gem(_, _, active, _), 697),
    aggregate_all(count, gem(_, _, spirit, _), 56),
    aggregate_all(count, gem(_, _, support, _), 739).
test(gem_tags_are_keywords) :-
    gem_named("Fireball", G),
    gem_tag(G, "AoESkill"), gem_tag(G, "Spell"),
    forall(gem_tag(_, K), keyword(K, _, _)).
test(skill_keywords) :-
    gem_named("Fireball", G), gem_main_skill(G, S),
    skill_keywords(S, ["AoESkill", "ElementalDamage", "Fire", "Hit", "Projectile", "Spell"]).
test(spell_and_hit_per_skill, [nondet]) :-
    gem_named("Burning Effigy", G),
    gem_skill(G, 0, Totem), \+ skill_is(Totem, spell), skill_is(Totem, totem),
    gem_skill(G, 1, Proj), skill_is(Proj, spell), skill_is(Proj, hit),
    once(gem_is(G, spell)).
test(attack_damage_applies_to_attack_hits, [nondet]) :-
    mod_tag(R, "#% increased Attack Damage", "Attack"),
    gem_named("Rolling Slam", G), gem_main_skill(G, S),
    skill_hit_kind(S, attack_hit),
    stat_applies(R, "#% increased Attack Damage", S),
    gem_named("Fireball", F), gem_main_skill(F, FS),
    \+ stat_applies(R, "#% increased Attack Damage", FS).
test(spell_echo) :-
    gem_named("Spell Echo", SE),
    gem_named("Frost Bomb", F), gem_supports(SE, F),
    gem_named("Rolling Slam", RS), \+ gem_supports(SE, RS).
test(level_values) :-
    gem_named("Fireball", G), gem_main_skill(G, S),
    skill_value_at(S, 1, cost(mana), 10),
    skill_value_at(S, 20, cast_time, 1200).
test(build_skills) :-
    plan_build("Sorceress", [asc("Sorceress3"), asc_targets([10561])], B0),
    solve_choices(B0, [], none, B),
    build_skills(B, Sk),
    memberchk(granted(_, "Navira's Fracturing", 1, 10561), Sk).

:- end_tests(gems).

%% ---------------------------------------------------------------- toolkit

knight_ctx(ctx("Duelist", "Duelist2", [])).

:- begin_tests(toolkit_alloc).

test(new) :-
    knight_ctx(C), alloc_new(C, A), A == [39383, 50986].
test(distance_and_avoid) :-
    knight_ctx(C), alloc_new(C, A),
    distance(C, A, 60095, 2, Added), Added == [19198, 60095],
    \+ distance(C, A, 60095, _, _, [avoid([19198])]).
test(distances_unreachable_last) :-
    knight_ctx(C), alloc_new(C, A),
    distances(C, A, [60095, 52006], Ps, [avoid([19198])]),
    Ps = [52006-2, 60095-unreachable].
test(connect_all_is_plan_build) :-
    knight_ctx(C), alloc_new(C, A0),
    connect_all(C, A0, [36189, 1087], A, []),
    plan_build("Duelist", [asc("Duelist2"), asc_targets([36189]), targets([1087])], build(_, _, A, _)).
test(connect_all_unreached) :-
    knight_ctx(C), alloc_new(C, A0),
    connect_all(C, A0, [60095], A, [60095], [avoid([19198])]), A == A0.
test(prune_and_disconnect) :-
    knight_ctx(C), alloc_new(C, A0),
    connect_all(C, A0, [60095, 52006], A, []),
    disconnect(C, A, 60095, [60095, 52006], A1, Removed),
    Removed == [19198, 60095], prune(C, A1, [52006], A1).
test(alloc_dependents) :-
    knight_ctx(C), alloc_new(C, A0),
    connect_all(C, A0, [60095], A, []),
    alloc_dependents(C, A, 19198, [60095]).
test(marginal_reconnects) :-
    knight_ctx(C), alloc_new(C, A0),
    connect_all(C, A0, [60095, 52006], A, []),
    marginal(C, A, [60095, 52006], 52006, 2),
    marginal(C, A, [60095, 52006], 19198, unreachable).
test(reroute_never_worse) :-
    knight_ctx(C), alloc_new(C, A0), Keep = [1087, 52392, 14540],
    connect_all(C, A0, Keep, A, []),
    reroute(C, A, Keep, A1),
    alloc_points(A, P), alloc_points(A1, P1), P1 =< P,
    subset(Keep, A1).
test(reroute_improves_and_avoids) :-
    knight_ctx(C), alloc_new(C, A0),
    Av = [52006, 7040, 15395, 60949, 62406],
    Keep = [19198, 60095, 9085, 33216, 18308, 54990, 49661, 44330, 46696, 4238,
            56910, 11037, 64327, 37244, 33978, 45599, 36808, 22967, 44605, 1352],
    connect_all(C, A0, Keep, A, [], [avoid(Av)]),
    reroute(C, A, Keep, A1, [avoid(Av)]),
    alloc_points(A, P), alloc_points(A1, P1), P1 < P,
    subset(Keep, A1), intersection(A1, Av, []).
test(issues_never_fail) :-
    plan_build("Duelist", [asc("Duelist2"), asc_targets([36189])], build(_, _, A, _)),
    knight_ctx(C),
    alloc_issues(C, A, [], [budget(100, 1)], Is),
    memberchk(missing_choices([36189]), Is),
    memberchk(over_budget(ascendancy, 2, 1), Is),
    alloc_stats(C, A, [], _, [36189]).
test(derived_stats) :-
    derived_stats("Warrior", [47175], [], D),
    memberchk(derived("maximum Life", 30), D).

:- end_tests(toolkit_alloc).

:- begin_tests(toolkit_find).

test(tag_shield_is_not_energy_shield) :-
    find_nodes([kind(notable), tag("Shield")], Ids),
    memberchk(36808, Ids), \+ memberchk(2254, Ids).
test(within_sorted_by_distance) :-
    knight_ctx(C), alloc_new(C, A),
    find_nodes([within(C, A, 3), tree(asc)], Ids),
    Ids = [I|_], node_ascendancy(I, "Duelist2").
test(knight_granted_skills) :-
    find_nodes([tree(asc("Duelist2")), mechanic(grants_skill(_))], [7040, 39210, 52006]).
test(node_info_options) :-
    knight_ctx(C), node_info(C, 52121, Info),
    memberchk(options(Os), Info), length(Os, 2).
test(requires) :-
    knight_ctx(C), requires(C, 60095, [19198]), requires(C, 52121, []).
test(dependents) :-
    knight_ctx(C), dependents(C, 7040, []), dependents(C, 19198, [60095]).
test(bad_filter, [throws(error(domain_error(find_filter, foo), _))]) :-
    find_nodes([foo], _).

:- end_tests(toolkit_find).

:- begin_tests(toolkit_skills).

test(haemorrhage_cannot_bleed) :-
    skill_facts("Haemorrhage", F),
    memberchk(cannot_inflict(bleeding), F), \+ memberchk(inflicts(bleeding), F),
    memberchk(needs_on_target(bleeding), F), memberchk(weapon(sword), F).
test(perforate_bleeds) :-
    skill_facts("Perforate", F), memberchk(inflicts(bleeding), F), memberchk(readied_skill, F).
test(dual_wield_only) :-
    once(skill_facts("Gladiator's Prowess", F)), memberchk(dual_wield_only, F).
test(support_fit) :-
    support_fit("Incision", "Haemorrhage", useless, _),
    support_fit("Incision", "Perforate", ok, _),
    support_fit("Haemocrystals", "Perforate", conflict, _),
    support_fit("Haemocrystals", "Haemorrhage", ok, [needs_other_source(bleeding)]),
    support_fit("Spell Echo", "Rolling Slam", incompatible, _).
test(weapon_conditions) :-
    weapon_conditions("#% increased Area of Effect while wielding a Two Handed Melee Weapon", [hands(two)]),
    weapon_conditions("#% increased maximum Energy Shield", []),
    weapon_conditions("Attack Skills deal #% increased Damage while holding a Shield", [shield]).
test(relevance) :-
    Spec = [loadout([one_hand(sword), shield]), skills(["Haemorrhage"])],
    node_relevance("Duelist", 10048, Spec, R), forall(member(_-V, R), V = wrong_weapon(_)),
    node_relevance("Duelist", 9085, Spec, R2), memberchk(_-needs_source(bleeding), R2),
    node_relevance("Duelist", 9085, [skills(["Perforate"])], R3), forall(member(_-V3, R3), V3 == applies).
test(defensive_scope) :-
    stat_scope(9535, "+#% of Armour also applies to Lightning Damage", []).
test(fix_choice) :-
    plan_build("Duelist", [asc("Duelist2"), asc_targets([52121])], B0),
    solve_choices(B0, [fix(52121, "Crusade of Faith")], none, build(_, _, _, Ch)),
    memberchk(52121-effect(996), Ch).

:- end_tests(toolkit_skills).
