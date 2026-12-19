:- encoding(utf8).
/*  Model entry point (facts are loaded separately: load_tree/1)

    tree.pl       loading facts from facts/<Tag>/, subsets
    passives.pl   graph, context, paths, greedy plan
    mechanics.pl  mechanics (effects) and slots
    build.pl      builds: effective refs, points, validity, stats, plan_build/3
    solver.pl     CLP(FD): solve_choices/4
*/
:- consult(tree).
:- consult(passives).
:- consult(mechanics).
:- consult(build).
:- consult(solver).
