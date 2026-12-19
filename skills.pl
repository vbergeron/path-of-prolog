:- encoding(utf8).
/*  Gems, skills and the unified tag system

    Facts: facts/<Tag>/gems.pl and keywords.pl (import_gems.pl).

    ---------------------------------------------------------------- tags
    Every tag is a KEYWORD id (keyword/3), whatever it is attached to:
      tagged(Ref, K)          passive node or effect(E)   (stat_tag/2: [K|text] markup)
      tagged(gem(G), K)       gem                         (gem_tag/2: gem_tags.json)
      tagged(skill(S), K)     skill                       (skill types, see below)
    Skill types are an engine vocabulary ("Area", "Triggered", "Totemable"...):
    type_keyword/2 maps the ones that mean a keyword; the others stay raw
    (skill_type/2, used to check supports).

    ---------------------------------------------------------------- what a skill is
    A gem grants one or more skills (gem_skill/3); spell, attack and hit are
    properties of each SKILL, from its types:
      spell   type "Spell"      cast with its own base damage
      attack  type "Attack"     uses the weapon (or its own base for some)
      hit     type "Hit"        deals hit damage (anything not damage over time)
    So Burning Effigy is a totem (neither spell nor hit) whose projectile skill
    is a spell that hits. A gem is a spell / an attack / hits if one of its
    skills is (gem_is/2).

    ---------------------------------------------------------------- stat scope
    A passive stat line has keyword tags (mod_tag/3). Its SCOPE is the tags
    that describe skills (scope_keyword/1): "#% increased Attack Damage" has
    scope ["Attack"], "#% increased Melee Damage with Hits on targets within
    2 metres" has ["Melee", "Hit"]. The line applies to a skill when the skill
    has every keyword of the scope, with the implications of keyword_implies/2
    (a Strike is Melee, Melee is an Attack, Fire is Elemental Damage...).
    "Attack Damage" thus applies to attack skills, which hit (Attack + Hit).
*/
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(aggregate)).
:- use_module(library(pairs)).
:- use_module(library(ordsets)).

%  Derived once per loaded database (load_tree/1 abolishes the tables)
:- table scope_keyword/1, skill_keywords/2, stat_scope/3.

%% ================================================================ keywords

%  Skill type -> keyword: same id when it is a keyword, else an alias
type_keyword(T, K) :- type_alias(T, K).
type_keyword(T, T) :- \+ type_alias(T, _), keyword(T, _, _).

type_alias("Area", "AoESkill").
type_alias("Duration", "DurationSkill").
type_alias("Chains", "Chain").
type_alias("Wolf", "Werewolf").
type_alias("Bone", "BoneSkill").
type_alias("SummonsTotem", "Totem").
type_alias("UsedByTotem", "Totem").
type_alias("ThrowsTrap", "Trap").
type_alias("Triggered", "Trigger").
type_alias("InbuiltTrigger", "Trigger").
type_alias("Channel", "Channelling").
type_alias("AppliesCurse", "Curse").
type_alias("CrossbowSkill", "Crossbow").
type_alias("CrossbowAmmoSkill", "Ammunition").
type_alias("CreatesMinion", "Minion").
type_alias("CreatesUndeadMinion", "Undead").
type_alias("CreatesCompanion", "Companion").
type_alias("CreatesPackCompanion", "PackCompanion").
type_alias("CommandsMinions", "Command").
type_alias("GeneratesRemnants", "Remnant").
type_alias("ActiveBlock", "ActiveBlocking").

%  keyword_implies(K1, K2): whatever has K1 also has K2
keyword_implies("Strike", "Melee").
keyword_implies("Slam", "Melee").
keyword_implies("Melee", "Attack").
keyword_implies("Fire", "ElementalDamage").
keyword_implies("Cold", "ElementalDamage").
keyword_implies("Lightning", "ElementalDamage").
keyword_implies("Undead", "Minion").
keyword_implies("Companion", "Minion").
keyword_implies("PackCompanion", "Companion").

