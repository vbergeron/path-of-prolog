:- encoding(utf8).
/*  Toolkit, lot 3: skill facts, support fit, loadout, relevance of stats

    Facts are read from the skill types and from the texts of the gem
    (description, every skill set at level 20): what a skill does, inflicts,
    cannot inflict, needs on its target. The texts are parsed with simple
    patterns: a fact says where it comes from only through its kind, so check
    a surprising one with skill_texts_at/4.

      skill_facts(X, Facts)              X: gem Id, skill Id or gem name
      support_facts(Sup, Facts)          Sup: support gem Id or name
      support_fit(Sup, X, Verdict, Reasons)
                                         Verdict: ok | conflict | useless | incompatible
      weapon_conditions(Text, Conds)     hands(one|two), dual, shield, buckler, focus,
                                         class(sword|mace|...) mentioned by a stat line
      stat_relevance(Ref, Template, Spec, Verdict)
      node_relevance(Ctx, Id, Spec, Report)          [Template-Verdict]
      alloc_relevance(Ctx, Alloc, Choices, Spec, Lines)   [Verdict-Sum-Template]
      wasted_nodes(Ctx, Alloc, Choices, Spec, Ids)   nodes none of whose lines apply

    Spec: [loadout(Items), skills(Xs)], both optional.
      Items: one_hand(Class), two_hand(Class), shield, buckler, focus, unarmed
             e.g. [one_hand(sword), shield], [one_hand(sword), one_hand(sword)]
      Xs: the build's skills (gem Ids, skill Ids or gem names)
    Skill facts from texts: inflicts(A), cannot_inflict(A), scales(A) ("... you
    inflict"), needs_on_target(A), ruptures(bleeding), aggravates(bleeding).
    Verdict of a stat line: applies | wrong_weapon(Conds) | needs_source(Ailment)
      (no skill of Spec inflicts it) | not_for_skills(Scope) (scope of no skill).
*/
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(pairs)).

%% ================================================================ resolving

%  resolve_skill(+X, -Gem, -Skill): gem Id, skill Id or gem name
resolve_skill(X, G, S) :- gem(X, _, _, _), !, G = X, gem_main_skill(G, S).
resolve_skill(X, G, S) :- skill(X, _, _), !, S = X, ( gem_skill(G0, _, S) -> G = G0 ; G = none ).
resolve_skill(X, G, S) :-
    (   gem_named(X, G), \+ gem(G, _, support, _), released(G) -> true
    ;   gem_named(X, G)
    ), !,
    gem_main_skill(G, S).
resolve_skill(X, _, _) :- throw(error(existence_error(skill_or_gem, X), context(resolve_skill/3, _))).

resolve_support(X, G) :- gem(X, _, support, _), !, G = X.
resolve_support(X, G) :- gem_named(X, G), gem(G, _, support, _), !.
resolve_support(X, _) :- throw(error(existence_error(support_gem, X), context(resolve_support/2, _))).

%% ================================================================ skill facts

type_fact("Attack", attack).
type_fact("Spell", spell).
type_fact("Melee", melee).
type_fact("Strike", strike).
type_fact("Slam", slam).
type_fact("Projectile", projectile).
type_fact("Area", area).
type_fact("DualWieldOnly", dual_wield_only).
type_fact("RequiresBothHands", requires_both_hands).
type_fact("RequiresOffHandNotWeapon", requires_offhand_not_weapon).
type_fact("ShieldSkill", shield_skill).
type_fact("NonWeaponAttack", non_weapon_attack).
type_fact("ActiveBlock", active_block).
type_fact("EntersReadiedStance", enters_ready_stance).
type_fact("ReadiedSkill", readied_skill).
type_fact("PerformsFinalStrike", final_strike).
type_fact("SkillConsumesParried", consumes(parried)).
type_fact("SkillConsumesFrenzyChargesOnUse", consumes(frenzy_charge)).
type_fact("RequiresCharges", requires(charges)).
type_fact("GeneratesCharges", generates(charges)).
type_fact("HasUsageCondition", usage_condition).
type_fact("CanGainGlory", glory).
type_fact("Channel", channelling).
type_fact("Travel", travel).
type_fact("Cooldown", cooldown).
type_fact("Triggered", triggered).
type_fact("Sustained", sustained).
type_fact("CreatesMinion", minion).
type_fact("SummonsTotem", totem).
type_fact("Persistent", persistent).
type_fact("Banner", banner).
type_fact("Warcry", warcry).
type_fact("CreatesSandDisk", creates(sand_disk)).
type_fact("Physical", damage(physical)).
type_fact("Fire", damage(fire)).
type_fact("Cold", damage(cold)).
type_fact("Lightning", damage(lightning)).
type_fact("Chaos", damage(chaos)).

