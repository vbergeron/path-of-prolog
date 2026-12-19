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
      reroute(Ctx, Alloc, Keep, Alloc1[, Opts])     local search (key paths, junctions): never
                                                    more expensive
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

tk_class_asc(X, C, A) :- functor(X, _, N), class_asc(N, X, C, A).

%  Dispatch on the arity: ctx/3, or a bare class (a string, arity 0)
class_asc(3, ctx(C, A, _), C, A).
class_asc(0, C, C, none).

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
tree_root(Ctx, Tree, S) :- tree_root_(Tree, Ctx, S).

tree_root_(main, Ctx, S) :- tk_class_asc(Ctx, C, _), start(C, S).
tree_root_(asc(G), Ctx, S) :-
    tk_class_asc(Ctx, _, A),
    findall(G, asc_graph(A, G), Gs),
    asc_tree_root(Gs, A, G, S).

asc_tree_root([], A, G, _) :- asc_root_error(A, G).
asc_tree_root([G|_], _, G, S) :-
    findall(S0, ( node_ascendancy(S0, G), node(S0, asc_start, _) ), [S|_]).

asc_root_error(none, G) :-
    throw(error(domain_error(ascendancy_chosen, none), context(tree_root/3, G))).
asc_root_error(A, G) :-
    A \== none,
    throw(error(domain_error(ascendancy_of_context(A), G), context(tree_root/3, _))).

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
    holding a target; first(N): the same, at most N levels deep; all: go on
    until every target is found. A single path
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

tk_bfs_(Ctx, F, Seen, Ts, Mode, H0, H) :-
    bfs_status(Ts, Mode, H0, F, St),
    bfs_go(St, Ctx, F, Seen, Ts, H0, H).

bfs_go(done, _, _, _, _, H, H).
bfs_go(go(Mode), Ctx, F, Seen, Ts, H0, H) :-
    expand(Ctx, F, Seen, Next, Ms),
    ord_union(Seen, Ms, Seen1),
    level_hits(Next, Ts, Hits, Ts1),
    append(H0, Hits, H1),
    tk_bfs_(Ctx, Next, Seen1, Ts1, Mode, H1, H).

%  Without cut: every test is a dispatch on the first argument
bfs_status([], _, _, _, done).
bfs_status([_|_], Mode, H, F, St) :- mode_status(Mode, H, F, St).

mode_status(all, _, F, St) :- frontier_status(F, all, St).
mode_status(first, H, F, St) :- first_status(H, F, first, St).
mode_status(first(N), H, F, St) :- compare(O, N, 0), levels_status(O, N, H, F, St).

levels_status(<, _, _, _, done).
levels_status(=, _, _, _, done).
levels_status(>, N, H, F, St) :- N1 is N - 1, first_status(H, F, first(N1), St).

first_status([], F, Mode, St) :- frontier_status(F, Mode, St).
first_status([_|_], _, _, done).

frontier_status([], _, done).
frontier_status([_|_], Mode, go(Mode)).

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

greedy(Ctx, A0, Ts, Av, A, Un) :- greedy_(Ts, Ctx, A0, Av, A, Un).

greedy_([], _, A, _, A, []).
greedy_([T0|Ts0], Ctx, A0, Av, A, Un) :-
    node_tree(T0, Tree),
    tree_roots(Ctx, A0, Tree, Roots),
    alloc_ctx(Ctx, A0, C1),
    tk_bfs(C1, Roots, Av, [T0|Ts0], first, Found),
    greedy_found(Found, [T0|Ts0], Ctx, A0, Av, A, Un).

%  Found is [] when no target can be reached
greedy_found([], Ts, _, A, _, A, Ts).
greedy_found([T-Path|_], Ts, Ctx, A0, Av, A, Un) :-
    append(A0, Path, A1), sort(A1, A2),
    subtract(Ts, [T], Rest),
    greedy_(Rest, Ctx, A2, Av, A, Un).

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
    compare(O, A2, A0),
    prune_next(O, Ctx, A2, K, A).

prune_next(=, _, A, _, A).
prune_next(<, Ctx, A0, K, A) :- prune_(Ctx, A0, K, A).
prune_next(>, Ctx, A0, K, A) :- prune_(Ctx, A0, K, A).

