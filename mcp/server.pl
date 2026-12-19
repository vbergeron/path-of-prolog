:- encoding(utf8).
/*  MCP server (Model Context Protocol, JSON-RPC 2.0 over stdio) for the
    Path of Prolog database.

    It downloads a release of the repository (the release asset
    path-of-prolog-<tag>.tar.gz, or else GitHub's source archive of the tag
    or branch), keeps it in a cache, loads the model and the facts of a tree
    version, and lets an agent run Prolog queries against it.

    This file is self-contained, so it can be loaded straight from GitHub:

      swipl -q -g "use_module(library(http/http_load)),consult('https://raw.githubusercontent.com/vbergeron/path-of-prolog/main/mcp/server.pl')" -g mcp_main -- [OPTIONS]

    or from a local copy:

      swipl mcp/server.pl [OPTIONS]

    Options (each also read from an environment variable):
      --repo=OWNER/NAME   POP_REPO      default vbergeron/path-of-prolog
      --release=REF       POP_RELEASE   latest (default), a release tag, or a branch
      --tree=TAG          POP_TREE      tree version in facts/ (default: the newest)
      --cache=DIR         POP_CACHE     default $XDG_CACHE_HOME/path-of-prolog
      --dir=DIR           POP_DIR       use a local checkout instead of downloading

    Downloads honour HTTPS_PROXY and SSL_CERT_FILE; GITHUB_TOKEN, when set,
    is sent to api.github.com only (higher rate limit).

    Security: queries and definitions are untrusted. A query must pass
    library(sandbox) (safe_goal/1: no files, processes, network, flags,
    threads, global variables...), runs in its own thread with a stack limit
    and is aborted when its time is up. The facts are made static, so the
    database cannot be changed; what a query asserts lives in the module
    pop_query, emptied after each query. Module-qualified goals (M:G) are
    refused.
*/
:- module(pop_mcp, [mcp_main/0]).

:- use_module(library(http/json)).
:- use_module(library(http/http_open)).
:- use_module(library(http/http_stream)).    % chunked transfer encoding
:- use_module(library(process)).
:- use_module(library(filesex)).
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(yall)).
:- use_module(library(option)).
:- use_module(library(main)).
:- use_module(library(time)).
:- use_module(library(readutil)).
:- use_module(library(url)).
:- use_module(library(sandbox)).
:- use_module(library(occurs), [sub_term/2]).

:- initialization(mcp_main, main).

server_version('0.2.0').
protocol_versions(['2025-06-18', '2025-03-26', '2024-11-05']).

query_module(pop_query).           % queries run here; emptied after each one
query_stack_limit(268435456).      % bytes, per query
max_timeout(120).                  % seconds
max_solutions(1000).
max_source(262144).                % characters of a query or a definition

:- dynamic config/2.           % config(Key, Value)
:- dynamic loaded/4.           % loaded(Repo, Ref, Tree, Dir)
:- dynamic main_started/0.
:- dynamic protocol_in/1.      % the stream the requests are read from

%% ================================================================ main loop

mcp_main :-
    (   main_started -> true          % loaded twice (-g mcp_main and initialization)
    ;   assertz(main_started),
        set_stream(user_input, encoding(utf8)),
        protocol_input(In), assertz(protocol_in(In)),
        set_stream(user_output, encoding(utf8)),
        set_stream(user_error, encoding(utf8)),
        read_config,
        log("path-of-prolog MCP server ready"),
        serve,
        halt(0)
    ).

%  Aborting a query thread resets the buffer of user_input (Sreset), which
%  would drop requests already read ahead: read them from a stream of our
%  own on the same file descriptor when the system has /dev/stdin.
protocol_input(In) :-
    (   current_prolog_flag(unix, true),
        catch(open('/dev/stdin', read, In, [encoding(utf8)]), _, fail)
    ->  true
    ;   In = user_input
    ).

serve :-
    protocol_in(In),
    read_line_to_string(In, Line),
    (   Line == end_of_file
    ->  true
    ;   ( split_string(Line, "", " \t\r\n", [""]) -> true ; handle_line(Line) ),
        serve
    ).

