:- encoding(utf8).
/*  Import de l'arbre des passifs PoE2 -> fichiers de faits Prolog

    Étape à part : lit l'export officiel GGG et ÉCRIT les faits dans facts/<Tag>/.
    Le modèle (tree.pl, passives.pl, choices.pl) ne charge que ces fichiers.

        swipl import_tree.pl 1.0.0            % télécharge (cache) + écrit facts/1.0.0/
        swipl import_tree.pl 1.0.0 data.json  % depuis un JSON local

    Une "référence" Ref est soit un Id de noeud (entier), soit effect(E) :
    un effet qui n'est pas un noeud de l'arbre (skillOverrides, variantEffects).

    facts/<Tag>/graph.pl
      node(Id, Kind, Name)          Kind ∈ start|asc_start|small|notable|keystone|
                                           jewel|mastery|attribute
      link(A, B)                    arête non orientée (A < B), arbre et ascendances
      asc_entry(StartId, AscStart)  départ de classe -> départ d'ascendance
      node_ascendancy(Id, AscId)    jewel_slot(Id)
    facts/<Tag>/content.pl          (sur Ref)
      stat(Ref, I, Texte)  stat_tag(Ref, Tag)  mod(Ref, Valeur, Gabarit)
      flag(Ref, Flag)  granted(Ref, Quoi, N)  granted_skill(Ref, Nom)
      granted_skill_stat(Ref, Texte)  flavour(Ref, Texte)  prop(Ref, Clé, Valeur)
    facts/<Tag>/rules.pl
      effect(E, IdTexte, Nom)       choice(Parent, OptionNoeud)   variant(Id, effect(E))
      asc_override(AscId, Id, effect(E))   unlock_constraint(Id, Noeuds, AscId|none)
      recipe(Id, Huiles)            keystone_radius(Id, Keystone)
    facts/<Tag>/classes.pl
      start(Classe, Id)  class(Index, Nom, Str, Dex, Int)
      ascendancy(AscId, Classe, Nom)  ascendancy_prop(AscId, Clé, Valeur)
    facts/<Tag>/layout.pl
      group(G, X, Y)  group_orbit(G, Orbite)  node_orbit(Id, G, Orbite, Index)
      pos(Id, X, Y)   arc(A, B, Orbite)       tree_info(Clé, Valeur)
*/
:- module(import_tree, [import_tree/1, import_tree/2]).

:- use_module(library(http/http_open)).
:- use_module(library(http/json)).
:- use_module(library(dcg/basics)).
:- use_module(library(apply)).
:- use_module(library(lists)).
:- use_module(library(pairs)).
:- use_module(library(ordsets)).
:- use_module(library(aggregate)).
:- use_module(library(filesex)).

:- initialization(cli, main).

cli :-
    current_prolog_flag(argv, Argv),
    (   Argv = [Tag]       -> import_tree(Tag)
    ;   Argv = [Tag, File] -> import_tree(Tag, File)
    ;   format(user_error, "usage: swipl import_tree.pl TAG [data.json]~n", []), halt(1)
    ).

%  Fichiers écrits et leurs prédicats
domain(graph,   [node/3, link/2, asc_entry/2, node_ascendancy/2, jewel_slot/1]).
domain(content, [stat/3, stat_tag/2, mod/3, flag/2, granted/3, granted_skill/2,
                 granted_skill_stat/2, flavour/2, prop/3]).
domain(rules,   [effect/3, choice/2, variant/2, asc_override/3, unlock_constraint/3,
                 recipe/2, keystone_radius/2]).
domain(classes, [start/2, class/5, ascendancy/3, ascendancy_prop/3]).
domain(layout,  [group/3, group_orbit/2, node_orbit/4, pos/3, arc/3, tree_info/2]).

facts(L) :- findall(P, (domain(_, Ps), member(P, Ps)), L).

:- facts(L), forall(member(P, L), dynamic(P)).

repo_url(Tag, URL) :-
    format(atom(URL),
           'https://raw.githubusercontent.com/grindinggear/poe2-skilltree-export/~w/data.json',
           [Tag]).

%% ================================================================ point d'entrée

import_tree(Tag) :-
    format(atom(Cache), 'poe2_tree_~w.json', [Tag]),
    (   exists_file(Cache) -> true
    ;   repo_url(Tag, URL), download(URL, Cache)
    ),
    import_tree(Tag, Cache).

import_tree(Tag, File) :-
    load_tree_file(File),
    format(atom(Dir), 'facts/~w', [Tag]),
    write_facts(Dir, Tag).

%% ================================================================ chargement

