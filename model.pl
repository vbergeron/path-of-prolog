:- encoding(utf8).
/*  Point d'entrée du modèle (les faits sont chargés à part : load_tree/1)

    tree.pl       chargement des faits facts/<Tag>/, sous-ensembles
    passives.pl   graphe, contexte, chemins, plan glouton
    mechanics.pl  mécaniques (effets) et slots
    build.pl      builds : refs effectives, points, validité, stats, plan_build/3
    solver.pl     CLP(FD) : solve_choices/4
*/
:- consult(tree).
:- consult(passives).
:- consult(mechanics).
:- consult(build).
:- consult(solver).
