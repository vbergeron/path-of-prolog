:- encoding(utf8).
/*  Chargement des faits déjà écrits par import_tree.pl

    ?- load_tree('1.0.0').      % consulte les fichiers de facts/1.0.0/
    ?- restrict_to(47175, 12).  % (tests) ne garder qu'un sous-ensemble en mémoire
*/
:- use_module(library(lists)).
:- use_module(library(ordsets)).
:- use_module(library(aggregate)).

tree_domains([graph, content, rules, classes, layout]).

load_tree(Tag) :-
    tree_domains(Ds),
    forall(member(D, Ds),
           ( format(atom(F), 'facts/~w/~w.pl', [Tag, D]),
             (   exists_file(F)
             ->  load_files(F, [if(true), silent(true)])
             ;   throw(error(existence_error(file, F),
                             context(load_tree/1, 'lancer d\'abord : swipl import_tree.pl TAG')))
             ) )),
    aggregate_all(count, node(_,_,_), NN),
    aggregate_all(count, link(_,_), NL),
    print_message(informational, format("Arbre ~w chargé : ~w noeuds, ~w arêtes", [Tag, NN, NL])).

%% ---------------------------------------------------------------- sous-ensemble

%  Garde les noeuds à =< Depth sauts de Start (arbre principal),
%  plus les ascendances dont l'entrée est conservée.
restrict_to(Start, Depth) :-
    bfs_levels([Start], [Start], Depth, Keep0),
    findall(A, ( member(S, Keep0), asc_entry(S, AS), node_ascendancy(AS, Asc),
                 node_ascendancy(A, Asc) ), As),
    ord_union(Keep0, As, Keep1), sort(Keep1, Keep),
    forall(( node(Id, _, _), \+ ord_memberchk(Id, Keep) ), drop(Id)),
    length(Keep, N),
    print_message(informational, format("Sous-ensemble : ~w noeuds", [N])).

bfs_levels(_, Seen, 0, Seen) :- !.
bfs_levels([], Seen, _, Seen) :- !.
bfs_levels(Front, Seen, D, Keep) :-
    findall(M, ( member(N, Front), ( link(N, M) ; link(M, N) ),
                 \+ ord_memberchk(M, Seen) ), Ms0),
    sort(Ms0, Ms), ord_union(Seen, Ms, Seen1),
    D1 is D - 1,
    bfs_levels(Ms, Seen1, D1, Keep).

node_keyed([ node/3, link/2, asc_entry/2, node_ascendancy/2, jewel_slot/1,
             stat/3, stat_tag/2, mod/3, flag/2, granted/3, granted_skill/2,
             granted_skill_stat/2, flavour/2, prop/3, choice/2, variant/2,
             unlock_constraint/3, recipe/2, keystone_radius/2,
             node_orbit/4, pos/3, arc/3 ]).

drop(Id) :-
    node_keyed(L),
    forall(member(F/A, L),
           ( functor(H, F, A), arg(1, H, Id), retractall(H) )),
    retractall(link(_, Id)), retractall(asc_entry(_, Id)), retractall(arc(_, Id, _)),
    retractall(choice(_, Id)), retractall(start(_, Id)), retractall(asc_override(_, Id, _)).
