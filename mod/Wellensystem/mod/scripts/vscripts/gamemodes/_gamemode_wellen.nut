untyped // noetig fuer camera.Fire() in der Boss-Cutscene (gibt es nur zur Laufzeit)
// Wellensystem - Server-Logik
// Spieler (Militia) gegen Wellen von KI-Gegnern (IMC).
// Jede Welle kommt automatisch Backup: Dropship mit Grunts + verbuendeter Titan (zufaelliges Loadout).

global function GamemodeWellen_Init
global function WS_MoveBossStatus

const int WS_TEAM_PLAYER = TEAM_MILITIA
const int WS_TEAM_ENEMY = TEAM_IMC

const float WS_PENDING_TIMEOUT = 45.0      // falls ein Dropship abgeschossen wird, nicht ewig warten
const float WS_STUCK_TIMEOUT = 120.0       // letzte Gegner, die irgendwo feststecken, werden entfernt
const float WS_ARRIVAL_GRACE = 15.0        // nach dem letzten Spawn mindestens so lange warten (Drop Pods / Dropships im Anflug)
const int WS_MAX_ALLY_INFANTRY = 8
const int WS_MAX_ALLY_TITANS = 5
const float WS_ALLY_TITAN_COOLDOWN = 12.0   // so oft kann ein verbuendeter Titan nachkommen
const float WS_ALLY_SHIP_COOLDOWN = 25.0    // so oft kann ein Dropship mit Grunts nachkommen
const float WS_BOSS_HEALTH_MULT = 5.0

const string WS_STATUS_ID = "wellensystem_status"
const string WS_LIVES_ID = "wellensystem_leben"
const string WS_BOSS_ID = "wellensystem_boss"

const array<string> WS_ENEMY_TITAN_AISETTINGS = [
	"npc_titan_atlas_stickybomb_bounty",
	"npc_titan_atlas_tracker_bounty",
	"npc_titan_ogre_minigun_bounty",
	"npc_titan_ogre_meteor_bounty",
	"npc_titan_stryder_leadwall_bounty",
	"npc_titan_stryder_sniper_bounty"
]

const array<string> WS_BOSS_AISETTINGS = [
	"npc_titan_ogre_meteor_bounty",
	"npc_titan_ogre_minigun_bounty",
	"npc_titan_atlas_tracker_bounty"
]

// Verbuendete Titans: zufaelliges Loadout, Name = Loadout-Name (Ion, Tone, ...)
const array<string> WS_ALLY_TITAN_AISETTINGS = [
	"npc_titan_atlas_vanguard_bounty",
	"npc_titan_atlas_stickybomb_bounty",
	"npc_titan_atlas_tracker_bounty",
	"npc_titan_ogre_minigun_bounty",
	"npc_titan_ogre_meteor_bounty",
	"npc_titan_stryder_leadwall_bounty",
	"npc_titan_stryder_sniper_bounty"
]

struct
{
	bool endless = true
	bool chaos = false // Dauerangriff & Co.: keine Wellen, staendig zufaellige Spawns
	bool titanRush = false   // Titan-Ansturm: nur feindliche Titans, du startest im Titan
	bool pilotHunt = false   // Pilotenjagd: nur Elite-Piloten
	bool loneWolf = false    // Einzelkaempfer: Dauerangriff ohne Verstaerkung, 1 Leben
	bool bossRush = false    // Boss-Rush: ein Boss nach dem anderen
	bool ffa = false         // Alle gegen Alle: jeder NPC-Pilot kaempft fuer sich
	bool allOnYou = false    // Alle auf dich: alle NPC-Piloten jagen dich
	bool pilotWar = false    // ffa || allOnYou: NPC-Piloten rufen eigene Titans und steigen ein
	int nextFfaTeam = 4      // naechste freie Team-Nummer fuer Alle gegen Alle
	int warEnemyType = 0     // Einstellung "Gegner-Art": 0 Piloten+Titans, 1 nur Titans, 2 nur Piloten, 3 nur Bodentruppen, 4 gemischt
	int playerKills = 0

	// Einstellungen (Private Match -> Match-Einstellungen -> Wellensystem)
	bool thievesEnabled = true
	bool randomBatteriesEnabled = true
	bool backupEnabled = true
	bool bossOfferEnabled = true
	int maxAlive = 32
	float titanFactor = 1.0
	float batteryInterval = 50.0
	float chaosLevelTime = 45.0
	int chaosBossEvery = 5
	bool startWithTitan = false
	int startKit = 0
	int maxWaves = 10
	int currentWave = 0
	bool waveRunning = false

	int pendingSpawns = 0
	float lastSpawnTime = 0.0
	int spawnedThisWave = 0
	bool waveSpawningDone = false

	array<entity> enemies
	array<entity> allyTitans
	array<entity> allyInfantry
	table<entity, bool> thiefHasBattery
	table<entity, bool> bossTitans
	array<entity> playerBossSouls // Titan-Seelen, die ein Spieler als Boss gesteuert hat
	bool bossOfferActive = false
	array<entity> bossAccepted // Strg+J oder beide Sticks = "Ja, ich bin der Boss"
	array<entity> bossDeclined // Strg+N = "Nein"

	int lives = 5
	int deaths = 0
	float enemyStrength = 1.0
	float waveBreak = 15.0

	string lastStatusTitle = ""
	string lastStatusText = ""
	array<entity> statusPlayers
} file

// =====================================================================
// Init
// =====================================================================

void function GamemodeWellen_Init()
{
	file.titanRush = ( GAMETYPE == GAMEMODE_TITANANSTURM )
	file.pilotHunt = ( GAMETYPE == GAMEMODE_PILOTENJAGD )
	file.loneWolf = ( GAMETYPE == GAMEMODE_EINZELKAEMPFER )
	file.bossRush = ( GAMETYPE == GAMEMODE_BOSSRUSH )
	file.ffa = ( GAMETYPE == GAMEMODE_ALLEGEGENALLE )
	file.allOnYou = ( GAMETYPE == GAMEMODE_ALLEAUFDICH )
	file.pilotWar = file.ffa || file.allOnYou
	file.chaos = ( GAMETYPE == GAMEMODE_DAUERANGRIFF || file.titanRush || file.pilotHunt || file.loneWolf )
	file.endless = ( GAMETYPE == GAMEMODE_WELLEN_ENDLOS || file.chaos || file.bossRush || file.pilotWar )

	file.lives = GetCurrentPlaylistVarInt( "wellen_leben", 5 )
	file.enemyStrength = GetCurrentPlaylistVarFloat( "wellen_staerke", 100.0 ) / 100.0
	if ( file.enemyStrength < 0.25 )
		file.enemyStrength = 0.25
	// Dauerangriff: keine Leben, einfach immer weiterkaempfen
	if ( file.chaos )
		file.lives = 0
	// Einzelkaempfer: genau 1 Leben
	if ( file.loneWolf )
		file.lives = 1
	// Alle gegen Alle: wie Deathmatch, unendlich Leben
	if ( file.ffa )
		file.lives = 0

	WS_ReadSettings()

	file.waveBreak = GetCurrentPlaylistVarFloat( "wellen_pause", 10.0 )
	if ( file.waveBreak < 3.0 )
		file.waveBreak = 3.0

	// Spawnpunkte von Attrition benutzen (haben alle KI-faehigen Karten)
	SetSpawnpointGamemodeOverride( ATTRITION )

	SetRespawnsEnabled( true )
	SetWeaponDropsEnabled( true )
	SetGamemodeAllowsTeamSwitch( false )
	SetKillcamsEnabled( false )
	ClassicMP_SetCustomIntro( ClassicMP_DefaultNoIntro_Setup, ClassicMP_DefaultNoIntro_GetLength() )
	ClassicMP_ForceDisableEpilogue( true )
	ScoreEvent_SetupEarnMeterValuesForMixedModes()

	AiGameModes_SetNPCWeapons( "npc_soldier", [ "mp_weapon_rspn101", "mp_weapon_dmr", "mp_weapon_r97", "mp_weapon_lmg", "mp_weapon_shotgun" ] )
	AiGameModes_SetNPCWeapons( "npc_spectre", [ "mp_weapon_hemlok_smg", "mp_weapon_doubletake", "mp_weapon_mastiff" ] )
	AiGameModes_SetNPCWeapons( "npc_stalker", [ "mp_weapon_hemlok_smg", "mp_weapon_lstar", "mp_weapon_mastiff" ] )

	WellenLoadouts_Init() // SP-artiger Loadout-Wechsel per Chat (!ion, !ronin, ...)

	AddCallback_OnClientConnected( WS_OnClientConnected )
	AddClientCommandCallback( "wellen_pad", WS_ClientCommand_Pad ) // Controller: Steuerkreuz rechts gehalten
	AddClientCommandCallback( "wellen_boss_ja", WS_ClientCommand_BossYes )
	AddClientCommandCallback( "wellen_boss_nein", WS_ClientCommand_BossNo )
	AddCallback_OnPlayerRespawned( WS_OnPlayerRespawned )
	AddOnRodeoStartedCallback( WS_OnRodeoStarted ) // Batterie vom Boss klauen -> Super-Batterie
	AddCallback_OnClientDisconnected( WS_OnClientDisconnected )
	AddCallback_OnPlayerKilled( WS_OnPlayerKilled )
	AddCallback_OnNPCKilled( WS_OnNPCKilled )
	AddCallback_OnTryGetTitanLoadout( WS_ChooseTitanLoadout )
	AddCallback_GameStateEnter( eGameState.Playing, WS_OnPlaying )
	SetTimeoutWinnerDecisionFunc( WS_TimeoutWinner )

	printt( "[Wellensystem] Init. Modus=" + GAMETYPE + " endlos=" + string( file.endless ) + " leben=" + string( file.lives ) + " staerke=" + string( file.enemyStrength ) )
}

void function WS_ReadSettings()
{
	file.thievesEnabled = GetCurrentPlaylistVarInt( "wellen_diebe", 1 ) != 0
	file.randomBatteriesEnabled = GetCurrentPlaylistVarInt( "wellen_batterien", 1 ) != 0
	file.backupEnabled = GetCurrentPlaylistVarInt( "wellen_verstaerkung", 1 ) != 0 && !file.loneWolf
	file.bossOfferEnabled = GetCurrentPlaylistVarInt( "wellen_bossfrage", 1 ) != 0 && !file.loneWolf

	file.maxAlive = WS_Clamp( GetCurrentPlaylistVarInt( "wellen_max_gegner", 32 ), 4, 64 )
	file.titanFactor = GetCurrentPlaylistVarFloat( "wellen_titan_anteil", 100.0 ) / 100.0
	if ( file.titanFactor < 0.0 )
		file.titanFactor = 0.0
	file.batteryInterval = GetCurrentPlaylistVarFloat( "wellen_batterie_takt", 50.0 )
	if ( file.batteryInterval < 10.0 )
		file.batteryInterval = 10.0

	file.chaosLevelTime = GetCurrentPlaylistVarFloat( "wellen_stufe_zeit", 45.0 )
	if ( file.chaosLevelTime < 10.0 )
		file.chaosLevelTime = 10.0
	file.chaosBossEvery = GetCurrentPlaylistVarInt( "wellen_boss_alle", 5 )
	if ( file.chaosBossEvery < 1 )
		file.chaosBossEvery = 1

	file.startWithTitan = GetCurrentPlaylistVarInt( "wellen_start_titan", 0 ) != 0 || file.titanRush || file.pilotWar
	// Piloten-Krieg: keine Verstaerkung, keine Bosse, keine Batteriediebe
	if ( file.pilotWar )
	{
		file.backupEnabled = false
		file.bossOfferEnabled = false
		file.thievesEnabled = false
	}
	file.startKit = GetCurrentPlaylistVarInt( "wellen_start_loadout", 0 )
	file.warEnemyType = WS_Clamp( GetCurrentPlaylistVarInt( "wellen_krieg_gegner", 0 ), 0, 4 )
}

// Titan-Leiste sofort voll -> Titanfall verfuegbar
void function WS_GrantTitan( entity player )
{
	if ( !IsValid( player ) || !IsAlive( player ) || player.IsTitan() || IsValid( player.GetPetTitan() ) )
		return
	PlayerEarnMeter_AddOwnedFrac( player, 1.0 )
}

