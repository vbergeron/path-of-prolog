:- encoding(utf8).
/*  Solveur CLP(FD) des choix d'un build

    Requiert mechanics.pl et build.pl.
*/
:- use_module(library(clpfd)).
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(yall)).
:- use_module(library(aggregate)).
:- use_module(library(pairs)).

%% ================================================================ CLP(FD)

/*  solve_choices(+B0, +Constraints, +Objective, -B)

    B0           build sans choix (Choix ignorés)
    Constraints  liste de  Qté >= N  |  Qté =< N
    Objective    none | max(Expr) | min(Expr)
    Qté / Expr   str | dex | int                 attributs finaux
                 stat(Gabarit)                   somme d'un mod (ex. "#% increased Damage")
                 count(Option)                   nb de noeuds d'attribut sur une option
                 combinaisons + - * avec entiers
    Les noeuds d'attribut sont interchangeables : on résout un COMPTEUR par option,
    puis on distribue. Les autres slots (variantes, choix multiple) ont chacun
    une variable 1..K reliée aux valeurs par element/3.
    Les stats sont calculées en centièmes (valeurs décimales).
*/
solve_choices(B0, Constraints, Objective, B) :-
    B0 = build(Class, Asc, Alloc, _),
    Bf = build(Class, Asc, Alloc, []),
    partition(is_slot, Alloc, SlotIds, _),
    partition(attribute_slot, SlotIds, AttrIds, OtherIds),
    % refs fixes (hors slots)
    exclude(is_slot, Alloc, FixedIds),
    maplist(effective_ref(Bf), FixedIds, FixedRefs),
    % options d'attribut autorisées (l'activation dépend des refs fixes)
    length(AttrIds, NA),
    findall(O, ( AttrIds = [A0|_], slot_option(A0, O, _, Req),
                 fixed_requirement(Bf, FixedRefs, Req) ), Os0),
    sort(Os0, AttrOpts),
    pairs_keys_values(Counts, AttrOpts, Ns),
    Ns ins 0..NA, sum(Ns, #=, NA),
    % autres slots
    maplist(other_slot(Bf, FixedRefs), OtherIds, Slots),
    pairs_values(Slots, Vs0), maplist([V-_, V]>>true, Vs0, SVars),
    M = model(Class, FixedRefs, Counts, Slots),
    maplist(post_constraint(M), Constraints),
    objective(Objective, M, LabOpts),
    append(Ns, SVars, All),
    labeling(LabOpts, All), !,
    distribute(AttrIds, Counts, AChoices),
    maplist([Id-(V-Opts), Id-O]>>nth1(V, Opts, O), Slots, OChoices),
    append(AChoices, OChoices, Choices),
    B = build(Class, Asc, Alloc, Choices).

fixed_requirement(_, _, none).
fixed_requirement(_, Refs, active(Mech)) :- member(R, Refs), mechanic(R, Mech), !.

other_slot(Bf, FixedRefs, Id, Id-(V-Opts)) :-
    findall(O, ( slot_option(Id, O, _, Req), fixed_requirement(Bf, FixedRefs, Req) ), Opts),
    length(Opts, K), K > 0,
    V in 1..K.

post_constraint(M, Q >= N) :- !, qty(M, Q, X), scale_for(Q, N, S), X #>= S.
post_constraint(M, Q =< N) :- !, qty(M, Q, X), scale_for(Q, N, S), X #=< S.

scale_for(Q, N, S) :- ( Q = stat(_) -> S is round(N * 100) ; S = N ).

objective(none, _, [ff]).
objective(max(E), M, [max(X), ff]) :- qty(M, E, X).
objective(min(E), M, [min(X), ff]) :- qty(M, E, X).

%  qty(+Modèle, +Expr, -VarCLP)
qty(_, N, N) :- integer(N), !.
qty(M, A + B, X) :- !, qty(M, A, XA), qty(M, B, XB), X #= XA + XB.
qty(M, A - B, X) :- !, qty(M, A, XA), qty(M, B, XB), X #= XA - XB.
qty(M, A * B, X) :- !, qty(M, A, XA), qty(M, B, XB), X #= XA * XB.
qty(M, count(O), X) :- !, M = model(_, _, Counts, _), ( memberchk(O-X, Counts) -> true ; X = 0 ).
qty(M, stat(T), X) :- !, linear(M, stat_value(T), X).
qty(M, A, X) :-
    memberchk(A-Attr, [str-strength, dex-dexterity, int-intelligence]), !,
    M = model(Class, FixedRefs, _, _),
    class_base(Class, Attr, Base),
    linear(M, granted_value(Attr), Flat),
    attr_increase(FixedRefs, Attr, Inc, Less),
    X #= (Base + Flat) * (100 + Inc) * (100 - Less) // 10000.

stat_value(T, R, V) :- aggregate_all(sum(X), mod(R, X, T), S), V is round(S * 100).
granted_value(Attr, R, V) :- ( granted(R, Attr, V) -> true ; V = 0 ).

%  Somme linéaire d'une valeur par ref : fixes + compteurs + slots
linear(model(_, FixedRefs, Counts, Slots), Val, X) :-
    foldl(add_fixed(Val), FixedRefs, 0, Fixed),
    foldl(add_count(Val), Counts, Fixed, E1),
    foldl(add_slot(Val), Slots, E1, Expr),
    X #= Expr.

%  (prédicats auxiliaires plutôt que des lambdas : les variables CLP doivent être partagées)
add_fixed(Val, R, A0, A) :- call(Val, R, V), A is A0 + V.

add_count(Val, O-N, E0, E) :-
    once(slot_option(_, O, Ref, _)), call(Val, Ref, V),
    ( V =:= 0 -> E = E0 ; E = E0 + N*V ).

add_slot(Val, Id-(V-Opts), E0, E) :-
    maplist(option_value(Val, Id), Opts, Ws),
    (   forall(member(W, Ws), W =:= 0) -> E = E0
    ;   element(V, Ws, Y), E = E0 + Y
    ).

option_value(Val, Id, O, W) :- once(slot_option(Id, O, Ref, _)), call(Val, Ref, W).

distribute([], _, []) :- !.
distribute(Ids, [_-0|Cs], Ch) :- !, distribute(Ids, Cs, Ch).
distribute([I|Is], [O-N|Cs], [I-O|Ch]) :- N1 is N - 1, distribute(Is, [O-N1|Cs], Ch).

