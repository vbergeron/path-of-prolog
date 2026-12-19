:- encoding(utf8).
/*  Toolkit, lot 1: allocations, distances, editing, evaluation

    Granular operations on an ALLOCATION: a list of node Ids (main tree and
    ascendancy together). They are pure (no state), cheap enough to call in
    findall/3, and an evaluation never fails silently: what is missing is
    reported (unresolved slots, issues). plan_build/3 is a composition of them.

    Ctx is ctx(Class, Asc, _) or a Class (Asc = none). The allocation passed
    to each operation is also the context of the unlocks (gate/2).

    Paths minimise the number of nodes (BFS); their cost is the sum of
    cost/2 (starts and free nodes cost 0).

      alloc_new(Ctx, Alloc)                         class start (+ ascendancy start)
      node_tree(Id, Tree)                           main | asc(Graph)
      distance(Ctx, Alloc, To, Pts, Added)          fails if To is unreachable
      distance(Ctx, Alloc, To, Pts, Added, Opts)    Opts: avoid(Ids)
      distances(Ctx, Alloc, Targets, Pairs)         Id-Pts sorted, Id-unreachable last
      distances(Ctx, Alloc, Targets, Pairs, Opts)
      distance_matrix(Ctx, Ids, Triples)            A-B-Pts, A @< B, same tree
      reachable_within(Ctx, Alloc, Max, Pairs)      every node at =< Max points, Id-Pts
      connect(Ctx, Alloc, To, Alloc1, Added)        (+ Opts: avoid(Ids))
      connect_all(Ctx, Alloc, Targets, Alloc1, Unreached)   greedy, as plan_build
      connect_all(Ctx, Alloc, Targets, Alloc1, Unreached, Opts)
      prune(Ctx, Alloc, Keep, Alloc1)               drops unreachable nodes and leaves not in Keep
      disconnect(Ctx, Alloc, Id, Keep, Alloc1, Removed)
      alloc_dependents(Ctx, Alloc, Id, Ids)         nodes cut off if Id is removed
      marginal(Ctx, Alloc, Keep, Id, Saved)         points saved by removing Id (cut-off kept
                                                    nodes reconnected), can be < 0
      marginals(Ctx, Alloc, Keep, Pairs)            Id-Saved for each Id of Keep
                                                    (both + Opts: avoid(Ids))
      reroute(Ctx, Alloc, Keep, Alloc1[, Opts])     local search: never more expensive
      alloc_cost(Alloc, Main, Asc)
      alloc_build(Ctx, Alloc, Choices, Build)       bridge to build/4
      alloc_issues(Ctx, Alloc, Choices, Opts, Issues)   Opts: budget(Main, Asc);
                                                    missing choices grouped: missing_choices(Ids)
      alloc_stats(Ctx, Alloc, Choices, Lines, Unresolved)
      derived_stats(Ctx, Alloc, Choices, Derived)   inherent bonuses of the attributes
*/
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(pairs)).
:- use_module(library(ordsets)).
:- use_module(library(option)).
:- use_module(library(aggregate)).

%% ================================================================ context

tk_class_asc(ctx(C, A, _), C, A) :- !.
tk_class_asc(C, C, none).

%  Context whose allocated nodes (for the unlocks) are Alloc
alloc_ctx(Ctx, Alloc, ctx(C, A, Alloc)) :- tk_class_asc(Ctx, C, A).

alloc_new(Ctx, Alloc) :-
    tk_class_asc(Ctx, C, A),
    start(C, S),
    (   A == none -> Alloc = [S]
    ;   once(asc_start(A, AS)), sort([S, AS], Alloc)
    ).

node_tree(Id, T) :- node(Id, _, _), ( node_ascendancy(Id, G) -> T = asc(G) ; T = main ).

%  Root of a tree in the context; an ascendancy tree must be the context's
tree_root(Ctx, main, S) :- !, tk_class_asc(Ctx, C, _), start(C, S).
tree_root(Ctx, asc(G), S) :-
    tk_class_asc(Ctx, _, A),
    (   A == none
    ->  throw(error(domain_error(ascendancy_chosen, none), context(tree_root/3, G)))
    ;   asc_graph(A, G) -> true
    ;   throw(error(domain_error(ascendancy_of_context(A), G), context(tree_root/3, _)))
    ),
    node_ascendancy(S, G), node(S, asc_start, _), !.