void function WS_GrantStartTitans()
{
	if ( !file.startWithTitan )
		return
	foreach ( entity player in GetPlayerArray() )
		WS_GrantTitan( player )
}

// Titan-Ansturm: nach jedem Respawn sofort wieder Titanfall bereit
void function WS_OnPlayerRespawned( entity player )
{
	if ( file.titanRush && GetGameState() == eGameState.Playing )
		thread WS_GrantTitanDelayed( player )
}

void function WS_GrantTitanDelayed( entity player )
{
	player.EndSignal( "OnDestroy" )
	wait 1.0
	WS_GrantTitan( player )
}

void function WS_OnClientConnected( entity player )
{
	SetTeam( player, WS_TEAM_PLAYER )
	if ( file.startKit > 0 )
		WellenLoadouts_SetWantedIndex( player, file.startKit - 1 )
	if ( file.currentWave > 0 )
		thread WS_CreateStatusDelayed( player )
}

void function WS_OnClientDisconnected( entity player )
{
	file.statusPlayers.removebyvalue( player )
}

int function WS_TimeoutWinner()
{
	// Endlos: wer bis zum Zeitlimit ueberlebt, gewinnt
	if ( file.endless )
		return WS_TEAM_PLAYER
	return WS_TEAM_ENEMY
}

// =====================================================================
// Welcher Titan faellt? Normal der aus dem Titanfall-Menue. Hat der Spieler
// per F1/Chat/Controller/Start-Loadout etwas gewaehlt, dann der passende
// ECHTE Titan (Legion -> Legion-Koerper usw., Expedition/Brute -> Monarch).
// =====================================================================

sTryGetTitanLoadoutCallbackReturn function WS_ChooseTitanLoadout( entity player, TitanLoadoutDef loadout, bool wasChanged )
{
	sTryGetTitanLoadoutCallbackReturn ret
	ret.wasChanged = false
	ret.runMoreCallbacks = true
	ret.loadout = loadout

	string body = WellenLoadouts_GetWantedBody( player )
	if ( body == "" || loadout.titanClass == body )
		return ret

	// eigenes Loadout des Spielers fuer diesen Titan (behaelt Skin, Kits usw.)
	for ( int i = 0; i < NUM_PERSISTENT_TITAN_LOADOUTS; i++ )
	{
		TitanLoadoutDef persistent = GetTitanLoadoutFromPersistentData( player, i )
		if ( persistent.titanClass == body )
		{
			ret.loadout = persistent
			ret.wasChanged = true
			ret.runMoreCallbacks = false
			return ret
		}
	}

	// sonst das Standard-Loadout dieses Titans
	for ( int i = 0; i < NUM_PERSISTENT_TITAN_LOADOUTS; i++ )
	{
		TitanLoadoutDef def = clone GetDefaultTitanLoadout( i ) // Kopie: das Spiel aendert das Loadout spaeter
		if ( def.titanClass == body )
		{
			ret.loadout = def
			ret.wasChanged = true
			ret.runMoreCallbacks = false
			return ret
		}
	}

	return ret
}

// =====================================================================
// Ablauf
// =====================================================================

void function WS_OnPlaying()
{
	if ( GetAINScriptVersion() != AIN_REV || GetNodeCount() == 0 )
	{
		foreach ( entity player in GetPlayerArray() )
			NSSendAnnouncementMessageToPlayer( player, "#WS_TITLE", "#WS_NO_AIN", < 1, 0.2, 0.2 >, 1, ANNOUNCEMENT_STYLE_BIG )
		printt( "[Wellensystem] FEHLER: Karte hat keine AI-Nodes (AIN)." )
		return
	}

	printt( "[Wellensystem] Karte: " + GetMapName() + "  DropPod-Punkte: " + string( SpawnPoints_GetDropPod().len() ) + "  Titan-Punkte: " + string( SpawnPoints_GetTitan().len() ) + "  Pilot-Punkte: " + string( SpawnPoints_GetPilot().len() ) + "  Dropship-Punkte: " + string( GetZiplineDropshipSpawns().len() ) + "  AI-Nodes: " + string( GetNodeCount() ) )

	// installierte Version anzeigen (hilft bei Fehlermeldungen)
	foreach ( entity player in GetPlayerArray() )
		NSSendInfoMessageToPlayer( player, "#WS_VERSION" )

	if ( file.pilotWar )
		thread WS_PilotWarLoop()
	else if ( file.bossRush )
		thread WS_BossRushLoop()
	else if ( file.chaos )
		thread WS_ChaosLoop()
	else
		thread WS_WaveLoop()

	thread WS_RandomBatteryLoop() // in allen Modi: ab und zu liegt irgendwo eine Batterie
}

void function WS_WaveLoop()
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	wait 2.0

	foreach ( entity player in GetPlayerArray() )
		thread WS_CreateStatusDelayed( player )

	string modeName = file.endless ? "#WS_MODE_ENDLESS" : "#WS_MODE_10"
	WS_AnnounceAll( "#WS_TITLE_CAPS", modeName + " - #WS_HOLD_ON", < 1.0, 0.6, 0.1 >, ANNOUNCEMENT_STYLE_BIG )
	WS_GrantStartTitans()
	wait 3.0

	while ( true )
	{
		file.currentWave++
		int wave = file.currentWave
		bool bossWave = WS_IsBossWave( wave )

		if ( bossWave )
			WS_AnnounceAll( "#WS_WAVE_CAPS " + wave + " - BOSS", "#WS_ENEMY_BOSS_LANDS", < 1.0, 0.1, 0.1 >, ANNOUNCEMENT_STYLE_BIG )
		else
			WS_AnnounceAll( "#WS_WAVE_CAPS " + wave, WS_GetWaveHint( wave ), < 1.0, 0.6, 0.1 >, ANNOUNCEMENT_STYLE_QUICK )

		PlayMusicToAll( eMusicPieceID.GAMEMODE_1 )

		file.waveRunning = true
		file.spawnedThisWave = 0
		file.waveSpawningDone = false
		thread WS_CallBackup( wave )
		waitthread WS_SpawnWave( wave, bossWave )
		file.waveSpawningDone = true

		if ( file.spawnedThisWave == 0 )
		{
			file.waveRunning = false
			printt( "[Wellensystem] FEHLER: In Welle " + string( wave ) + " konnte kein einziger Gegner gespawnt werden." )
			WS_SetStatus( "#WS_ERROR", "#WS_MAP_UNSUITABLE" )
			WS_AnnounceAll( "#WS_MAP_INCOMPATIBLE", "#WS_MAP_INCOMPATIBLE_DESC", < 1, 0.2, 0.2 >, ANNOUNCEMENT_STYLE_BIG )
			return
		}

		waitthread WS_WaitForWaveCleared( wave )
		file.waveRunning = false
		printt( "[Wellensystem] Welle " + string( wave ) + " geschafft" )

		foreach ( entity player in GetPlayerArray() )
			player.AddToPlayerGameStat( PGS_ASSAULT_SCORE, 10 * wave )

		if ( !file.endless && wave >= file.maxWaves )
		{
			WS_SetStatus( "#WS_VICTORY", "#WS_ALL_WAVES" )
			WS_AnnounceAll( "#WS_VICTORY", "#WS_VICTORY_DESC", < 0.2, 1.0, 0.2 >, ANNOUNCEMENT_STYLE_BIG )
			wait 4.0
			SetWinner( WS_TEAM_PLAYER ) // keine eigenen Texte: SetWinner kennt nur registrierte Strings
			return
		}

		WS_AnnounceAll( "#WS_WAVE_CAPS " + wave + " #WS_CLEARED_CAPS", "#WS_NEXT_WAVE_IN " + int( file.waveBreak ) + " #WS_SECONDS", < 0.2, 1.0, 0.2 >, ANNOUNCEMENT_STYLE_QUICK )

		for ( int t = int( file.waveBreak ); t > 0; t-- )
		{
			WS_SetStatus( "#WS_PAUSE", "#WS_WAVE " + ( wave + 1 ) + " - " + t + "s" )
			wait 1.0
		}
	}
}

// =====================================================================
// Modus "Dauerangriff": keine Wellen, Gegner kommen staendig zu
// zufaelligen Zeiten. Alle 45 Sekunden steigt die Stufe (mehr + staerkere Gegner),
// alle 5 Stufen ein Boss.
// =====================================================================

const float WS_CHAOS_LEVEL_TIME = 45.0

void function WS_ChaosLoop()
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	wait 2.0
	foreach ( entity player in GetPlayerArray() )
		thread WS_CreateStatusDelayed( player )

	if ( file.titanRush )
		WS_AnnounceAll( "#WS_TITANRUSH_CAPS", "#WS_TITANRUSH_DESC", < 1.0, 0.3, 0.1 >, ANNOUNCEMENT_STYLE_BIG )
	else if ( file.pilotHunt )
		WS_AnnounceAll( "#WS_PILOTHUNT_CAPS", "#WS_PILOTHUNT_DESC", < 1.0, 0.3, 0.1 >, ANNOUNCEMENT_STYLE_BIG )
	else if ( file.loneWolf )
		WS_AnnounceAll( "#WS_LONEWOLF_CAPS", "#WS_LONEWOLF_DESC", < 1.0, 0.3, 0.1 >, ANNOUNCEMENT_STYLE_BIG )
	else
		WS_AnnounceAll( "#WS_CHAOS_CAPS", "#WS_CHAOS_DESC", < 1.0, 0.3, 0.1 >, ANNOUNCEMENT_STYLE_BIG )
	WS_GrantStartTitans()
	wait 3.0

	float startTime = Time()
	file.currentWave = 1
	file.waveRunning = true
	file.waveSpawningDone = false
	PlayMusicToAll( eMusicPieceID.GAMEMODE_1 )
	thread WS_CallBackup( 1 )

	float nextSpawn = Time()
	int lastBossLevel = 0

	while ( true )
	{
		// Stufe steigt mit der Zeit
		int level = 1 + int( ( Time() - startTime ) / file.chaosLevelTime )
		if ( level != file.currentWave )
		{
			file.currentWave = level
			foreach ( entity player in GetPlayerArray() )
				player.AddToPlayerGameStat( PGS_ASSAULT_SCORE, 10 * level )
			WS_AnnounceAll( "#WS_LEVEL_CAPS " + level, WS_GetWaveHint( level ), < 1.0, 0.5, 0.1 >, ANNOUNCEMENT_STYLE_QUICK )
		}

		// Boss alle 5 Stufen
		if ( level % file.chaosBossEvery == 0 && level != lastBossLevel && !file.pilotHunt )
		{
			lastBossLevel = level
			WS_AnnounceAll( "BOSS - #WS_LEVEL_CAPS " + level, "#WS_ENEMY_BOSS_LANDS", < 1.0, 0.1, 0.1 >, ANNOUNCEMENT_STYLE_BIG )
			WS_SpawnEvent( "boss", level )
			// auch unser Team bekommt einen Boss - wer will, ist es selbst
			if ( file.bossOfferEnabled )
				thread WS_AllyBossOffer( level )
			else if ( file.backupEnabled )
				thread WS_SpawnAllyBossNPC( level )
		}

		WS_UpdatePending()
		int alive = WS_CountAliveEnemies()
		int maxAlive = WS_Clamp( 16 + level * 3, 16, file.maxAlive )
		int minAlive = WS_Clamp( 6 + level * 2, 8, 20 )
		if ( file.titanRush )
		{
			// nur Titans: weniger, aber dicke Brocken
			maxAlive = WS_Clamp( 2 + level, 2, 8 )
			minAlive = WS_Clamp( 1 + level / 2, 1, 5 )
		}
		else if ( file.pilotHunt )
		{
			maxAlive = WS_Clamp( 4 + level * 2, 4, file.maxAlive )
			minAlive = WS_Clamp( 2 + level, 3, 12 )
		}
		if ( minAlive > maxAlive )
			minAlive = maxAlive
		int load = alive + file.pendingSpawns * 4

		// immer etwas zu bekaempfen: unter der Mindestzahl sofort nachschieben
		bool tooFew = load < minAlive
		if ( load < maxAlive && ( tooFew || Time() >= nextSpawn ) )
		{
			// manchmal ein Ueberraschungsangriff mit mehreren Gruppen auf einmal
			int count = 1
			if ( !tooFew && RandomFloat( 1.0 ) < 0.3 )
				count = RandomIntRange( 2, 4 + level / 3 )

			for ( int i = 0; i < count; i++ )
				WS_SpawnEvent( WS_PickChaosEvent( level ), level )

			// zufaellige Pause bis zum naechsten Spawn, wird mit der Stufe kuerzer
			float maxWait = 5.0 - level * 0.4
			if ( maxWait < 2.0 )
				maxWait = 2.0
			nextSpawn = Time() + RandomFloatRange( 0.5, maxWait ) / file.enemyStrength
		}

		WS_UpdateChaosStatus( level )
		wait 0.5
	}
}