%  Closure of a set of keywords under keyword_implies/2
keyword_closure(Ks0, Ks) :-
    findall(K2, ( member(K, Ks0), keyword_implies(K, K2) ), New0),
    sort(New0, New), ord_subtract(New, Ks0, Add),
    (   Add == [] -> Ks = Ks0
    ;   ord_union(Ks0, Add, Ks1), keyword_closure(Ks1, Ks)
    ).

%  tagged(?Thing, ?K): the unified tag relation
tagged(skill(S), K) :- skill_keywords(S, Ks), member(K, Ks).
tagged(gem(G), K)   :- gem_tag(G, K).
tagged(Ref, K)      :- stat_tag(Ref, K).

%  skill_keywords(+S, -Ks): sorted keywords of a skill, implications included
skill_keywords(S, Ks) :-
    findall(K, ( skill_type(S, T), type_keyword(T, K) ), Ks0),
    sort(Ks0, Ks1),
    keyword_closure(Ks1, Ks).

keyword_name(K, Term) :- keyword(K, Term, _), !.
keyword_name(K, K).

%% ================================================================ what a skill is

%  skill_is(?S, ?Property)
skill_is(S, P) :- skill_property(P, T), skill_type(S, T).

skill_property(spell, "Spell").
skill_property(attack, "Attack").
skill_property(hit, "Hit").
skill_property(melee, "Melee").
skill_property(projectile, "Projectile").
skill_property(area, "Area").
skill_property(duration, "Duration").
skill_property(damage_over_time, "DamageOverTime").
skill_property(minion, "CreatesMinion").
skill_property(totem, "SummonsTotem").
skill_property(trap, "ThrowsTrap").
skill_property(triggered, "Triggered").
skill_property(persistent, "Persistent").
skill_property(channelling, "Channel").

%  Kind of hit: attack_hit (Attack + Hit) or spell_hit (Spell + Hit)
skill_hit_kind(S, attack_hit) :- skill_type(S, "Attack"), skill_type(S, "Hit").
skill_hit_kind(S, spell_hit)  :- skill_type(S, "Spell"), skill_type(S, "Hit").

%  A gem is a spell / attack / ... when one of its skills is
gem_is(G, P) :- gem(G, _, _, _), once(( gem_skill(G, _, S), skill_is(S, P) )).

%% ================================================================ gems and skills

gem_named(Name, G) :- gem(G, Name, _, _).
released(G) :- \+ gem_flag(G, unreleased).
gem_main_skill(G, S) :- gem_skill(G, 0, S).

%  skill_value_at(+S, +Level, ?Key, -V): value at a gem level
%  (Level-0 facts hold at every level; others from their level on)
skill_value_at(S, Level, Key, V) :-
    setof(Key, L^V0^skill_value(S, L, Key, V0), Keys), member(Key, Keys),
    aggregate_all(max(L, V0), ( skill_value(S, L, Key, V0), L =< Level ), max(_, V)).

%  skill_texts_at(+S, +Set, +Level, -Texts): static texts then per-level texts
skill_texts_at(S, Set, Level, Texts) :-
    skill_set(S, Set, _),
    ( skill_text(S, Set, 0, T0) -> true ; T0 = [] ),
    (   aggregate_all(max(L, T), ( skill_text(S, Set, L, T), L > 0, L =< Level ), max(_, T1))
    ->  true
    ;   T1 = []
    ),
    append(T0, T1, Texts).

%% ================================================================ supports

%  supports(+SupportSkill, +Skill): the support can apply to the skill
supports(Sup, S) :-
    findall(T, skill_type(S, T), Ts),
    (   \+ support_allows(Sup, _) -> true
    ;   support_allows(Sup, E), type_expr(Ts, E) -> true
    ),
    \+ ( support_excludes(Sup, E2), type_expr(Ts, E2) ).