tree_part([], _, []).
tree_part([I|Is], T, Out) :-
    ( node_tree(I, T) -> Out = [I|Out1] ; Out = Out1 ),
    tree_part(Is, T, Out1).

tree_roots(Ctx, Alloc, Tree, Roots) :-
    tree_root(Ctx, Tree, R),
    tree_part(Alloc, Tree, Part),
    sort([R|Part], Roots).

%% ================================================================ BFS

/*  tk_bfs(+Ctx, +Roots, +Avoid, +Targets, +Mode, -Found)
    Level-by-level BFS from Roots, never entering Avoid. Found = [T-Path]
    (Path from a root to T), sorted by T. Mode first: stop at the first level
    holding a target; all: go on until every target is found. A single path
    per node (expand/5), so the result does not depend on the targets asked.
*/
tk_bfs(Ctx, Roots, Avoid, Targets, Mode, Found) :-
    sort(Roots, Rs), sort(Avoid, Av0), ord_subtract(Av0, Rs, Av), sort(Targets, Ts),
    findall(R-[R], member(R, Rs), F0),
    ord_union(Rs, Av, Seen0),
    level_hits(F0, Ts, H0, Ts1),
    tk_bfs_(Ctx, F0, Seen0, Ts1, Mode, H0, Found0),
    keysort(Found0, Found1),
    reverse_paths(Found1, Found).

tk_bfs_(_, _, _, [], _, H, H) :- !.
tk_bfs_(_, _, _, _, first, H, H) :- H \== [], !.
tk_bfs_(_, [], _, _, _, H, H) :- !.
tk_bfs_(Ctx, F, Seen, Ts, Mode, H0, H) :-
    expand(Ctx, F, Seen, Next, Ms),
    ord_union(Seen, Ms, Seen1),
    level_hits(Next, Ts, Hits, Ts1),
    append(H0, Hits, H1),
    tk_bfs_(Ctx, Next, Seen1, Ts1, Mode, H1, H).

level_hits(Frontier, Ts, Hits, Rest) :-
    keep_keys(Frontier, Ts, Hits),
    pairs_keys(Hits, Ks), ord_subtract(Ts, Ks, Rest).

reverse_paths([], []).
reverse_paths([T-R|Ps], [T-P|Qs]) :- reverse(R, P), reverse_paths(Ps, Qs).

%  Nodes of a path that are not allocated yet, and their cost
new_nodes(Path, Alloc, Added) :-
    sort(Alloc, A), sort(Path, P), ord_subtract(P, A, Added).

cost_of(Ids, Pts) :- alloc_points(Ids, Pts).

%% ================================================================ distances

distance(Ctx, Alloc, To, Pts, Added) :- distance(Ctx, Alloc, To, Pts, Added, []).
distance(Ctx, Alloc, To, Pts, Added, Opts) :-
    option(avoid(Av), Opts, []),
    node_tree(To, Tree),
    tree_roots(Ctx, Alloc, Tree, Roots),
    alloc_ctx(Ctx, Alloc, C1),
    tk_bfs(C1, Roots, Av, [To], first, [To-Path]),
    new_nodes(Path, Alloc, Added), cost_of(Added, Pts).

distances(Ctx, Alloc, Targets, Pairs) :- distances(Ctx, Alloc, Targets, Pairs, []).
distances(Ctx, Alloc, Targets, Pairs, Opts) :-
    option(avoid(Av), Opts, []),
    alloc_ctx(Ctx, Alloc, C1),
    sort(Targets, Ts),
    findall(Tree, ( member(T, Ts), node_tree(T, Tree) ), Trees0), sort(Trees0, Trees),
    findall(P-T,
            ( member(Tree, Trees), tree_part(Ts, Tree, TTs),
              tree_roots(Ctx, Alloc, Tree, Roots),
              tk_bfs(C1, Roots, Av, TTs, all, Found),
              member(T-Path, Found),
              new_nodes(Path, Alloc, Added), cost_of(Added, P) ),
            Ps0),
    keysort(Ps0, Ps), transpose_pairs_(Ps, Reached),
    pairs_keys(Reached, RK), sort(RK, RKs), ord_subtract(Ts, RKs, Un),
    findall(U-unreachable, member(U, Un), UPs),
    append(Reached, UPs, Pairs).

