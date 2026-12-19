:- encoding(utf8).
/*  Model entry point (facts are loaded separately: load_tree/1)

    tree.pl       loading facts from facts/<Tag>/, subsets
    conditions.pl conditional parts of the tree: gate/2, alternative/3, holds/2
    passives.pl   graph, context, paths, greedy plan
    mechanics.pl  mechanics (effects) and slots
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