// Zufaelliger Gegnertyp, abhaengig von der Stufe
string function WS_PickChaosEvent( int level )
{
	if ( file.titanRush )
		return "titan"
	if ( file.pilotHunt )
		return ( file.thievesEnabled && RandomFloat( 1.0 ) < 0.15 ) ? "thief" : "pilots"

	array<string> bag
	for ( int i = 0; i < 6; i++ )
		bag.append( "pod_grunt" )
	for ( int i = 0; i < 2; i++ )
		bag.append( "ship_grunt" )
	if ( level >= 2 )
	{
		for ( int i = 0; i < 3; i++ )
			bag.append( "pod_spectre" )
		bag.append( "titan" )
	}
	if ( level >= 3 )
	{
		bag.append( "reaper" )
		if ( file.thievesEnabled && RandomFloat( 1.0 ) < 0.3 )
			bag.append( "thief" )
	}
	if ( level >= 4 )
	{
		for ( int i = 0; i < 2; i++ )
			bag.append( "pod_stalker" )
		bag.append( "titan" )
	}
	if ( level >= 6 )
	{
		bag.append( "titan" )
		bag.append( "reaper" )
	}
	string ev = bag[ RandomInt( bag.len() ) ]
	// Titan-Anteil (Einstellung): weniger Titans -> durch Grunts ersetzen, mehr Titans -> oefter Titan
	if ( ev == "titan" && file.titanFactor < 1.0 && RandomFloat( 1.0 ) > file.titanFactor )
		ev = "pod_grunt"
	else if ( ev != "titan" && level >= 2 && file.titanFactor > 1.0 && RandomFloat( 1.0 ) < ( file.titanFactor - 1.0 ) * 0.15 )
		ev = "titan"
	return ev
}

void function WS_UpdateChaosStatus( int level )
{
	WS_SetStatus( "#WS_LEVEL " + level, "#WS_ENEMIES " + string( WS_CountAliveEnemies() ) )
}

// =====================================================================
// Boss-Rush: ein Boss nach dem anderen, jeder staerker als der letzte.
// Ab Boss 3 mit Begleitern. Jeder Boss laesst eine Super-Batterie fallen.
// =====================================================================

void function WS_BossRushLoop()
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	wait 2.0
	foreach ( entity player in GetPlayerArray() )
		thread WS_CreateStatusDelayed( player )

	WS_AnnounceAll( "#WS_BOSSRUSH_CAPS", "#WS_BOSSRUSH_DESC", < 1.0, 0.2, 0.2 >, ANNOUNCEMENT_STYLE_BIG )
	WS_GrantStartTitans()
	wait 5.0

	while ( true )
	{
		file.currentWave++
		int n = file.currentWave

		WS_AnnounceAll( "BOSS " + n, "#WS_ENEMY_BOSS_LANDS", < 1.0, 0.1, 0.1 >, ANNOUNCEMENT_STYLE_BIG )
		PlayMusicToAll( eMusicPieceID.GAMEMODE_1 )

		file.waveRunning = true
		file.spawnedThisWave = 0
		file.waveSpawningDone = false
		thread WS_CallBackup( n )

		WS_SpawnEvent( "boss", n )
		if ( n >= 3 )
			WS_SpawnEvent( "pod_grunt", n )
		if ( n >= 5 )
			WS_SpawnEvent( "pod_spectre", n )
		if ( n >= 7 )
			WS_SpawnEvent( "reaper", n )
		file.waveSpawningDone = true

		if ( file.spawnedThisWave == 0 )
		{
			file.waveRunning = false
			WS_SetStatus( "#WS_ERROR", "#WS_MAP_UNSUITABLE" )
			WS_AnnounceAll( "#WS_MAP_INCOMPATIBLE", "#WS_MAP_INCOMPATIBLE_DESC", < 1, 0.2, 0.2 >, ANNOUNCEMENT_STYLE_BIG )
			return
		}

		waitthread WS_WaitForWaveCleared( n )
		file.waveRunning = false
		printt( "[Wellensystem] Boss " + string( n ) + " besiegt" )

		foreach ( entity player in GetPlayerArray() )
			player.AddToPlayerGameStat( PGS_ASSAULT_SCORE, 25 * n )

		WS_AnnounceAll( "BOSS " + n + " #WS_DEFEATED_CAPS", "#WS_NEXT_BOSS_IN " + int( file.waveBreak ) + " #WS_SECONDS", < 0.2, 1.0, 0.2 >, ANNOUNCEMENT_STYLE_QUICK )

		for ( int t = int( file.waveBreak ); t > 0; t-- )
		{
			WS_SetStatus( "#WS_PAUSE", "Boss " + ( n + 1 ) + " - " + t + "s" )
			wait 1.0
		}
	}
}

// Pilotenjagd (und Dauerangriff-Varianten): Gruppe von Elite-Piloten
void function WS_SpawnElitePilots( vector origin, vector angles, int count )
{
	file.spawnedThisWave++
	file.lastSpawnTime = Time()

	array<string> weapons = [ "mp_weapon_rspn101", "mp_weapon_car", "mp_weapon_alternator_smg", "mp_weapon_hemlok", "mp_weapon_r97", "mp_weapon_shotgun" ]
	array<entity> guys

	for ( int i = 0; i < count; i++ )
	{
		vector pos = origin + < RandomFloatRange( -48.0, 48.0 ), RandomFloatRange( -48.0, 48.0 ), 0 >
		entity pilot = CreateElitePilot( WS_TEAM_ENEMY, pos, angles )
		DispatchSpawn( pilot )

		foreach ( entity weapon in pilot.GetMainWeapons() )
			pilot.TakeWeapon( weapon.GetWeaponClassName() )
		string w = weapons[ RandomInt( weapons.len() ) ]
		pilot.GiveWeapon( w )
		pilot.SetActiveWeaponByName( w )

		file.enemies.append( pilot )
		WS_ShowEnemyOnMinimap( pilot )
		guys.append( pilot )
	}

	thread WS_HuntPlayers( guys, 600.0 )
}

// Verbuendeter NPC-Boss (wenn die Boss-Frage ausgeschaltet ist)
void function WS_SpawnAllyBossNPC( int level )
{
	array<entity> points = WS_GetTitanSpawns()
	if ( points.len() == 0 )
		return
	entity node = WS_PickNode( points, WS_GetFocusOrigin(), 0.0, 2500.0 )
	thread WS_SpawnAllyTitan( node.GetOrigin(), node.GetAngles(), true, level )
}

// =====================================================================
// Piloten-Krieg ("Alle gegen Alle" / "Alle auf dich")
// NPC-Piloten laden ihren Titan auf, rufen ihn per Titanfall, rennen hin
// und steigen selbst ein. Wird ihr Titan zerstoert, steigen sie aus und
// kaempfen zu Fuss weiter, bis der naechste Titan bereit ist.
// (Respawns eigene NPC-Titan-Pilot-Funktionen sind im Spiel abgeschaltet,
//  daher hier selbst nachgebaut.)
// =====================================================================

const array<string> WS_PILOT_CALLSIGNS = [ "Falcon", "Cobra", "Wolf", "Ghost", "Blitz", "Raven", "Shark", "Lynx", "Hawk", "Fox", "Tiger", "Viper", "Bear", "Storm", "Jackal", "Orca" ]
const array<string> WS_PILOT_WEAPONS = [ "mp_weapon_rspn101", "mp_weapon_car", "mp_weapon_alternator_smg", "mp_weapon_hemlok", "mp_weapon_r97", "mp_weapon_shotgun", "mp_weapon_vinson", "mp_weapon_lmg" ]

void function WS_PilotWarLoop()
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	wait 2.0
	foreach ( entity player in GetPlayerArray() )
		thread WS_CreateStatusDelayed( player )

	if ( file.ffa )
		WS_AnnounceAll( "#WS_FFA_CAPS", "#WS_FFA_DESC", < 1.0, 0.3, 0.1 >, ANNOUNCEMENT_STYLE_BIG )
	else
		WS_AnnounceAll( "#WS_ALLONYOU_CAPS", "#WS_ALLONYOU_DESC", < 1.0, 0.3, 0.1 >, ANNOUNCEMENT_STYLE_BIG )
	WS_GrantStartTitans()
	wait 3.0

	float startTime = Time()
	file.currentWave = 1
	file.waveRunning = true
	PlayMusicToAll( eMusicPieceID.GAMEMODE_1 )

	while ( true )
	{
		int level = 1 + int( ( Time() - startTime ) / file.chaosLevelTime )
		if ( level != file.currentWave )
		{
			file.currentWave = level
			foreach ( entity player in GetPlayerArray() )
				player.AddToPlayerGameStat( PGS_ASSAULT_SCORE, 10 * level )
			WS_AnnounceAll( "#WS_LEVEL_CAPS " + level, "#WS_PILOTS_STRONGER", < 1.0, 0.5, 0.1 >, ANNOUNCEMENT_STYLE_QUICK )
		}

		// so viele Gegner-Einheiten sollen gleichzeitig unterwegs sein
		int wanted = file.ffa ? WS_Clamp( 6 + level / 2, 6, 12 ) : WS_Clamp( 2 + level, 3, 12 )
		if ( file.warEnemyType == 3 )
			wanted *= 3 // Bodentruppen kommen in Vierergruppen und sind schwaecher
		else if ( file.warEnemyType == 4 )
			wanted *= 2
		wanted = WS_Clamp( int( wanted * file.enemyStrength + 0.5 ), 1, file.maxAlive )

		if ( WS_CountAliveEnemies() < wanted )
		{
			array<entity> points = WS_GetGroundSpawns()
			if ( points.len() > 0 )
			{
				entity node = WS_PickNode( points, WS_GetFocusOrigin(), 1500.0, 6000.0 )
				int team = WS_TEAM_ENEMY
				if ( file.ffa )
					team = WS_NextFfaTeam()

				int kind = file.warEnemyType
				if ( kind == 4 ) // gemischt
				{
					float r = RandomFloat( 1.0 )
					kind = r < 0.4 ? 0 : ( r < 0.6 ? 1 : ( r < 0.75 ? 2 : 3 ) )
				}

				if ( kind == 0 )
					thread WS_SpawnWarPilot( node.GetOrigin(), node.GetAngles(), team, level, "", true )
				else if ( kind == 1 )
					thread WS_SpawnWarTitanDirect( team, level )
				else if ( kind == 2 )
					thread WS_SpawnWarPilot( node.GetOrigin(), node.GetAngles(), team, level, "", false )
				else
				{
					thread WS_SpawnWarGroundSquad( node.GetOrigin(), node.GetAngles(), team, level )
					wait 4.0 // Drop Pod ist unterwegs, nicht sofort nochmal zaehlen
				}
			}
		}

		WS_SetStatus( "#WS_LEVEL " + level, file.ffa ? ( "Kills: " + file.playerKills ) : ( "#WS_ENEMIES " + string( WS_CountAliveEnemies() ) ) )
		wait RandomFloatRange( 1.0, 3.0 )
	}
}

// jeder FFA-Pilot bekommt ein eigenes Team (4 ... 17)
int function WS_NextFfaTeam()
{
	int team = file.nextFfaTeam
	file.nextFfaTeam++
	if ( file.nextFfaTeam > 17 )
		file.nextFfaTeam = 4
	return team
}

int function WS_CountWarPilots()
{
	// Piloten zu Fuss + Titans, in denen ein Pilot sitzt
	int n = 0
	foreach ( entity npc in GetNPCArray() )
	{
		if ( !IsAlive( npc ) || npc.GetTeam() == WS_TEAM_PLAYER )
			continue
		string cls = npc.GetClassName()
		if ( cls == "npc_pilot_elite" || cls == "npc_titan" )
			n++
	}
	return n
}