handle_line(Line) :-
    (   catch(atom_json_dict(Line, Msg, [value_string_as(string)]), _, fail)
    ->  (   is_list(Msg)                              % batch
        ->  convlist(handle_message, Msg, Rs),
            ( Rs == [] -> true ; send(Rs) )
        ;   ( handle_message(Msg, R) -> send(R) ; true )
        )
    ;   send(_{jsonrpc:"2.0", id:null, error:_{code: -32700, message:"Parse error"}})
    ).

%  handle_message(+Msg, -Response): fails for notifications
handle_message(Msg, Resp) :-
    is_dict(Msg),
    get_dict(method, Msg, Method0),
    atom_string(Method, Method0),
    ( get_dict(params, Msg, Params) -> true ; Params = _{} ),
    (   get_dict(id, Msg, Id)
    ->  catch(( dispatch(Method, Params, Result)
              -> Resp = _{jsonrpc:"2.0", id:Id, result:Result}
              ;  Resp = _{jsonrpc:"2.0", id:Id,
                          error:_{code: -32601, message:"Method not found"}} ),
              E,
              ( error_text(E, Txt),
                Resp = _{jsonrpc:"2.0", id:Id, error:_{code: -32603, message:Txt}} ))
    ;   catch(notify(Method, Params), E, (error_text(E, T), log(T))),
        fail
    ).

notify(_, _).

send(Term) :-
    with_output_to(string(S), json_write_dict(current_output, Term, [width(0)])),
    format(user_output, "~s~n", [S]),
    flush_output(user_output).

log(Msg) :- format(user_error, "[path-of-prolog] ~w~n", [Msg]), flush_output(user_error).

%% ================================================================ methods

dispatch(initialize, Params, _{protocolVersion:V, capabilities:_{tools:_{}},
                               serverInfo:_{name:"path-of-prolog", version:SV},
                               instructions:I}) :-
    protocol_versions(Vs),
    (   get_dict(protocolVersion, Params, PV), atom_string(A, PV), memberchk(A, Vs)
    ->  V = A
    ;   Vs = [V|_]
    ),
    server_version(SV),
    instructions(I).
dispatch(ping, _, _{}).
dispatch('tools/list', _, _{tools:Tools}) :-
    findall(T, tool(T), Tools).
dispatch('tools/call', Params, Result) :-
    get_dict(name, Params, Name0), atom_string(Name, Name0),
    ( get_dict(arguments, Params, Args), is_dict(Args) -> true ; Args = _{} ),
    (   tool_name(Name)
    ->  catch(( call_tool(Name, Args, T0)
              -> ( T0 = error(Text) -> IsError = true ; Text = T0, IsError = false )
              ; Text = "The tool failed.", IsError = true ),
              E, ( error_text(E, Text), IsError = true ))
    ;   format(string(Text), "Unknown tool: ~w", [Name]), IsError = true
    ),
    Result = _{content:[_{type:"text", text:Text}], isError:IsError}.

instructions(I) :-
    I = "Path of Prolog: a SWI-Prolog model of the Path of Exile 2 passive tree and gems. \c
Call load_release first (or let query load the default release), then query the database \c
with Prolog goals. Main relations: node(Id, Kind, Name), link(A, B), stat(Id, Text, Value), \c
class(_, Class, Str, Dex, Int), start(Class, Node), ascendancy(Id, Class, Name), \c
gem_named(Name, Gem), gem_main_skill(Gem, Skill), skill_keywords(Skill, Ks), \c
gem_supports(Support, Gem), keyword(K, Term, Definition), tagged(Thing, K); \c
builds: prefer the granular toolkit, on an allocation (a list of node Ids) and a context \c
ctx(Class, Asc, []): find_nodes(Filters, Ids), node_info(Ctx, Id, Info), requires/3, dependents/3; \c
alloc_new/2, distance/5, distances/4, connect/5, connect_all/5, prune/4, disconnect/6, marginal/5, \c
reroute/4 (Opts: avoid(Ids)); alloc_issues/5, alloc_stats/5, derived_stats/4; \c
skill_facts(Gem, Facts), support_fit(Support, Gem, Verdict, Reasons), \c
alloc_relevance/5 and wasted_nodes/5 with [loadout([one_hand(sword), shield]), skills([...])]; \c
solve_choices(Build, Constraints, Objective, Build1) (alloc_build/4 makes the Build; fix(Id, Option)). \c
plan_build(Class, Options, Build) is a shortcut over connect_all. \c
Read README.md (section Toolkit) and the model sources (alloc.pl, find.pl, skillfacts.pl...) with \c
read_file to learn the rest. A query cannot define helper predicates: compose the toolkit with \c
findall/3, aggregate_all/3 and forall/2. \c
Queries run in a sandbox: no file, process or network access, no assert/retract on the database, \c
no listing/1 or write/1 (use format/2).".