weapon_tag("Sword", sword).
weapon_tag("Mace", mace).
weapon_tag("Axe", axe).
weapon_tag("Spear", spear).
weapon_tag("Quarterstaff", quarterstaff).
weapon_tag("Dagger", dagger).
weapon_tag("Claw", claw).
weapon_tag("Flail", flail).
weapon_tag("Bow", bow).
weapon_tag("Crossbow", crossbow).

%  Ailments and other debuffs, by the stem found in the texts (lower case)
ailment("bleed", bleeding).
ailment("poison", poison).
ailment("ignite", ignite).
ailment("shock", shock).
ailment("freez", freeze).
ailment("frozen", freeze).
ailment("chill", chill).
ailment("electrocut", electrocute).
ailment("maim", maim).
ailment("blind", blind).
ailment("impal", impale).
ailment("daze", daze).

skill_facts(X, Facts) :-
    resolve_skill(X, G, S),
    findall(F, ( skill_type(S, T), type_fact(T, F) ), F1),
    findall(weapon(W), ( G \== none, ( gem_tag(G, Tg) ; gem_crafting_type(G, Tg) ), weapon_tag(Tg, W) ), F2),
    findall(weights(St, Dx, In), ( G \== none, gem_weights(G, St, Dx, In) ), F3),
    skill_lines(S, Lines),
    findall(F, ( member(L, Lines), line_fact(skill, L, F) ), F4),
    append([F1, F2, F3, F4], All0), sort(All0, All1),
    exclude(overridden(All1), All1, Facts).

%  A skill that cannot inflict an ailment does not inflict it
overridden(All, inflicts(A)) :- memberchk(cannot_inflict(A), All).

skill_lines(S, Lines) :-
    ( skill(S, _, D), D \== "" -> L0 = [D] ; L0 = [] ),
    findall(T, ( skill_set(S, Set, _), skill_texts_at(S, Set, 20, Ts), member(T, Ts) ), L1),
    append(L0, L1, Lines).

support_lines(G, Lines) :-
    ( gem_prop(G, support_text, D) -> L0 = [D] ; L0 = [] ),
    findall(T, ( gem_skill(G, _, S), skill_set(S, Set, _), skill_texts_at(S, Set, 20, Ts), member(T, Ts) ), L1),
    append(L0, L1, Lines).

has(L, Sub) :- sub_string(L, _, _, _, Sub), !.

%  line_fact(+Kind, +Line, -Fact): Kind skill | support
line_fact(Kind, Line, F) :-
    string_lower(Line, L),
    line_fact_(Kind, L, F).

line_fact_(Kind, L, F) :-
    ailment(W, A), has(L, W),
    (   ( has(L, "cannot inflict") ; has(L, "prevent") )
    ->  ( Kind == support -> F = removes(inflict(A)) ; F = cannot_inflict(A) )
    ;   Kind == support, ( has(L, "inflict") ; has(L, "magnitude") ; has(L, "duration") ; has(L, "chance to") )
    ->  F = boosts(inflict(A))
    ;   Kind == skill, has(L, "you inflict")
    ->  F = scales(A)                       % improves the ailment, does not inflict it
    ;   Kind == skill, inflicts_pattern(L, W)
    ->  F = inflicts(A)
    ;   ( has(L, " target") ; has(L, "against ") ; has(L, " enemies") ; has(L, " enemy") )
    ->  F = needs_on_target(A)
    ).
line_fact_(support, L, boosts(inflict(bleeding))) :- has(L, "incision").
line_fact_(_, L, ruptures(bleeding)) :- has(L, "rupture").
line_fact_(_, L, aggravates(bleeding)) :- has(L, "aggravat").
line_fact_(skill, L, usage_condition) :- has(L, "cannot be used until").
line_fact_(support, L, adds(usage_condition)) :- has(L, "cannot be used until").
line_fact_(support, L, needs(block)) :- has(L, "cannot be used until"), has(L, "block").
line_fact_(support, L, excludes(usage_condition)) :- has(L, "cannot support skills which already have a usage condition").
line_fact_(support, L, consumes(life_flask_charges)) :- has(L, "consume"), has(L, "life flask").
line_fact_(support, L, consumes(frenzy_charge)) :- has(L, "consume"), has(L, "frenzy charge").
line_fact_(_, L, grants(ancestral_boost)) :- has(L, "ancestrally boosted").

inflicts_pattern(L, W) :-
    (   has(L, "inflict")
    ;   string_concat(W, "ing hits", P), has(L, P)          % "shocking hits"
    ;   string_concat(W, " enemies on hit", P), has(L, P)   % "blind enemies on hit"
    ;   string_concat(W, " on hit", P), has(L, P)
    ), !.