void function WS_SpawnWarPilot( vector origin, vector angles, int team, int level, string callsign, bool canCallTitan = true )
{
	if ( callsign == "" )
		callsign = WS_PILOT_CALLSIGNS[ RandomInt( WS_PILOT_CALLSIGNS.len() ) ]

	entity pilot = CreateElitePilot( team, origin, angles )
	DispatchSpawn( pilot )

	foreach ( entity weapon in pilot.GetMainWeapons() )
		pilot.TakeWeapon( weapon.GetWeaponClassName() )
	string w = WS_PILOT_WEAPONS[ RandomInt( WS_PILOT_WEAPONS.len() ) ]
	pilot.GiveWeapon( w )
	pilot.SetActiveWeaponByName( w )

	pilot.SetTitle( callsign )
	WS_ShowEnemyOnMinimap( pilot )

	thread WS_WarPilotBrain( pilot, callsign, level, canCallTitan )
}

// Gegner-Art "Nur Titans": KI-Titan faellt direkt (ohne Pilot, kein Aussteigen)
void function WS_SpawnWarTitanDirect( int team, int level )
{
	array<entity> points = WS_GetTitanSpawns()
	if ( points.len() == 0 )
		return
	entity node = WS_PickNode( points, WS_GetFocusOrigin(), 2000.0, 6500.0 )

	string aiSettings = WS_ALLY_TITAN_AISETTINGS[ RandomInt( WS_ALLY_TITAN_AISETTINGS.len() ) ]
	string setFile = expect string( Dev_GetAISettingByKeyField_Global( aiSettings, "npc_titan_player_settings" ) )

	entity titan = CreateNPCTitan( setFile, team, node.GetOrigin(), node.GetAngles() )
	SetSpawnOption_Titanfall( titan )
	SetSpawnOption_Warpfall( titan )
	SetSpawnOption_AISettings( titan, aiSettings )
	DispatchSpawn( titan )

	titan.SetTitle( WS_TitanDisplayName( setFile ) )
	WS_ShowEnemyOnMinimap( titan )
	thread WS_WarTitanBrain( titan, "", level, false )
}

// Gegner-Art "Nur Bodentruppen": Vierergruppe per Drop Pod
void function WS_SpawnWarGroundSquad( vector origin, vector angles, int team, int level )
{
	array<string> types = [ "npc_soldier", "npc_soldier" ]
	if ( level >= 2 )
		types.append( "npc_spectre" )
	if ( level >= 4 )
		types.append( "npc_stalker" )
	string content = types[ RandomInt( types.len() ) ]

	thread AiGameModes_SpawnDropPod( origin, angles, team, content, WS_WarSquadHandler )
}

void function WS_WarSquadHandler( array<entity> guys )
{
	foreach ( entity guy in guys )
		if ( IsAlive( guy ) )
			WS_ShowEnemyOnMinimap( guy )

	svGlobal.levelEnt.EndSignal( "GameStateChanged" )
	while ( true )
	{
		bool anyAlive = false
		foreach ( entity guy in guys )
		{
			if ( !IsAlive( guy ) )
				continue
			anyAlive = true
			entity target = WS_WarFindTarget( guy )
			if ( IsValid( target ) )
			{
				guy.AssaultPoint( target.GetOrigin() )
				guy.AssaultSetGoalRadius( 1200 )
			}
		}
		if ( !anyAlive )
			return
		wait RandomFloatRange( 5.0, 9.0 )
	}
}

// sucht das naechste Ziel: im FFA jeder andere, sonst die Spieler
entity function WS_WarFindTarget( entity me )
{
	if ( !file.ffa )
		return WS_GetClosestAlivePlayer( me.GetOrigin() )

	entity best = null
	float bestDist = 999999999.0
	array<entity> candidates = GetPlayerArray()
	candidates.extend( GetNPCArray() )
	foreach ( entity other in candidates )
	{
		if ( other == me || !IsAlive( other ) || other.GetTeam() == me.GetTeam() )
			continue
		if ( other.IsNPC() && !WS_IsCombatNPC( other ) )
			continue
		float d = DistanceSqr( other.GetOrigin(), me.GetOrigin() )
		if ( d < bestDist )
		{
			bestDist = d
			best = other
		}
	}
	return best
}

void function WS_WarPilotBrain( entity pilot, string callsign, int level, bool canCallTitan )
{
	pilot.EndSignal( "OnDeath" )
	pilot.EndSignal( "OnDestroy" )
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	// Titan wird mit der Zeit "aufgeladen" (spaeter in der Runde schneller)
	float buildTime = RandomFloatRange( 25.0, 45.0 ) - level * 2.0
	if ( buildTime < 10.0 )
		buildTime = 10.0
	float titanReadyAt = Time() + buildTime

	while ( true )
	{
		entity target = WS_WarFindTarget( pilot )
		if ( IsValid( target ) )
		{
			pilot.AssaultPoint( target.GetOrigin() )
			pilot.AssaultSetGoalRadius( 600 )
		}

		if ( canCallTitan && Time() >= titanReadyAt )
		{
			waitthread WS_WarPilotCallTitan( pilot, callsign, level )
			// hat nicht geklappt (kein Platz / Titan sofort zerstoert) -> spaeter nochmal
			titanReadyAt = Time() + 20.0
		}

		wait RandomFloatRange( 2.0, 4.0 )
	}
}

void function WS_WarPilotCallTitan( entity pilot, string callsign, int level )
{
	pilot.EndSignal( "OnDeath" )
	pilot.EndSignal( "OnDestroy" )

	array<entity> points = WS_GetTitanSpawns()
	if ( points.len() == 0 )
		return
	entity node = WS_PickNode( points, pilot.GetOrigin(), 0.0, 1200.0 )

	string aiSettings = WS_ALLY_TITAN_AISETTINGS[ RandomInt( WS_ALLY_TITAN_AISETTINGS.len() ) ]
	string setFile = expect string( Dev_GetAISettingByKeyField_Global( aiSettings, "npc_titan_player_settings" ) )

	entity titan = CreateNPCTitan( setFile, pilot.GetTeam(), node.GetOrigin(), node.GetAngles() )
	SetSpawnOption_Titanfall( titan )
	SetSpawnOption_Warpfall( titan )
	SetSpawnOption_AISettings( titan, aiSettings )
	DispatchSpawn( titan )

	string titanName = WS_TitanDisplayName( setFile )
	titan.SetTitle( callsign + " (" + titanName + ")" )
	WS_ShowEnemyOnMinimap( titan )

	if ( file.allOnYou )
	{
		foreach ( entity player in GetPlayerArray() )
			NSSendInfoMessageToPlayer( player, callsign + " #WS_CALLS_TITAN" )
	}

	// Pilot rennt zum Titan und steigt ein
	titan.EndSignal( "OnDeath" )
	titan.EndSignal( "OnDestroy" )
	wait 4.0 // Titanfall abwarten
	float giveUp = Time() + 12.0
	while ( Time() < giveUp )
	{
		pilot.AssaultPoint( titan.GetOrigin() )
		pilot.AssaultSetGoalRadius( 64 )
		if ( Distance( pilot.GetOrigin(), titan.GetOrigin() ) < 260.0 )
			break
		wait 0.3
	}

	// einsteigen: Titan uebernimmt (zuerst starten, dann Pilot entfernen -
	// das Entfernen beendet diesen Thread)
	thread WS_WarTitanBrain( titan, callsign, level, true )
	pilot.Destroy()
}

void function WS_WarTitanBrain( entity titan, string callsign, int level, bool ejects )
{
	// stirbt der Titan, steigt der Pilot aus und kaempft weiter
	AddEntityCallback_OnKilled( titan,
		void function( entity t, var damageInfo ) : ( callsign, level, ejects )
		{
			if ( !ejects || GetGameState() != eGameState.Playing )
				return
			vector pos = t.GetOrigin() + < RandomFloatRange( -150.0, 150.0 ), RandomFloatRange( -150.0, 150.0 ), 32 >
			thread WS_SpawnWarPilot( pos, < 0, RandomFloat( 360.0 ), 0 >, t.GetTeam(), level, callsign )
		}
	)

	titan.EndSignal( "OnDeath" )
	titan.EndSignal( "OnDestroy" )
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	while ( true )
	{
		entity target = WS_WarFindTarget( titan )
		if ( IsValid( target ) )
		{
			titan.AssaultPoint( target.GetOrigin() )
			titan.AssaultSetGoalRadius( 1200 )
		}
		wait RandomFloatRange( 3.0, 6.0 )
	}
}

bool function WS_IsBossWave( int wave )
{
	if ( file.endless )
		return wave % 10 == 0
	return wave == file.maxWaves
}

string function WS_GetWaveHint( int wave )
{
	if ( wave == 3 )
		return "#WS_HINT_3"
	if ( wave == 4 )
		return "#WS_HINT_4"
	if ( wave == 5 )
		return "#WS_HINT_5"
	return "#WS_HINT_DEFAULT"
}

// =====================================================================
// Wellen-Zusammensetzung
// =====================================================================

int function WS_Scale( int baseCount )
{
	int n = int( baseCount * file.enemyStrength + 0.5 )
	if ( baseCount > 0 && n < 1 )
		n = 1
	return n
}

int function WS_Clamp( int v, int lo, int hi )
{
	if ( v < lo )
		return lo
	if ( v > hi )
		return hi
	return v
}

array<string> function WS_BuildWaveEvents( int wave, bool bossWave )
{
	array<string> infantry
	array<string> heavy

	int gruntPods = WS_Scale( WS_Clamp( 2 + wave / 2, 2, 7 ) )
	int gruntShips = wave >= 2 ? WS_Scale( WS_Clamp( 1 + wave / 4, 1, 3 ) ) : 0
	int spectrePods = wave >= 3 ? WS_Scale( WS_Clamp( ( wave - 1 ) / 2, 1, 4 ) ) : 0
	int stalkerPods = wave >= 5 ? WS_Scale( WS_Clamp( ( wave - 3 ) / 2, 1, 4 ) ) : 0
	int reapers = wave >= 4 ? WS_Scale( WS_Clamp( ( wave - 1 ) / 3, 1, 3 ) ) : 0
	int titans = wave >= 3 ? WS_Scale( WS_Clamp( 1 + ( wave - 3 ) / 2, 1, 5 ) ) : 0
	titans = int( titans * file.titanFactor + 0.5 )

	// Batteriediebe: selten, ab Welle 3
	int thieves = 0
	if ( wave >= 3 && RandomFloat( 1.0 ) < 0.4 )
		thieves = 1
	if ( wave >= 8 && RandomFloat( 1.0 ) < 0.4 )
		thieves++
	if ( !file.thievesEnabled )
		thieves = 0

	// Boss-Welle: etwas weniger Fussvolk, dafuer der Boss
	if ( bossWave )
	{
		gruntPods = WS_Clamp( gruntPods - 2, 1, 7 )
		titans = WS_Clamp( titans - 1, 0, 5 )
	}

	for ( int i = 0; i < gruntPods; i++ )
		infantry.append( "pod_grunt" )
	for ( int i = 0; i < gruntShips; i++ )
		infantry.append( "ship_grunt" )
	for ( int i = 0; i < spectrePods; i++ )
		infantry.append( "pod_spectre" )
	for ( int i = 0; i < stalkerPods; i++ )
		infantry.append( "pod_stalker" )
	infantry.randomize()

	for ( int i = 0; i < reapers; i++ )
		heavy.append( "reaper" )
	for ( int i = 0; i < titans; i++ )
		heavy.append( "titan" )
	for ( int i = 0; i < thieves; i++ )
		heavy.append( "thief" )
	heavy.randomize()

	// Fussvolk zuerst, schwere Einheiten untergemischt in der zweiten Haelfte
	array<string> events
	int half = infantry.len() / 2
	for ( int i = 0; i < half; i++ )
		events.append( infantry[ i ] )
	int hi = 0
	for ( int i = half; i < infantry.len(); i++ )
	{
		events.append( infantry[ i ] )
		if ( hi < heavy.len() )
		{
			events.append( heavy[ hi ] )
			hi++
		}
	}
	for ( ; hi < heavy.len(); hi++ )
		events.append( heavy[ hi ] )

	if ( bossWave )
		events.append( "boss" )

	return events
}

