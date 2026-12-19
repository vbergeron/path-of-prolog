:- encoding(utf8).
/*  Builds: effective references, active effects, points, validity, stats, plan

    A build:  build(Class, Asc, Alloc, Choices)
      Asc      ascendancy Id or none
      Alloc    allocated Ids (main tree + ascendancy)
      Choices  list of Node-Option for each allocated choice node
               (attributes: strength|dexterity|intelligence|damage|defences|cost_efficiency;
                variants: effect(E); multiple choice: Id of the option node)

    Requires passives.pl and mechanics.pl. No weapon sets for now.
*/
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(yall)).
:- use_module(library(aggregate)).
:- use_module(library(pairs)).
:- use_module(library(option)).

%% ================================================================ build

build_ctx(build(Class, Asc, Alloc, _), ctx(Class, Asc, Alloc)).

build_parts(build(_, _, Alloc, _), Main, AscPart) :-
    partition([I]>>node_ascendancy(I, _), Alloc, AscPart, Main).

%  Effective reference of a node: alternative (conditions.pl), then choice;
%  a slot without a choice gives unresolved(Id), which has no effect (never fails)
effective_ref(B, Id, Ref) :-
    B = build(_, _, _, Choices),
    build_ctx(B, Ctx),
    base_ref(Ctx, Id, R0),
    (   is_slot(Id)
    ->  (   memberchk(Id-Opt, Choices)
        ->  once(slot_option(Id, Opt, Ref, _))
        ;   Ref = unresolved(Id)        % no effect until chosen (build_errors: missing_choice)
        )
    ;   Ref = R0
    ).

build_refs(B, Refs) :-
    B = build(_, _, Alloc, _),
    maplist(effective_ref(B), Alloc, Refs).

