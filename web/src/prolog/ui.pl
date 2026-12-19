:- encoding(utf8).
/*  Bridge between the web interface and the model (loaded after model.pl and load_tree/1)

    Every ui_* predicate produces a JSON term (dicts, lists, numbers,
    strings) that ui_run/2 serialises. Prolog terms (effect(E), errors...)
    are passed on as text.
*/
:- use_module(library(json)).
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(yall)).
:- use_module(library(aggregate)).
:- use_module(library(pairs)).

%% ================================================================ execution

%  ui_run(+Text, -Json)  Text is a goal where the variable Out holds the result
ui_run(Text, Json) :-
    catch(ui_run_(Text, R), E, ( ui_error_text(E, Msg), R = _{ok:false, error:Msg} )),
    atom_json_dict(Json, R, [width(0)]).

ui_run_(Text, R) :-
    term_string(G, Text, [variable_names(Vs)]),
    (   memberchk('Out'=Out, Vs) -> true ; Out = null ),
    (   call(G) -> R = _{ok:true, value:Out} ; R = _{ok:false, error:"Goal failed."} ).

ui_error_text(E, Msg) :-
    (   catch(message_to_codes(E, Codes), _, fail)
    ->  string_codes(Msg, Codes)
    ;   term_string(E, Msg)
    ).

message_to_codes(E, Codes) :-
    '$messages':translate_message(E, Lines, []),
    with_output_to(codes(Codes), print_message_lines(current_output, '', Lines)).

%% ================================================================ console

%  ui_query(+Text, +Max, -Json): up to Max solutions, output captured
ui_query(Text, Max, Json) :-
    catch(ui_query_(Text, Max, R), E, ( ui_error_text(E, Msg), R = _{ok:false, error:Msg, output:""} )),
    atom_json_dict(Json, R, [width(0)]).

ui_query_(Text, Max, R) :-
    term_string(G, Text, [variable_names(Vs0)]),
    exclude([N=_]>>sub_atom(N, 0, _, _, '_'), Vs0, Vs),
    Max1 is Max + 1,
    with_output_to(string(Out),
        catch(findall(Vs, limit(Max1, call(user:G)), Sols0), E, true)),
    (   nonvar(E)
    ->  ui_error_text(E, Msg), R = _{ok:false, error:Msg, output:Out}
    ;   length(Sols0, N),
        (   N > Max -> length(Sols, Max), append(Sols, _, Sols0), More = true
        ;   Sols = Sols0, More = false
        ),
        maplist(binding_dicts, Sols, Ds),
        R = _{ok:true, solutions:Ds, more:More, output:Out}
    ).

binding_dicts(Vs0, L) :-
    exclude([_=V]>>var(V), Vs0, Vs),            % variables left unbound: not shown
    maplist(binding_dict, Vs, L).
binding_dict(N=V, _{name:N, value:S}) :-
    format(string(S), "~W", [V, [quoted(true), portray(true), max_depth(60), spacing(next_argument)]]).

%% ================================================================ tree

ui_tree(_{nodes:Ns, links:Ls, classes:Cs, ascendancies:As}) :-
    findall([Id, K, Name, X, Y, A],
            ( node(Id, K, Name), pos(Id, X, Y),
              ( node_ascendancy(Id, A0) -> A = A0 ; A = null ) ),
            Ns),
    findall(L, ( link(A, B), link_json(A, B, L) ), Ls),
    findall(_{name:C, start:S, base:[Str, Dex, Int], ascendancies:Ascs},
            ( class(_, C, Str, Dex, Int), start(C, S),
              findall(Id, asc_of(C, Id, _), Ascs) ),
            Cs),
    findall(_{id:Id, class:C, name:N, graph:G},
            ( ascendancy(Id, C, N), N \== "", once(asc_graph(Id, G)) ),
            As).

%  Straight link [A,B] or arc around the group centre [A,B,Cx,Cy]
link_json(A, B, [A, B, Cx, Cy]) :-
    node_orbit(A, G, O, _), O > 0, node_orbit(B, G, O, _),
    group(G, Cx, Cy), !.
link_json(A, B, [A, B]).

%% ================================================================ nodes

ui_node(Id, D) :-
    node(Id, K, Name),
    ( node_ascendancy(Id, A0) -> A = A0 ; A = null ),
    ref_stats(Id, Stats),
    findall(F, flag(Id, F), Flags),
    findall(S, granted_skill(Id, S), Skills),
    ( flavour(Id, Fl) -> true ; Fl = null ),
    findall(_{option:OS, label:Lab, stats:OSt, requires:RS},
            ( slot_option(Id, O, Ref, Req),
              term_string(O, OS), option_label(O, Lab),
              ref_stats(Ref, OSt), req_text(Req, RS) ),
            Opts),
    findall(MS, ( mechanic(Id, M), M \= choose_one(_), term_string(M, MS) ), Mechs),
    findall(U, ( gate(Id, C), cond_allocated(C, U) ), Unlocks0), sort(Unlocks0, Unlocks),
    findall(_{when:W, stats:OvSt},
            ( alternative(Id, R, C), cond_text(C, W), ref_stats(R, OvSt) ), Overrides),
    D = _{id:Id, kind:K, name:Name, ascendancy:A, stats:Stats, flags:Flags,
          skills:Skills, flavour:Fl, options:Opts, mechanics:Mechs,
          requires:Unlocks, overrides:Overrides}.

