:- encoding(utf8).
/*  Builds : références effectives, effets actifs, points, validité, stats, plan

    Un build :  build(Classe, Asc, Alloc, Choix)
      Asc    Id d'ascendance ou none
      Alloc  Ids alloués (arbre principal + ascendance)
      Choix  liste Noeud-Option pour chaque noeud à choix alloué
             (attributs : strength|dexterity|intelligence|damage|defences|cost_efficiency ;
              variantes : effect(E) ; choix multiple : Id du noeud option)

    Requiert passives.pl et mechanics.pl. Pas de sets d'armes pour l'instant.
*/
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(yall)).
:- use_module(library(aggregate)).
:- use_module(library(pairs)).
:- use_module(library(option)).

%% ================================================================ build

build_parts(build(_, _, Alloc, _), Main, AscPart) :-
    partition([I]>>node_ascendancy(I, _), Alloc, AscPart, Main).

%  Référence effective d'un noeud : remplacement d'ascendance, puis choix
effective_ref(build(_, Asc, _, Choices), Id, Ref) :-
    ( asc_override(Asc, Id, R0) -> true ; R0 = Id ),
    (   is_slot(Id)
    ->  memberchk(Id-Opt, Choices), once(slot_option(Id, Opt, Ref, _))
    ;   Ref = R0
    ).

build_refs(B, Refs) :-
    B = build(_, _, Alloc, _),
    maplist(effective_ref(B), Alloc, Refs).

%  Effets actifs (les options d'un slot ne s'activent pas elles-mêmes)
active(B, M) :-
    build_refs(B, Refs),
    member(R, Refs), mechanic(R, M).
active(build(_, Asc, _, _), ascendancy(Asc)) :- Asc \== none.

%% ---------------------------------------------------------------- points

%  Points dépensés : arbre principal et ascendance séparés
build_points(B, MainPts, AscPts) :-
    build_parts(B, Main, AscPart),
    maplist(effective_ref(B), Main, MainRefs),
    pairs_cost(Main, MainRefs, MainPts),
    maplist(effective_ref(B), AscPart, AscRefs),
    pairs_cost(AscPart, AscRefs, AscPts).

pairs_cost(Ids, Refs, P) :- foldl(add_cost, Ids, Refs, 0, P).

add_cost(I, R, A0, A) :- cost(I, C0), ( mechanic(R, free) -> C = 0 ; C = C0 ), A is A0 + C.

%  Budget : base + points accordés par les effets actifs
build_budget(B, Base, Budget) :-
    aggregate_all(sum(N), active(B, passive_points(N)), Extra),
    Budget is Base + Extra.

%% ---------------------------------------------------------------- validité

%  valid_build(+B)  ;  valid_build(+B, +BaseMain, +BaseAsc) vérifie aussi les budgets
valid_build(B) :- build_errors(B, []).
valid_build(B, BaseMain, BaseAsc) :-
    build_errors(B, []),
    build_points(B, MP, AP), build_budget(B, BaseMain, Budget),
    MP =< Budget, AP =< BaseAsc.

%  build_errors(+B, -Erreurs) : liste des problèmes (vide si valide)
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

%  Valeur finale (approximation : flat * (1+inc) * (1-less), arrondi bas, sans équipement)
build_attribute(B, Attr, Final) :-
    B = build(Class, _, _, _),
    build_refs(B, Refs),
    class_base(Class, Attr, Base),
    aggregate_all(sum(V), (member(R, Refs), granted(R, Attr, V)), G),
    attr_increase(Refs, Attr, Inc, Less),
    Final is (Base + G) * (100 + Inc) * (100 - Less) // 10000.

build_attributes(B, Vals) :-
    attributes_list(As), maplist(build_attribute(B), As, Vals).

%% ================================================================ plan d'un build

/*  plan_build(+Classe, +Options, -B0)
    Options :
      asc(Asc)            ascendance (défaut none)
      asc_targets(Ids)    cibles dans l'ascendance (défaut [])
      targets(Ids)        cibles dans l'arbre principal (défaut [])
    L'ascendance est planifiée d'abord (ses effets peuvent déverrouiller des
    noeuds de l'arbre), puis l'arbre dans ce contexte. B0 n'a pas encore de choix.
*/
plan_build(Class, Options, build(Class, Asc, Alloc, [])) :-
    option(asc(Asc), Options, none),
    option(asc_targets(AscTargets), Options, []),
    option(targets(MainTargets), Options, []),
    plan_build_(Class, Asc, AscTargets, MainTargets, Alloc), !.

plan_build_(Class, Asc, AscTargets, MainTargets, Alloc) :-
    (   Asc == none
    ->  AscAlloc = []
    ;   asc_start(Asc, S),
        plan_from(ctx(Class, Asc, []), [S], AscTargets, AscAlloc, _)
    ),
    plan(ctx(Class, Asc, AscAlloc), MainTargets, MainAlloc, _),
    append(MainAlloc, AscAlloc, Alloc0), sort(Alloc0, Alloc).