transpose_pairs_([], []).
transpose_pairs_([P-T|Xs], [T-P|Ys]) :- transpose_pairs_(Xs, Ys).

distance_matrix(Ctx, Ids, Triples) :-
    alloc_ctx(Ctx, [], C1),
    sort(Ids, S),
    findall(A-B-P,
            ( member(A, S), node_tree(A, Tree),
              findall(B0, ( member(B0, S), B0 @> A, node_tree(B0, Tree) ), Bs),
              Bs \== [],
              tk_bfs(C1, [A], [], Bs, all, Found),
              member(B-Path, Found),
              Path = [_|New], cost_of(New, P) ),
            Triples).

%  Every node at =< Max points from the allocation (all its trees), Id-Pts
reachable_within(Ctx, Alloc, Max, Pairs) :-
    alloc_ctx(Ctx, Alloc, C1),
    tk_class_asc(Ctx, _, A),
    (   A == none -> Trees = [main]
    ;   asc_graph(A, G) -> Trees = [main, asc(G)]
    ;   Trees = [main]
    ),
    findall(Id-P,
            ( member(Tree, Trees), tree_roots(Ctx, Alloc, Tree, Roots),
              findall(R-[R], member(R, Roots), F0),
              within_(C1, F0, Roots, Max, Alloc, Id, P) ),
            Ps0),
    sort(Ps0, Ps1), sort(2, @=<, Ps1, Pairs).

%  Frontier items carry the reversed path; cost = new nodes on the path
within_(Ctx, F, Seen, Max, Alloc, Id, P) :-
    expand(Ctx, F, Seen, Next0, Ms),
    findall(M-Rev, ( member(M-Rev, Next0), new_nodes(Rev, Alloc, Nw), cost_of(Nw, C), C =< Max ), Next),
    Next \== [],
    (   member(Id-Rev, Next), new_nodes(Rev, Alloc, Nw), cost_of(Nw, P)
    ;   ord_union(Seen, Ms, Seen1), within_(Ctx, Next, Seen1, Max, Alloc, Id, P)
    ).

%% ================================================================ editing

connect(Ctx, Alloc, To, Alloc1, Added) :- connect(Ctx, Alloc, To, Alloc1, Added, []).
connect(Ctx, Alloc, To, Alloc1, Added, Opts) :-
    distance(Ctx, Alloc, To, _, Added, Opts),
    append(Alloc, Added, A0), sort(A0, Alloc1).

/*  connect_all(+Ctx, +Alloc, +Targets, -Alloc1, -Unreached[, +Opts])
    Greedy (Steiner heuristic): connect the closest target (fewest nodes,
    ties to the smallest Id), repeat. Ascendancy targets first (their effects
    may unlock tree nodes). Unreached: targets that could not be connected.
*/
connect_all(Ctx, Alloc, Targets, Alloc1, Unreached) :-
    connect_all(Ctx, Alloc, Targets, Alloc1, Unreached, []).
connect_all(Ctx, Alloc, Targets, Alloc1, Unreached, Opts) :-
    option(avoid(Av), Opts, []),
    partition([T]>>node_ascendancy(T, _), Targets, AscTs, MainTs),
    greedy(Ctx, Alloc, AscTs, Av, A1, U1),
    greedy(Ctx, A1, MainTs, Av, Alloc1, U2),
    append(U1, U2, Unreached).

greedy(_, A, [], _, A, []) :- !.
greedy(Ctx, A0, Ts, Av, A, Un) :-
    Ts = [T0|_], node_tree(T0, Tree),
    tree_roots(Ctx, A0, Tree, Roots),
    alloc_ctx(Ctx, A0, C1),
    (   tk_bfs(C1, Roots, Av, Ts, first, [T-Path|_])
    ->  append(A0, Path, A1), sort(A1, A2),
        subtract(Ts, [T], Rest),
        greedy(Ctx, A2, Rest, Av, A, Un)
    ;   A = A0, Un = Ts
    ).