ref_stats(Ref, Stats) :- findall(S, stat(Ref, _, S), Stats).

req_text(none, null) :- !.
req_text(R, S) :- term_string(R, S).

%  ui_search(+Class, +Text, +Max, -L): by name, then by stat text
%  (case-insensitive); ascendancies limited to those of the class
ui_search(Class, Text, Max, L) :-
    string_lower(Text, T),
    findall(Rank-Id, ( search_hit(T, Id, Rank), class_node(Class, Id) ), Hits0),
    keysort(Hits0, Hits1), pairs_values(Hits1, Ids0),
    list_to_set(Ids0, Ids1),
    ( length(Ids, Max), append(Ids, _, Ids1) -> true ; Ids = Ids1 ),
    findall(_{id:Id, kind:K, name:N, ascendancy:A, match:M},
            ( member(Id, Ids), node(Id, K, N),
              ( node_ascendancy(Id, A0) -> A = A0 ; A = null ),
              ( match_line(T, Id, M0) -> M = M0 ; M = null ) ),
            L).

class_node(Class, Id) :-
    (   node_ascendancy(Id, G)
    ->  once(( ascendancy(Asc, Class, _), asc_graph(Asc, G) ))
    ;   \+ ( node(Id, start, _), \+ start(Class, Id) )
    ).

%  Rank: node kind first, then match quality
search_hit(T, Id, R) :-
    node(Id, K, N), K \== attribute, K \== mastery,
    string_lower(N, LN),
    (   sub_string(LN, 0, _, _, T) -> R0 = 0
    ;   sub_string(LN, _, _, _, T) -> R0 = 1
    ;   match_line(T, Id, _) -> R0 = 3
    ),
    kind_rank(K, KR), R is KR + 2 * R0.

match_line(T, Id, S) :- stat(Id, _, S), string_lower(S, LS), sub_string(LS, _, _, _, T), !.

kind_rank(keystone, 0).
kind_rank(notable, 1).
kind_rank(jewel, 2).
kind_rank(small, 3).
kind_rank(_, 4).

%% ================================================================ paths

%  ui_path(+Class, +Asc, +Alloc, +Target, -D): shortest path to add
%  Target to the build (from the allocation, or from the start if empty)
ui_path(Class, Asc, Alloc, Target, _{path:Path, points:P}) :-
    partition(asc_node, Alloc, AscAl, Main),
    (   asc_node(Target)
    ->  Asc \== none,
        once(asc_start(Asc, S)),
        ( AscAl == [] -> From = [S] ; From = AscAl ),
        shortest_path(ctx(Class, Asc, []), From, Target, Path0)
    ;   start(Class, S),
        ( Main == [] -> From = [S] ; From = Main ),
        shortest_path(ctx(Class, Asc, AscAl), From, Target, Path0)
    ),
    exclude(in_list(Alloc), Path0, Path),
    alloc_points(Path, P).

%  (helper predicates rather than lambdas: a variable repeated in several
%  lambdas of the same clause would be shared between them)
asc_node(I) :- node_ascendancy(I, _).
in_list(L, X) :- memberchk(X, L).

%% ================================================================ builds

%  ui_plan(+Class, +Asc, +Targets, +AscTargets, +Constraints, +Objective, -D)
ui_plan(Class, Asc, Targets, AscTargets, Cs, Obj, D) :-
    (   plan_build(Class, [asc(Asc), asc_targets(AscTargets), targets(Targets)], B0)
    ->  B0 = build(_, _, Alloc, _),
        ui_solve(Class, Asc, Alloc, Cs, Obj, D)
    ;   D = _{planned:false}
    ).

%  ui_solve(+Class, +Asc, +Alloc, +Constraints, +Objective, -D)
ui_solve(Class, Asc, Alloc0, Cs, Obj, D) :-
    sort(Alloc0, Alloc),
    B0 = build(Class, Asc, Alloc, []),
    (   catch(solve_choices(B0, Cs, Obj, B), _, fail)
    ->  Solved = true
    ;   B = B0, Solved = false
    ),
    build_report(B, Solved, D).

