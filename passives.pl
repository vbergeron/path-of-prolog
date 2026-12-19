:- encoding(utf8).
/*  PoE2 passive tree model — STRUCTURE: graph, access and paths
    Facts come from facts/<Tag>/graph.pl (tree.pl: load_tree/1). Nothing here
    reads what the nodes give (content.pl, rules.pl: see mechanics.pl).

    A context Ctx is either a Class (string) or ctx(Class, Asc, Allocated):
    it decides which nodes can be traversed (other classes' starts,
    nodes to unlock such as those of the Oracle's The Unseen Path).
*/

:- use_module(library(lists)).
:- use_module(library(pairs)).
:- use_module(library(aggregate)).
:- use_module(library(ordsets)).

%% Adjacency
adj(A, B) :- link(A, B).
adj(A, B) :- link(B, A).

%% Context
ctx_class(ctx(C, _, _), C) :- !.
ctx_class(C, C).
ctx_asc(ctx(_, A, _), A) :- !.
ctx_asc(_, none).
ctx_alloc(ctx(_, _, L), L) :- !.
ctx_alloc(_, []).
ctx_with_alloc(Ctx, L, ctx(C, A, L)) :- ctx_class(Ctx, C), ctx_asc(Ctx, A).

%% Access: gate(Id, Cond), node Id can only be traversed when Cond holds
%  (conditions.pl). New kinds of locked branches are new clauses.

%  Class start: only for the classes that start there
gate(Id, any(Cs)) :-
    node(Id, start, _),
    findall(class(C), start(C, Id), Cs).