%% ================================================================ tools

tool_name(N) :- tool(T), atom_string(N, T.name).

tool(_{name:"load_release",
       description:"Download (or reuse from the cache) a release of the Path of Prolog repository and load its model and facts. Replaces the database loaded before.",
       inputSchema:_{type:"object",
                     properties:_{release:_{type:"string", description:"\"latest\" (default), a release tag such as v1.0.0, or a branch such as main"},
                                  tree:_{type:"string", description:"tree version in facts/ (default: the newest one in the release)"},
                                  refresh:_{type:"boolean", description:"download again even if cached"}}}}).
tool(_{name:"list_releases",
       description:"List the releases of the repository on GitHub and show what is loaded.",
       inputSchema:_{type:"object", properties:_{}}}).
tool(_{name:"query",
       description:"Run a Prolog goal against the loaded database and return its solutions (variable bindings, as the toplevel prints them) and what it printed with format/2. Variables starting with _ are not shown. The goal runs in a sandbox (no files, processes, network or database changes). Example: node(Id, notable, Name), sub_string(Name, _, _, _, \"Fire\").",
       inputSchema:_{type:"object",
                     properties:_{query:_{type:"string", description:"a Prolog goal, without the final period"},
                                  max_solutions:_{type:"integer", description:"maximum number of solutions (default 20, at most 1000)"},
                                  timeout:_{type:"number", description:"time limit in seconds (default 30, at most 120)"}},
                     required:["query"]}}).
tool(_{name:"list_files",
       description:"List the files of the loaded release (model sources, facts, README).",
       inputSchema:_{type:"object", properties:_{}}}).
tool(_{name:"read_file",
       description:"Read a file of the loaded release, e.g. README.md, passives.pl, facts/1.0.0/gems.pl. Lines are numbered.",
       inputSchema:_{type:"object",
                     properties:_{path:_{type:"string"},
                                  offset:_{type:"integer", description:"first line, from 1 (default 1)"},
                                  limit:_{type:"integer", description:"number of lines (default 400)"}},
                     required:["path"]}}).

call_tool(load_release, Args, Text) :-
    config(release, Default),
    arg_or(release, Args, Default, Ref),
    config(tree, DefTree),
    arg_or(tree, Args, DefTree, Tree),
    arg_or(refresh, Args, false, Refresh),
    load_release(Ref, Tree, Refresh, Text).
call_tool(list_releases, _, Text) :-
    config(repo, Repo),
    format(atom(URL), "https://api.github.com/repos/~w/releases?per_page=100", [Repo]),
    github_json(URL, Rels),
    with_output_to(string(Text),
        ( (   Rels == []
          ->  format("No release published in ~w (load_release falls back to the default branch).~n", [Repo])
          ;   format("Releases of ~w:~n", [Repo]),
              forall(member(R, Rels),
                     ( ( R.get(prerelease) == true -> P = " (pre-release)" ; P = "" ),
                       format("- ~w~w, published ~w~n", [R.tag_name, P, R.get(published_at, "")]) ))
          ),
          (   loaded(LR, LRef, LT, LD)
          ->  format("Loaded: ~w ~w, tree ~w, in ~w~n", [LR, LRef, LT, LD])
          ;   format("Nothing loaded yet.~n")
          ) )).