void function WS_SpawnWave( int wave, bool bossWave )
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	array<string> events = WS_BuildWaveEvents( wave, bossWave )
	printt( "[Wellensystem] Welle " + wave + ": " + events.len() + " Spawn-Ereignisse" )

	foreach ( string ev in events )
	{
		while ( WS_CountAliveEnemies() + file.pendingSpawns * 4 >= file.maxAlive )
		{
			WS_UpdatePending()
			WS_UpdateWaveStatus( wave )
			wait 0.5
		}

		WS_SpawnEvent( ev, wave )
		WS_UpdateWaveStatus( wave )
		wait RandomFloatRange( 0.3, 0.8 )
	}
}

void function WS_WaitForWaveCleared( int wave )
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	int lastCount = -1
	float lastProgress = Time()

	while ( true )
	{
		WS_UpdatePending()
		int alive = WS_CountAliveEnemies()

		if ( alive != lastCount )
		{
			lastCount = alive
			lastProgress = Time()
		}

		WS_UpdateWaveStatus( wave )

		bool graceOver = Time() - file.lastSpawnTime > WS_ARRIVAL_GRACE
		if ( alive == 0 && file.pendingSpawns == 0 && graceOver )
			return

		// die letzten Gegner hervorheben, damit man sie findet
		if ( alive <= 3 && file.pendingSpawns == 0 )
		{
			foreach ( entity npc in file.enemies )
				if ( IsAlive( npc ) )
					Highlight_SetEnemyHighlight( npc, "enemy_boss_bounty" )
		}

		// Notfall: festgesteckte Nachzuegler entfernen
		if ( alive <= 3 && file.pendingSpawns == 0 && Time() - lastProgress > WS_STUCK_TIMEOUT )
		{
			printt( "[Wellensystem] Entferne " + alive + " festgesteckte Gegner" )
			foreach ( entity npc in clone file.enemies )
				if ( IsAlive( npc ) )
					npc.Die()
		}

		wait 1.0
	}
}

void function WS_UpdatePending()
{
	if ( file.pendingSpawns > 0 && Time() - file.lastSpawnTime > WS_PENDING_TIMEOUT )
	{
		printt( "[Wellensystem] Pending-Spawns zurueckgesetzt (" + file.pendingSpawns + ")" )
		file.pendingSpawns = 0
	}
}

// Zaehlt ALLE lebenden feindlichen Kampf-NPCs auf der Karte
// (unabhaengig davon, ob der Spawn uns zurueckgemeldet wurde)
int function WS_CountAliveEnemies()
{
	array<entity> alive
	array<entity> candidates = file.ffa ? GetNPCArray() : GetNPCArrayOfTeam( WS_TEAM_ENEMY )
	foreach ( entity npc in candidates )
		if ( IsAlive( npc ) && npc.GetTeam() != WS_TEAM_PLAYER && WS_IsCombatNPC( npc ) )
			alive.append( npc )
	file.enemies = alive
	return alive.len()
}

bool function WS_IsCombatNPC( entity npc )
{
	switch ( npc.GetClassName() )
	{
		case "npc_soldier":
		case "npc_spectre":
		case "npc_stalker":
		case "npc_super_spectre":
		case "npc_titan":
		case "npc_pilot_elite":
		case "npc_drone":
		case "npc_frag_drone":
			return true
	}
	return false
}

// Bodenspawnpunkte mit Ausweichmoeglichkeiten, falls die Karte keine Drop-Pod-Punkte hat
array<entity> function WS_GetGroundSpawns()
{
	array<entity> pts = SpawnPoints_GetDropPod()
	if ( pts.len() == 0 )
		pts = GetEntArrayByClass_Expensive( "info_spawnpoint_droppod_start" )
	if ( pts.len() == 0 )
		pts = SpawnPoints_GetTitan()
	if ( pts.len() == 0 )
		pts = SpawnPoints_GetPilot()
	return pts
}

array<entity> function WS_GetTitanSpawns()
{
	array<entity> pts = SpawnPoints_GetTitan()
	if ( pts.len() == 0 )
	{
		pts = SpawnPoints_GetTitanStart( TEAM_IMC )
		pts.extend( SpawnPoints_GetTitanStart( TEAM_MILITIA ) )
	}
	if ( pts.len() == 0 )
		pts = WS_GetGroundSpawns()
	return pts
}

// =====================================================================
// Gegner spawnen
// =====================================================================

void function WS_SpawnEvent( string ev, int wave )
{
	vector focus = WS_GetFocusOrigin()

	if ( ev == "ship_grunt" )
	{
		array<entity> ships = GetZiplineDropshipSpawns()
		if ( ships.len() > 0 )
		{
			entity node = WS_PickNode( ships, focus, 2000.0, 6500.0 )
			WS_MarkPending()
			thread AiGameModes_SpawnDropShip( node.GetOrigin(), node.GetAngles(), WS_TEAM_ENEMY, 4, WS_EnemySquadHandler )
			return
		}
		ev = "pod_grunt" // Karte hat keine Dropship-Punkte
	}

	if ( ev == "pod_grunt" || ev == "pod_spectre" || ev == "pod_stalker" )
	{
		string content = "npc_soldier"
		if ( ev == "pod_spectre" )
			content = "npc_spectre"
		else if ( ev == "pod_stalker" )
			content = "npc_stalker"

		array<entity> pods = WS_GetGroundSpawns()
		if ( pods.len() == 0 )
		{
			printt( "[Wellensystem] Keine Boden-Spawnpunkte fuer " + ev )
			return
		}
		entity node = WS_PickNode( pods, focus, 1800.0, 6000.0 )
		WS_MarkPending()
		thread AiGameModes_SpawnDropPod( node.GetOrigin(), node.GetAngles(), WS_TEAM_ENEMY, content, WS_EnemySquadHandler )
		return
	}

	if ( ev == "reaper" )
	{
		array<entity> pods = WS_GetGroundSpawns()
		if ( pods.len() == 0 )
		{
			printt( "[Wellensystem] Keine Boden-Spawnpunkte fuer " + ev )
			return
		}
		entity node = WS_PickNode( pods, focus, 2000.0, 6000.0 )
		WS_MarkPending()
		thread AiGameModes_SpawnReaper( node.GetOrigin(), node.GetAngles(), WS_TEAM_ENEMY, "npc_super_spectre_aitdm", WS_EnemyReaperHandler )
		return
	}

	if ( ev == "pilots" )
	{
		array<entity> pods = WS_GetGroundSpawns()
		if ( pods.len() == 0 )
		{
			printt( "[Wellensystem] Keine Boden-Spawnpunkte fuer " + ev )
			return
		}
		entity node = WS_PickNode( pods, focus, 1500.0, 5000.0 )
		thread WS_SpawnElitePilots( node.GetOrigin(), node.GetAngles(), 2 )
		return
	}

	if ( ev == "thief" )
	{
		array<entity> pods = WS_GetGroundSpawns()
		if ( pods.len() == 0 )
		{
			printt( "[Wellensystem] Keine Boden-Spawnpunkte fuer " + ev )
			return
		}
		entity node = WS_PickNode( pods, focus, 2000.0, 5000.0 )
		thread WS_SpawnBatteryThief( node.GetOrigin(), node.GetAngles() )
		return
	}

	if ( ev == "titan" || ev == "boss" )
	{
		array<entity> points = WS_GetTitanSpawns()
		if ( points.len() == 0 )
		{
			printt( "[Wellensystem] Keine Titan-Spawnpunkte" )
			return
		}
		entity node = WS_PickNode( points, focus, 2500.0, 7000.0 )
		thread WS_SpawnEnemyTitan( node.GetOrigin(), node.GetAngles(), ev == "boss", wave )
		return
	}
}

void function WS_MarkPending()
{
	file.pendingSpawns++
	file.lastSpawnTime = Time()
	file.spawnedThisWave++
}

void function WS_EnemySquadHandler( array<entity> guys )
{
	if ( file.pendingSpawns > 0 )
		file.pendingSpawns--

	foreach ( entity guy in guys )
	{
		if ( !IsAlive( guy ) )
			continue
		file.enemies.append( guy )
		WS_ShowEnemyOnMinimap( guy )
	}

	thread WS_HuntPlayers( guys, 1600.0 )
}

void function WS_EnemyReaperHandler( entity reaper )
{
	if ( file.pendingSpawns > 0 )
		file.pendingSpawns--

	if ( !IsAlive( reaper ) )
		return

	file.enemies.append( reaper )
	WS_ShowEnemyOnMinimap( reaper )
	thread WS_HuntPlayers( [ reaper ], 500.0 )
}

void function WS_SpawnEnemyTitan( vector origin, vector angles, bool isBoss, int wave )
{
	array<string> pool = isBoss ? WS_BOSS_AISETTINGS : WS_ENEMY_TITAN_AISETTINGS
	string aiSettings = pool[ RandomInt( pool.len() ) ]
	string setFile = expect string( Dev_GetAISettingByKeyField_Global( aiSettings, "npc_titan_player_settings" ) )

	file.spawnedThisWave++
	file.lastSpawnTime = Time()
	entity titan = CreateNPCTitan( setFile, WS_TEAM_ENEMY, origin, angles )
	SetSpawnOption_Titanfall( titan )
	SetSpawnOption_Warpfall( titan )
	SetSpawnOption_AISettings( titan, aiSettings )
	DispatchSpawn( titan )

	file.enemies.append( titan )

	float mult = 1.0
	if ( wave > 10 )
		mult += 0.1 * ( wave - 10 )
	if ( isBoss )
		mult *= WS_BOSS_HEALTH_MULT
	// Boss-Rush: Boss 1 = 2x, danach jeder Boss +1x
	if ( isBoss && file.bossRush )
		mult = 2.0 + ( wave - 1 ) * 1.0
	mult *= file.enemyStrength
	if ( mult < 0.5 )
		mult = 0.5

	titan.SetMaxHealth( int( titan.GetMaxHealth() * mult ) )
	titan.SetHealth( titan.GetMaxHealth() )

	WS_ShowEnemyOnMinimap( titan )

	string titanName = WS_TitanDisplayName( setFile )
	if ( isBoss )
	{
		titan.SetTitle( "BOSS - " + titanName )
		thread WS_BossHighlightThink( titan )
		AddEntityCallback_OnKilled( titan, WS_OnEnemyBossKilled ) // Boss laesst eine Super-Batterie fallen
		file.bossTitans[ titan ] <- true
	}
	else
	{
		titan.SetTitle( titanName )
	}

	thread WS_HuntPlayers( [ titan ], 1200.0 )
}

void function WS_BossHighlightThink( entity titan )
{
	titan.EndSignal( "OnDestroy" )
	titan.EndSignal( "OnDeath" )

	while ( true )
	{
		Highlight_SetEnemyHighlight( titan, "enemy_boss_bounty" )
		titan.WaitSignal( "StopPhaseShift" )
	}
}

void function WS_ShowEnemyOnMinimap( entity npc )
{
	foreach ( entity player in GetPlayerArray() )
		npc.Minimap_AlwaysShow( 0, player )
}

// Schickt die Gegner immer wieder zum naechsten Spieler
void function WS_HuntPlayers( array<entity> guys, float radius )
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	while ( true )
	{
		array<entity> alive
		foreach ( entity guy in guys )
			if ( IsAlive( guy ) )
				alive.append( guy )

		if ( alive.len() == 0 )
			return

		entity target = WS_GetClosestAlivePlayer( alive[ 0 ].GetOrigin() )
		if ( IsValid( target ) )
		{
			foreach ( entity guy in alive )
			{
				guy.AssaultPoint( target.GetOrigin() )
				guy.AssaultSetGoalRadius( radius )
			}
		}

		wait RandomFloatRange( 6.0, 12.0 )
	}
}

// =====================================================================
// Batteriedieb: seltener Elite-Pilot, der Titans die Batterie klaut
// (KI kann kein echtes Rodeo, daher wird der Diebstahl simuliert,
//  sobald er nah genug an deinem Titan ist)
// =====================================================================

const float WS_THIEF_STEAL_RANGE = 260.0
const float WS_THIEF_HULL_DAMAGE_FRAC = 0.2

