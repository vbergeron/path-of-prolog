:- encoding(utf8).
/*  Import of the PoE2 gems and keywords -> Prolog fact files

    Source: RePoE export of the game data (github.com/repoe-fork/poe2),
    files data/{skill_gems,skills,gem_tags,keywords}.json and version.txt.

        swipl import_gems.pl 1.0.0              % downloads (cached), ref master
        swipl import_gems.pl 1.0.0 REF          % a branch or commit of repoe-fork/poe2
        swipl import_gems.pl 1.0.0 - DIR        % from a local copy of data/

    Tags: every tag is a KEYWORD id, the same ids as the [Keyword|text]
    markup of the passive stats (stat_tag/2): "Spell", "Hit", "AoESkill"...

    facts/<Tag>/keywords.pl
      keyword(K, Term, Definition)
    facts/<Tag>/gems.pl
      gems_info(Key, Value)               source, version
      gem(Gem, Name, Type, Colour)        Type ∈ active|spirit|support, Colour ∈ r|g|b|w
      gem_tag(Gem, K)                     keyword of a gem tag ("area" -> "AoESkill")
      gem_flag(Gem, F)                    tags without keyword (grants_active_skill,
                                          low_max_level, awakened), lineage, unreleased
      gem_skill(Gem, I, Skill)            skills granted, in order (I = 0 first)
      gem_weights(Gem, Str, Dex, Int)     attribute requirement weights
      gem_prop(Gem, Key, Value)           crafting_level, icon, support_text
      gem_crafting_type(Gem, T)  gem_recommended(Gem, SupportGem)
      skill(Skill, Name, Description)
      skill_type(Skill, Type)             raw skill types ("Spell", "Area", "Triggered"...)
      skill_weapon(Skill, Restriction)
      skill_value(Skill, Level, Key, V)   Level 0 = every level; otherwise the value
                                          from that level on (only changes are written)
                                          Key: cast_time, cost(Res), reservation(Res),
                                          cooldown, cost_multiplier, stored_uses,
                                          attack_speed_multiplier, crit_chance,
                                          damage_multiplier, cooldown_bypass
      skill_set(Skill, Set, Label)        stat sets (sub-skills: "Explosion"...)
      skill_text(Skill, Set, Level, Texts)  Level 0 = every level; else from that level on
      skill_quality(Skill, Set, Kind, Text) Kind ∈ quality|alt_quality
      support_allows(Skill, Expr)         the support applies to a skill whose types
      support_excludes(Skill, Expr)       match an allows Expr and no excludes Expr
      support_adds(Skill, Type)           Expr: "Type" | and(E, E) | or(E, E) | not(E)
      support_adds_minion(Skill, Type)
*/
:- module(import_gems, [import_gems/1, import_gems/2, import_gems/3]).

:- use_module(library(http/json)).
:- use_module(library(apply)).
:- use_module(library(lists)).
:- use_module(library(pairs)).
:- use_module(library(aggregate)).
:- use_module(library(filesex)).
:- use_module(import_common).

:- initialization(cli, main).

cli :-
    current_prolog_flag(argv, Argv),
    (   Argv = [Tag]           -> import_gems(Tag)
    ;   Argv = [Tag, Ref]      -> import_gems(Tag, Ref)
    ;   Argv = [Tag, -, Dir]   -> import_gems(Tag, local, Dir)
    ;   Argv = [Tag, '-', Dir] -> import_gems(Tag, local, Dir)
    ;   format(user_error, "usage: swipl import_gems.pl TAG [REF | - DIR]~n", []), halt(1)
    ).

domain(keywords, [keyword/3]).
domain(gems, [gems_info/2, gem/4, gem_tag/2, gem_flag/2, gem_skill/3, gem_weights/4,
              gem_prop/3, gem_crafting_type/2, gem_recommended/2,
              skill/3, skill_type/2, skill_weapon/2, skill_value/4, skill_set/3,
              skill_text/4, skill_quality/4,
              support_allows/2, support_excludes/2, support_adds/2, support_adds_minion/2]).

facts(L) :- findall(P, (domain(_, Ps), member(P, Ps)), L).

