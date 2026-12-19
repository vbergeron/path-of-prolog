:- encoding(utf8).
/*  CLP(FD) solver for a build's choices

    Requires mechanics.pl and build.pl.
*/
:- use_module(library(clpfd)).
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(yall)).
:- use_module(library(aggregate)).
:- use_module(library(pairs)).

%% ================================================================ CLP(FD)

/*  solve_choices(+B0, +Constraints, +Objective, -B)

    B0           build without choices (Choices ignored)
    Constraints  list of  Qty >= N  |  Qty =< N  |  fix(Id, Option)
                 (Option: an option term or its label, e.g. "Crusade of Faith")
    Objective    none | max(Expr) | min(Expr)
    Qty / Expr   str | dex | int                 final attributes
                 stat(Template)                  sum of a mod (e.g. "#% increased Damage")
                 count(Option)                   number of attribute nodes on an option
                 combinations + - * with integers
    Attribute nodes are interchangeable: we solve one COUNTER per option,
    then distribute. The other slots (variants, multiple choice) each have
    a variable 1..K tied to the values with element/3.
    Stats are computed in hundredths (decimal values).
*/
solve_choices(B0, Constraints, Objective, B) :-
    B0 = build(Class, Asc, Alloc, _),
    Bf = build(Class, Asc, Alloc, []),
    partition(is_slot, Alloc, SlotIds, _),
    partition(attribute_slot, SlotIds, AttrIds, OtherIds),
    % fixed refs (outside slots)
    exclude(is_slot, Alloc, FixedIds),
    maplist(effective_ref(Bf), FixedIds, FixedRefs),
    % allowed attribute options (activation depends on the fixed refs)
    length(AttrIds, NA),
    findall(O, ( AttrIds = [A0|_], slot_option(A0, O, _, Req),
                 fixed_requirement(Bf, FixedRefs, Req) ), Os0),
    sort(Os0, AttrOpts),
    pairs_keys_values(Counts, AttrOpts, Ns),
    Ns ins 0..NA, sum(Ns, #=, NA),
    % other slots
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

post_constraint(M, fix(Id, Opt)) :- !, fix_choice(M, Id, Opt).
post_constraint(M, Q >= N) :- !, qty(M, Q, X), scale_for(Q, N, S), X #>= S.
post_constraint(M, Q =< N) :- !, qty(M, Q, X), scale_for(Q, N, S), X #=< S.

%  fix(Id, Opt): the slot Id takes the option Opt (option term or its label)
fix_choice(model(_, _, _, Slots), Id, Opt) :-
    (   memberchk(Id-(V-Opts), Slots)
    ->  (   nth1(K, Opts, O), ( O == Opt ; option_label(O, L), L == Opt )
        ->  V #= K
        ;   throw(error(domain_error(option_of(Id), Opt), context(solve_choices/4, _)))
        )
    ;   attribute_slot(Id)
    ->  throw(error(domain_error(non_attribute_slot, Id),
                    context(solve_choices/4, 'attribute nodes are interchangeable: use count(Option) >= N')))
    ;   throw(error(existence_error(choice_slot, Id), context(solve_choices/4, _)))
    ).

scale_for(Q, N, S) :- ( Q = stat(_) -> S is round(N * 100) ; S = N ).

objective(none, _, [ff]).
objective(max(E), M, [max(X), ff]) :- qty(M, E, X).
objective(min(E), M, [min(X), ff]) :- qty(M, E, X).

%  qty(+Model, +Expr, -ClpVar)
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

%  Linear sum of a per-ref value: fixed + counters + slots
linear(model(_, FixedRefs, Counts, Slots), Val, X) :-
    foldl(add_fixed(Val), FixedRefs, 0, Fixed),
    foldl(add_count(Val), Counts, Fixed, E1),
    foldl(add_slot(Val), Slots, E1, Expr),
    X #= Expr.

%  (helper predicates rather than lambdas: the CLP variables must be shared)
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