void function WS_SpawnBatteryThief( vector origin, vector angles )
{
	file.spawnedThisWave++
	file.lastSpawnTime = Time()
	entity thief = CreateElitePilot( WS_TEAM_ENEMY, origin, angles )
	DispatchSpawn( thief )

	foreach ( entity weapon in thief.GetMainWeapons() )
		thief.TakeWeapon( weapon.GetWeaponClassName() )
	thief.GiveWeapon( "mp_weapon_car" )
	thief.SetActiveWeaponByName( "mp_weapon_car" )

	thief.SetTitle( "#WS_THIEF_TITLE" )
	file.enemies.append( thief )
	file.thiefHasBattery[ thief ] <- false
	WS_ShowEnemyOnMinimap( thief )
	AddEntityCallback_OnKilled( thief, WS_OnThiefKilled )

	foreach ( entity player in GetPlayerArray() )
		NSSendInfoMessageToPlayer( player, "#WS_THIEF_APPEARED" )

	thread WS_BatteryThiefThink( thief )
}

entity function WS_GetPlayerTitanTarget( vector origin )
{
	entity best = null
	float bestDist = 999999999.0
	foreach ( entity player in GetPlayerArray() )
	{
		entity titan = null
		if ( IsAlive( player ) && player.IsTitan() )
			titan = player
		else if ( IsValid( player.GetPetTitan() ) && IsAlive( player.GetPetTitan() ) )
			titan = player.GetPetTitan()

		if ( titan == null )
			continue

		float d = DistanceSqr( titan.GetOrigin(), origin )
		if ( d < bestDist )
		{
			bestDist = d
			best = titan
		}
	}
	return best
}

void function WS_BatteryThiefThink( entity thief )
{
	thief.EndSignal( "OnDeath" )
	thief.EndSignal( "OnDestroy" )
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	while ( !file.thiefHasBattery[ thief ] )
	{
		entity titan = WS_GetPlayerTitanTarget( thief.GetOrigin() )
		if ( IsValid( titan ) )
		{
			thief.AssaultPoint( titan.GetOrigin() )
			thief.AssaultSetGoalRadius( 64 )

			if ( Distance( thief.GetOrigin(), titan.GetOrigin() ) < WS_THIEF_STEAL_RANGE )
				WS_StealBattery( thief, titan )
		}
		else
		{
			// kein Titan da: normal kaempfen
			entity target = WS_GetClosestAlivePlayer( thief.GetOrigin() )
			if ( IsValid( target ) )
			{
				thief.AssaultPoint( target.GetOrigin() )
				thief.AssaultSetGoalRadius( 800 )
			}
			wait 2.0
		}
		wait 0.3
	}

	// Batterie geklaut -> weglaufen
	Highlight_SetEnemyHighlight( thief, "enemy_boss_bounty" )
	while ( true )
	{
		entity target = WS_GetClosestAlivePlayer( thief.GetOrigin() )
		if ( IsValid( target ) )
		{
			array<entity> pods = WS_GetGroundSpawns()
			if ( pods.len() > 0 )
			{
				entity node = WS_PickNode( pods, target.GetOrigin(), 3000.0, 8000.0 )
				thief.AssaultPoint( node.GetOrigin() )
				thief.AssaultSetGoalRadius( 300 )
			}
		}
		wait 8.0
	}
}

void function WS_StealBattery( entity thief, entity titan )
{
	file.thiefHasBattery[ thief ] = true

	entity soul = titan.GetTitanSoul()
	if ( IsValid( soul ) )
		soul.SetShieldHealth( 0 )

	int dmg = int( titan.GetMaxHealth() * WS_THIEF_HULL_DAMAGE_FRAC )
	titan.SetHealth( titan.GetHealth() > dmg ? titan.GetHealth() - dmg : 1 )

	entity owner = titan.IsPlayer() ? titan : GetPetTitanOwner( titan )
	foreach ( entity player in GetPlayerArray() )
	{
		if ( player == owner )
			NSSendAnnouncementMessageToPlayer( player, "#WS_BATTERY_STOLEN", "#WS_BATTERY_STOLEN_DESC", < 1.0, 0.8, 0.1 >, 1, ANNOUNCEMENT_STYLE_QUICK )
		else
			NSSendInfoMessageToPlayer( player, "#WS_THIEF_STOLE" )
	}
}

void function WS_OnThiefKilled( entity thief, var damageInfo )
{
	if ( !( thief in file.thiefHasBattery ) )
		return

	bool hadBattery = file.thiefHasBattery[ thief ]
	delete file.thiefHasBattery[ thief ]

	if ( !hadBattery )
		return

	entity battery = Rodeo_CreateBatteryPack()
	battery.SetOrigin( thief.GetOrigin() + < 0, 0, 40 > )

	foreach ( entity player in GetPlayerArray() )
		NSSendInfoMessageToPlayer( player, "#WS_THIEF_KILLED" )
}

// =====================================================================
// Dauerangriff: Boss fuer unser Team. Jeder Spieler bekommt 10 Sekunden
// lang die Frage, ob er selbst der Boss sein will (Taste 1). Wer ja sagt,
// faellt per Titanfall (mit Cutscene im Cockpit) als Boss-Titan mit
// seinem gewaehlten Loadout herunter. Sagt keiner ja -> NPC-Boss.
// =====================================================================

const float WS_BOSS_OFFER_TIME = 10.0
// Panzerung des eigenen Bosses waechst mit der Stufe:
// Stufe 5 = 3x, Stufe 10 = 4x, Stufe 15 = 5x, Stufe 20 = 6x ...
float function WS_AllyBossHealthMult( int level )
{
	float mult = 2.0 + level * 0.2
	if ( mult < 3.0 )
		mult = 3.0
	return mult
}

// Controller: Steuerkreuz rechts gehalten = naechstes Titan-Loadout
bool function WS_ClientCommand_Pad( entity player, array<string> args )
{
	if ( IsValid( player ) )
		WellenLoadouts_PadCycle( player )
	return true
}

// Boss-Frage per Tastenkombination (Strg+J / beide Sticks = Ja, Strg+N = Nein)
bool function WS_ClientCommand_BossYes( entity player, array<string> args )
{
	if ( IsValid( player ) && file.bossOfferActive && !file.bossAccepted.contains( player ) )
		file.bossAccepted.append( player )
	return true
}

bool function WS_ClientCommand_BossNo( entity player, array<string> args )
{
	if ( IsValid( player ) && file.bossOfferActive && !file.bossDeclined.contains( player ) )
		file.bossDeclined.append( player )
	return true
}

void function WS_AllyBossOffer( int level )
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	// gut sichtbar machen: grosse Einblendung + Ton + Countdown in der Statusanzeige
	WS_AnnounceAll( "#WS_BOSS_TIME_CAPS", "#WS_BOSS_TIME_DESC", < 0.3, 0.7, 1.0 >, ANNOUNCEMENT_STYLE_BIG )
	foreach ( entity player in GetPlayerArray() )
	{
		EmitSoundOnEntityOnlyToPlayer( player, player, "UI_CTF_1P_GrabFlag" )
		NSCreateStatusMessageOnPlayer( player, "BOSS?", "#WS_BOSS_KEY " + int( WS_BOSS_OFFER_TIME ) + "s", WS_BOSS_ID )
	}
	int lastShown = int( WS_BOSS_OFFER_TIME )
	file.bossAccepted.clear()
	file.bossDeclined.clear()
	file.bossOfferActive = true
	OnThreadEnd(
		function() : ( level )
		{
			file.bossOfferActive = false
		}
	)

	entity chosen = null
	float endTime = Time() + WS_BOSS_OFFER_TIME + 1.0
	while ( Time() < endTime && chosen == null )
	{
		bool allDeclined = true
		foreach ( entity player in GetPlayerArray() )
		{
			if ( !IsValid( player ) )
				continue
			if ( file.bossAccepted.contains( player ) )
			{
				chosen = player
				break
			}
			if ( !file.bossDeclined.contains( player ) )
				allDeclined = false
		}
		if ( allDeclined )
			break

		// Countdown aktualisieren
		int left = int( endTime - 1.0 - Time() + 0.99 )
		if ( left < 0 )
			left = 0
		if ( left != lastShown )
		{
			lastShown = left
			foreach ( entity player in GetPlayerArray() )
				NSEditStatusMessageOnPlayer( player, "BOSS?", "#WS_BOSS_KEY " + left + "s", WS_BOSS_ID )
		}
		wait 0.1
	}

	foreach ( entity player in GetPlayerArray() )
		NSDeleteStatusMessageOnPlayer( player, WS_BOSS_ID )

	// gewaehlt, aber gerade tot oder mitten in Rodeo/Einsteigen/Exekution/Core: kurz warten
	if ( IsValid( chosen ) )
	{
		float waitUntil = Time() + 15.0
		while ( IsValid( chosen ) && ( !IsAlive( chosen ) || WellenLoadouts_IsBusy( chosen ) ) && Time() < waitUntil )
			wait 0.5
	}

	if ( IsValid( chosen ) && IsAlive( chosen ) && !WellenLoadouts_IsBusy( chosen ) )
	{
		thread WS_PlayerBossDrop( chosen, level )
		return
	}

	// niemand wollte -> NPC-Boss fuer unser Team
	array<entity> points = WS_GetTitanSpawns()
	if ( points.len() > 0 )
	{
		entity node = WS_PickNode( points, WS_GetFocusOrigin(), 0.0, 2500.0 )
		thread WS_SpawnAllyTitan( node.GetOrigin(), node.GetAngles(), true, level )
	}
}

string function WS_MultText( float mult )
{
	int whole = int( mult )
	if ( mult - whole < 0.05 )
		return string( whole ) + "x"
	return string( whole ) + "." + string( int( ( mult - whole ) * 10 + 0.5 ) ) + "x"
}

// Der Spieler-Boss hat den Titan gewechselt: der neue ist jetzt der Boss
void function WS_MoveBossStatus( entity oldSoul, entity newSoul )
{
	if ( !file.playerBossSouls.contains( oldSoul ) )
		return
	file.playerBossSouls.removebyvalue( oldSoul )
	if ( IsValid( newSoul ) )
		file.playerBossSouls.append( newSoul )
}

bool function WS_IsPlayerBoss( entity titan )
{
	entity soul = titan.GetTitanSoul()
	return IsValid( soul ) && file.playerBossSouls.contains( soul )
}

// Der alte Boss des Spielers wird ein eigenstaendiger KI-Verbuendeter.
// Leben und Schaden bleiben, wie sie waren. Er darf dem Spieler nicht mehr
// gehoeren, sonst toetet das Spiel ihn, sobald der neue Titan kommt.
void function WS_ReleaseOldBoss( entity player, entity titan )
{
	entity soul = titan.GetTitanSoul()
	file.playerBossSouls.removebyvalue( soul )

	player.SetPetTitan( null )
	titan.ClearBossPlayer()
	soul.ClearBossPlayer()
	titan.Signal( "TitanStopsThinking" )
	titan.UnsetUsable()
	titan.s.disableAutoTitanConversation <- true // keine Funksprueche an den alten Piloten
	titan.DisableBehavior( "Follow" )
	titan.EnableBehavior( "Assault" )

	// Ordnance/Utility sind bei leeren Titans gesperrt -> als Kaempfer wieder erlauben
	foreach ( int slot in [ OFFHAND_ORDNANCE, OFFHAND_TITAN_CENTER ] )
	{
		entity offhand = titan.GetOffhandWeapon( slot )
		if ( IsValid( offhand ) )
			offhand.AllowUse( true )
	}

	titan.SetTitle( "BOSS - " + WS_TitanDisplayName( GetSoulPlayerSettings( soul ) ) )
	file.allyTitans.append( titan )
	thread WS_OldBossFights( titan )

	foreach ( entity p in GetPlayerArray() )
		NSSendInfoMessageToPlayer( p, "#WS_OLD_BOSS_STAYS" )
}

void function WS_OldBossFights( entity titan )
{
	titan.EndSignal( "OnDeath" )
	titan.EndSignal( "OnDestroy" )

	// kniet er noch (Spieler war ausgestiegen): erst aufstehen
	entity soul = titan.GetTitanSoul()
	if ( IsValid( soul ) && soul.GetStance() < STANCE_STANDING )
	{
		titan.Anim_Stop()
		waitthread PlayAnimGravity( titan, "at_hotdrop_quickstand" )
		if ( IsValid( soul ) )
			SetStanceStand( soul )
	}

	thread WS_FollowPlayer( [ titan ], 1000.0 )
}