support_facts(X, Facts) :-
    resolve_support(X, G),
    support_lines(G, Lines),
    findall(F, ( member(L, Lines), line_fact(support, L, F) ), F0),
    findall(weights(St, Dx, In), gem_weights(G, St, Dx, In), F1),
    append(F0, F1, F2), sort(F2, Facts).

/*  support_fit(+Sup, +X, -Verdict, -Reasons)
    incompatible: the types do not allow it (gem_supports/2), or a usage
      condition clashes;
    useless: it improves an ailment the skill cannot inflict;
    conflict: it prevents an ailment the skill inflicts;
    ok otherwise. Reasons also hold notes: needs_other_source(A) (it pays off
    an ailment the skill does not inflict), needs_chance_to_inflict(A).
*/
support_fit(Sup, X, Verdict, Reasons) :-
    resolve_support(Sup, SG),
    resolve_skill(X, G, S),
    support_facts(SG, SF), skill_facts(X, TF),
    findall(R, fit_reason(SG, G, S, SF, TF, R), Rs0), sort(Rs0, Reasons),
    (   memberchk(incompatible(_), Reasons) -> Verdict = incompatible
    ;   memberchk(useless(_), Reasons) -> Verdict = useless
    ;   memberchk(conflict(_), Reasons) -> Verdict = conflict
    ;   Verdict = ok
    ).

fit_reason(SG, G, S, _, _, incompatible(skill_types)) :-
    gem_main_skill(SG, Sup),
    \+ ( G \== none -> gem_supports(SG, G) ; supports(Sup, S) ).
fit_reason(_, _, _, SF, TF, incompatible(usage_condition)) :-
    memberchk(usage_condition, TF),
    ( memberchk(adds(usage_condition), SF) ; memberchk(excludes(usage_condition), SF) ).
fit_reason(_, _, _, SF, TF, useless(cannot_inflict(A))) :-
    member(boosts(inflict(A)), SF), memberchk(cannot_inflict(A), TF).
fit_reason(_, _, _, SF, TF, needs_chance_to_inflict(A)) :-
    member(boosts(inflict(A)), SF),
    \+ memberchk(cannot_inflict(A), TF), \+ memberchk(inflicts(A), TF),
    \+ memberchk(removes(inflict(A)), SF).
fit_reason(_, _, _, SF, TF, conflict(removes_inflict(A))) :-
    member(removes(inflict(A)), SF), memberchk(inflicts(A), TF).
fit_reason(_, _, _, SF, TF, needs_other_source(A)) :-
    member(needs_on_target(A), SF), \+ memberchk(inflicts(A), TF).

%% ================================================================ loadout

weapon_word("Sword", sword). weapon_word("Swords", sword).
weapon_word("Mace", mace). weapon_word("Maces", mace).
weapon_word("Axe", axe). weapon_word("Axes", axe).
weapon_word("Spear", spear). weapon_word("Spears", spear).
weapon_word("Dagger", dagger). weapon_word("Daggers", dagger).
weapon_word("Claw", claw). weapon_word("Claws", claw).
weapon_word("Flail", flail). weapon_word("Flails", flail).
weapon_word("Quarterstaff", quarterstaff). weapon_word("Quarterstaves", quarterstaff).
weapon_word("Bow", bow). weapon_word("Bows", bow).
weapon_word("Crossbow", crossbow). weapon_word("Crossbows", crossbow).
weapon_word("Wand", wand). weapon_word("Wands", wand).
weapon_word("Sceptre", sceptre). weapon_word("Sceptres", sceptre).
weapon_word("Staff", staff). weapon_word("Staves", staff).
weapon_word("Talisman", talisman). weapon_word("Talismans", talisman).
weapon_word("Unarmed", unarmed).

/*  weapon_conditions(+Text, -Conds): the equipment a stat line asks for.
    Several weapon classes in one line are alternatives (any of them).
*/
weapon_conditions(Text, Conds) :-
    split_string(Text, " ,.:;()", "", Ws),
    findall(C, word_condition(Text, Ws, C), Cs0),
    sort(Cs0, Conds).

word_condition(Text, _, hands(two)) :- ( has(Text, "Two Handed") ; has(Text, "Two-Handed") ).
word_condition(Text, _, hands(one)) :- ( has(Text, "One Handed") ; has(Text, "One-Handed") ).
word_condition(Text, _, dual) :- has(Text, "Dual Wield").
word_condition(_, Ws, shield) :-
    nextto(Prev, W, Ws), memberchk(W, ["Shield", "Shields"]), Prev \== "Energy".
word_condition(_, [W|_], shield) :- memberchk(W, ["Shield", "Shields"]).
word_condition(_, Ws, buckler) :- ( memberchk("Buckler", Ws) ; memberchk("Bucklers", Ws) ).
word_condition(_, Ws, focus) :- memberchk("Focus", Ws).
word_condition(_, Ws, class(C)) :- member(W, Ws), weapon_word(W, C).

