// Wellensystem - geteilte Initialisierung (Client + Server)
// Registriert die Spielmodi fuer Private Matches (Kategorie PvE):
//   "wellen"         -> Wellensystem: Endlos
//   "wellen10"       -> Wellensystem: 10 Wellen + Boss
//   "dauerangriff"   -> Dauerangriff
//   "titanansturm"   -> Titan-Ansturm
//   "bossrush"       -> Boss-Rush
//   "pilotenjagd"    -> Pilotenjagd
//   "einzelkaempfer" -> Einzelkaempfer
//   "allegegenalle"  -> Alle gegen Alle (NPC-Piloten mit eigenen Titans, jeder gegen jeden)
//   "alleaufdich"    -> Alle auf dich (NPC-Piloten mit eigenen Titans jagen dich)

global function Sh_GamemodeWellen_Init

global const string GAMEMODE_WELLEN_ENDLOS = "wellen"
global const string GAMEMODE_WELLEN_10 = "wellen10"
global const string GAMEMODE_DAUERANGRIFF = "dauerangriff"
global const string GAMEMODE_TITANANSTURM = "titanansturm"
global const string GAMEMODE_BOSSRUSH = "bossrush"
global const string GAMEMODE_PILOTENJAGD = "pilotenjagd"
global const string GAMEMODE_EINZELKAEMPFER = "einzelkaempfer"
global const string GAMEMODE_ALLEGEGENALLE = "allegegenalle"
global const string GAMEMODE_ALLEAUFDICH = "alleaufdich"

void function Sh_GamemodeWellen_Init()
{
	AddCallback_OnCustomGamemodesInit( CreateGamemodesWellen )
}

void function CreateGamemodesWellen()
{
	CreateOneWellenMode( GAMEMODE_WELLEN_ENDLOS, "#GAMEMODE_WELLEN", "#PL_wellen_desc", [ 220, 120, 40, 255 ] )
	CreateOneWellenMode( GAMEMODE_WELLEN_10, "#GAMEMODE_WELLEN10", "#PL_wellen10_desc", [ 200, 60, 60, 255 ] )
	CreateOneWellenMode( GAMEMODE_DAUERANGRIFF, "#GAMEMODE_DAUERANGRIFF", "#PL_dauerangriff_desc", [ 230, 80, 20, 255 ] )
	CreateOneWellenMode( GAMEMODE_TITANANSTURM, "#GAMEMODE_TITANANSTURM", "#PL_titanansturm_desc", [ 240, 160, 30, 255 ] )
	CreateOneWellenMode( GAMEMODE_BOSSRUSH, "#GAMEMODE_BOSSRUSH", "#PL_bossrush_desc", [ 220, 40, 40, 255 ] )
	CreateOneWellenMode( GAMEMODE_PILOTENJAGD, "#GAMEMODE_PILOTENJAGD", "#PL_pilotenjagd_desc", [ 60, 160, 230, 255 ] )
	CreateOneWellenMode( GAMEMODE_EINZELKAEMPFER, "#GAMEMODE_EINZELKAEMPFER", "#PL_einzelkaempfer_desc", [ 150, 150, 150, 255 ] )
	CreateOneWellenMode( GAMEMODE_ALLEGEGENALLE, "#GAMEMODE_ALLEGEGENALLE", "#PL_allegegenalle_desc", [ 180, 90, 220, 255 ] )
	CreateOneWellenMode( GAMEMODE_ALLEAUFDICH, "#GAMEMODE_ALLEAUFDICH", "#PL_alleaufdich_desc", [ 230, 50, 120, 255 ] )

	// Einstellungen im Private-Match-Menue ("Match-Einstellungen")
	// Hinweis: bewusst nur Zahlenfelder (Arbitrary). Auswahllisten (Enum) loesen im
	// Private-Match-Menue von Northstar einen Absturz aus ("negative index -1").

	// Allgemein
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN", "wellen_leben", "5", "#WELLEN_SETTING_LEBEN" )
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN", "wellen_staerke", "100", "#WELLEN_SETTING_STAERKE" )
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN", "wellen_pause", "10", "#WELLEN_SETTING_PAUSE" )

	// Features an/aus
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_FEATURES", "wellen_diebe", "1", "#WELLEN_SETTING_DIEBE" )
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_FEATURES", "wellen_batterien", "1", "#WELLEN_SETTING_BATTERIEN" )
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_FEATURES", "wellen_verstaerkung", "1", "#WELLEN_SETTING_VERSTAERKUNG" )
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_FEATURES", "wellen_bossfrage", "1", "#WELLEN_SETTING_BOSSFRAGE" )
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_FEATURES", "wellen_f1menue", "1", "#WELLEN_SETTING_F1MENUE" )

	// Gegner-Mengen
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_MENGEN", "wellen_max_gegner", "32", "#WELLEN_SETTING_MAX_GEGNER" )
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_MENGEN", "wellen_titan_anteil", "100", "#WELLEN_SETTING_TITAN_ANTEIL" )
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_MENGEN", "wellen_batterie_takt", "50", "#WELLEN_SETTING_BATTERIE_TAKT" )

	// Tempo Dauerangriff (gilt auch fuer Titan-Ansturm, Pilotenjagd, Einzelkaempfer)
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_TEMPO", "wellen_stufe_zeit", "45", "#WELLEN_SETTING_STUFE_ZEIT" )
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_TEMPO", "wellen_boss_alle", "5", "#WELLEN_SETTING_BOSS_ALLE" )

	// Startausruestung
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_START", "wellen_start_titan", "0", "#WELLEN_SETTING_START_TITAN" )
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_START", "wellen_start_loadout", "0", "#WELLEN_SETTING_START_LOADOUT" )

	// Alle gegen Alle / Alle auf dich
	AddPrivateMatchModeSettingArbitrary( "#MODE_SETTING_CATEGORY_WELLEN_KRIEG", "wellen_krieg_gegner", "0", "#WELLEN_SETTING_KRIEG_GEGNER" )
}

void function CreateOneWellenMode( string mode, string name, string desc, array<int> color )
{
	GameMode_Create( mode )
	GameMode_SetName( mode, name )
	GameMode_SetDesc( mode, desc )
	GameMode_SetGameModeAnnouncement( mode, "gnrc_modeDesc" )
	GameMode_SetDefaultTimeLimits( mode, 120, 0.0 )
	GameMode_SetDefaultScoreLimits( mode, 100000, 0 )
	GameMode_AddScoreboardColumnData( mode, "#SCOREBOARD_SCORE", PGS_ASSAULT_SCORE, 4 )
	GameMode_AddScoreboardColumnData( mode, "#SCOREBOARD_DEATHS", PGS_DEATHS, 2 )
	GameMode_SetColor( mode, color )
	GameMode_SetEvacEnabled( mode, false )

	AddPrivateMatchMode( mode ) // im Private-Match-Menue anzeigen

	#if SERVER
		GameMode_AddServerInit( mode, GamemodeWellen_Init )
		GameMode_SetPilotSpawnpointsRatingFunc( mode, RateSpawnpoints_Generic )
		GameMode_SetTitanSpawnpointsRatingFunc( mode, RateSpawnpoints_Generic )
	#elseif CLIENT
		GameMode_AddClientInit( mode, ClGamemodeWellen_Init )
	#endif
	#if !UI
		GameMode_SetScoreCompareFunc( mode, CompareAssaultScore )
	#endif
}
