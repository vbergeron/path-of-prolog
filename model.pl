:- encoding(utf8).
/*  Model entry point (facts are loaded separately: load_tree/1)

    tree.pl       loading facts from facts/<Tag>/, subsets
    conditions.pl condition language: holds/2 (shared by structure and content)
    passives.pl   STRUCTURE: graph, access (gate/2), context, paths, greedy plan
    mechanics.pl  CONTENT: replaced effects (alternative/3), mechanics, slots
    build.pl      builds: effective refs, points, validity, stats, plan_build/3
    solver.pl     CLP(FD): solve_choices/4
    skills.pl     gems, skills, unified tags (keywords), supports, build_skills/2
*/
:- consult(tree).
:- consult(conditions).
:- consult(passives).
:- consult(mechanics).
:- consult(build).
:- consult(solver).
:- consult(skills).