call_tool(query, Args, Text) :-
    ensure_loaded_release,
    get_dict(query, Args, Q),
    arg_or(max_solutions, Args, 20, Max0),
    arg_or(timeout, Args, 30, TO0),
    max_solutions(MS), max_timeout(MT),
    ( integer(Max0) -> Max is max(1, min(MS, Max0)) ; Max = 20 ),
    ( number(TO0) -> TO is max(0.1, min(MT, TO0)) ; TO = 30 ),
    run_query(Q, Max, TO, Text).
call_tool(list_files, _, Text) :-
    ensure_loaded_release,
    loaded(_, _, _, Dir),
    findall(Rel-Size,
            ( directory_member(Dir, F, [recursive(true)]),
              exists_file(F),
              directory_file_path(Dir, Rel, F),
              \+ sub_atom(Rel, 0, _, _, '.'),
              size_file(F, Size) ),
            Fs0),
    msort(Fs0, Fs),
    with_output_to(string(Text),
        forall(member(R-S, Fs), format("~w (~D bytes)~n", [R, S]))).
call_tool(read_file, Args, Text) :-
    ensure_loaded_release,
    loaded(_, _, _, Dir),
    get_dict(path, Args, P),
    arg_or(offset, Args, 1, Off),
    arg_or(limit, Args, 400, Lim),
    safe_path(Dir, P, File),
    read_lines(File, Off, Lim, Text).

arg_or(K, Args, Default, V) :-
    (   get_dict(K, Args, V0), V0 \== null, V0 \== ""
    ->  ( string(V0) -> atom_string(V, V0) ; V = V0 )
    ;   V = Default
    ).

%% ================================================================ queries

%  run_query(+Text, +Max, +Timeout, -Result)
%  Parse, check with the sandbox, run in a worker thread; Result is a string
%  or error(String).
run_query(QText, Max, Timeout, Result) :-
    check_size(QText),
    query_module(M),
    catch(term_string(G, QText, [variable_names(Vs0), module(M)]), E,
          ( error_text(E, Msg), throw(pop_error(Msg)) )),
    (   catch(( no_module_qualification(G), safe_goal(M:G) ), SE, true), nonvar(SE)
    ->  error_text(SE, SMsg),
        format(string(T), "Refused by the sandbox: ~s", [SMsg]),
        Result = error(T)
    ;   exclude([N=_]>>sub_atom(N, 0, _, _, '_'), Vs0, Vs),
        get_time(T0),
        call_cleanup(run_worker(M:G, Vs, Max, Timeout, R), clear_module(M)),
        get_time(T1), Ms is round((T1 - T0) * 1000),
        format_result(R, Max, Timeout, Ms, Result)
    ).

%  The goal runs in its own thread, with its own stack limit. When the time
%  is up the thread is aborted: '$aborted' is re-thrown by catch/3, so a
%  goal cannot swallow it the way it can catch time_limit_exceeded.
run_worker(Goal, Vs, Max, Timeout, R) :-
    thread_self(Me),
    query_stack_limit(SL),
    thread_create(worker(Me, Goal, Vs, Max), Id, [stack_limit(SL)]),
    (   thread_get_message(Me, pop_result(Id, R0), [timeout(Timeout)])
    ->  R = R0, thread_join(Id, _)
    ;   catch(thread_signal(Id, abort), _, true),
        thread_join(Id, _),
        ( thread_peek_message(Me, pop_result(Id, _)) -> thread_get_message(Me, pop_result(Id, _)) ; true ),
        R = timeout
    ).

worker(Parent, Goal, Vs, Max) :-
    thread_self(Me),
    Max1 is Max + 1,
    catch(( with_output_to(string(Out), findall(Vs, limit(Max1, Goal), Sols)),
            solutions_text(Sols, Max, Text),
            R = ok(Out, Text) ),
          E,
          ( E == '$aborted' -> throw(E)
          ; error_text(E, Msg), R = error(Msg) )),
    thread_send_message(Parent, pop_result(Me, R)).