load_tree_file(File) :-
    setup_call_cleanup(open(File, read, In, [encoding(utf8)]),
                       json_read_dict(In, D, [value_string_as(string)]),
                       close(In)),
    import_dict(D).

download(URL, File) :-
    http_options(Opts),
    setup_call_cleanup(
        http_open(URL, In, [status_code(Code)|Opts]),
        ( Code == 200
        -> setup_call_cleanup(open(File, write, Out, [type(binary)]),
                              ( set_stream(In, type(binary)), copy_stream_data(In, Out) ),
                              close(Out))
        ;  throw(error(http_status(Code, URL), _))
        ),
        close(In)).

%  Proxy (HTTPS_PROXY) et certificats (SSL_CERT_FILE) depuis l'environnement
http_options(Opts) :-
    (   ( getenv('HTTPS_PROXY', P) ; getenv(https_proxy, P) ),
        parse_url(P, Parts), memberchk(host(H), Parts)
    ->  ( memberchk(port(Port), Parts) -> true ; Port = 80 ),
        ProxyOpt = [proxy(H:Port)]
    ;   ProxyOpt = []
    ),
    (   getenv('SSL_CERT_FILE', CA), exists_file(CA)
    ->  CAOpt = [cacerts([file(CA)])]
    ;   CAOpt = []
    ),
    append(ProxyOpt, CAOpt, Opts).

%% ================================================================ import

clear :-
    facts(L),
    forall(member(F/A, L), ( functor(H, F, A), retractall(H) )).

import_dict(D) :-
    clear,
    import_meta(D),
    import_classes(D.classes),
    import_groups(D.groups),
    dict_pairs(D.nodes, _, Pairs0),
    exclude([K-_]>>(K == root), Pairs0, Pairs),
    dict_pairs(D.skillOverrides, _, Ovs),             % effets d'abord :
    forall(member(K-O, Ovs), ( key_id(K, E), import_effect(E, O) )),  % les variantes s'y réfèrent
    forall(member(K-N, Pairs), ( key_id(K, Id), import_node(D.classes, Id, N) )),
    forall(member(K-N, Pairs), ( key_id(K, Id), import_edges(Id, N) )),
    forall(member(J, D.jewelSlots), assertz(jewel_slot(J))),
    report.

report :-
    aggregate_all(count, node(_,_,_), NN),
    aggregate_all(count, link(_,_), NL),
    aggregate_all(count, node_ascendancy(_,_), NA),
    aggregate_all(count, effect(_,_,_), NE),
    print_message(informational,
        format("Arbre importé : ~w noeuds (~w d'ascendance), ~w arêtes, ~w effets alternatifs",
               [NN, NA, NL, NE])).

import_meta(D) :-
    forall(( member(K, [tree, min_x, min_y, max_x, max_y]), get_dict(K, D, V) ),
           assertz(tree_info(K, V))).

import_classes(Classes) :-
    forall(nth0(I, Classes, C),
           ( assertz(class(I, C.name, C.base_str, C.base_dex, C.base_int)),
             forall(member(A, C.ascendancies), import_ascendancy(C.name, A)) )).

import_ascendancy(Class, A) :-
    ( get_dict(name, A, Name), Name \== null -> true ; Name = "" ),
    assertz(ascendancy(A.id, Class, Name)),
    dict_pairs(A, _, APs),                      % ordre des clés stable
    forall(( member(K-V0, APs), \+ memberchk(K, [id, name, overridePairs]), V0 \== null ),
           ( plain_value(V0, V), assertz(ascendancy_prop(A.id, K, V)) )),
    %  overridePairs : {noeud: effet} -> asc_override(Asc, Noeud, effect(E))
    (   get_dict(overridePairs, A, OP), is_dict(OP)
    ->  dict_pairs(OP, _, Ps),
        forall(member(K-E, Ps), ( key_id(K, Id), assertz(asc_override(A.id, Id, effect(E))) ))
    ;   true
    ).

import_groups(Groups) :-
    dict_pairs(Groups, _, Ps),
    forall(member(K-G, Ps),
           ( key_id(K, Id),
             assertz(group(Id, G.x, G.y)),
             forall(member(O, G.orbits), assertz(group_orbit(Id, O))) )).

key_id(K, Id) :- atom(K), !, atom_number(K, Id).
key_id(K, Id) :- string(K), !, number_string(Id, K).
key_id(K, K).

%% ---------------------------------------------------------------- noeuds

