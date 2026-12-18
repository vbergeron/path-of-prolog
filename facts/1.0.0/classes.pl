:- encoding(utf8).
%  Arbre des passifs PoE2 1.0.0 — classes (généré par import_tree.pl, ne pas éditer)

:- dynamic start/2.
:- dynamic class/5.
:- dynamic ascendancy/3.
:- dynamic ascendancy_prop/3.

start("Shadow", 44683).
start("Monk", 44683).
start("Marauder", 47175).
start("Warrior", 47175).
start("Ranger", 50459).
start("Huntress", 50459).
start("Duelist", 50986).
start("Mercenary", 50986).
start("Witch", 54447).
start("Sorceress", 54447).
start("Templar", 61525).
start("Druid", 61525).
class(0, "Marauder", 15, 7, 7).
class(1, "Witch", 7, 7, 15).
class(2, "Ranger", 7, 15, 7).
class(3, "Duelist", 11, 11, 7).
class(4, "Shadow", 7, 11, 11).
class(5, "Templar", 11, 7, 11).
class(6, "Warrior", 15, 7, 7).
class(7, "Sorceress", 7, 7, 15).
class(8, "Huntress", 7, 15, 7).
class(9, "Mercenary", 11, 11, 7).
class(10, "Monk", 7, 11, 11).
class(11, "Druid", 11, 7, 11).
ascendancy("Witch1", "Witch", "Infernalist").
ascendancy("Witch2", "Witch", "Blood Mage").
ascendancy("Witch3", "Witch", "Lich").
ascendancy("Witch3b", "Witch", "Abyssal Lich").
ascendancy("Ranger1", "Ranger", "Deadeye").
ascendancy("Ranger2", "Ranger", "").
ascendancy("Ranger3", "Ranger", "Pathfinder").
ascendancy("Duelist1", "Duelist", "Master at Arms").
ascendancy("Duelist2", "Duelist", "Knight").
ascendancy("Duelist3", "Duelist", "").
ascendancy("Shadow1", "Shadow", "Assassin").
ascendancy("Shadow2", "Shadow", "Infiltrator").
ascendancy("Shadow3", "Shadow", "").
ascendancy("Warrior1", "Warrior", "Titan").
ascendancy("Warrior2", "Warrior", "Warbringer").
ascendancy("Warrior3", "Warrior", "Smith of Kitava").
ascendancy("Sorceress1", "Sorceress", "Stormweaver").
ascendancy("Sorceress2", "Sorceress", "Chronomancer").
ascendancy("Sorceress3", "Sorceress", "Disciple of Varashta").
ascendancy("Huntress1", "Huntress", "Amazon").
ascendancy("Huntress2", "Huntress", "Spirit Walker").
ascendancy("Huntress3", "Huntress", "Ritualist").
ascendancy("Mercenary1", "Mercenary", "Tactician").
ascendancy("Mercenary2", "Mercenary", "Witchhunter").
ascendancy("Mercenary3", "Mercenary", "Gemling Legionnaire").
ascendancy("Monk1", "Monk", "Martial Artist").
ascendancy("Monk2", "Monk", "Invoker").
ascendancy("Monk3", "Monk", "Acolyte of Chayula").
ascendancy("Druid1", "Druid", "Oracle").
ascendancy("Druid2", "Druid", "Shaman").
ascendancy("Druid3", "Druid", "").
ascendancy_prop("Witch1", flavourText, "You seek power at any cost... and there is no price too high to pay.").
ascendancy_prop("Witch1", flavourTextColour, "ffa57e").
ascendancy_prop("Witch1", flavourTextRect, [height-500, width-1000, x-0, y-400]).
ascendancy_prop("Witch1", flavourTextSize, 135).
ascendancy_prop("Witch1", image, "Art/2DArt/BaseClassIllustrations/InfernalistAscendancy.png").
ascendancy_prop("Witch1", offsetX, -5.82236e-5).
ascendancy_prop("Witch1", offsetY, 1332).
ascendancy_prop("Witch2", flavourText, "Your search for power took you on a journey inwards.").
ascendancy_prop("Witch2", flavourTextColour, "ead59f").
ascendancy_prop("Witch2", flavourTextRect, [height-500, width-1000, x-0, y-400]).
ascendancy_prop("Witch2", flavourTextSize, 135).
ascendancy_prop("Witch2", image, "Art/2DArt/BaseClassIllustrations/BloodMageAscendancy.png").
ascendancy_prop("Witch2", offsetX, -5.82236e-5).
ascendancy_prop("Witch2", offsetY, 1332).
ascendancy_prop("Witch3", flavourText, "Death is your domain, your flesh merely a material to be mastered.").
ascendancy_prop("Witch3", flavourTextColour, "d6e5fe").
ascendancy_prop("Witch3", flavourTextRect, [height-500, width-1000, x-0, y-400]).
ascendancy_prop("Witch3", flavourTextSize, 135).
ascendancy_prop("Witch3", image, "Art/2DArt/BaseClassIllustrations/LichAscendancy.png").
ascendancy_prop("Witch3", offsetX, -5.82236e-5).
ascendancy_prop("Witch3", offsetY, 1332).
ascendancy_prop("Witch3b", flavourText, "The Well of Souls is yours to command.").
ascendancy_prop("Witch3b", flavourTextColour, "d6e5fe").
ascendancy_prop("Witch3b", flavourTextRect, [height-500, width-1000, x-0, y-400]).
ascendancy_prop("Witch3b", flavourTextSize, 135).
ascendancy_prop("Witch3b", image, "Art/2DArt/BaseClassIllustrations/LichAbyssalAscendancy.png").
ascendancy_prop("Witch3b", offsetX, -5.82236e-5).
ascendancy_prop("Witch3b", offsetY, 1332).
ascendancy_prop("Ranger1", flavourText, "A woman can change the world with a single well-placed arrow.").
ascendancy_prop("Ranger1", flavourTextColour, "cecdff").
ascendancy_prop("Ranger1", flavourTextRect, [height-500, width-1000, x-0, y- -600]).
ascendancy_prop("Ranger1", flavourTextSize, 135).
ascendancy_prop("Ranger1", image, "Art/2DArt/BaseClassIllustrations/DeadeyeAscendancy.png").
ascendancy_prop("Ranger1", offsetX, -1153.55).
ascendancy_prop("Ranger1", offsetY, -666).
ascendancy_prop("Ranger2", offsetX, -1153.55).
ascendancy_prop("Ranger2", offsetY, -666).
ascendancy_prop("Ranger3", flavourText, "There are venoms and virtues aplenty in the wilds, if you know where to look.").
ascendancy_prop("Ranger3", flavourTextColour, "9feab2").
ascendancy_prop("Ranger3", flavourTextRect, [height-500, width-1000, x-0, y- -600]).
ascendancy_prop("Ranger3", flavourTextSize, 135).
ascendancy_prop("Ranger3", image, "Art/2DArt/BaseClassIllustrations/PathfinderAscendancy.png").
ascendancy_prop("Ranger3", offsetX, -1153.55).
ascendancy_prop("Ranger3", offsetY, -666).
ascendancy_prop("Duelist1", flavourText, "You've travelled far and wide to hone your craft: in your hands, all the world is a weapon.").
ascendancy_prop("Duelist1", flavourTextColour, "96afc8").
ascendancy_prop("Duelist1", flavourTextRect, [height-500, width-530, x- -260, y- -500]).
ascendancy_prop("Duelist1", flavourTextSize, 135).
ascendancy_prop("Duelist1", image, "Art/2DArt/BaseClassIllustrations/WeaponmasterAscendancy.png").
ascendancy_prop("Duelist1", offsetX, 1.58839e-5).
ascendancy_prop("Duelist1", offsetY, -1332).
ascendancy_prop("Duelist2", flavourText, "You will deliver the righteous justice this cruel world did not afford you.").
ascendancy_prop("Duelist2", flavourTextColour, "efbf04").
ascendancy_prop("Duelist2", flavourTextRect, [height-500, width-700, x-450, y- -190]).
ascendancy_prop("Duelist2", flavourTextSize, 135).
ascendancy_prop("Duelist2", image, "Art/2DArt/BaseClassIllustrations/KnightAscendancy.png").
ascendancy_prop("Duelist2", offsetX, 1.58839e-5).
ascendancy_prop("Duelist2", offsetY, -1332).
ascendancy_prop("Duelist3", offsetX, 1.58839e-5).
ascendancy_prop("Duelist3", offsetY, -1332).
ascendancy_prop("Shadow1", flavourText, "The Silent Brotherhood taught \nyou the fine art of murder. \nProspero shall have the \nsouls you owe.").
ascendancy_prop("Shadow1", flavourTextColour, "72818d").
ascendancy_prop("Shadow1", flavourTextRect, [height-500, width-700, x- -150, y-400]).
ascendancy_prop("Shadow1", flavourTextSize, 135).
ascendancy_prop("Shadow1", image, "Art/2DArt/BaseClassIllustrations/ShadowAssassinAscendancy.png").
ascendancy_prop("Shadow1", offsetX, -1153.55).
ascendancy_prop("Shadow1", offsetY, 666).
ascendancy_prop("Shadow2", flavourText, "Wraeclast holds many secrets, begging to be stolen.").
ascendancy_prop("Shadow2", flavourTextColour, "72818d").
ascendancy_prop("Shadow2", flavourTextRect, [height-500, width-700, x- -120, y-200]).
ascendancy_prop("Shadow2", flavourTextSize, 135).
ascendancy_prop("Shadow2", image, "Art/2DArt/BaseClassIllustrations/ShadowInfiltratorAscendancy.png").
ascendancy_prop("Shadow2", offsetX, -1153.55).
ascendancy_prop("Shadow2", offsetY, 666).
ascendancy_prop("Shadow3", offsetX, -1153.55).
ascendancy_prop("Shadow3", offsetY, 666).
ascendancy_prop("Warrior1", flavourText, "Incredible might has always laid buried within you. Now is the time to rise.").
ascendancy_prop("Warrior1", flavourTextColour, "f6b88a").
ascendancy_prop("Warrior1", flavourTextRect, [height-500, width-1000, x-0, y- -600]).
ascendancy_prop("Warrior1", flavourTextSize, 135).
ascendancy_prop("Warrior1", image, "Art/2DArt/BaseClassIllustrations/TitanAscendancy.png").
ascendancy_prop("Warrior1", offsetX, 1153.55).
ascendancy_prop("Warrior1", offsetY, -666).
ascendancy_prop("Warrior2", flavourText, "Your home has been threatened. A good man must be roused to war.").
ascendancy_prop("Warrior2", flavourTextColour, "ddc1a3").
ascendancy_prop("Warrior2", flavourTextRect, [height-500, width-1000, x-0, y- -600]).
ascendancy_prop("Warrior2", flavourTextSize, 135).
ascendancy_prop("Warrior2", image, "Art/2DArt/BaseClassIllustrations/WarbringerAscendancy.png").
ascendancy_prop("Warrior2", offsetX, 1153.55).
ascendancy_prop("Warrior2", offsetY, -666).
ascendancy_prop("Warrior3", flavourText, "You hunger for power, and by force of arms, you will take it.").
ascendancy_prop("Warrior3", flavourTextColour, "78b3ad").
ascendancy_prop("Warrior3", flavourTextRect, [height-500, width-700, x-150, y- -550]).
ascendancy_prop("Warrior3", flavourTextSize, 135).
ascendancy_prop("Warrior3", image, "Art/2DArt/BaseClassIllustrations/SmithOfKitavaAscendancy.png").
ascendancy_prop("Warrior3", offsetX, 1153.55).
ascendancy_prop("Warrior3", offsetY, -666).
ascendancy_prop("Sorceress1", flavourText, "The rumble of thunder heralds your approach. Woe to those that draw your ire.").
ascendancy_prop("Sorceress1", flavourTextColour, "e3bfff").
ascendancy_prop("Sorceress1", flavourTextRect, [height-500, width-1000, x-0, y-400]).
ascendancy_prop("Sorceress1", flavourTextSize, 135).
ascendancy_prop("Sorceress1", image, "Art/2DArt/BaseClassIllustrations/StormcallerAscendancy.png").
ascendancy_prop("Sorceress1", offsetX, -5.82236e-5).
ascendancy_prop("Sorceress1", offsetY, 1332).
ascendancy_prop("Sorceress2", flavourText, "The tapestry of time is yours to weave; an element you alone may master.").
ascendancy_prop("Sorceress2", flavourTextColour, "bfd1ff").
ascendancy_prop("Sorceress2", flavourTextRect, [height-500, width-800, x-0, y-550]).
ascendancy_prop("Sorceress2", flavourTextSize, 135).
ascendancy_prop("Sorceress2", image, "Art/2DArt/BaseClassIllustrations/ChronomancerAscendancy.png").
ascendancy_prop("Sorceress2", offsetX, -5.82236e-5).
ascendancy_prop("Sorceress2", offsetY, 1332).
ascendancy_prop("Sorceress3", flavourText, "By your command, they will earn redemption...one duty at a time.").
ascendancy_prop("Sorceress3", flavourTextColour, "9ac3c9").
ascendancy_prop("Sorceress3", flavourTextRect, [height-500, width-700, x-0, y-650]).
ascendancy_prop("Sorceress3", flavourTextSize, 135).
ascendancy_prop("Sorceress3", image, "Art/2DArt/BaseClassIllustrations/DiscipleoftheDjinnAscendancy.png").
ascendancy_prop("Sorceress3", offsetX, -5.82236e-5).
ascendancy_prop("Sorceress3", offsetY, 1332).
ascendancy_prop("Huntress1", flavourText, "You became a weapon of war so that others could live in peace.").
ascendancy_prop("Huntress1", flavourTextColour, "dcf5cb").
ascendancy_prop("Huntress1", flavourTextRect, [height-500, width-1000, x-0, y- -550]).
ascendancy_prop("Huntress1", flavourTextSize, 135).
ascendancy_prop("Huntress1", image, "Art/2DArt/BaseClassIllustrations/AmazonAscendancy.png").
ascendancy_prop("Huntress1", offsetX, -1153.55).
ascendancy_prop("Huntress1", offsetY, -666).
ascendancy_prop("Huntress2", flavourText, "You were chosen by the Sacred Wisps to enact the Spirit's will.").
ascendancy_prop("Huntress2", flavourTextColour, "ee9266").
ascendancy_prop("Huntress2", flavourTextRect, [height-500, width-1000, x-0, y- -550]).
ascendancy_prop("Huntress2", flavourTextSize, 135).
ascendancy_prop("Huntress2", image, "Art/2DArt/BaseClassIllustrations/WildspeakerAscendancy.png").
ascendancy_prop("Huntress2", offsetX, -1153.55).
ascendancy_prop("Huntress2", offsetY, -666).
ascendancy_prop("Huntress3", flavourText, "Corruption cost you your home, but taught you so much more...").
ascendancy_prop("Huntress3", flavourTextColour, "f0e5ff").
ascendancy_prop("Huntress3", flavourTextRect, [height-500, width-1000, x-0, y- -550]).
ascendancy_prop("Huntress3", flavourTextSize, 135).
ascendancy_prop("Huntress3", image, "Art/2DArt/BaseClassIllustrations/PrimalistAscendancy.png").
ascendancy_prop("Huntress3", offsetX, -1153.55).
ascendancy_prop("Huntress3", offsetY, -666).
ascendancy_prop("Mercenary1", flavourText, "Countless wars have left you with skills somewhat resembling a decent officer...").
ascendancy_prop("Mercenary1", flavourTextColour, "f0e6ae").
ascendancy_prop("Mercenary1", flavourTextRect, [height-500, width-1000, x-0, y- -600]).
ascendancy_prop("Mercenary1", flavourTextSize, 135).
ascendancy_prop("Mercenary1", image, "Art/2DArt/BaseClassIllustrations/TacticianAscendancy.png").
ascendancy_prop("Mercenary1", offsetX, 1.58839e-5).
ascendancy_prop("Mercenary1", offsetY, -1332).
ascendancy_prop("Mercenary2", flavourText, "There's something very wrong with this world... and you're going to fix it.").
ascendancy_prop("Mercenary2", flavourTextColour, "bde9e1").
ascendancy_prop("Mercenary2", flavourTextRect, [height-500, width-1000, x-0, y- -600]).
ascendancy_prop("Mercenary2", flavourTextSize, 135).
ascendancy_prop("Mercenary2", image, "Art/2DArt/BaseClassIllustrations/WitchhunterAscendancy.png").
ascendancy_prop("Mercenary2", offsetX, 1.58839e-5).
ascendancy_prop("Mercenary2", offsetY, -1332).
ascendancy_prop("Mercenary3", flavourText, "The more you embrace virtue gems, the more power they offer...").
ascendancy_prop("Mercenary3", flavourTextColour, "e0ddb3").
ascendancy_prop("Mercenary3", flavourTextRect, [height-500, width-1000, x-0, y- -600]).
ascendancy_prop("Mercenary3", flavourTextSize, 135).
ascendancy_prop("Mercenary3", image, "Art/2DArt/BaseClassIllustrations/GemlingAscendancy.png").
ascendancy_prop("Mercenary3", offsetX, 1.58839e-5).
ascendancy_prop("Mercenary3", offsetY, -1332).
ascendancy_prop("Monk1", flavourText, "They made you a human weapon... but that strength has set you free.").
ascendancy_prop("Monk1", flavourTextColour, "73b5f5").
ascendancy_prop("Monk1", flavourTextRect, [height-700, width-1000, x-0, y-600]).
ascendancy_prop("Monk1", flavourTextSize, 135).
ascendancy_prop("Monk1", image, "Art/2DArt/BaseClassIllustrations/MartialArtistIllustration.png").
ascendancy_prop("Monk1", offsetX, -1153.55).
ascendancy_prop("Monk1", offsetY, 666).
ascendancy_prop("Monk2", flavourText, "True strength lies within. One must only focus... and believe.").
ascendancy_prop("Monk2", flavourTextColour, "c7b8ee").
ascendancy_prop("Monk2", flavourTextRect, [height-500, width-1000, x-0, y-400]).
ascendancy_prop("Monk2", flavourTextSize, 135).
ascendancy_prop("Monk2", image, "Art/2DArt/BaseClassIllustrations/InvokerAscendancy.png").
ascendancy_prop("Monk2", offsetX, -1153.55).
ascendancy_prop("Monk2", offsetY, 666).
ascendancy_prop("Monk3", flavourText, "The truth of your faith threatens to break your very soul... but in that struggle lies power beyond belief.").
ascendancy_prop("Monk3", flavourTextColour, "ffd3dc").
ascendancy_prop("Monk3", flavourTextRect, [height-500, width-1000, x-0, y-400]).
ascendancy_prop("Monk3", flavourTextSize, 135).
ascendancy_prop("Monk3", image, "Art/2DArt/BaseClassIllustrations/AcolyteofChayulaAscendancy.png").
ascendancy_prop("Monk3", offsetX, -1153.55).
ascendancy_prop("Monk3", offsetY, 666).
ascendancy_prop("Druid1", flavourText, "There are many paths to achieve your goals... and you see them all.").
ascendancy_prop("Druid1", flavourTextColour, "c7d5ff").
ascendancy_prop("Druid1", flavourTextRect, [height-500, width-800, x-0, y-530]).
ascendancy_prop("Druid1", flavourTextSize, 135).
ascendancy_prop("Druid1", image, "Art/2DArt/BaseClassIllustrations/OracleAscendancy.png").
ascendancy_prop("Druid1", offsetX, 1153.55).
ascendancy_prop("Druid1", offsetY, 666).
ascendancy_prop("Druid2", flavourText, "Wraeclast has suffered for too long.\nYou are vengeance incarnate.").
ascendancy_prop("Druid2", flavourTextColour, "ffafa8").
ascendancy_prop("Druid2", flavourTextRect, [height-500, width-1000, x-0, y- -600]).
ascendancy_prop("Druid2", flavourTextSize, 135).
ascendancy_prop("Druid2", image, "Art/2DArt/BaseClassIllustrations/ShamanAscendancy.png").
ascendancy_prop("Druid2", offsetX, 1153.55).
ascendancy_prop("Druid2", offsetY, 666).
ascendancy_prop("Druid3", offsetX, 1153.55).
ascendancy_prop("Druid3", offsetY, 666).
