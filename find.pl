:- encoding(utf8).
/*  Toolkit, lot 2: finding nodes, describing them, dependencies

      find_nodes(Filters, Ids)       nodes matching every filter (data, no goal)
      node_info(Ctx, Id, Info)       what a node is and gives, as a list of Key(Value)
      requires(Ctx, Id, Ids)         nodes on EVERY path from the tree's root to Id
      dependents(Ctx, Id, Ids)       nodes of the tree that can only be reached through Id

    Filters (a list, all must hold):
      kind(K) | kind([K...])         notable, keystone, small, attribute, jewel...
      name(Text)                     substring of the name, case ignored
      stat(Text)                     substring of a stat line, case ignored (the node's
                                     effect in the context, or one of its options)
      tag(Keyword)                   keyword tag of a stat line (stat_tag/2), e.g. "Block",
                                     "Shield" (equipped shield, not Energy Shield), "Bleeding"
      tree(main) | tree(asc) | tree(asc(AscId))
      mechanic(M)                    e.g. mechanic(grants_skill(_)), mechanic(passive_points(_))
      allocatable                    not a start, not an option of a multiple choice
      ctx(Ctx)                       effects as in this context (class overrides), and
                                     only the nodes this class/ascendancy can use
      within(Ctx, Alloc, Max)        at =< Max points from Alloc; the result is then
                                     sorted by distance (reachable_within/4)
      not(Filter) | any([Filters])
    Without within/3, Ids are sorted by Id.
*/
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(pairs)).
:- use_module(library(ordsets)).

find_nodes(Filters, Ids) :-
    must_be(list, Filters),
    filters_ctx(Filters, Ctx),
    (   memberchk(within(WC, WA, Max), Filters)
    ->  reachable_within(WC, WA, Max, Pairs), pairs_keys(Pairs, Cands)
    ;   findall(I, node(I, _, _), Cands0), sort(Cands0, Cands)
    ),
    include(match_all(Ctx, Filters), Cands, Ids).

filters_ctx(Fs, Ctx) :-
    (   memberchk(ctx(C), Fs) -> Ctx = C
    ;   memberchk(within(C, _, _), Fs) -> Ctx = C
    ;   Ctx = none
    ).

match_all(Ctx, Fs, I) :- forall(member(F, Fs), match(F, Ctx, I)).

match(kind(K), _, I) :- !, node(I, Kd, _), ( is_list(K) -> memberchk(Kd, K) ; Kd == K ).
match(name(S), _, I) :- !, node(I, _, N), icontains(N, S).
match(stat(S), Ctx, I) :- !,
    once(( node_ref_or_option(Ctx, I, R), stat(R, _, T), icontains(T, S) )).
match(tag(K), Ctx, I) :- !,
    once(( node_ref_or_option(Ctx, I, R), stat_tag(R, K) )).
match(tree(main), _, I) :- !, \+ node_ascendancy(I, _).
match(tree(asc), _, I) :- !, node_ascendancy(I, _).
match(tree(asc(A)), _, I) :- !, asc_graph(A, G), node_ascendancy(I, G).
match(mechanic(M), Ctx, I) :- !, tk_ref(Ctx, I, R), once(mechanic(R, M)).
match(allocatable, _, I) :- !,
    node(I, K, _), \+ memberchk(K, [start, asc_start]),
    \+ flag(I, isMultipleChoiceOption).
match(ctx(_), Ctx, I) :- !, usable_in(Ctx, I).
match(within(_, _, _), _, _) :- !.
match(not(F), Ctx, I) :- !, \+ match(F, Ctx, I).
match(any(Fs), Ctx, I) :- !, once(( member(F, Fs), match(F, Ctx, I) )).
match(F, _, _) :- throw(error(domain_error(find_filter, F), context(find_nodes/2, _))).

icontains(Text, Sub) :-
    string_lower(Text, T), string_lower(Sub, S), sub_string(T, _, _, _, S), !.

