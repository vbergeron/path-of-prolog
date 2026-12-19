:- encoding(utf8).
/*  Condition language, shared by the structure and the content

    A condition is evaluated in a context (passives.pl: a Class or
    ctx(Class, Asc, Allocated)):

      true | class(C) | ascendancy(A) | allocated(Id)
      all([C1, ...]) | any([C1, ...]) | not(C)

    It guards two independent things, each on its own side:
      STRUCTURE  gate(Id, Cond)            passives.pl  node Id can be traversed
      CONTENT    alternative(Id, Ref, Cond) mechanics.pl node Id gives Ref instead
    A new kind of locked branch is a clause of gate/2; a new kind of
    replaced effect a clause of alternative/3. Neither knows about the other.
*/
:- use_module(library(lists)).
:- use_module(library(apply)).

%  holds(+Ctx, +Cond)
holds(_, true) :- !.
holds(Ctx, all(Cs)) :- !, forall(member(C, Cs), holds(Ctx, C)).
holds(Ctx, any(Cs)) :- !, member(C, Cs), holds(Ctx, C), !.
holds(Ctx, not(C))  :- !, \+ holds(Ctx, C).
holds(Ctx, class(C)) :- !, ctx_class(Ctx, C).
holds(Ctx, ascendancy(A)) :- !, ctx_asc(Ctx, Asc), asc_matches(Asc, A).
holds(Ctx, allocated(N)) :- !, ctx_alloc(Ctx, L), memberchk(N, L).

simplify(all([C]), C) :- !.
simplify(any([C]), C) :- !.
simplify(C, C).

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