// Spieler faellt selbst als Boss-Titan herunter (Kamera wie beim Titan-Respawn in Titan Brawl)
void function WS_PlayerBossDrop( entity player, int level )
{
	player.EndSignal( "OnDestroy" )
	player.EndSignal( "OnDeath" )

	bool keptOldBoss = false

	// sitzt er gerade im Titan: aussteigen
	if ( player.IsTitan() )
	{
		entity oldTitan = CreateAutoTitanForPlayer_ForTitanBecomesPilot( player )
		DispatchSpawn( oldTitan )
		TitanBecomesPilot( player, oldTitan )
		// war das schon ein Boss, kaempft er als KI weiter - sonst verschwindet er
		if ( WS_IsPlayerBoss( oldTitan ) )
		{
			WS_ReleaseOldBoss( player, oldTitan )
			keptOldBoss = true
		}
		else
			oldTitan.Destroy()
	}
	else if ( IsValid( player.GetPetTitan() ) )
	{
		entity petTitan = player.GetPetTitan()
		if ( IsAlive( petTitan ) && WS_IsPlayerBoss( petTitan ) )
		{
			WS_ReleaseOldBoss( player, petTitan )
			keptOldBoss = true
		}
		else
			petTitan.Destroy()
	}

	array<entity> points = WS_GetTitanSpawns()
	if ( points.len() == 0 )
		return
	// Abstand halten, damit der neue Boss nicht auf dem alten landet
	entity node = WS_PickNode( points, player.GetOrigin(), keptOldBoss ? 800.0 : 0.0, keptOldBoss ? 3000.0 : 1500.0 )
	vector origin = node.GetOrigin()
	vector angles = node.GetAngles()

	// Pilot waehrend der Cutscene schuetzen und festhalten
	player.SetInvulnerable()
	player.FreezeControlsOnServer()
	AddCinematicFlag( player, CE_FLAG_CLASSIC_MP_SPAWNING ) // HUD ausblenden

	TitanLoadoutDef loadout = GetTitanLoadoutForPlayer( player )
	entity titan = CreateAutoTitanForPlayer_FromTitanLoadout( player, loadout, origin, angles )
	DispatchSpawn( titan )
	player.SetPetTitan( null )

	entity camera = CreateTitanDropCamera( angles, < 90, titan.GetAngles().y, 0 > )
	camera.SetParent( titan )
	camera.SetLocalOrigin( RotateAroundOrigin2D( < 44, 0, 520 >, < 0, 0, 0 >, angles.y ) )
	camera.Fire( "Enable", "!activator", 0, player )

	OnThreadEnd(
		function() : ( player, camera )
		{
			if ( IsValid( camera ) )
			{
				if ( IsValid( player ) )
					camera.Fire( "Disable", "!activator", 0, player )
				camera.Destroy()
			}
			if ( IsValid( player ) )
			{
				RemoveCinematicFlag( player, CE_FLAG_CLASSIC_MP_SPAWNING )
				player.ClearInvulnerable()
				player.UnfreezeControlsOnServer()
			}
		}
	)

	WS_AnnounceAll( "#WS_YOUR_BOSS_LANDS", player.GetPlayerName() + " #WS_IS_OUR_BOSS", < 0.3, 0.7, 1.0 >, ANNOUNCEMENT_STYLE_QUICK )

	waitthread TitanHotDrop( titan, "at_hotdrop_01", origin, angles, player, camera )

	if ( !IsValid( titan ) || !IsAlive( player ) )
		return

	// einsteigen
	player.SetOrigin( titan.GetOrigin() )
	PilotBecomesTitan( player, titan )
	if ( IsValid( titan ) )
		titan.Destroy() // PilotBecomesTitan laesst ein NPC-Titan-Objekt zurueck

	// merken: das ist ein Boss (die Seele bleibt beim Ein-/Aussteigen dieselbe)
	entity bossSoul = player.GetTitanSoul()
	if ( IsValid( bossSoul ) )
		file.playerBossSouls.append( bossSoul )

	// Boss-Panzerung
	float mult = WS_AllyBossHealthMult( level )
	player.SetMaxHealth( int( player.GetMaxHealth() * mult ) )
	player.SetHealth( player.GetMaxHealth() )
	NSSendAnnouncementMessageToPlayer( player, "#WS_YOU_ARE_BOSS", "#WS_ARMOR " + WS_MultText( mult ) + " - #WS_LEVEL " + level, < 0.3, 0.7, 1.0 >, 1, ANNOUNCEMENT_STYLE_QUICK )
}

// =====================================================================
// Super-Batterie: faellt, wenn ein gegnerischer Boss stirbt (alle Modi).
// Wird sie in einen Titan gesteckt: volle Huelle, volles Schild,
// voller Core und 8 Sekunden unverwundbar.
// =====================================================================

const float WS_SUPER_BATTERY_INVULN_TIME = 8.0

void function WS_OnEnemyBossKilled( entity titan, var damageInfo )
{
	if ( titan in file.bossTitans )
		delete file.bossTitans[ titan ]

	entity battery = Rodeo_CreateBatteryPack()
	battery.SetOrigin( titan.GetOrigin() + < 0, 0, 60 > )
	WS_MakeSuperBattery( battery )

	WS_AnnounceAll( "#WS_SUPER_BATTERY_CAPS", "#WS_SUPER_BATTERY_DROPPED", < 1.0, 0.85, 0.1 >, ANNOUNCEMENT_STYLE_QUICK )
}

void function WS_MakeSuperBattery( entity battery )
{
	try
	{
		battery.kv.modelscale = 2.0 // doppelt so gross -> sofort erkennbar
	}
	catch ( ex )
	{
	}
	thread WS_SuperBatteryThink( battery )
}

// Jemand springt auf einen gegnerischen Boss (Rodeo): klaut er ihm die
// Batterie, wird diese Batterie eine Super-Batterie
void function WS_OnRodeoStarted( entity player, entity titan )
{
	if ( !IsValid( player ) || !player.IsPlayer() || !IsValid( titan ) )
		return
	if ( !( titan in file.bossTitans ) || titan.GetTeam() == player.GetTeam() )
		return
	thread WS_WatchBossBatterySteal( player )
}

array<entity> function WS_GetBatteriesCarriedBy( entity player )
{
	array<entity> result
	foreach ( entity b in GetEntArrayByClass_Expensive( "item_titan_battery" ) )
		if ( b.GetParent() == player )
			result.append( b )
	return result
}

void function WS_WatchBossBatterySteal( entity player )
{
	player.EndSignal( "OnDestroy" )
	player.EndSignal( "OnDeath" )

	array<entity> before = WS_GetBatteriesCarriedBy( player )
	float endTime = Time() + 25.0 // so lange kann das Batterie-Ziehen hoechstens dauern

	while ( Time() < endTime )
	{
		foreach ( entity b in WS_GetBatteriesCarriedBy( player ) )
		{
			if ( before.contains( b ) )
				continue
			WS_MakeSuperBattery( b )
			NSSendAnnouncementMessageToPlayer( player, "#WS_SUPER_BATTERY_STOLEN", "#WS_SUPER_BATTERY_STOLEN_DESC", < 1.0, 0.85, 0.1 >, 1, ANNOUNCEMENT_STYLE_QUICK )
			return
		}
		wait 0.2
	}
}

// Beobachtet, wer die Super-Batterie traegt. Sobald sie verbraucht wird
// (in einen Titan gesteckt -> Entity verschwindet), wirkt der Bonus.
void function WS_SuperBatteryThink( entity battery )
{
	table state = { holder = null }

	OnThreadEnd(
		function() : ( state )
		{
			if ( state.holder == null )
				return
			entity holder = expect entity( state.holder )
			if ( IsValid( holder ) && IsAlive( holder ) && GetGameState() == eGameState.Playing )
				thread WS_ApplySuperBattery( holder )
		}
	)

	battery.EndSignal( "OnDestroy" )

	while ( true )
	{
		entity carrier = battery.GetParent() // "parent" ist ein reserviertes Wort
		if ( IsValid( carrier ) && carrier.IsPlayer() )
			state.holder = carrier
		else if ( carrier == null )
			state.holder = null // liegt wieder auf dem Boden
		wait 0.2
	}
}

void function WS_ApplySuperBattery( entity player )
{
	player.EndSignal( "OnDestroy" )
	wait 0.5 // Batterie-Animation abwarten

	// Ziel: der eigene Titan (eingestiegen) oder ein verbuendeter Titan in der Naehe (Rodeo)
	entity target = null
	if ( player.IsTitan() )
		target = player
	else
	{
		float best = 700.0 * 700.0
		array<entity> titans = GetNPCArrayOfTeam( player.GetTeam() )
		foreach ( entity t in titans )
		{
			if ( !IsAlive( t ) || !t.IsTitan() )
				continue
			float d = DistanceSqr( t.GetOrigin(), player.GetOrigin() )
			if ( d < best )
			{
				best = d
				target = t
			}
		}
	}

	if ( !IsValid( target ) || !IsAlive( target ) )
		return

	target.SetHealth( target.GetMaxHealth() )
	entity soul = target.GetTitanSoul()
	if ( IsValid( soul ) )
		soul.SetShieldHealth( soul.GetShieldHealthMax() )

	try
	{
		AddCreditToTitanCoreBuilder( target, 1.0 ) // Core sofort voll
	}
	catch ( ex )
	{
		printt( "[Wellensystem] Core aufladen fehlgeschlagen", ex )
	}

	NSSendAnnouncementMessageToPlayer( player, "#WS_SUPER_BATTERY_ACTIVE", "#WS_SUPER_BATTERY_ACTIVE_DESC", < 1.0, 0.85, 0.1 >, 1, ANNOUNCEMENT_STYLE_QUICK )

	target.SetInvulnerable()
	wait WS_SUPER_BATTERY_INVULN_TIME
	if ( IsValid( target ) )
		target.ClearInvulnerable()
}

// =====================================================================
// Zufaellige Batterien (alle Modi): etwa alle 35-70 s taucht in der
// Umgebung eine Batterie auf. Max. 3 gleichzeitig, nach 2 Min. weg.
// =====================================================================

const int WS_BATTERY_MAX_ON_MAP = 3
const float WS_BATTERY_LIFETIME = 120.0

void function WS_RandomBatteryLoop()
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	if ( !file.randomBatteriesEnabled )
		return

	array<entity> batteries
	wait RandomFloatRange( 20.0, 40.0 ) // die erste kommt etwas frueher

	while ( true )
	{
		array<entity> stillThere
		foreach ( entity b in batteries )
			if ( IsValid( b ) )
				stillThere.append( b )
		batteries = stillThere

		if ( batteries.len() < WS_BATTERY_MAX_ON_MAP )
		{
			array<entity> points = WS_GetGroundSpawns()
			if ( points.len() > 0 )
			{
				entity node = WS_PickNode( points, WS_GetFocusOrigin(), 600.0, 3500.0 )
				entity battery = Rodeo_CreateBatteryPack()
				battery.SetOrigin( node.GetOrigin() + < 0, 0, 24 > )
				batteries.append( battery )
				thread WS_BatteryLifetime( battery )

				foreach ( entity player in GetPlayerArray() )
					NSSendInfoMessageToPlayer( player, "#WS_BATTERY_NEARBY" )
			}
		}

		wait RandomFloatRange( file.batteryInterval * 0.7, file.batteryInterval * 1.4 )
	}
}

void function WS_BatteryLifetime( entity battery )
{
	battery.EndSignal( "OnDestroy" )
	wait WS_BATTERY_LIFETIME
	// nur entfernen, wenn sie noch frei herumliegt (nicht von jemandem getragen)
	if ( IsValid( battery ) && battery.GetParent() == null )
		battery.Destroy()
}

// =====================================================================
// Backup (automatisch jede Welle)
// =====================================================================