type_expr(Ts, and(A, B)) :- !, type_expr(Ts, A), type_expr(Ts, B).
type_expr(Ts, or(A, B))  :- !, ( type_expr(Ts, A) -> true ; type_expr(Ts, B) ).
type_expr(Ts, not(A))    :- !, \+ type_expr(Ts, A).
type_expr(Ts, T)         :- memberchk(T, Ts).

%  gem_supports(?SupportGem, ?Gem): the support gem can support the gem's first skill
gem_supports(SG, G) :-
    gem(SG, _, support, _), gem_main_skill(SG, Sup),
    gem(G, _, T, _), T \== support, gem_main_skill(G, S),
    supports(Sup, S).

%% ================================================================ stat scope

%  Keywords that describe skills (not attributes, defences...):
%  the keywords of some skill
scope_keyword(K) :-
    setof(K1, S^T^K0^Ks^( skill_type(S, T), type_keyword(T, K0),
                          keyword_closure([K0], Ks), member(K1, Ks) ), All),
    member(K, All).

%  stat_scope(+Ref, +Template, -Scope): sorted scope keywords of a stat line
%  A defensive line ("Armour also applies to Elemental Damage", "+8% to Fire
%  Resistance", "... each time you've been Hit") describes no skill: scope [].
stat_scope(Ref, Tpl, Scope) :-
    (   defensive_template(Tpl)
    ->  Scope = []
    ;   findall(K, ( mod_tag(Ref, Tpl, K), scope_keyword(K) ), Ks),
        sort(Ks, Scope)
    ).

defensive_template(T) :-
    string_lower(T, L),
    (   member(P, ["taken", "applies to", "been hit", "hit by", "against you", " on you", "hits you", "block"]),
        sub_string(L, _, _, _, P)
    ->  true
    ;   sub_string(L, _, _, _, "resistance"),
        \+ sub_string(L, _, _, _, "penetrat"),
        \+ sub_string(L, _, _, _, "enem")
    ).

%  stat_applies(+Ref, +Template, +Skill): the stat line concerns the skill
%  (a line without scope applies to every skill)
stat_applies(Ref, Tpl, S) :-
    stat_scope(Ref, Tpl, Scope),
    skill_keywords(S, Ks),
    subtract(Scope, Ks, []).

%% ================================================================ skills of a build

%  Gem of a skill granted by the tree (granted_skill/2 holds its name).
%  Ascendancy gems share their name with an ordinary gem: they come first.
granted_gem(Ref, G) :-
    granted_skill(Ref, Name),
    findall(R-G0, ( gem_named(Name, G0), ( sub_string(G0, _, _, _, "Ascendancy") -> R = 0 ; R = 1 ) ), Ps),
    keysort(Ps, [_-G|_]).

%  build_skills(+B, -Skills): skills granted by the build's active effects,
%  as granted(Gem, Name, Level, Ref) (Gem = none if no gem matches)
build_skills(B, Skills) :-
    build_refs(B, Refs),
    findall(granted(G, Name, Lv, R),
            ( member(R, Refs), granted_skill(R, Name),
              ( granted_gem(R, G0) -> G = G0 ; G = none ),
              ( prop(R, skill_level, Lv0) -> Lv = Lv0 ; Lv = 1 ) ),
            Skills0),
    sort(Skills0, Skills).

%  build_skill_summary(+B, +Skill, -Lines): the build's stat lines that target
%  skills (non-empty scope) and apply to this one (Sum-Template, as build_summary/2)
build_skill_summary(B, S, Lines) :-
    build_refs(B, Refs),
    findall(T-V, ( member(R, Refs), mod(R, V, T),
                   stat_scope(R, T, [_|_]), stat_applies(R, T, S) ), Ps),
    keysort(Ps, Sorted), group_pairs_by_key(Sorted, G),
    findall(Sum-T, ( member(T-Vs, G), sum_list(Vs, Sum) ), Lines).
