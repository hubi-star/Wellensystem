# Erzeugt keyvalues/playlists_v2.txt fuer alle Wellensystem-Modi
import sys
MODES = ["wellen", "wellen10", "dauerangriff", "titanansturm", "bossrush", "pilotenjagd", "einzelkaempfer", "allegegenalle", "alleaufdich"]
MAX_TEAMS = { "allegegenalle": 16 } # jeder NPC-Pilot ein eigenes Team
MAPS = """mp_forwardbase_kodai mp_grave mp_homestead mp_thaw mp_black_water_canal mp_eden mp_drydock mp_crashsite3 mp_complex3 mp_angel_city mp_colony02 mp_glitch mp_relic02 mp_wargames mp_rise mp_lf_stacks mp_lf_deck mp_lf_meadow mp_lf_traffic mp_lf_township mp_lf_uma""".split()
def gm(m):
    return f"""		{m}
		{{
			inherit defaults
			vars
			{{
				name #PL_{m}
				lobbytitle #PL_{m}_lobby
				description #PL_{m}_desc
				hint #PL_{m}_desc
				abbreviation #PL_{m}_abbr
				max_players 4
				max_teams {MAX_TEAMS.get(m, 2)}
				classic_mp 1
				timelimit 120
				scorelimit 100000

				// Standardwerte der Wellensystem-Einstellungen (damit das Menue immer einen Wert findet)
				wellen_leben 5
				wellen_staerke 100
				wellen_pause 10
				wellen_diebe 1
				wellen_batterien 1
				wellen_verstaerkung 1
				wellen_bossfrage 1
				wellen_f1menue 1
				wellen_max_gegner 32
				wellen_titan_anteil 100
				wellen_batterie_takt 50
				wellen_stufe_zeit 45
				wellen_boss_alle 5
				wellen_start_titan 0
				wellen_start_loadout 0
				wellen_krieg_gegner 0

				gamemode_score_hint #PL_{m}_desc
			}}
		}}
"""
def pl(m):
    ml = "".join(f"\t\t\t\t\t\t{x} 1\n" for x in MAPS)
    return f"""		{m}
		{{
			inherit defaults
			vars
			{{
				name #PL_{m}
				lobbytitle #PL_{m}_lobby
				description #PL_{m}_desc
				abbreviation #PL_{m}_abbr
				image ps
				mixtape_timeout 120
				visible 0
			}}
			gamemodes
			{{
				{m}
				{{
					maps
					{{
{ml}					}}
				}}
			}}
		}}
"""
s = "playlists\n{\n\tGamemodes\n\t{\n" + "".join(gm(m) for m in MODES) + "\t}\n\tPlaylists\n\t{\n" + "".join(pl(m) for m in MODES) + "\t}\n}\n"
open(sys.argv[1], "w").write(s)
print("ok", len(MODES), "Modi", s.count("{"), s.count("}"))