%  unlockConstraint: allocated nodes, optionally within an ascendancy
%  (the Oracle's The Unseen Path)
gate(Id, Cond) :-
    unlock_constraint(Id, Ns, A),
    findall(allocated(N), member(N, Ns), Cs0),
    ( A == none -> Cs = Cs0 ; Cs = [ascendancy(A)|Cs0] ),
    simplify(all(Cs), Cond).

%  A node can be traversed if all its gates hold in the context
passable(Ctx, Id) :- forall(gate(Id, C), holds(Ctx, C)).

%  A "b" ascendancy (Abyssal Lich) counts as the one whose graph it reuses
asc_matches(Asc, Asc) :- !.
asc_matches(Asc, A) :- Asc \== none, asc_graph(Asc, A).

%  Graph of an ascendancy: its own, or that of the nodes it overrides
asc_graph(Asc, G) :-
    (   node_ascendancy(_, Asc) -> G = Asc
    ;   once(asc_override(Asc, Id, _)), node_ascendancy(Id, G)
    ).

%% Point cost of a node: starts and free nodes cost 0
cost(Id, 0) :- node(Id, K, _), memberchk(K, [start, asc_start]), !.
cost(Id, 0) :- flag(Id, isFree), !.
cost(_, 1).
%% ---------- Shortest path (BFS, cost = number of nodes) ----------
%  shortest_path(+Ctx, +From:list, +To, -Path)  From = already allocated set
%  The nodes of From are added to the context's allocated nodes (unlocks).
shortest_path(Ctx0, From, To, Path) :-
    ctx_alloc(Ctx0, L0), append(L0, From, L), ctx_with_alloc(Ctx0, L, Ctx),
    findall(F-[F], member(F, From), Frontier),
    sort(From, Seen),
    bfs(Ctx, Frontier, To, Seen, RevPath),
    reverse(RevPath, Path).

%  Level-by-level BFS: the whole frontier is expanded at once
bfs(_, Frontier, To, _, P) :- memberchk(To-P, Frontier), !.
bfs(Ctx, Frontier, To, Seen, Out) :-
    Frontier \== [],
    findall(M-[M|P],
            ( member(N-P, Frontier), adj(N, M),
              \+ ord_memberchk(M, Seen), passable(Ctx, M) ),
            Next0),
    sort(1, @<, Next0, Next),           % a single path per node
    pairs_keys(Next, Ms),
    ord_union(Seen, Ms, Seen1),
    bfs(Ctx, Next, To, Seen1, Out).

%% Point cost from the start of the context's class
points_to(Ctx, Target, Points, Path) :-
    ctx_class(Ctx, Class), start(Class, S),
    shortest_path(Ctx, [S], Target, Path),
    alloc_points(Path, Points).

%% ---------- Ascendancies ----------
%  Each ascendancy is a separate graph starting at its asc_start node.
asc_of(Class, AscId, Name) :- ascendancy(AscId, Class, Name), Name \== "".

asc_start(AscId, S) :- asc_graph(AscId, G), node_ascendancy(S, G), node(S, asc_start, _).

asc_points_to(AscId, Target, Points, Path) :-
    once(asc_start(AscId, S)),
    once(ascendancy(AscId, Class, _)),
    shortest_path(ctx(Class, AscId, []), [S], Target, Path),
    alloc_points(Path, Points).

%  Notables of an ascendancy with their cost from the entry
asc_notable(AscId, Id, Name, Points) :-
    asc_graph(AscId, G),
    node_ascendancy(Id, G), node(Id, notable, Name),
    \+ flag(Id, isMultipleChoiceOption),
    asc_points_to(AscId, Id, Points, _).

%% ---------- Validity of a main tree allocation ----------
%  Contains the start, is connected, and every node can be traversed
%  in the context (unlocks checked against the final allocation).
valid_allocation(Ctx0, Alloc) :-
    ctx_class(Ctx0, Class), start(Class, S),
    memberchk(S, Alloc),
    ctx_alloc(Ctx0, L0), append(L0, Alloc, L), ctx_with_alloc(Ctx0, L, Ctx),
    forall(member(I, Alloc), passable(Ctx, I)),
    connected(S, Alloc).

connected(S, Alloc) :-
    sort(Alloc, Set),
    reach(Set, [S], [S], Reached),
    length(Set, N), length(Reached, N).

reach(_, [], R, R) :- !.
reach(Set, Frontier, Seen, R) :-
    findall(M, ( member(N, Frontier), adj(N, M),
                 ord_memberchk(M, Set), \+ ord_memberchk(M, Seen) ), Ms0),
    sort(Ms0, Ms),
    ord_union(Seen, Ms, Seen1),
    reach(Set, Ms, Seen1, R).

alloc_points(Alloc, P) :- aggregate_all(sum(C), (member(N, Alloc), cost(N, C)), P).

%% ---------- Planning towards several targets (greedy) ----------
%  At each step, connect the target closest to the tree built so far.
%  Heuristic (Steiner problem): good, not always optimal.
%  plan(+Ctx, +Targets, -Alloc, -Points)  ;  plan_from(+Ctx, +Roots, ...) for an ascendancy
plan(Ctx, Targets, Alloc, Points) :-
    ctx_class(Ctx, Class), start(Class, S),
    plan_from(Ctx, [S], Targets, Alloc, Points).

plan_from(Ctx, Roots, Targets, Alloc, Points) :-
    plan_(Ctx, Targets, Roots, Alloc0),
    sort(Alloc0, Alloc),
    alloc_points(Alloc, Points), !.

plan_(_, [], A, A) :- !.
plan_(Ctx, Targets, A0, A) :-
    findall(L-T-P,
            ( member(T, Targets), shortest_path(Ctx, A0, T, P), length(P, L) ),
            Cands),
    keysort(Cands, [_-T-P|_]),
    append(A0, P, A1), sort(A1, A2),
    subtract(Targets, [T], Rest),
    plan_(Ctx, Rest, A2, A).

%% ---------- Stats (without choices) ----------
total(Alloc, Template, Sum) :-
    aggregate_all(sum(V), (member(N, Alloc), mod(N, V, Template)), Sum).

summary(Alloc, Lines) :-
    findall(T-V, (member(N, Alloc), mod(N, V, T)), Ps),
    keysort(Ps, S), group_pairs_by_key(S, G),
    findall(Sum-T, (member(T-Vs, G), sum_list(Vs, Sum)), Lines).

notable_about(Tag, Id, Name) :-
    node(Id, Kind, Name), memberchk(Kind, [notable, keystone]),
    once(stat_tag(Id, Tag)).

%% ---------- Display ----------
show_path(Path) :-
    forall(member(N, Path), ( node(N, K, Name), format("  ~w ~w (~w)~n", [N, Name, K]) )).

%% ---------- Nearest node satisfying a goal ----------
%  nearest(+Ctx, +From, :Goal, -Path)   a single BFS, Goal called with the Id
nearest(Ctx0, From, Goal, Path) :-
    ctx_alloc(Ctx0, L0), append(L0, From, L), ctx_with_alloc(Ctx0, L, Ctx),
    findall(F-[F], member(F, From), Frontier),
    sort(From, Seen),
    nearest_(Ctx, Frontier, Goal, Seen, Rev), !,
    reverse(Rev, Path).

nearest_(Ctx, Frontier, Goal, Seen, P) :-
    findall(M-[M|Q],
            ( member(N-Q, Frontier), adj(N, M),
              \+ ord_memberchk(M, Seen), passable(Ctx, M) ),
            Next0),
    sort(1, @<, Next0, Next),
    (   member(M-P, Next), call(Goal, M)
    ->  true
    ;   Next \== [],
        pairs_keys(Next, Ms), ord_union(Seen, Ms, Seen1),
        nearest_(Ctx, Next, Goal, Seen1, P)
    ).