build_report(B, Solved, D) :-
    B = build(_, _, Alloc, Choices),
    build_errors(B, Es0), maplist(term_string, Es0, Es),
    build_points(B, MP, AP),
    build_budget(B, 0, Extra),
    catch(build_attributes(B, [S, Dx, I]), _, (S = null, Dx = null, I = null)),
    findall(_{node:Id, name:N, option:OS, label:Lab},
            ( member(Id-O, Choices), node(Id, _, N), term_string(O, OS), option_label(O, Lab) ),
            Ch),
    findall(MS, ( active(B, M), M \= choose_one(_), M \= unlocks(_), M \= replaces(_, _),
                  term_string(M, MS) ), Ms0),
    sort(Ms0, Ms),
    catch(build_summary(B, Lines), _, Lines = []),
    findall(_{value:V, template:T}, member(V-T, Lines), Sum),
    catch(ui_build_skills(B, Skills), _, Skills = []),
    D = _{planned:true, solved:Solved, alloc:Alloc, choices:Ch, errors:Es,
          main_points:MP, asc_points:AP, extra_points:Extra,
          attributes:_{str:S, dex:Dx, int:I}, effects:Ms, summary:Sum, skills:Skills}.

%  Skills granted by the build, with what each of their skills is (spell,
%  attack, hit...), its keywords and the build's stat lines that apply to it
ui_build_skills(B, L) :-
    build_skills(B, Gs),
    findall(_{name:Name, gem:GJ, level:Lv, node:Node, skills:Ss},
            ( member(granted(G, Name, Lv, R), Gs),
              ( G == none -> GJ = null ; GJ = G ),
              ( integer(R) -> Node = R ; Node = null ),
              findall(SD, ( gem_skill(G, _, S), ui_skill(B, S, SD) ), Ss) ),
            L).

ui_skill(B, S, _{id:S, name:N, is:Ps, keywords:Ks, stats:Sum}) :-
    skill(S, N, _),
    findall(P, skill_is(S, P), Ps),
    skill_keywords(S, Ks),
    build_skill_summary(B, S, Lines),
    findall(_{value:V, template:T}, member(V-T, Lines), Sum).

%  ui_gem(+Name, -D): a gem, its skills (level 1 and 20) and compatible supports
ui_gem(Name, _{id:G, name:Name, type:T, tags:Tags, skills:Ss, supports:Sups}) :-
    gem_named(Name, G), !,
    gem(G, _, T, _),
    findall(K, gem_tag(G, K), Tags),
    findall(_{id:S, name:SN, is:Ps, keywords:Ks, level1:T1, level20:T20},
            ( gem_skill(G, _, S), skill(S, SN, _),
              findall(P, skill_is(S, P), Ps), skill_keywords(S, Ks),
              ui_level_texts(S, 1, T1), ui_level_texts(S, 20, T20) ),
            Ss),
    findall(SN2, ( gem_supports(SG, G), released(SG), gem(SG, SN2, _, _) ), Sups0),
    sort(Sups0, Sups).

%  Texts of every stat set at a level; a labelled sub-skill prefixes its texts
ui_level_texts(S, Lv, Ts) :-
    findall(T, ( skill_texts_at(S, Set, Lv, L), member(T0, L),
                 (   Set > 0, skill_set(S, Set, Lab), Lab \== ""
                 ->  format(string(T), "~w: ~w", [Lab, T0])
                 ;   T = T0
                 ) ),
            Ts0),
    list_to_set(Ts0, Ts).

%% ================================================================ ascendancies

ui_asc_notables(Asc, L) :-
    findall(_{id:Id, name:N, points:P}, asc_notable(Asc, Id, N, P), L0),
    sort(points, @=<, L0, L).

%  Summable stat templates (for the solver's stat(Template))
ui_templates(L) :- setof(T, R^V^mod(R, V, T), L).

%% ================================================================ editor

%  ui_consult(+File, -Json): (re)consults a file, with its errors and warnings
:- dynamic ui_capturing/0, ui_msg/2.
:- multifile user:message_hook/3.

user:message_hook(_, Kind, Lines) :-
    ui_capturing, memberchk(Kind, [error, warning]),
    with_output_to(string(S0), print_message_lines(current_output, kind(Kind), Lines)),
    split_string(S0, "", "\n", [S1]),
    (   source_location(F, L), \+ sub_string(S1, _, _, _, F)
    ->  format(string(S), "~w:~w:~n~w", [F, L, S1])
    ;   S = S1
    ),
    assertz(ui_msg(Kind, S)),
    fail.

ui_consult(File, Json) :-
    retractall(ui_msg(_, _)),
    setup_call_cleanup(
        assertz(ui_capturing),
        catch(( load_files(File, [if(true)]) -> Ok = true ; Ok = false ), E,
              ( Ok = false, ui_error_text(E, Msg), assertz(ui_msg(error, Msg)) )),
        retractall(ui_capturing)),
    findall(_{kind:K, text:T}, ui_msg(K, T), Ms),
    aggregate_all(count, ui_msg(error, _), NE),
    ( Ok == true, NE =:= 0 -> Ok1 = true ; Ok1 = false ),
    atom_json_dict(Json, _{ok:Ok1, messages:Ms}, [width(0)]).