droppable_leaf(A, I) :-
    node(I, Type, _),
    alloc_degree(A, I, D),
    leaf_type(Type, D).

leaf_type(asc_start, 0).
leaf_type(Type, D) :- Type \== start, Type \== asc_start, D =< 1.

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

/*  reroute(+Ctx, +Alloc, +Keep, -Alloc1[, +Opts]): local search on the
    connections (Steiner tree moves), best improvement, to a fixpoint. A move
    removes a set R of nodes, then joins each part cut off from its tree's
    root back to the root's part by a shortest path that avoids R:
      - key path: R is the inside of a chain between two key nodes (kept
        nodes, roots, nodes whose degree in the allocation is not 2);
      - junction: R is a node of degree >= 3 that is not kept.
    Phase whole joins the cut-off parts whole (their own connections stay);
    when no such move helps, phase kept joins only the kept nodes they hold,
    one by one. A move is taken only if it is strictly cheaper once pruned
    and keeps every node of Keep that the allocation connects; each BFS is
    bounded by the points the move can save. Opts: avoid(Ids).
    Written without cut, if-then-else or once/1: the control goes through
    first-argument indexing ([] / [_|_], phase atoms, compare/3 results) and
    findall/msort (the best move, or none).
*/
reroute(Ctx, Alloc, Keep, Alloc1) :- reroute(Ctx, Alloc, Keep, Alloc1, []).
reroute(Ctx, Alloc, Keep, Alloc1, Opts) :-
    option(avoid(Av0), Opts, []), sort(Av0, Av),
    prune(Ctx, Alloc, Keep, A0),
    sort(Keep, K0), ord_intersection(K0, A0, K),
    reroute_(whole, Ctx, A0, K, Av, Alloc1).

%  After a move, back to phase whole; phase kept is slower (larger budgets)
reroute_(Phase, Ctx, A0, K, Av, A) :-
    alloc_points(A0, P0),
    findall(P-A1, ( reroute_move(Phase, Ctx, A0, K, Av, A1), alloc_points(A1, P), P < P0 ), Ms),
    msort(Ms, Best),
    reroute_next(Best, Phase, Ctx, A0, K, Av, A).

reroute_next([_-A1|_], _, Ctx, _, K, Av, A) :- reroute_(whole, Ctx, A1, K, Av, A).
reroute_next([], Phase, Ctx, A0, K, Av, A) :- reroute_none(Phase, Ctx, A0, K, Av, A).

reroute_none(whole, Ctx, A0, K, Av, A) :- reroute_(kept, Ctx, A0, K, Av, A).
reroute_none(kept, _, A, _, _, A).

reroute_move(Phase, Ctx, A0, K, Av, A) :-
    removal(Ctx, A0, K, R, Budget),
    move_avoid(Phase, R, Off),
    R = [R0|_], node_tree(R0, Tree),
    ord_subtract(A0, R, A1),
    tree_root(Ctx, Tree, Root),
    tree_part(A1, Tree, Part),
    reach(Part, [Root], [Root], Comp),
    ord_subtract(Part, Comp, Cut),
    ord_union(Off, Av, Av1),
    alloc_ctx(Ctx, A1, C1),
    rejoin_targets(Phase, Cut, K, Budget, A1, Parts, Budget1, A1b),
    rejoin(Parts, C1, Comp, Av1, Budget1, Joined),
    ord_union(A1b, Joined, A2),
    prune(Ctx, A2, K, A),
    ord_subset(K, A).

%  Nodes the new path may not use: all of R, or (phase kept) one of them, so
%  that the path can take back a piece of the chain
move_avoid(whole, R, R).
move_avoid(kept, R, [X]) :- member(X, R).

/*  removal(+Ctx, +Alloc, +K, -R, -Budget): the nodes a move takes away
    (sorted), and the most points it can save. Key nodes: kept nodes, roots,
    nodes whose degree is not 2. A key path is the inside of a chain of
    degree-2 nodes between two key nodes. A junction (not kept, degree >= 3)
    goes alone: the key paths that touch it stay as bridges, and prune drops
    the ones left hanging, hence the budget.
*/
removal(Ctx, A, K, R, Budget) :-
    key_nodes(Ctx, A, K, Key),
    ord_subtract(A, Key, Inner),
    findall(U-I, key_path(A, Key, Inner, U, I), UIs),
    removal_(UIs, A, K, Key, R, Budget).

