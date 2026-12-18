:- encoding(utf8).
/*  Mécaniques et slots

    Chaque mécanique particulière est un EFFET à part, porté par une référence
    (noeud ou effect(E)) : mechanic(Ref, M). Les règles du build (build.pl) ne
    lisent que les effets actifs.

    Slots : noeuds où le joueur choisit un effet (attributs, variantes, choix multiple).
    Requiert tree.pl (faits) et passives.pl.
*/
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(aggregate)).

%% ================================================================ mécaniques

%  mechanic(?Ref, ?Mécanique)
mechanic(R, free)                 :- flag(R, isFree).
mechanic(R, passive_points(N))    :- granted(R, passive_points, N).
mechanic(R, grants_skill(S))      :- granted_skill(R, S).
mechanic(R, unlocks(Id))          :- unlock_constraint(Id, Ns, _), member(R, Ns).
mechanic(R, enables_attribute_option(Opt)) :-
    stat(R, _, Line), integer(R),
    string_concat("Attribute Passive Skills can instead grant ", Txt, Line),
    attribute_option(Opt, effect(E), _), stat(effect(E), 0, Txt).
mechanic(R, choose_one(Labels))   :-
    integer(R), node(R, _, _), findall(L, slot_option(R, L, _, _), Labels), Labels \== [].
mechanic(R, ascendancy_override(Asc, Id)) :- asc_override(Asc, Id, R).

%% ================================================================ slots (choix)

%  slot_option(?Noeud, ?Option, ?RefEffective, ?Requis)   Requis = none | active(Mécanique)
slot_option(Id, Opt, Ref, Req) :-                       % noeuds d'attribut
    node(Id, attribute, _),
    attribute_option(Opt, Ref, Req).
slot_option(Id, effect(E), effect(E), none) :-          % variantes
    variant(Id, effect(E)).
slot_option(Id, Opt, Opt, none) :-                      % choix multiple (option = noeud)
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

