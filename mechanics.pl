:- encoding(utf8).
/*  CONTENT: alternatives, mechanics and slots

    Each special mechanic is a separate EFFECT, carried by a reference
    (node or effect(E)): mechanic(Ref, M). The build rules (build.pl) only
    read active effects.

    Slots: nodes where the player picks an effect (attributes, variants, multiple choice).
    Requires tree.pl (facts) and passives.pl.
*/
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(aggregate)).

%% ================================================================ alternatives

%  CONTENT replaced under a condition (conditions.pl); the graph is unchanged.
%  alternative(?Id, ?Ref, ?Cond): node Id gives Ref instead of its own effect
%  when Cond holds. Most specific first: ascendancy, then class.
alternative(Id, Ref, ascendancy(A)) :- asc_override(A, Id, Ref).
alternative(Id, Ref, class(C))      :- class_override(C, Id, Ref).

%  base_ref(+Ctx, +Id, -Ref): what node Id gives in the context
base_ref(Ctx, Id, Ref) :-
    (   alternative(Id, R, C), holds(Ctx, C) -> Ref = R ; Ref = Id ).

%% ================================================================ mechanics

%  mechanic(?Ref, ?Mechanic)
mechanic(R, free)                 :- flag(R, isFree).
mechanic(R, passive_points(N))    :- granted(R, passive_points, N).
mechanic(R, grants_skill(S))      :- granted_skill(R, S).
mechanic(R, unlocks(Id))          :- gate(Id, C), cond_allocated(C, R).
mechanic(R, enables_attribute_option(Opt)) :-
    stat(R, _, Line), integer(R),
    string_concat("Attribute Passive Skills can instead grant ", Txt, Line),
    attribute_option(Opt, effect(E), _), stat(effect(E), 0, Txt).
mechanic(R, choose_one(Labels))   :-
    integer(R), node(R, _, _), findall(L, slot_option(R, L, _, _), Labels), Labels \== [].
mechanic(R, replaces(Id, Cond))   :- alternative(Id, R, Cond).

%% ================================================================ slots (choices)

%  slot_option(?Node, ?Option, ?EffectiveRef, ?Required)   Required = none | active(Mechanic)
slot_option(Id, Opt, Ref, Req) :-                       % attribute nodes
    node(Id, attribute, _),
    attribute_option(Opt, Ref, Req).
slot_option(Id, effect(E), effect(E), none) :-          % variants
    variant(Id, effect(E)).
slot_option(Id, Opt, Opt, none) :-                      % multiple choice (option = node)
    choice(Id, Opt).

attribute_option(Opt, effect(E), Req) :-
    effect(E, SId, _),
    (   string_concat("generic_attribute_", _, SId)
    ->  granted(effect(E), Opt, _),
        memberchk(Opt, [strength, dexterity, intelligence]),
        Req = none
    ;   string_concat("pathfinder_alternate_generic_attribute_", Rest, SId)
    ->  atom_string(Opt, Rest),
        Req = active(enables_attribute_option(Opt))
    ).

is_slot(Id) :- once(slot_option(Id, _, _, _)).
attribute_slot(Id) :- node(Id, attribute, _).

option_label(Opt, Label) :-
    (   atom(Opt) -> Label = Opt
    ;   Opt = effect(E), effect(E, _, N), N \== "" -> Label = N
    ;   Opt = effect(_), stat(Opt, 0, T) -> Label = T
    ;   integer(Opt), node(Opt, _, N) -> Label = N
    ;   term_string(Opt, Label)
    ).