// Verstaerkung laeuft die ganze Welle mit und gleicht aus:
// - mindestens 1 verbuendeter Titan, bei mehr Gegner-Titans entsprechend mehr
// - regelmaessig Dropships mit Grunts, solange es wenige Verbuendete gibt
void function WS_CallBackup( int wave )
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	if ( !file.backupEnabled )
		return

	wait 1.0
	WS_AnnounceAll( "#WS_BACKUP_CAPS", "#WS_BACKUP_DESC", < 0.3, 0.7, 1.0 >, ANNOUNCEMENT_STYLE_QUICK )

	float nextTitan = 0.0
	float nextShip = 0.0

	while ( file.waveRunning && ( file.chaos || file.currentWave == wave ) )
	{
		vector focus = WS_GetFocusOrigin()

		// Titans ausbalancieren
		int enemyTitans = WS_CountEnemyTitans()
		int allyTitans = WS_CountAllyTitans()
		int wanted = enemyTitans > 1 ? enemyTitans : 1
		if ( wanted > WS_MAX_ALLY_TITANS )
			wanted = WS_MAX_ALLY_TITANS

		if ( allyTitans < wanted && Time() >= nextTitan )
		{
			array<entity> points = WS_GetTitanSpawns()
			if ( points.len() > 0 )
			{
				entity node = WS_PickNode( points, focus, 0.0, 2500.0 )
				thread WS_SpawnAllyTitan( node.GetOrigin(), node.GetAngles() )
				nextTitan = Time() + WS_ALLY_TITAN_COOLDOWN
			}
		}

		// Infanterie nachschicken
		if ( !file.titanRush && WS_CountAllyInfantry() < WS_MAX_ALLY_INFANTRY && Time() >= nextShip )
		{
			array<entity> ships = GetZiplineDropshipSpawns()
			if ( ships.len() > 0 )
			{
				entity node = WS_PickNode( ships, focus, 0.0, 3000.0 )
				thread AiGameModes_SpawnDropShip( node.GetOrigin(), node.GetAngles(), WS_TEAM_PLAYER, 4, WS_AllySquadHandler )
			}
			else
			{
				array<entity> pods = WS_GetGroundSpawns()
				if ( pods.len() > 0 )
				{
					entity node = WS_PickNode( pods, focus, 0.0, 2500.0 )
					thread AiGameModes_SpawnDropPod( node.GetOrigin(), node.GetAngles(), WS_TEAM_PLAYER, "npc_soldier", WS_AllySquadHandler )
				}
			}
			nextShip = Time() + WS_ALLY_SHIP_COOLDOWN
		}

		wait 2.0
	}
}

int function WS_CountEnemyTitans()
{
	int n = 0
	foreach ( entity npc in GetNPCArrayOfTeam( WS_TEAM_ENEMY ) )
		if ( IsAlive( npc ) && npc.IsTitan() )
			n++
	return n
}

int function WS_CountAllyTitans()
{
	array<entity> alive
	foreach ( entity t in file.allyTitans )
		if ( IsAlive( t ) )
			alive.append( t )
	file.allyTitans = alive
	return alive.len()
}

void function WS_AllySquadHandler( array<entity> guys )
{
	foreach ( entity guy in guys )
		if ( IsAlive( guy ) )
			file.allyInfantry.append( guy )

	thread WS_FollowPlayer( guys, 700.0 )
}

void function WS_SpawnAllyTitan( vector origin, vector angles, bool isBoss = false, int level = 5 )
{
	string aiSettings = WS_ALLY_TITAN_AISETTINGS[ RandomInt( WS_ALLY_TITAN_AISETTINGS.len() ) ]
	string setFile = expect string( Dev_GetAISettingByKeyField_Global( aiSettings, "npc_titan_player_settings" ) )

	entity titan = CreateNPCTitan( setFile, WS_TEAM_PLAYER, origin, angles )
	SetSpawnOption_Titanfall( titan )
	SetSpawnOption_Warpfall( titan )
	SetSpawnOption_AISettings( titan, aiSettings )
	DispatchSpawn( titan )

	string titanName = WS_TitanDisplayName( setFile )
	if ( isBoss )
	{
		titan.SetMaxHealth( int( titan.GetMaxHealth() * WS_AllyBossHealthMult( level ) ) )
		titan.SetHealth( titan.GetMaxHealth() )
		titan.SetTitle( "BOSS - " + titanName )
		foreach ( entity player in GetPlayerArray() )
			NSSendInfoMessageToPlayer( player, "#WS_ALLY_BOSS " + titanName + " #WS_LANDS" )
	}
	else
	{
		titan.SetTitle( titanName )
		foreach ( entity player in GetPlayerArray() )
			NSSendInfoMessageToPlayer( player, "#WS_ALLY_TITAN " + titanName + " #WS_LANDS" )
	}
	file.allyTitans.append( titan )

	thread WS_FollowPlayer( [ titan ], 1000.0 )
}

int function WS_CountAllyInfantry()
{
	array<entity> alive
	foreach ( entity g in file.allyInfantry )
		if ( IsAlive( g ) )
			alive.append( g )
	file.allyInfantry = alive
	return alive.len()
}

// Verbuendete bleiben in der Naehe des Spielers
void function WS_FollowPlayer( array<entity> guys, float radius )
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	while ( true )
	{
		array<entity> alive
		foreach ( entity guy in guys )
			if ( IsAlive( guy ) )
				alive.append( guy )

		if ( alive.len() == 0 )
			return

		entity player = WS_GetClosestAlivePlayer( alive[ 0 ].GetOrigin() )
		if ( IsValid( player ) )
		{
			foreach ( entity guy in alive )
			{
				guy.AssaultPoint( player.GetOrigin() )
				guy.AssaultSetGoalRadius( radius )
			}
		}

		wait 4.0
	}
}

// =====================================================================
// Spieler: Titan, Tode, Punkte
// =====================================================================

// Hinweis: Der eigene Titan wird NICHT geschenkt. Er wird wie im normalen
// Multiplayer ueber die Titan-Leiste (Kills) verdient. Explodiert er, muss
// die Leiste erneut gefuellt werden.

void function WS_OnPlayerKilled( entity victim, entity attacker, var damageInfo )
{
	if ( GetGameState() != eGameState.Playing )
		return
	if ( file.lives <= 0 ) // 0 = unendlich viele Leben
		return

	file.deaths++
	int left = file.lives - file.deaths
	foreach ( entity player in file.statusPlayers )
		if ( IsValid( player ) )
			NSEditStatusMessageOnPlayer( player, "#WS_LIVES", string( left > 0 ? left : 0 ), WS_LIVES_ID )

	if ( left <= 0 )
	{
		thread WS_GameOver()
		return
	}

	foreach ( entity player in GetPlayerArray() )
		NSSendInfoMessageToPlayer( player, "#WS_LIVES_LEFT " + left )
}

void function WS_GameOver()
{
	svGlobal.levelEnt.EndSignal( "GameStateChanged" )

	int reached = file.currentWave
	string unit = ( file.chaos || file.pilotWar ) ? "#WS_LEVEL " : "#WS_WAVE "
	if ( file.bossRush )
		unit = "Boss "
	WS_SetStatus( "GAME OVER", unit + reached )
	WS_AnnounceAll( "GAME OVER", "#WS_SURVIVED_UNTIL " + unit + reached, < 1.0, 0.1, 0.1 >, ANNOUNCEMENT_STYLE_BIG )
	wait 3.0
	SetWinner( WS_TEAM_ENEMY ) // keine eigenen Texte: SetWinner kennt nur registrierte Strings
}

void function WS_OnNPCKilled( entity victim, entity attacker, var damageInfo )
{
	if ( !IsValid( attacker ) || victim.GetTeam() == WS_TEAM_PLAYER )
		return

	entity player = attacker
	if ( !player.IsPlayer() )
	{
		// Kills vom eigenen Titan zaehlen fuer den Spieler
		if ( player.IsNPC() && player.IsTitan() )
			player = GetPetTitanOwner( player )
		if ( !IsValid( player ) || !player.IsPlayer() )
			return
	}

	int points = 1
	string cls = victim.GetClassName()
	if ( cls == "npc_spectre" || cls == "npc_stalker" )
		points = 2
	else if ( cls == "npc_pilot_elite" )
		points = 8
	else if ( cls == "npc_super_spectre" )
		points = 5
	else if ( cls == "npc_titan" )
		points = 10

	player.AddToPlayerGameStat( PGS_ASSAULT_SCORE, points )
	if ( cls == "npc_pilot_elite" )
		file.playerKills++
}

// =====================================================================
// Hilfsfunktionen
// =====================================================================

// Anzeigename eines Titans nach seinem Loadout (Ion, Scorch, Ronin, Northstar, Tone, Legion, Monarch)
string function WS_TitanDisplayName( string setFile )
{
	string c = GetTitanCharacterNameFromSetFile( setFile )
	if ( c == "vanguard" )
		return "Monarch"
	if ( c == "ion" )
		return "Ion"
	if ( c == "scorch" )
		return "Scorch"
	if ( c == "ronin" )
		return "Ronin"
	if ( c == "northstar" )
		return "Northstar"
	if ( c == "tone" )
		return "Tone"
	if ( c == "legion" )
		return "Legion"
	return c
}

vector function WS_GetFocusOrigin()
{
	foreach ( entity player in GetPlayerArray() )
		if ( IsAlive( player ) )
			return player.GetOrigin()

	array<entity> players = GetPlayerArray()
	if ( players.len() > 0 )
		return players[ 0 ].GetOrigin()

	return < 0, 0, 0 >
}

entity function WS_GetClosestAlivePlayer( vector origin )
{
	entity best = null
	float bestDist = 999999999.0
	foreach ( entity player in GetPlayerArray() )
	{
		if ( !IsAlive( player ) )
			continue
		float d = DistanceSqr( player.GetOrigin(), origin )
		if ( d < bestDist )
		{
			bestDist = d
			best = player
		}
	}
	return best
}

// Waehlt einen Spawnpunkt zwischen minDist und maxDist vom Spieler.
// Gibt es keinen, wird der passendste genommen.
entity function WS_PickNode( array<entity> nodes, vector focus, float minDist, float maxDist )
{
	// Dauerangriff: Gegner landen naeher, damit sofort Action ist
	if ( file.chaos )
	{
		minDist *= 0.7
		maxDist *= 0.7
	}

	array<entity> good
	foreach ( entity node in nodes )
	{
		float d = Distance2D( node.GetOrigin(), focus )
		if ( d >= minDist && d <= maxDist )
			good.append( node )
	}

	if ( good.len() > 0 )
		return good[ RandomInt( good.len() ) ]

	// Fallback: Gegner -> moeglichst nicht direkt neben dem Spieler, Verbuendete -> moeglichst nah
	entity best = nodes[ 0 ]
	float bestScore = 999999999.0
	foreach ( entity node in nodes )
	{
		float d = Distance2D( node.GetOrigin(), focus )
		float score = d < minDist ? ( minDist - d ) * 2.0 : ( d - maxDist )
		if ( score < bestScore )
		{
			bestScore = score
			best = node
		}
	}
	return best
}

void function WS_UpdateWaveStatus( int wave )
{
	// kurz halten: die Anzeige hat nur wenig Platz, sonst laufen die Zeilen ineinander
	string title = ( file.bossRush ? "Boss " : "#WS_WAVE " ) + wave
	if ( !file.endless )
		title += "/" + file.maxWaves
	string text = "#WS_ENEMIES " + string( WS_CountAliveEnemies() )
	if ( file.pendingSpawns > 0 || !file.waveSpawningDone )
		text += "+"
	WS_SetStatus( title, text )
}

void function WS_CreateStatusDelayed( entity player )
{
	player.EndSignal( "OnDestroy" )
	wait 1.0
	if ( file.statusPlayers.contains( player ) )
		return
	file.statusPlayers.append( player )
	NSCreateStatusMessageOnPlayer( player, file.lastStatusTitle == "" ? "#WS_TITLE" : file.lastStatusTitle, file.lastStatusText, WS_STATUS_ID )
	if ( file.lives > 0 )
		NSCreateStatusMessageOnPlayer( player, "#WS_LIVES", string( file.lives - file.deaths ), WS_LIVES_ID )
}

void function WS_SetStatus( string title, string text )
{
	if ( title == file.lastStatusTitle && text == file.lastStatusText )
		return

	file.lastStatusTitle = title
	file.lastStatusText = text

	foreach ( entity player in file.statusPlayers )
		if ( IsValid( player ) )
			NSEditStatusMessageOnPlayer( player, title, text, WS_STATUS_ID )
}

void function WS_AnnounceAll( string title, string text, vector color, int style )
{
	foreach ( entity player in GetPlayerArray() )
		NSSendAnnouncementMessageToPlayer( player, title, text, color, 1, style )
}