%  Active effects (a slot's options do not activate themselves)
active(B, M) :-
    build_refs(B, Refs),
    member(R, Refs), mechanic(R, M).
active(build(_, Asc, _, _), ascendancy(Asc)) :- Asc \== none.

%% ---------------------------------------------------------------- points

%  Points spent: main tree and ascendancy separately
build_points(B, MainPts, AscPts) :-
    build_parts(B, Main, AscPart),
    maplist(effective_ref(B), Main, MainRefs),
    pairs_cost(Main, MainRefs, MainPts),
    maplist(effective_ref(B), AscPart, AscRefs),
    pairs_cost(AscPart, AscRefs, AscPts).

pairs_cost(Ids, Refs, P) :- foldl(add_cost, Ids, Refs, 0, P).

add_cost(I, R, A0, A) :- cost(I, C0), ( mechanic(R, free) -> C = 0 ; C = C0 ), A is A0 + C.

%  Budget: base + points granted by active effects
build_budget(B, Base, Budget) :-
    aggregate_all(sum(N), active(B, passive_points(N)), Extra),
    Budget is Base + Extra.

%% ---------------------------------------------------------------- validity

%  valid_build(+B)  ;  valid_build(+B, +BaseMain, +BaseAsc) also checks the budgets
valid_build(B) :- build_errors(B, []).
valid_build(B, BaseMain, BaseAsc) :-
    build_errors(B, []),
    build_points(B, MP, AP), build_budget(B, BaseMain, Budget),
    MP =< Budget, AP =< BaseAsc.

%  build_errors(+B, -Errors): list of problems (empty if valid)
build_errors(B, Errors) :-
    findall(E, build_error(B, E), Errors).

build_error(build(Class, _, _, _), unknown_class(Class)) :- \+ start(Class, _).
build_error(B, main_tree_invalid) :-
    B = build(Class, Asc, _, _),
    build_parts(B, Main, AscPart),
    \+ valid_allocation(ctx(Class, Asc, AscPart), Main).
build_error(B, ascendancy_without_choice) :-
    B = build(_, none, _, _), build_parts(B, _, [_|_]).
build_error(build(Class, Asc, _, _), wrong_ascendancy(Asc)) :-
    Asc \== none, \+ ascendancy(Asc, Class, _).
build_error(B, ascendancy_invalid) :-
    B = build(_, Asc, _, _), Asc \== none,
    build_parts(B, _, AscPart), AscPart \== [],
    asc_graph(Asc, G),
    \+ ( forall(member(I, AscPart), node_ascendancy(I, G)),
         once(asc_start(Asc, S)), memberchk(S, AscPart), connected(S, AscPart) ).
build_error(B, missing_choice(Id)) :-
    B = build(_, _, Alloc, Choices),
    member(Id, Alloc), is_slot(Id), \+ memberchk(Id-_, Choices).
build_error(B, invalid_choice(Id-Opt)) :-
    B = build(_, _, Alloc, Choices),
    member(Id-Opt, Choices),
    \+ ( memberchk(Id, Alloc), slot_option(Id, Opt, _, Req), requirement_met(B, Req) ).

requirement_met(_, none).
requirement_met(B, active(M)) :- once(active(B, M)).

%% ---------------------------------------------------------------- stats

build_summary(B, Lines) :-
    build_refs(B, Refs),
    findall(T-V, ( member(R, Refs), mod(R, V, T),
                   \+ string_concat("Attribute Passive Skills can instead grant", _, T) ),
            Ps),
    keysort(Ps, S), group_pairs_by_key(S, G),
    findall(Sum-T, (member(T-Vs, G), sum_list(Vs, Sum)), Lines).

build_total(B, Template, Sum) :-
    build_refs(B, Refs),
    aggregate_all(sum(V), (member(R, Refs), mod(R, V, Template)), Sum).

attributes_list([strength, dexterity, intelligence]).

attr_label(strength, "Strength").
attr_label(dexterity, "Dexterity").
attr_label(intelligence, "Intelligence").

class_base(Class, Attr, Base) :-
    class(_, Class, S, D, I), !,
    attributes_list(As), once(nth1(K, As, Attr)), nth1(K, [S, D, I], Base).

attr_increase(Refs, Attr, Inc, Less) :-
    attr_label(Attr, L),
    format(string(Spec), "#% increased ~w", [L]),
    aggregate_all(sum(V), (member(R, Refs), ( mod(R, V, Spec) ; mod(R, V, "#% increased Attributes") )), Inc),
    aggregate_all(sum(V), (member(R, Refs), mod(R, V, "#% less Attributes")), Less).

%  Final value (approximation: flat * (1+inc) * (1-less), rounded down, no equipment)
build_attribute(B, Attr, Final) :-
    B = build(Class, _, _, _),
    build_refs(B, Refs),
    class_base(Class, Attr, Base),
    aggregate_all(sum(V), (member(R, Refs), granted(R, Attr, V)), G),
    attr_increase(Refs, Attr, Inc, Less),
    Final is (Base + G) * (100 + Inc) * (100 - Less) // 10000.

build_attributes(B, Vals) :-
    attributes_list(As), maplist(build_attribute(B), As, Vals).

%% ================================================================ planning a build

/*  plan_build(+Class, +Options, -B0)
    Options:
      asc(Asc)            ascendancy (default none)
      asc_targets(Ids)    targets in the ascendancy (default [])
      targets(Ids)        targets in the main tree (default [])
      avoid(Ids)          nodes never used to connect (default [])
    A composition of the toolkit (alloc.pl): alloc_new/2, then connect_all/6,
    ascendancy first (its effects may unlock tree nodes). Fails if a target
    cannot be reached. B0 has no choices yet.
*/
plan_build(Class, Options, build(Class, Asc, Alloc, [])) :-
    option(asc(Asc), Options, none),
    option(asc_targets(AscTargets), Options, []),
    option(targets(MainTargets), Options, []),
    option(avoid(Avoid), Options, []),
    Ctx = ctx(Class, Asc, []),
    alloc_new(Ctx, A0),
    append(AscTargets, MainTargets, Targets),
    connect_all(Ctx, A0, Targets, Alloc, [], [avoid(Avoid)]), !.
