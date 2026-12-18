:- encoding(utf8).
/*  Modèle de l'arbre des passifs PoE2 — graphe et chemins
    Les faits viennent de facts/<Tag>/ (tree.pl : load_tree/1).

    Un contexte Ctx est soit une Classe (chaîne), soit ctx(Classe, Asc, Alloués) :
    il décide quels noeuds sont traversables (départs des autres classes,
    noeuds à déverrouiller comme ceux de The Unseen Path de l'Oracle).
*/

:- use_module(library(lists)).
:- use_module(library(pairs)).
:- use_module(library(aggregate)).
:- use_module(library(ordsets)).

%% Adjacence
adj(A, B) :- link(A, B).
adj(A, B) :- link(B, A).

%% Contexte
ctx_class(ctx(C, _, _), C) :- !.
ctx_class(C, C).
ctx_asc(ctx(_, A, _), A) :- !.
ctx_asc(_, none).
ctx_alloc(ctx(_, _, L), L) :- !.
ctx_alloc(_, []).
ctx_with_alloc(Ctx, L, ctx(C, A, L)) :- ctx_class(Ctx, C), ctx_asc(Ctx, A).

%  Un noeud est traversable s'il n'est pas le départ d'une autre classe
%  et si ses conditions de déverrouillage sont remplies dans le contexte.
passable(Ctx, Id) :-
    ctx_class(Ctx, Class),
    \+ ( node(Id, start, _), \+ start(Class, Id) ),
    unlocked(Ctx, Id).

unlocked(Ctx, Id) :-
    (   unlock_constraint(Id, Ns, A)
    ->  ( A == none -> true ; ctx_asc(Ctx, Asc), asc_matches(Asc, A) ),
        ctx_alloc(Ctx, L),
        forall(member(N, Ns), memberchk(N, L))
    ;   true
    ).

%  Une ascendance "b" (Abyssal Lich) compte comme celle dont elle réutilise le graphe
asc_matches(Asc, Asc) :- !.
asc_matches(Asc, A) :- Asc \== none, asc_graph(Asc, A).

%  Graphe d'une ascendance : le sien, ou celui des noeuds qu'elle remplace
asc_graph(Asc, G) :-
    (   node_ascendancy(_, Asc) -> G = Asc
    ;   once(asc_override(Asc, Id, _)), node_ascendancy(Id, G)
    ).

%% Coût en points d'un noeud : départs et noeuds gratuits valent 0
cost(Id, 0) :- node(Id, K, _), memberchk(K, [start, asc_start]), !.
cost(Id, 0) :- flag(Id, isFree), !.
cost(_, 1).
%% ---------- Plus court chemin (BFS, coût = nombre de noeuds) ----------
%  shortest_path(+Ctx, +From:list, +To, -Path)  From = ensemble déjà alloué
%  Les noeuds de From sont ajoutés aux alloués du contexte (déverrouillages).
shortest_path(Ctx0, From, To, Path) :-
    ctx_alloc(Ctx0, L0), append(L0, From, L), ctx_with_alloc(Ctx0, L, Ctx),
    findall(F-[F], member(F, From), Frontier),
    sort(From, Seen),
    bfs(Ctx, Frontier, To, Seen, RevPath),
    reverse(RevPath, Path).

%  BFS niveau par niveau : la frontière entière est développée d'un coup
bfs(_, Frontier, To, _, P) :- memberchk(To-P, Frontier), !.
bfs(Ctx, Frontier, To, Seen, Out) :-
    Frontier \== [],
    findall(M-[M|P],
            ( member(N-P, Frontier), adj(N, M),
              \+ ord_memberchk(M, Seen), passable(Ctx, M) ),
            Next0),
    sort(1, @<, Next0, Next),           % un seul chemin par noeud
    pairs_keys(Next, Ms),
    ord_union(Seen, Ms, Seen1),
    bfs(Ctx, Next, To, Seen1, Out).

%% Coût en points depuis le départ de la classe du contexte
points_to(Ctx, Target, Points, Path) :-
    ctx_class(Ctx, Class), start(Class, S),
    shortest_path(Ctx, [S], Target, Path),
    alloc_points(Path, Points).

%% ---------- Ascendances ----------
%  Chaque ascendance est un graphe séparé qui part de son noeud asc_start.
asc_of(Class, AscId, Name) :- ascendancy(AscId, Class, Name), Name \== "".

asc_start(AscId, S) :- asc_graph(AscId, G), node_ascendancy(S, G), node(S, asc_start, _).

asc_points_to(AscId, Target, Points, Path) :-
    once(asc_start(AscId, S)),
    once(ascendancy(AscId, Class, _)),
    shortest_path(ctx(Class, AscId, []), [S], Target, Path),
    alloc_points(Path, Points).

%  Notables d'une ascendance avec leur coût depuis l'entrée
asc_notable(AscId, Id, Name, Points) :-
    asc_graph(AscId, G),
    node_ascendancy(Id, G), node(Id, notable, Name),
    \+ flag(Id, isMultipleChoiceOption),
    asc_points_to(AscId, Id, Points, _).

%% ---------- Validité d'une allocation de l'arbre principal ----------
%  Contient le départ, est connexe, et chaque noeud est traversable
%  dans le contexte (déverrouillages vérifiés sur l'allocation finale).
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

%% ---------- Planification vers plusieurs cibles (glouton) ----------
%  On relie à chaque étape la cible la plus proche de l'arbre déjà construit.
%  Heuristique (problème de Steiner) : bonne, pas toujours optimale.
%  plan(+Ctx, +Targets, -Alloc, -Points)  ;  plan_from(+Ctx, +Roots, ...) pour une ascendance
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

%% ---------- Stats (sans choix) ----------
total(Alloc, Template, Sum) :-
    aggregate_all(sum(V), (member(N, Alloc), mod(N, V, Template)), Sum).

summary(Alloc, Lines) :-
    findall(T-V, (member(N, Alloc), mod(N, V, T)), Ps),
    keysort(Ps, S), group_pairs_by_key(S, G),
    findall(Sum-T, (member(T-Vs, G), sum_list(Vs, Sum)), Lines).

notable_about(Tag, Id, Name) :-
    node(Id, Kind, Name), memberchk(Kind, [notable, keystone]),
    once(stat_tag(Id, Tag)).

%% ---------- Affichage ----------
show_path(Path) :-
    forall(member(N, Path), ( node(N, K, Name), format("  ~w ~w (~w)~n", [N, Name, K]) )).

%% ---------- Noeud le plus proche satisfaisant un but ----------
%  nearest(+Ctx, +From, :Goal, -Path)   une seule BFS, Goal appelé avec l'Id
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