cond_ok(L, hands(two)) :- memberchk(two_hand(_), L).
cond_ok(L, hands(one)) :- memberchk(one_hand(_), L).
cond_ok(L, dual) :- findall(x, member(one_hand(_), L), [_, _|_]).
cond_ok(L, shield) :- ( memberchk(shield, L) ; memberchk(buckler, L) ).
cond_ok(L, buckler) :- memberchk(buckler, L).
cond_ok(L, focus) :- memberchk(focus, L).
cond_ok(L, class(unarmed)) :- ( memberchk(unarmed, L) ; L == [] ).
cond_ok(L, class(C)) :- member(H, L), ( H = one_hand(C) ; H = two_hand(C) ; H == C ), !.

%  Conditions not met; the weapon classes count as one alternative
unmet_conditions(L, Conds, Unmet) :-
    partition([C]>>(C = class(_)), Conds, Classes, Others),
    exclude(cond_ok(L), Others, U1),
    (   Classes == [] -> U2 = []
    ;   include(cond_ok(L), Classes, [_|_]) -> U2 = []
    ;   U2 = Classes
    ),
    append(U1, U2, Unmet).

%% ================================================================ relevance

spec_skills(Spec, Skills) :-
    (   memberchk(skills(Xs), Spec)
    ->  findall(S-F, ( member(X, Xs), resolve_skill(X, _, S), skill_facts(S, F) ), Skills)
    ;   Skills = none
    ).

/*  stat_relevance(+Ref, +Template, +Spec, -Verdict)
    Template is the mod/3 template (or any stat text). Checks, in order:
    weapon (loadout), ailment source (skills), skill scope (skills).
*/
stat_relevance(Ref, Template, Spec, Verdict) :-
    spec_skills(Spec, Skills),
    stat_relevance_(Ref, Template, Spec, Skills, Verdict).

stat_relevance_(Ref, T, Spec, Skills, Verdict) :-
    (   memberchk(loadout(L), Spec),
        weapon_conditions(T, Conds), unmet_conditions(L, Conds, Unmet), Unmet \== []
    ->  Verdict = wrong_weapon(Unmet)
    ;   Skills \== none, ailment_need(T, A),
        \+ ( member(_-F, Skills), memberchk(inflicts(A), F) )
    ->  Verdict = needs_source(A)
    ;   Skills \== none, stat_scope(Ref, T, Scope), Scope \== [],
        \+ ( member(S-_, Skills), stat_applies(Ref, T, S) )
    ->  Verdict = not_for_skills(Scope)
    ;   Verdict = applies
    ).

%  The line pays off an ailment you inflict (and is not itself a source)
ailment_need(T, A) :-
    string_lower(T, L),
    ailment(W, A), has(L, W),
    \+ has(L, " on you"), \+ has(L, "you are"), \+ has(L, "taken"), \+ has(L, "inflicted on you"),
    \+ ( has(L, "chance to"), ( string_concat("chance to inflict ", W, P1), has(L, P1)
                              ; string_concat("chance to ", W, P2), has(L, P2) ) ), !.

node_relevance(Ctx, Id, Spec, Report) :-
    spec_skills(Spec, Skills),
    tk_ref(Ctx, Id, R),
    findall(T-V, ( mod(R, _, T), stat_relevance_(R, T, Spec, Skills, V) ), Report).

alloc_relevance(Ctx, Alloc, Choices, Spec, Lines) :-
    spec_skills(Spec, Skills),
    alloc_build(Ctx, Alloc, Choices, B),
    build_refs(B, Refs),
    findall(T-(V-X),
            ( member(R, Refs), mod(R, X, T),
              \+ string_concat("Attribute Passive Skills can instead grant", _, T),
              stat_relevance_(R, T, Spec, Skills, V) ),
            Ps0),
    keysort(Ps0, Ps), group_pairs_by_key(Ps, G),
    findall(V-Sum-T, ( member(T-VXs, G), VXs = [V-_|_],
                       findall(X, member(_-X, VXs), Xs), sum_list(Xs, Sum) ), Lines0),
    msort(Lines0, Lines).

/*  wasted_nodes(+Ctx, +Alloc, +Choices, +Spec, -Ids): allocated nodes with
    stat lines, none of which applies (attribute nodes, starts and nodes
    without lines are left out).
*/
wasted_nodes(Ctx, Alloc, Choices, Spec, Ids) :-
    spec_skills(Spec, Skills),
    alloc_build(Ctx, Alloc, Choices, B),
    findall(I,
            ( member(I, Alloc), \+ node(I, attribute, _),
              effective_ref(B, I, R),
              findall(V, ( mod(R, _, T), stat_relevance_(R, T, Spec, Skills, V) ), Vs),
              Vs \== [], \+ memberchk(applies, Vs) ),
            Ids).