solutions_text([], _, "false.\n") :- !.
solutions_text(Sols0, Max, Text) :-
    length(Sols0, N),
    ( N > Max -> length(Sols, Max), append(Sols, _, Sols0) ; Sols = Sols0 ),
    with_output_to(string(Text),
        (   forall(member(S, Sols), print_solution(S)),
            (   N > Max
            ->  format("(more than ~w solutions; raise max_solutions or refine the query)~n", [Max])
            ;   true
            ) )).

format_result(R, _, Timeout, Ms, Result) :-
    (   R = ok(Out, Sols)
    ->  split_string(Out, "", " \t\r\n", [Trimmed]),
        with_output_to(string(T0),
            ( ( Trimmed \== "" -> format("Output:~n~s~n~n", [Trimmed]) ; true ),
              format("~s[~w ms]~n", [Sols, Ms]) )),
        truncate_text(T0, 60000, Result)
    ;   R = timeout
    ->  format(string(T), "Error: time limit of ~w s exceeded.~n[~w ms]~n", [Timeout, Ms]),
        Result = error(T)
    ;   R = error(Msg),
        format(string(T), "Error: ~s~n[~w ms]~n", [Msg, Ms]),
        Result = error(T)
    ).

print_solution(Vs) :-
    exclude([_=V]>>var(V), Vs, Bound),
    (   Bound == []
    ->  format("true.~n")
    ;   foldl(print_binding, Bound, "", _), format(".~n")
    ).
print_binding(N=V, Sep, ",\n") :-
    format("~s~w = ~W", [Sep, N, V, [quoted(true), portray(true), max_depth(200),
                                      spacing(next_argument)]]).

%  library(sandbox) lets M:assertz(...) through for any module M, which
%  would reach the server's own state (pop_mcp:config/2) or user's hooks.
%  Nothing in the model needs an explicit module: M:G is refused anywhere.
no_module_qualification(T) :-
    (   sub_term(S, T), compound(S), S = (Mod:_), atom(Mod)
    ->  format(string(Msg), "Module-qualified goals are not allowed (found ~q)", [S]),
        throw(pop_error(Msg))
    ;   true
    ).

check_size(Text) :-
    max_source(Max),
    (   string_length(Text, L), L > Max
    ->  format(string(M), "Too long: ~D characters (at most ~D)", [L, Max]), throw(pop_error(M))
    ;   true
    ).

%  Queries run in pop_query, which sees the model (user). What a query
%  asserts lives there and does not outlive it.
init_query_module :-
    query_module(Q),
    ( import_module(Q, user) -> true ; add_import_module(Q, user, end) ).

%  What a query asserted (in its own module) does not outlive it
clear_module(M) :-
    forall(( current_predicate(M:F/A), functor(H, F, A),
             \+ predicate_property(M:H, imported_from(_)) ),
           abolish(M:F/A)).

truncate_text(T, Max, T) :- string_length(T, L), L =< Max, !.
truncate_text(T, Max, R) :-
    sub_string(T, 0, Max, _, H),
    string_concat(H, "\n... (output truncated)\n", R).

error_text(pop_error(Msg), Msg) :- !.
error_text(E, Msg) :-
    (   catch(message_to_codes(E, Codes), _, fail)
    ->  string_codes(Msg, Codes)
    ;   term_string(E, Msg)
    ).

message_to_codes(E, Codes) :-
    '$messages':translate_message(E, Lines, []),
    with_output_to(codes(Codes), print_message_lines(current_output, '', Lines)).

%% ================================================================ files

safe_path(Dir, P, File) :-
    atom_string(PA, P),
    (   ( is_absolute_file_name(PA) ; atomic_list_concat(Parts, '/', PA), memberchk('..', Parts) )
    ->  throw(pop_error("The path must be relative to the release, without ..."))
    ;   directory_file_path(Dir, PA, File),
        ( exists_file(File) -> true
        ; format(string(M), "No such file: ~w (see list_files)", [PA]), throw(pop_error(M)) )
    ).