%  Effect of a node in a context (none: the node itself)
tk_ref(none, I, I) :- !.
tk_ref(Ctx, I, R) :- tk_class_asc(Ctx, C, A), base_ref(ctx(C, A, []), I, R).

%  The node's effect, or one of its options (variants, multiple choice;
%  not the generic attribute options)
node_ref_or_option(Ctx, I, R) :- tk_ref(Ctx, I, R).
node_ref_or_option(_, I, R) :- \+ node(I, attribute, _), slot_option(I, _, R, _).

%  Usable by the context's class and ascendancy
usable_in(Ctx, I) :-
    tk_class_asc(Ctx, C, A),
    (   node_ascendancy(I, G) -> A \== none, asc_graph(A, G)
    ;   passable(ctx(C, A, []), I)
    ;   unlock_constraint(I, _, _)          % locked, but can be unlocked
    ).

%% ================================================================ node_info

/*  node_info(+Ctx, +Id, -Info): [id, name, kind, tree, cost, ref (effect in
    the context), stats, tags, options([opt(Option, Label, Stats, Required)]),
    gates (conditions to traverse it), mechanics, alternatives([Ref-Condition]),
    neighbours]. Ctx may be none.
*/
node_info(Ctx, Id, Info) :-
    node(Id, K, N), node_tree(Id, T), cost(Id, C),
    tk_ref(Ctx, Id, R),
    findall(Tx, stat(R, _, Tx), Stats),
    findall(Tg, stat_tag(R, Tg), Tags0), sort(Tags0, Tags),
    findall(opt(O, L, OTx, Req),
            ( slot_option(Id, O, ORef, Req), option_label(O, L),
              findall(X, stat(ORef, _, X), OTx) ),
            Opts),
    findall(G, gate(Id, G), Gates),
    findall(M, ( mechanic(R, M), M \= choose_one(_) ), Ms),
    findall(R2-Cd, alternative(Id, R2, Cd), Alts),
    findall(J, adj(Id, J), Ns0), sort(Ns0, Ns),
    Info = [id(Id), name(N), kind(K), tree(T), cost(C), ref(R), stats(Stats), tags(Tags),
            options(Opts), gates(Gates), mechanics(Ms), alternatives(Alts), neighbours(Ns)].

%% ================================================================ dependencies

%  Context with its own allocation (for the unlocks)
dep_ctx(Ctx, C1) :-
    (   Ctx = ctx(_, _, L) -> true ; L = [] ),
    alloc_ctx(Ctx, L, C1).

/*  requires(+Ctx, +Id, -Ids): the nodes (root excluded) through which every
    path from the root of Id's tree goes: allocating Id means allocating
    them. In path order. Throws if Id cannot be reached in the context.
*/
requires(Ctx, Id, Ids) :-
    node_tree(Id, Tree), tree_root(Ctx, Tree, R),
    dep_ctx(Ctx, C1),
    (   tk_bfs(C1, [R], [], [Id], first, [Id-Path])
    ->  true
    ;   throw(error(existence_error(path_to, Id), context(requires/3, _)))
    ),
    findall(X, ( member(X, Path), X \== R, X \== Id,
                 tk_bfs(C1, [R], [X], [Id], first, []) ),
            Ids).

/*  dependents(+Ctx, +Id, -Ids): the nodes of Id's tree that are reachable
    from the root, but no longer once Id is removed: they all depend on Id.
*/
dependents(Ctx, Id, Ids) :-
    node_tree(Id, Tree), tree_root(Ctx, Tree, R),
    dep_ctx(Ctx, C1),
    findall(N, node_tree(N, Tree), All),
    tk_bfs(C1, [R], [], All, all, F1), pairs_keys(F1, K1),
    (   Id == R -> K2 = []
    ;   tk_bfs(C1, [R], [Id], All, all, F2), pairs_keys(F2, K2)
    ),
    ord_subtract(K1, K2, D), ord_del_element(D, Id, Ids).