import_node(Classes, Id, N) :-
    kind(N, Kind),
    ( get_dict(name, N, Name) -> true ; Name = "" ),
    assertz(node(Id, Kind, Name)),
    (   get_dict(x, N, X0)
    ->  X is round(X0), Y is round(N.y), assertz(pos(Id, X, Y))
    ;   true
    ),
    assertz(node_orbit(Id, N.group, N.orbit, N.orbitIndex)),
    ( get_dict(ascendancyId, N, Asc) -> assertz(node_ascendancy(Id, Asc)) ; true ),
    forall(( get_dict(classStartIndex, N, CI), member(C, CI), nth0(C, Classes, Cl) ),
           assertz(start(Cl.name, Id))),
    forall(( get_dict(keystonesInRadius, N, KR), member(KS, KR) ),
           assertz(keystone_radius(Id, KS))),
    ( get_dict(recipe, N, R) -> assertz(recipe(Id, R)) ; true ),
    (   get_dict(unlockConstraint, N, UC)
    ->  ( get_dict(nodes, UC, UN) -> true ; UN = [] ),
        ( get_dict(ascendancy, UC, UA) -> true ; UA = none ),
        assertz(unlock_constraint(Id, UN, UA))
    ;   true
    ),
    ( get_dict(multipleChoiceParent, N, P) -> key_id(P, PId), assertz(choice(PId, Id)) ; true ),
    forall(( get_dict(variantEffects, N, VEs), member(VE, VEs) ),
           ( E = VE.effect,
             assertz(variant(Id, effect(E))),
             (   effect(E, _, _)
             ->  true                       % déjà décrit dans skillOverrides
             ;   assertz(effect(E, "", "")),
                 import_content(effect(E), VE)
             ) )),
    import_content(Id, N).

kind(N, start)     :- get_dict(classStartIndex, N, _), !.
kind(N, asc_start) :- get_dict(isAscendancyStart, N, true), !.
kind(N, keystone)  :- get_dict(isKeystone, N, true), !.
kind(N, jewel)     :- get_dict(isJewelSocket, N, true), !.
kind(N, mastery)   :- get_dict(isMastery, N, true), !.
kind(N, notable)   :- get_dict(isNotable, N, true), !.
kind(N, attribute) :- get_dict(isGenericAttribute, N, true), !.
kind(_, small).

%  Arêtes : out/in réunis ; un lien arbre <-> ascendance devient asc_entry/2
import_edges(Id, N) :-
    forall(( member(F, [out, in]), get_dict(F, N, Os), member(O, Os),
             O \== "root", key_id(O, B), B \== Id, node(B, _, _) ),
           add_edge(Id, B)),
    forall(( get_dict(connections, N, Cs), member(C, Cs),
             get_dict(orbit, C, Orb), Orb =\= 0, key_id(C.to, B) ),
           ( arc(Id, B, _) -> true ; assertz(arc(Id, B, Orb)) )).

add_edge(A, B) :-
    asc_side(A, SA), asc_side(B, SB),
    (   SA == SB
    ->  ( A < B -> L = link(A, B) ; L = link(B, A) ),
        ( call(L) -> true ; assertz(L) )
    ;   ( SA == main -> E = asc_entry(A, B) ; E = asc_entry(B, A) ),
        ( call(E) -> true ; assertz(E) )
    ).

asc_side(Id, S) :- ( node_ascendancy(Id, A) -> S = A ; S = main ).

%% ---------------------------------------------------------------- effets

import_effect(E, O) :-
    ( get_dict(id, O, SId) -> true ; SId = "" ),
    ( get_dict(name, O, Name) -> true ; Name = "" ),
    retractall(effect(E, _, _)),
    assertz(effect(E, SId, Name)),
    ( get_dict(ascendancyId, O, A) -> assertz(prop(effect(E), ascendancy, A)) ; true ),
    import_content(effect(E), O).

%% ---------------------------------------------------------------- contenu commun

import_content(Ref, N) :-
    ( get_dict(stats, N, Stats) -> true ; Stats = [] ),
    forall(nth0(I, Stats, S), import_stat(Ref, I, S)),
    dict_pairs(N, _, NPs),
    forall(( member(K-true, NPs), flag_key(K) ), assertz(flag(Ref, K))),
    forall(( granted_key(K, What), get_dict(K, N, V) ), assertz(granted(Ref, What, V))),
    (   get_dict(grantedSkill, N, GS)
    ->  skill_name(GS, SN), assertz(granted_skill(Ref, SN)),
        forall(skill_stat(GS, T), assertz(granted_skill_stat(Ref, T)))
    ;   true
    ),
    (   get_dict(flavourText, N, FT)
    ->  ( is_list(FT) -> atomic_list_concat(FT, '\n', FA), atom_string(FA, F) ; F = FT ),
        assertz(flavour(Ref, F))
    ;   true
    ),
    forall(( prop_key(K, P), get_dict(K, N, V), V \== null ), assertz(prop(Ref, P, V))).