read_lines(File, Off, Lim, Text) :-
    setup_call_cleanup(open(File, read, In, [encoding(utf8)]),
                       read_string(In, _, All), close(In)),
    split_string(All, "\n", "", Lines),
    length(Lines, Total),
    Last is min(Total, Off + Lim - 1),
    with_output_to(string(Text0),
        (   forall(( between(Off, Last, I), nth1(I, Lines, L) ),
                   format("~t~w~6|  ~s~n", [I, L])),
            (   Last < Total
            ->  Next is Last + 1,
                format("(~w lines in all; continue with offset ~w)~n", [Total, Next])
            ;   true
            ) )),
    truncate_text(Text0, 60000, Text).

%% ================================================================ configuration

read_config :-
    current_prolog_flag(argv, Argv),
    argv_options(Argv, _, Opts),
    cfg(repo, 'POP_REPO', 'vbergeron/path-of-prolog', Opts),
    cfg(release, 'POP_RELEASE', latest, Opts),
    cfg(tree, 'POP_TREE', default, Opts),
    cfg(dir, 'POP_DIR', none, Opts),
    default_cache(DC),
    cfg(cache, 'POP_CACHE', DC, Opts).

cfg(K, Env, Default, Opts) :-
    Opt =.. [K, V0],
    (   option(Opt, Opts) -> true
    ;   getenv(Env, V0), V0 \== '' -> true
    ;   V0 = Default
    ),
    ( string(V0) -> atom_string(V, V0) ; V = V0 ),
    retractall(config(K, _)), assertz(config(K, V)).

default_cache(Dir) :-
    (   getenv('XDG_CACHE_HOME', B), B \== '' -> true
    ;   getenv('LOCALAPPDATA', B), B \== '' -> true
    ;   getenv('HOME', H) -> directory_file_path(H, '.cache', B)
    ;   B = '.'
    ),
    directory_file_path(B, 'path-of-prolog', Dir).

%% ================================================================ releases

ensure_loaded_release :-
    (   loaded(_, _, _, _) -> true
    ;   config(release, Ref), config(tree, Tree),
        load_release(Ref, Tree, false, Text),
        log(Text)
    ).

%  call_tool(+Name, +Args, -Text): Text is a string, or error(String)
%  load_release(+Ref, +Tree, +Refresh, -Text)
load_release(Ref0, Tree0, Refresh, Text) :-
    check_name(Ref0, release), check_name(Tree0, tree),
    config(repo, Repo),
    (   config(dir, Local), Local \== none
    ->  absolute_file_name(Local, Dir, [file_type(directory)]),
        Ref = local, How = "local directory"
    ;   fetch_release(Repo, Ref0, Refresh, Ref, Dir, How)
    ),
    pick_tree(Dir, Tree0, Tree),
    unload_current,
    load_model(Dir, Tree),
    retractall(loaded(_, _, _, _)),
    assertz(loaded(Repo, Ref, Tree, Dir)),
    aggregate_all(count, user:node(_, _, _), NN),
    aggregate_all(count, user:link(_, _), NL),
    ( catch(aggregate_all(count, user:gem(_, _, _, _), NG), _, fail) -> true ; NG = '?' ),
    format(string(Text),
           "Loaded ~w ~w (~w), tree ~w: ~D nodes, ~D links, ~w gems.~nFiles in ~w",
           [Repo, Ref, How, Tree, NN, NL, NG, Dir]).

%  Names given by the agent end up in URLs and cache paths
check_name(N, What) :-
    (   atom(N), atom_length(N, L), L > 0, L =< 100,
        atom_codes(N, Cs), forall(member(C, Cs), name_code(C)),
        \+ sub_atom(N, _, _, _, '..'), \+ sub_atom(N, 0, _, _, '/'), \+ sub_atom(N, 0, _, _, '-')
    ->  true
    ;   format(string(M), "Invalid ~w name: ~w", [What, N]), throw(pop_error(M))
    ).
name_code(C) :- code_type(C, alnum), C < 128, !.
name_code(C) :- memberchk(C, `._/-+`).