:- facts(L), forall(member(P, L), dynamic(P)).

source_files(['skill_gems.json', 'skills.json', 'gem_tags.json', 'keywords.json', 'version.txt']).

%% ================================================================ entry points

import_gems(Tag) :- import_gems(Tag, master).

import_gems(Tag, Ref) :-
    format(atom(Dir), 'poe2_data_~w', [Ref]),
    make_directory_path(Dir),
    source_files(Fs),
    forall(member(F, Fs),
           ( directory_file_path(Dir, F, Path),
             (   exists_file(Path) -> true
             ;   ( F == 'version.txt' -> Sub = '' ; Sub = 'data/' ),
                 format(atom(URL), 'https://raw.githubusercontent.com/repoe-fork/poe2/~w/~w~w',
                        [Ref, Sub, F]),
                 download(URL, Path)
             ) )),
    import_gems(Tag, Ref, Dir).

import_gems(Tag, Ref, Dir) :-
    clear,
    load_json(Dir, 'gem_tags.json', GemTags),
    load_json(Dir, 'keywords.json', Keywords),
    load_json(Dir, 'skill_gems.json', Gems),
    load_json(Dir, 'skills.json', Skills),
    (   directory_file_path(Dir, 'version.txt', VF), exists_file(VF)
    ->  read_file_to_string(VF, V0, []), split_string(V0, "", " \n\r", [Version])
    ;   Version = "unknown"
    ),
    assertz(gems_info(source, "github.com/repoe-fork/poe2")),
    assertz(gems_info(ref, Ref)),
    assertz(gems_info(version, Version)),
    import_keywords(Keywords),
    dict_pairs(Gems, _, GPs),
    forall(member(K-G, GPs), import_gem(GemTags, K, G)),
    forall(( gem_skill(_, _, S), \+ skill_done(S) ),
           ( assertz(skill_done(S)), atom_string(SA, S),
             get_dict(SA, Skills, Sk), import_skill(S, Sk) )),
    retractall(skill_done(_)),
    report,
    format(atom(Out), 'facts/~w', [Tag]),
    make_directory_path(Out),
    forall(domain(Name, Preds),
           ( format(atom(File), '~w/~w.pl', [Out, Name]),
             write_domain(File, Tag, Name, Preds) )),
    print_message(informational, format("Facts written to ~w/", [Out])).

:- dynamic skill_done/1.

clear :-
    facts(L),
    forall(member(F/A, L), ( functor(H, F, A), retractall(H) )).

load_json(Dir, F, D) :-
    directory_file_path(Dir, F, Path),
    setup_call_cleanup(open(Path, read, In, [encoding(utf8)]),
                       json_read_dict(In, D, [value_string_as(string)]),
                       close(In)).

report :-
    forall(member(T, [active, spirit, support]),
           ( aggregate_all(count, gem(_, _, T, _), N),
             print_message(informational, format("~w ~w gems", [N, T])) )),
    aggregate_all(count, skill(_, _, _), NS),
    aggregate_all(count, keyword(_, _, _), NK),
    print_message(informational, format("~w skills, ~w keywords", [NS, NK])).

%% ================================================================ keywords

import_keywords(Keywords) :-
    dict_pairs(Keywords, _, Ps),
    forall(( member(K-D, Ps), get_dict(term, D, T), T \== "" ),
           ( atom_string(K, KS),
             ( get_dict(definition, D, Def0) -> true ; Def0 = "" ),
             clean_lines(Def0, Def),
             assertz(keyword(KS, T, Def)) )).

clean_lines(Raw, Text) :-
    split_string(Raw, "\r", "", Parts), atomic_list_concat(Parts, Raw1),
    clean_text(Raw1, Text, _).

%% ================================================================ gems

%  "Metadata/Items/Gem/SkillGemFireball" -> "SkillGemFireball"
gem_id(Path, Id) :-
    split_string(Path, "/", "", Parts), last(Parts, Id).