flag_key(K) :- sub_atom(K, 0, _, _, is), \+ memberchk(K, [isNotable, isKeystone, isMastery,
                isJewelSocket, isGenericAttribute, isAscendancyStart]), !.
flag_key(hideConnection).

granted_key(grantedStrength, strength).
granted_key(grantedDexterity, dexterity).
granted_key(grantedIntelligence, intelligence).
granted_key(grantedPassivePoints, passive_points).
granted_key(passivePointsGranted, passive_points).
granted_key(weaponPassivePointsGranted, weapon_points).

prop_key(id, id).
prop_key(skill, skill).
prop_key(icon, icon).
prop_key(activeEffectImage, active_effect_image).

skill_name(GS, N) :-
    (   get_dict(baseType, GS, N0), N0 \== "" -> N = N0
    ;   get_dict(typeLine, GS, N0), N0 \== "" -> N = N0
    ;   get_dict(name, GS, N)
    ).

skill_stat(GS, T) :-
    get_dict(gemTabs, GS, Tabs), member(Tab, Tabs),
    get_dict(pages, Tab, Pages), member(P, Pages),
    get_dict(stats, P, Ss), member(S, Ss),
    clean_text(S, T, _).

import_stat(Ref, I, Raw) :-
    split_string(Raw, "\n", "", Lines),
    forall(member(L, Lines),
           ( clean_text(L, Text, Tags),
             assertz(stat(Ref, I, Text)),
             forall(member(T, Tags), ( stat_tag(Ref, T) -> true ; assertz(stat_tag(Ref, T)) )),
             ( string_codes(Text, Cs), one_number(Cs, V, Tpl) -> assertz(mod(Ref, V, Tpl)) ; true ) )).

clean_text(Raw, Text, Tags) :-
    string_codes(Raw, Cs),
    phrase(markup(Clean, Tags), Cs),
    string_codes(Text, Clean).

%% ================================================================ DCG

%  "[Hit|Hits] against you" -> texte "Hits against you", tags ["Hit"]
markup(Out, Tags) --> "[", string_without(`|]`, A), tag_rest(A, Disp), !,
    { string_codes(T, A), append(Disp, Rest, Out), Tags = [T|Ts] },
    markup(Rest, Ts).
markup(Out, Tags) --> "<", string_without(`>`, _), ">{", string_without(`}`, X), "}", !,
    { append(X, Rest, Out) },                     % "<underline>{Into The Shadows}"
    markup(Rest, Tags).
markup([C|Out], Tags) --> [C], !, markup(Out, Tags).
markup([], []) --> [].

tag_rest(_, D) --> "|", string_without(`]`, D), "]".
tag_rest(A, A) --> "]".

%  Une ligne avec exactement un nombre -> valeur + gabarit "#"
one_number(Cs, V, Tpl) :-
    phrase(numbers(Ns, TplCs), Cs),
    Ns = [V],
    string_codes(Tpl, TplCs).

numbers([N|Ns], [0'#|T]) --> number_tok(N), !, numbers(Ns, T).
numbers(Ns, [C|T]) --> [C], !, numbers(Ns, T).
numbers([], []) --> [].

number_tok(N) --> digits1(I), ( ".", digits1(F) -> { append(I, [0'.|F], Ds) } ; { Ds = I } ),
    { number_codes(N, Ds) }.
digits1([D|T]) --> digit(D), digits(T).

%% ================================================================ écriture

write_facts(Dir, Tag) :-
    make_directory_path(Dir),
    forall(domain(Name, Preds),
           ( format(atom(File), '~w/~w.pl', [Dir, Name]),
             write_domain(File, Tag, Name, Preds) )),
    print_message(informational, format("Faits écrits dans ~w/", [Dir])).

write_domain(File, Tag, Name, Preds) :-
    setup_call_cleanup(open(File, write, Out, [encoding(utf8)]),
        ( format(Out, ":- encoding(utf8).~n", []),
          format(Out, "%  Arbre des passifs PoE2 ~w — ~w (généré par import_tree.pl, ne pas éditer)~n~n",
                 [Tag, Name]),
          forall(member(P, Preds), format(Out, ":- dynamic ~q.~n", [P])),
          nl(Out),
          forall(member(F/A, Preds),
                 ( functor(H, F, A),
                   forall(H, portray_clause(Out, H)) )) ),
        close(Out)).

%  Un dict imbriqué devient une liste Clé-Valeur triée (terme ordinaire, stable)
plain_value(V, Ps) :- is_dict(V), !, dict_pairs(V, _, Ps).
plain_value(V, V).