/*  prune(+Ctx, +Alloc, +Keep, -Alloc1): to a fixpoint, drops the nodes cut
    off from their tree's root (or no longer passable) and the leaves that are
    not in Keep. The class start stays; the ascendancy start goes when it is
    alone and not kept.
*/
prune(Ctx, Alloc, Keep, Alloc1) :-
    sort(Alloc, A0), sort(Keep, K),
    prune_(Ctx, A0, K, Alloc1).

prune_(Ctx, A0, K, A) :-
    drop_unreachable(Ctx, A0, A1),
    findall(I, ( member(I, A1), \+ ord_memberchk(I, K), droppable_leaf(A1, I) ), Ls),
    ord_subtract(A1, Ls, A2),
    (   A2 == A0 -> A = A0 ; prune_(Ctx, A2, K, A) ).

droppable_leaf(A, I) :-
    aggregate_all(count, ( adj(I, J), ord_memberchk(J, A) ), D),
    (   node(I, start, _) -> fail
    ;   node(I, asc_start, _) -> D =:= 0
    ;   D =< 1
    ).

drop_unreachable(Ctx, A0, A) :-
    alloc_ctx(Ctx, A0, C1),
    include(passable(C1), A0, A1),
    findall(T, ( member(I, A1), node_tree(I, T) ), Ts0), sort(Ts0, Ts),
    findall(Rs, ( member(T, Ts), tree_part(A1, T, Part),
                  catch(tree_root(Ctx, T, R), _, fail), ord_memberchk(R, Part),
                  reach(Part, [R], [R], Rs) ), Rss),
    ord_union(Rss, A).

disconnect(Ctx, Alloc, Id, Keep, Alloc1, Removed) :-
    sort(Alloc, A), ord_del_element(A, Id, A0),
    subtract(Keep, [Id], K),
    prune(Ctx, A0, K, Alloc1),
    ord_subtract(A, Alloc1, Removed).

alloc_dependents(Ctx, Alloc, Id, Ids) :-
    sort(Alloc, A), ord_del_element(A, Id, A0),
    drop_unreachable(Ctx, A0, A1),
    ord_subtract(A0, A1, Ids).

/*  marginal(+Ctx, +Alloc, +Keep, +Id, -Saved): points saved by dropping Id
    from Alloc, once the kept nodes it cut off are connected again (greedy);
    both sides are pruned to Keep, so nodes kept by nobody count for nothing;
    Saved can be negative (Id was a good junction). unreachable if a kept
    node cannot be connected without Id.
*/
marginal(Ctx, Alloc, Keep, Id, Saved) :- marginal(Ctx, Alloc, Keep, Id, Saved, []).
marginal(Ctx, Alloc, Keep, Id, Saved, Opts) :-
    option(avoid(Av), Opts, []),
    prune(Ctx, Alloc, Keep, Base),          % baseline: only what Keep needs
    alloc_points(Base, P0),
    disconnect(Ctx, Base, Id, Keep, A1, Removed),
    subtract(Keep, [Id], K1),
    intersection(Removed, K1, Lost),
    connect_all(Ctx, A1, Lost, A2, Un, [avoid([Id|Av])]),
    (   Un == []
    ->  prune(Ctx, A2, K1, A3), alloc_points(A3, P1), Saved is P0 - P1
    ;   Saved = unreachable
    ).

marginals(Ctx, Alloc, Keep, Pairs) :- marginals(Ctx, Alloc, Keep, Pairs, []).
marginals(Ctx, Alloc, Keep, Pairs, Opts) :-
    findall(Id-S, ( member(Id, Keep), memberchk(Id, Alloc), marginal(Ctx, Alloc, Keep, Id, S, Opts) ), Pairs).

/*  reroute(+Ctx, +Alloc, +Keep, -Alloc1): local search on the connections,
    accepting only strictly cheaper allocations, to a fixpoint. Moves:
      - disconnect a kept node, then connect it again;
      - remove a node that is not kept, then reconnect the kept nodes it cut off.
    Alloc1 keeps every node of Keep that Alloc connects, and never costs more.
*/
reroute(Ctx, Alloc, Keep, Alloc1) :- reroute(Ctx, Alloc, Keep, Alloc1, []).
reroute(Ctx, Alloc, Keep, Alloc1, Opts) :-
    option(avoid(Av), Opts, []),
    prune(Ctx, Alloc, Keep, A0),
    reroute_(Ctx, A0, Keep, Av, 20, Alloc1).