import_gem(GemTags, _, G) :-
    gem_id(G.base_item.id, Id),
    Name = G.base_item.display_name,
    atom_string(Type, G.gem_type),
    atom_string(Colour, G.color),
    assertz(gem(Id, Name, Type, Colour)),
    forall(member(T, G.tags), import_gem_tag(GemTags, Id, T)),
    (   sub_string(Name, 0, _, _, "[DNT") -> assertz(gem_flag(Id, unreleased)) ; true ),
    (   G.get(is_lineage) == true -> assertz(gem_flag(Id, lineage)) ; true ),
    forall(nth0(I, G.grants_skills, S), assertz(gem_skill(Id, I, S))),
    W = G.requirement_weights,
    assertz(gem_weights(Id, W.strength, W.dexterity, W.intelligence)),
    assertz(gem_prop(Id, crafting_level, G.crafting_level)),
    ( string(G.icon_dds_file) -> assertz(gem_prop(Id, icon, G.icon_dds_file)) ; true ),
    (   string(G.support_text)
    ->  clean_text(G.support_text, ST, _), assertz(gem_prop(Id, support_text, ST))
    ;   true
    ),
    forall(( is_list(G.crafting_types), member(CT, G.crafting_types) ),
           assertz(gem_crafting_type(Id, CT))),
    forall(( member(R, G.get(recommended_supports, [])) ),
           ( gem_id(R, RId), assertz(gem_recommended(Id, RId)) )).

%  Gem tag -> keyword id via gem_tags.json ("[AoESkill|AoE]" -> "AoESkill").
%  Attribute tags have no markup: their keyword is the capitalised name.
import_gem_tag(GemTags, Id, T) :-
    atom_string(TA, T),
    (   tag_keyword(GemTags, TA, K) -> assertz(gem_tag(Id, K))
    ;   assertz(gem_flag(Id, TA))
    ).

tag_keyword(_, strength, "Strength") :- !.
tag_keyword(_, dexterity, "Dexterity") :- !.
tag_keyword(_, intelligence, "Intelligence") :- !.
tag_keyword(GemTags, T, K) :-
    get_dict(T, GemTags, Disp), string(Disp),
    clean_text(Disp, _, [K|_]).

%% ================================================================ skills

import_skill(S, Sk) :-
    (   get_dict(active_skill, Sk, A)
    ->  clean_text(A.description, Desc, _),
        skill_name(S, A.display_name, Name),
        assertz(skill(S, Name, Desc)),
        forall(member(T, A.types), assertz(skill_type(S, T))),
        forall(member(W, A.get(weapon_restrictions, [])), assertz(skill_weapon(S, W)))
    ;   once(( gem_skill(G, _, S), gem(G, Name, _, _) )),
        assertz(skill(S, Name, ""))
    ),
    ( get_dict(cast_time, Sk, CT) -> assertz(skill_value(S, 0, cast_time, CT)) ; true ),
    level_values(Sk.static, 0, Static),
    forall(member(K-V, Static), assertz(skill_value(S, 0, K, V))),
    levels(Sk.per_level, Levels),
    per_level_values(S, Levels, []),
    forall(nth0(I, Sk.stat_sets, Set), import_stat_set(S, I, Set)),
    (   get_dict(support_gem, Sk, SG) -> import_support(S, SG) ; true ).

%  "Command: {0} " -> "Command: <gem name>" (name of the first gem granting it)
skill_name(S, Raw, Name) :-
    (   sub_string(Raw, B, 3, A, "{0}"), once(( gem_skill(G, _, S), gem(G, GN, _, _) ))
    ->  sub_string(Raw, 0, B, _, Pre), sub_string(Raw, _, A, 0, Post),
        atomic_list_concat([Pre, GN, Post], N0), split_string(N0, "", " ", [Name])
    ;   Name = Raw
    ).

%  per_level {"1": {...}, "10": {...}} -> sorted Level-Dict
levels(PL, Levels) :-
    dict_pairs(PL, _, Ps0),
    findall(L-D, ( member(K-D, Ps0), atom_number(K, L) ), Ps),
    keysort(Ps, Levels).

%  Writes a value only when it changes from the previous level
per_level_values(_, [], _).
per_level_values(S, [L-D|Ls], Prev) :-
    level_values(D, L, Vs),
    forall(( member(K-V, Vs), \+ memberchk(K-V, Prev) ),
           assertz(skill_value(S, L, K, V))),
    per_level_values(S, Ls, Vs).