%  fetch_release(+Repo, +Ref0, +Refresh, -Ref, -Dir, -How)
fetch_release(Repo, latest, Refresh, Ref, Dir, How) :- !,
    format(atom(URL), "https://api.github.com/repos/~w/releases/latest", [Repo]),
    (   catch(github_json(URL, Rel), error(http_status(404, _), _), fail)
    ->  atom_string(Tag, Rel.tag_name),
        fetch_tag(Repo, Tag, Rel, Refresh, Dir, How), Ref = Tag
    ;   format(atom(RU), "https://api.github.com/repos/~w", [Repo]),
        github_json(RU, Info),
        atom_string(Branch, Info.default_branch),
        log("no release published: using the default branch"),
        fetch_archive(Repo, Branch, branch, true, Dir),
        Ref = Branch,
        How = "default branch, no release published"
    ).
fetch_release(Repo, Ref, Refresh, Ref, Dir, How) :-
    format(atom(URL), "https://api.github.com/repos/~w/releases/tags/~w", [Repo, Ref]),
    (   catch(github_json(URL, Rel), error(http_status(404, _), _), fail)
    ->  fetch_tag(Repo, Ref, Rel, Refresh, Dir, How)
    ;   fetch_archive(Repo, Ref, ref, Refresh, Dir),       % a tag without release, or a branch
        How = "source archive"
    ).

%  A release: its asset path-of-prolog-<tag>.tar.gz, else the source archive
fetch_tag(Repo, Tag, Rel, Refresh, Dir, How) :-
    format(atom(Asset), "path-of-prolog-~w.tar.gz", [Tag]),
    (   member(A, Rel.assets), atom_string(Asset, A.name)
    ->  cache_dir(Repo, Tag, Dir),
        atom_string(AURL, A.browser_download_url),
        fetch_tarball(AURL, Refresh, Dir),
        How = "release asset"
    ;   fetch_archive(Repo, Tag, tag, Refresh, Dir),
        How = "release source archive"
    ).

%  Source archive of a tag or branch (codeload). Branches move: always fetched.
fetch_archive(Repo, Ref, Kind, Refresh0, Dir) :-
    cache_dir(Repo, Ref, Dir),
    ( Kind == branch -> Refresh = true ; Refresh = Refresh0 ),
    format(atom(URL), "https://codeload.github.com/~w/tar.gz/~w", [Repo, Ref]),
    fetch_tarball(URL, Refresh, Dir).

cache_dir(Repo, Ref, Dir) :-
    config(cache, Base),
    atomic_list_concat(Parts, '/', Repo), atomic_list_concat(Parts, '_', R),
    atomic_list_concat(RParts, '/', Ref), atomic_list_concat(RParts, '_', F),
    atomic_list_concat([Base, R, F], '/', Dir).

fetch_tarball(URL, Refresh, Dir) :-
    directory_file_path(Dir, '.complete', Mark),
    (   Refresh \== true, exists_file(Mark)
    ->  true
    ;   format(atom(Msg), "downloading ~w", [URL]), log(Msg),
        ( exists_directory(Dir) -> delete_directory_and_contents(Dir) ; true ),
        make_directory_path(Dir),
        directory_file_path(Dir, '.download.tar.gz', Tmp),
        download(URL, [], Tmp),
        process_create(path(tar), ['-xzf', Tmp, '-C', Dir, '--strip-components=1'],
                       [stdout(null), stderr(pipe(Err)), process(Pid)]),
        read_string(Err, _, ErrTxt), close(Err),
        process_wait(Pid, Status),
        delete_file(Tmp),
        (   Status == exit(0) -> true
        ;   format(string(M), "tar failed (~w): ~s", [Status, ErrTxt]), throw(pop_error(M))
        ),
        setup_call_cleanup(open(Mark, write, O), format(O, "~w~n", [URL]), close(O))
    ).

%  The tree versions are the directories of facts/
pick_tree(Dir, Tree0, Tree) :-
    directory_file_path(Dir, facts, FD),
    (   exists_directory(FD)
    ->  directory_files(FD, Es0),
        include(subdir(FD), Es0, Es)
    ;   Es = []
    ),
    (   Tree0 == default
    ->  (   Es == [] -> throw(pop_error("No tree version in facts/"))
        ;   sort_versions(Es, Sorted), last(Sorted, Tree)
        )
    ;   memberchk(Tree0, Es) -> Tree = Tree0
    ;   format(string(M), "No tree ~w in this release (available: ~w)", [Tree0, Es]),
        throw(pop_error(M))
    ).

