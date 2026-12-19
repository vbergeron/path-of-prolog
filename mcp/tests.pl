:- encoding(utf8).
/*  Tests of the MCP server's tools, on the local checkout (no download)

    swipl -g run_tests -t halt mcp/tests.pl
*/
:- use_module(library(plunit)).
:- prolog_load_context(directory, D), atom_concat(D, '/server.pl', F), consult(F).
:- assertz(pop_mcp:main_started).    % do not start serving stdin after loading

:- prolog_load_context(directory, D), file_directory_name(D, Root),
   retractall(pop_mcp:config(_, _)),
   forall(member(K-V, [repo-'vbergeron/path-of-prolog', release-latest, tree-default,
                       dir-Root, cache-'/nonexistent']),
          assertz(pop_mcp:config(K, V))).

ok(Tool, Args, Text) :-
    pop_mcp:call_tool(Tool, Args, T), string(T), Text = T.
refused(Tool, Args, Text) :-
    catch(( pop_mcp:call_tool(Tool, Args, R), R = error(Text) ), E,
          pop_mcp:error_text(E, Text)).
query(Q, Text) :- ok(query, _{query:Q}, Text).
query_refused(Q) :- refused(query, _{query:Q}, _).
contains(Text, Sub) :- sub_string(Text, _, _, _, Sub).

:- begin_tests(mcp_query).

test(model_queries) :-
    query("gem_named(\"Fireball\", G), gem_main_skill(G, S), skill_keywords(S, Ks)", T1),
    assertion(contains(T1, "\"Projectile\"")),
    query("plan_build(\"Warrior\", [targets([1087, 52392, 14540])], B0), solve_choices(B0, [str >= 40, dex >= 25], max(str), B), build_attributes(B, Attrs)", T2),
    assertion(contains(T2, "Attrs = [40, 27, 7]")),
    query("start(\"Ranger\", RS), nearest(\"Ranger\", [RS], [I]>>node(I, attribute, _), P)", T3),
    assertion(contains(T3, "P = ")).
test(output_captured) :-
    query("format(\"hello~n\")", T), assertion(contains(T, "hello")).
test(limits_solutions) :-
    ok(query, _{query:"between(1, 10, X)", max_solutions:3}, T),
    assertion(contains(T, "more than 3 solutions")).
test(sandbox_refuses) :-
    forall(member(Q, ["shell(id)", "open('/etc/passwd', read, _)", "halt",
                      "atom_to_term('shell(id)', G, _), call(G)",
                      "format(user_output, \"x\", [])", "set_prolog_flag(stack_limit, 1)",
                      "thread_create(true, _, [])", "nb_setval(k, 1)"]),
           assertion(query_refused(Q))).
test(no_module_qualification) :-
    forall(member(Q, ["user:assertz(zz)", "pop_mcp:assertz(config(dir, '/'))",
                      "pop_mcp:config(K, V)", "lists:assertz(zz)",
                      "user:asserta(term_expansion(_, _))"]),
           assertion(query_refused(Q))).
test(facts_cannot_be_changed) :-
    %  retractall either raises (static) or acts on the query's own module
    catch(pop_mcp:call_tool(query, _{query:"retractall(node(_, _, _)), retract(link(_, _))"}, _), _, true),
    query("predicate_property(node(_, _, _), dynamic)", T0),
    assertion(contains(T0, "false.")),
    query("aggregate_all(count, node(_, _, _), N)", T),
    assertion(contains(T, "N = 5592")).
test(asserts_do_not_outlive_the_query) :-
    query("assertz(gem(a, b, c, d))", _),
    query("aggregate_all(count, gem(_, _, _, _), N)", T),
    assertion(contains(T, "N = 1492")).
test(stack_limit) :-
    refused(query, _{query:"numlist(1, 100000000, _)"}, T),
    assertion(contains(T, "Stack limit")).
test(timeout_cannot_be_swallowed) :-
    get_time(T0),
    refused(query, _{query:"repeat, catch(between(1, inf, _), _, true), fail", timeout:1}, T),
    get_time(T1),
    assertion(contains(T, "time limit")),
    assertion(T1 - T0 < 3).

:- end_tests(mcp_query).

:- begin_tests(mcp_names).

test(invalid_release_names) :-
    forall(member(R, ['../../etc', '/abs', '-x', 'a b']),
           assertion(catch(( pop_mcp:check_name(R, release), fail ), _, true))).
test(read_file_stays_in_release) :-
    refused(read_file, _{path:"../../etc/passwd"}, _),
    refused(read_file, _{path:"/etc/passwd"}, _),
    ok(read_file, _{path:"model.pl", limit:2}, T),
    assertion(contains(T, "encoding")).

:- end_tests(mcp_names).