level_values(D, _, Vs) :-
    findall(K-V, level_value(D, K, V), Vs).

level_value(D, cost(R), V)        :- get_dict(costs, D, C), is_dict(C), dict_pairs(C, _, Ps),
                                     member(R0-V, Ps), res_name(R0, R).
level_value(D, reservation(R), V) :- get_dict(reservations, D, C), is_dict(C), dict_pairs(C, _, Ps),
                                     member(R0-V, Ps), res_name(R0, R).
level_value(D, K, V) :-
    member(K, [cooldown, cost_multiplier, stored_uses, attack_speed_multiplier,
               crit_chance, damage_multiplier, cooldown_bypass_type]),
    get_dict(K, D, V0), V0 \== null,
    ( K == cooldown_bypass_type -> atom_string(V, V0) ; V = V0 ).

res_name(R0, R) :- atom_string(R0, S), string_lower(S, L), atom_string(R, L).

import_stat_set(S, I, Set) :-
    (   Set.label = [_, Label|_] -> true ; Label = "" ),
    assertz(skill_set(S, I, Label)),
    St = Set.static,
    (   texts(St, Ts), Ts \== [] -> assertz(skill_text(S, I, 0, Ts)) ; true ),
    forall(( member(QK-Kind, [quality_stats-quality, alt_quality_stats-alt_quality]),
             get_dict(QK, St, Qs), is_list(Qs), member(Q, Qs) ),
           ( quality_text(Q, T), assertz(skill_quality(S, I, Kind, T)) )),
    levels(Set.per_level, Levels),
    level_texts(S, I, Levels, none).

level_texts(_, _, [], _).
level_texts(S, I, [L-D|Ls], Prev) :-
    texts(D, Ts),
    (   Ts \== Prev, Ts \== [] -> assertz(skill_text(S, I, L, Ts)) ; true ),
    level_texts(S, I, Ls, Ts).

%  stat_text {stat ids: text} -> cleaned texts (one per line), in the given order
texts(D, Ts) :-
    (   get_dict(stat_text, D, ST), is_dict(ST)
    ->  dict_pairs(ST, _, Ps), pairs_values(Ps, Raw),
        findall(T, ( member(R, Raw), split_string(R, "\n", "", Ls), member(L, Ls),
                     L \== "", clean_text(L, T, _) ), Ts)
    ;   Ts = []
    ).

%  "+{stat_id}% chance..." with {stat_id: 500} (per 1000 quality) -> "+#% chance..."
quality_text(Q, T) :-
    clean_text(Q.stat, T0, _),
    string_codes(T0, Cs),
    phrase(braces(Out), Cs),
    string_codes(T, Out).

braces(Out) --> "{", skip_to_brace, !, { Out = [0'#|R] }, braces(R).
braces([C|R]) --> [C], !, braces(R).
braces([]) --> [].
skip_to_brace --> "}", !.
skip_to_brace --> [_], skip_to_brace.

%% ================================================================ supports

import_support(S, SG) :-
    forall(( rpn(SG.allowed_types, Es), member(E, Es) ), assertz(support_allows(S, E))),
    forall(( rpn(SG.excluded_types, Es), member(E, Es) ), assertz(support_excludes(S, E))),
    forall(( is_list(SG.added_types), member(T, SG.added_types) ), assertz(support_adds(S, T))),
    forall(( is_list(SG.added_minion_types), member(T, SG.added_minion_types) ),
           assertz(support_adds_minion(S, T))).

%  Postfix type expression -> remaining stack (implicitly OR-ed)
%  ["Strike", "Wind", "Attack", "AND", "OR"] -> [or("Strike", and("Wind", "Attack"))]
rpn(null, []) :- !.
rpn(Tokens, Es) :-
    foldl(rpn_step, Tokens, [], Stack),
    reverse(Stack, Es).

rpn_step("AND", [B, A|S], [and(A, B)|S]) :- !.
rpn_step("OR",  [B, A|S], [or(A, B)|S]) :- !.
rpn_step("NOT", [A|S], [not(A)|S]) :- !.
rpn_step(T, S, [T|S]).
