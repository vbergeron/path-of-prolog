:- encoding(utf8).
/*  Shared by the importers (import_tree.pl, import_gems.pl)

    download/2        HTTP download honouring HTTPS_PROXY and SSL_CERT_FILE
    write_domain/4    writes the facts of some predicates to a .pl file
    clean_text/3      game markup -> plain text + keyword tags
    stat_value/3      stat line -> value + template ("#")
*/
:- module(import_common, [download/2, write_domain/4, clean_text/3, stat_value/3]).

:- use_module(library(http/http_open)).
:- use_module(library(dcg/basics)).
:- use_module(library(lists)).

%% ================================================================ download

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

%  Proxy (HTTPS_PROXY) and certificates (SSL_CERT_FILE) from the environment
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

%% ================================================================ writing

%  write_domain(+File, +Tag, +Name, +Preds): Preds are F/A of the CALLER's module
:- meta_predicate write_domain(+, +, +, :).
write_domain(File, Tag, Name, M:Preds) :-
    setup_call_cleanup(open(File, write, Out, [encoding(utf8)]),
        ( format(Out, ":- encoding(utf8).~n", []),
          format(Out, "%  PoE2 data ~w — ~w (generated, do not edit)~n~n", [Tag, Name]),
          forall(member(P, Preds), format(Out, ":- dynamic ~q.~n", [P])),
          nl(Out),
          forall(member(F/A, Preds),
                 ( functor(H, F, A),
                   forall(M:H, portray_clause(Out, H)) )) ),
        close(Out)).

%% ================================================================ markup (DCG)

%  clean_text(+Raw, -Text, -Tags)
%  "[Hit|Hits] against you" -> text "Hits against you", tags ["Hit"]
%  The tags are keyword ids (keyword/3 in keywords.pl).
clean_text(Raw, Text, Tags) :-
    string_codes(Raw, Cs),
    phrase(markup(Clean, Tags), Cs),
    string_codes(Text, Clean).


%  "[Hit|Hits] against you" -> text "Hits against you", tags ["Hit"]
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

/*  A line with at least one number -> value + template where that number is "#".
    With several numbers, the value is the first one followed by "%", else the
    first one preceded by "+" or "-", else the first one; the other numbers stay
    in the template, which then names its own kind of stat:
      "15% increased Melee Damage with Hits on targets within 2 metres"
      -> 15, "#% increased Melee Damage with Hits on targets within 2 metres"
*/
stat_value(Cs, V, Tpl) :-
    phrase(segments(Segs), Cs),
    principal(Segs, K),
    nth0(K, Segs, num(V, _)),
    template(Segs, 0, K, TplCs),
    string_codes(Tpl, TplCs).

segments([num(N, Ds)|Ss]) --> number_tok(N, Ds), !, segments(Ss).
segments([c(C)|Ss]) --> [C], !, segments(Ss).
segments([]) --> [].

principal(Segs, K) :- nth0(K, Segs, num(_, _)), K1 is K + 1, nth0(K1, Segs, c(0'%)), !.
principal(Segs, K) :- nth0(K, Segs, num(_, _)), K > 0, K0 is K - 1,
                      nth0(K0, Segs, c(S)), memberchk(S, `+-`), !.
principal(Segs, K) :- nth0(K, Segs, num(_, _)), !.

template([], _, _, []).
template([S|Ss], I, K, Out) :-
    (   I == K           -> Out = [0'#|T]
    ;   S = num(_, Ds)   -> append(Ds, T, Out)
    ;   S = c(C),           Out = [C|T]
    ),
    I1 is I + 1,
    template(Ss, I1, K, T).

number_tok(N, Ds) --> digits1(I), ( ".", digits1(F) -> { append(I, [0'.|F], Ds) } ; { Ds = I } ),
    { number_codes(N, Ds) }.
digits1([D|T]) --> digit(D), digits(T).