subdir(D, E) :-
    E \== '.', E \== '..',
    directory_file_path(D, E, P), exists_directory(P).

sort_versions(Vs, Sorted) :-
    map_list_to_pairs(version_key, Vs, Ps), keysort(Ps, S), pairs_values(S, Sorted).
version_key(V, K) :-
    atomic_list_concat(Parts, '.', V),
    maplist([P, N]>>( atom_number(P, N0) -> N = N0 ; N = P ), Parts, K).

%% ================================================================ loading

load_model(Dir, Tree) :-
    directory_file_path(Dir, 'model.pl', Model),
    (   exists_file(Model) -> true
    ;   format(string(M), "No model.pl in ~w", [Dir]), throw(pop_error(M))
    ),
    working_directory(_, Dir),                    % load_tree/1 reads facts/<Tag>/
    with_output_to(string(Out),                   % keep stdout for the protocol
        ( load_files(user:Model, [silent(true)]),
          user:load_tree(Tree) )),
    ( Out == "" -> true ; log(Out) ),
    freeze_facts(Dir),
    init_query_module.

%  The facts files declare their predicates dynamic; once loaded they are
%  compiled to static code, so that no query can assert or retract them.
freeze_facts(Dir) :-
    directory_file_path(Dir, facts, FD),
    findall(F/A, ( predicate_property(user:H, dynamic),
                   \+ predicate_property(user:H, imported_from(_)),
                   predicate_property(user:H, file(File)),
                   sub_atom(File, 0, _, _, FD),
                   functor(H, F, A) ), PIs0),
    sort(PIs0, PIs),
    forall(member(PI, PIs), compile_predicates([user:PI])).

%  Unloads the files of the release loaded before (switching releases)
unload_current :-
    (   loaded(_, _, _, Dir)
    ->  atom_concat(Dir, '/', Prefix),
        source_file(pop_mcp:mcp_main, Self),           % this server may live in the checkout
        forall(( source_file(F), F \== Self, sub_atom(F, 0, _, _, Prefix) ), unload_file(F)),
        abolish_all_tables
    ;   true
    ).

%% ================================================================ HTTP

github_json(URL, Dict) :-
    (   getenv('GITHUB_TOKEN', Tok), Tok \== ''
    ->  format(atom(Auth), "Bearer ~w", [Tok]),
        Hs = [request_header('Authorization'=Auth)]
    ;   Hs = []
    ),
    http_get_string(URL, [request_header('Accept'='application/vnd.github+json')|Hs], S),
    atom_json_dict(S, Dict, [value_string_as(string)]).

http_get_string(URL, Extra, S) :-
    http_options(Opts0), append(Extra, Opts0, Opts),
    setup_call_cleanup(
        http_open(URL, In, [status_code(Code)|Opts]),
        ( set_stream(In, encoding(utf8)), read_string(In, _, S) ),
        close(In)),
    ( Code == 200 -> true ; throw(error(http_status(Code, URL), _)) ).

download(URL, Extra, File) :-
    http_options(Opts0), append(Extra, Opts0, Opts),
    setup_call_cleanup(
        http_open(URL, In, [status_code(Code)|Opts]),
        (   Code == 200
        ->  setup_call_cleanup(open(File, write, Out, [type(binary)]),
                               ( set_stream(In, type(binary)), copy_stream_data(In, Out) ),
                               close(Out))
        ;   throw(error(http_status(Code, URL), _))
        ),
        close(In)).

%  Proxy (HTTPS_PROXY) and certificates (SSL_CERT_FILE) from the environment
http_options(Opts) :-
    (   ( getenv('HTTPS_PROXY', P) ; getenv(https_proxy, P) ), P \== '',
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

:- multifile prolog:error_message//1.
prolog:error_message(http_status(Code, URL)) -->
    [ 'HTTP ~w for ~w'-[Code, URL] ].