reroute_(_, A, _, _, 0, A) :- !.
reroute_(Ctx, A0, Keep, Av, N, A) :-
    alloc_points(A0, P0),
    (   reroute_move(Ctx, A0, Keep, Av, A1), alloc_points(A1, P1), P1 < P0
    ->  N1 is N - 1, reroute_(Ctx, A1, Keep, Av, N1, A)
    ;   A = A0
    ).

reroute_move(Ctx, A0, Keep, Av0, A) :-
    member(X, A0), \+ node(X, start, _), \+ node(X, asc_start, _), cost(X, 1),
    disconnect(Ctx, A0, X, Keep, A1, Removed),
    intersection(Removed, Keep, Lost), Lost \== [],
    ( memberchk(X, Keep) -> Av = Av0 ; Av = [X|Av0] ),
    connect_all(Ctx, A1, Lost, A2, [], [avoid(Av)]),
    prune(Ctx, A2, Keep, A).

%% ================================================================ evaluation

alloc_cost(Alloc, Main, Asc) :-
    partition([I]>>node_ascendancy(I, _), Alloc, AscPart, MainPart),
    alloc_points(MainPart, Main), alloc_points(AscPart, Asc).

alloc_build(Ctx, Alloc, Choices, build(C, A, S, Choices)) :-
    tk_class_asc(Ctx, C, A), sort(Alloc, S).

alloc_issues(Ctx, Alloc, Choices, Opts, Issues) :-
    alloc_build(Ctx, Alloc, Choices, B),
    build_errors(B, E00),
    findall(Id, member(missing_choice(Id), E00), Missing),
    exclude([E]>>(E = missing_choice(_)), E00, E01),
    ( Missing == [] -> E0 = E01 ; append(E01, [missing_choices(Missing)], E0) ),
    (   option(budget(BM, BA), Opts)
    ->  build_points(B, MP, AP), build_budget(B, BM, Bud),
        findall(over_budget(Part, Spent, Max),
                ( member(Part-Spent-Max, [main-MP-Bud, ascendancy-AP-BA]), Spent > Max ),
                E1)
    ;   E1 = []
    ),
    append(E0, E1, Issues).

alloc_stats(Ctx, Alloc, Choices, Lines, Unresolved) :-
    alloc_build(Ctx, Alloc, Choices, B),
    build_summary(B, Lines),
    findall(Id, ( member(Id, Alloc), is_slot(Id), \+ memberchk(Id-_, Choices) ), Unresolved).

/*  derived_stats(+Ctx, +Alloc, +Choices, -Derived): the inherent bonuses of
    the final attributes, read from the keyword definitions
    ("Strength provides an inherent bonus of +2 to maximum Life per 1 Strength"):
    [attribute(Attr, Value), derived(What, Total)...]. No equipment.
*/
derived_stats(Ctx, Alloc, Choices, Derived) :-
    alloc_build(Ctx, Alloc, Choices, B),
    build_attributes(B, Vals),
    pairs_keys_values(AVs, ["Strength", "Dexterity", "Intelligence"], Vals),
    findall(attribute(A, V), member(A-V, AVs), D1),
    findall(derived(What, T),
            ( member(A-V, AVs), inherent_bonus(A, N, What), T is N * V ),
            D2),
    append(D1, D2, Derived).

inherent_bonus(Attr, N, What) :-
    keyword(Attr, _, Def),
    sub_string(Def, B0, _, _, "inherent bonus of +"), !,
    sub_string(Def, B0, _, 0, Rest0),
    string_concat("inherent bonus of +", Rest, Rest0),
    split_string(Rest, " ", "", [NS, "to"|Ws]),
    number_string(N, NS),
    append(WhatWs, ["per"|_], Ws), !,
    atomic_list_concat(WhatWs, ' ', WA), atom_string(WA, What).