removal_(UIs, _, _, _, R, Budget) :-
    pairs_values(UIs, Is0), sort(Is0, Is),
    member(R, Is), alloc_points(R, Budget).
removal_(UIs, A, K, Key, [J], Budget) :-
    member(J, Key), \+ ord_memberchk(J, K), \+ node(J, start, _), \+ node(J, asc_start, _),
    alloc_degree(A, J, D), D >= 3,
    findall(I, member(J-I, UIs), Is),
    ord_union([[J]|Is], Freed), alloc_points(Freed, Budget).

key_nodes(Ctx, A, K, Key) :-
    findall(N, ( member(N, A), alloc_degree(A, N, D), D =\= 2 ), Odd),
    findall(N, ( member(N, A), root_node(Ctx, N) ), Roots),
    ord_union([K, Odd, Roots], Key0), sort(Key0, Key).

root_node(Ctx, N) :- tk_class_asc(Ctx, C, _), start(C, N).
root_node(_, N) :- node(N, asc_start, _).

alloc_degree(A, N, D) :- aggregate_all(count, ( adj(N, M), ord_memberchk(M, A) ), D).

%  Sorted inside of the chain leaving the key node U by its neighbour V
key_path(A, Key, Inner, U, I) :-
    member(U, Key), adj(U, V), ord_memberchk(V, Inner),
    chain(Inner, A, U, V, [V], I0), sort(I0, I).

%  Walk the inner nodes (degree 2) until a key node
chain(Inner, A, Prev, V, Acc, I) :-
    adj(V, W), W \== Prev, ord_memberchk(W, A),
    chain_step(Inner, A, V, W, Acc, I).

chain_step(Inner, A, V, W, Acc, I) :-
    ord_memberchk(W, Inner), chain(Inner, A, V, W, [W|Acc], I).
chain_step(Inner, _, _, W, Acc, Acc) :- \+ ord_memberchk(W, Inner).

/*  rejoin_targets(+Phase, +Cut, +K, +Budget, +A, -Parts, -Budget1, -A1):
    what to join back. whole: the cut-off parts; kept: the kept nodes they
    hold, one by one (the rest of the parts goes, its points add to the
    budget).
*/
rejoin_targets(whole, Cut, _, Budget, A, Parts, Budget, A) :-
    components(Cut, Parts).
rejoin_targets(kept, Cut, K, Budget, A, Parts, Budget1, A1) :-
    ord_intersection(Cut, K, Kept),
    ord_subtract(Cut, Kept, Dropped),
    Dropped = [_|_],
    findall([N], member(N, Kept), Parts),
    ord_subtract(A, Dropped, A1),
    alloc_points(Dropped, P), Budget1 is Budget + P.

%  Connected parts of a sorted set
components([], []).
components([N|Ns], [C|Cs]) :-
    reach([N|Ns], [N], [N], C),
    ord_subtract(Ns, C, Rest),
    components(Rest, Cs).

%  Join each part to Comp, closest part first (shortest path, ties to the
%  smallest node), adding fewer than Budget points in all; fails otherwise. A
%  BFS level is a point (the few free nodes aside: the bound may then miss a
%  move, never take a worse one). The BFS
%  goes from the parts (small) to Comp (large): the tree is undirected.
rejoin([], _, Comp, _, _, Comp).
rejoin([P|Ps], Ctx, Comp, Av, Budget, Out) :-
    ord_union([P|Ps], Srcs),
    tk_bfs(Ctx, Srcs, Av, Comp, first(Budget), [_-Path|_]),
    Path = [S|_],
    partition(ord_memberchk(S), [P|Ps], Hit, Rest),
    sort(Path, PathS), ord_subtract(PathS, Comp, New0), ord_subtract(New0, Srcs, New),
    alloc_points(New, Cost), Budget1 is Budget - Cost,
    ord_union([Comp, PathS|Hit], Comp1),
    rejoin(Rest, Ctx, Comp1, Av, Budget1, Out).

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
