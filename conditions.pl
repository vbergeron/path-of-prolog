:- encoding(utf8).
/*  Conditional parts of the tree

    Two generic rules, both guarded by a condition Cond on the context
    (passives.pl: a Class or ctx(Class, Asc, Allocated)):

      gate(Id, Cond)           node Id can only be traversed when Cond holds
                               (other classes' starts, The Unseen Path's hidden nodes)
      alternative(Id, Ref, Cond)
                               node Id has the effect Ref instead of its own when
                               Cond holds (class overrides of the shared start
                               area, Abyssal Lich overrides)

    Conditions:
      true | class(C) | ascendancy(A) | allocated(Id)
      all([C1, ...]) | any([C1, ...]) | not(C)

    New kinds of locked branches are added as clauses of gate/2 or
    alternative/3: the rest of the model (paths, validity, effective
    references) only goes through holds/2.
*/
:- use_module(library(lists)).
:- use_module(library(apply)).

%% ================================================================ rules

%  Class start: only for the classes that start there
gate(Id, any(Cs)) :-
    node(Id, start, _),
    findall(class(C), start(C, Id), Cs).
%  unlockConstraint: allocated nodes, optionally within an ascendancy
gate(Id, Cond) :-
    unlock_constraint(Id, Ns, A),
    findall(allocated(N), member(N, Ns), Cs0),
    ( A == none -> Cs = Cs0 ; Cs = [ascendancy(A)|Cs0] ),
    simplify(all(Cs), Cond).

%  Most specific first: ascendancy, then class
alternative(Id, Ref, ascendancy(A)) :- asc_override(A, Id, Ref).
alternative(Id, Ref, class(C))      :- class_override(C, Id, Ref).

simplify(all([C]), C) :- !.
simplify(any([C]), C) :- !.
simplify(C, C).

%% ================================================================ evaluation

%  holds(+Ctx, +Cond)
holds(_, true) :- !.
holds(Ctx, all(Cs)) :- !, forall(member(C, Cs), holds(Ctx, C)).
holds(Ctx, any(Cs)) :- !, member(C, Cs), holds(Ctx, C), !.
holds(Ctx, not(C))  :- !, \+ holds(Ctx, C).
holds(Ctx, class(C)) :- !, ctx_class(Ctx, C).
holds(Ctx, ascendancy(A)) :- !, ctx_asc(Ctx, Asc), asc_matches(Asc, A).
holds(Ctx, allocated(N)) :- !, ctx_alloc(Ctx, L), memberchk(N, L).

%  Node Id can be traversed in the context
open_in(Ctx, Id) :- forall(gate(Id, C), holds(Ctx, C)).

%  Effect of node Id in the context: first alternative whose condition holds
base_ref(Ctx, Id, Ref) :-
    (   alternative(Id, R, C), holds(Ctx, C) -> Ref = R ; Ref = Id ).

%  Nodes whose allocation a condition requires
cond_allocated(allocated(N), N).
cond_allocated(all(Cs), N) :- member(C, Cs), cond_allocated(C, N).
cond_allocated(any(Cs), N) :- member(C, Cs), cond_allocated(C, N).

%  Readable condition, for display
cond_text(true, "always") :- !.
cond_text(class(C), C) :- !.
cond_text(ascendancy(A), T) :- !,
    ( ascendancy(A, _, N), N \== "" -> T = N ; T = A ).
cond_text(allocated(N), T) :- !,
    ( node(N, _, Name) -> format(string(T), "~w allocated", [Name]) ; format(string(T), "~w allocated", [N]) ).
cond_text(not(C), T) :- !, cond_text(C, T0), format(string(T), "not ~w", [T0]).
cond_text(all(Cs), T) :- !, maplist(cond_text, Cs, Ts), atomic_list_concat(Ts, ' and ', A), atom_string(A, T).
cond_text(any(Cs), T) :- !, maplist(cond_text, Cs, Ts), atomic_list_concat(Ts, ' or ', A), atom_string(A, T).
cond_text(C, T) :- term_string(C, T).
