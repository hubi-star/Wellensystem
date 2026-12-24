untyped // Waffen-/Seelen-Abfragen, die es teils nur zur Laufzeit gibt
// Wellensystem - Singleplayer-artiger Loadout-Wechsel fuer den eigenen Titan
// Taste F1 -> Menue, Auswahl mit 1-8.
// Chat-Befehle:  !loadouts  (Liste)   !ion  !scorch  !ronin  !northstar
//                !tone  !legion  !expedition  !brute
// Ion, Scorch, Ronin, Northstar, Tone, Legion = der ECHTE Titan (Koerper + Waffen).
// Expedition und Brute gibt es nicht als Titan: Monarch-Koerper mit deren Waffen.

global function WellenLoadouts_Init
global function WellenLoadouts_SetWantedIndex
global function WellenLoadouts_PadCycle
global function WellenLoadouts_IsBusy
global function WellenLoadouts_GetWantedBody

const float WS_LOADOUT_COOLDOWN = 8.0

struct WS_TitanKit
{
	string id
	string body       // Titan-Name im Spiel (GetTitanCharacterName)
	string displayName
	string primary
	string ordnance   // OFFHAND_ORDNANCE  (rechts)
	string defensive  // OFFHAND_SPECIAL   (links)
	string utility    // OFFHAND_TITAN_CENTER
	string core       // OFFHAND_EQUIPMENT
	string melee      // OFFHAND_MELEE
}

struct
{
	array<WS_TitanKit> kits
	table<entity, string> wantedKit
	table<entity, int> padCursor       // Controller: aktuell angezeigtes Loadout
	table<entity, float> padApplyAt    // Controller: wann das gewaehlte Loadout uebernommen wird
	table<entity, float> lastSwitch
	array<entity> swappingBody         // Koerper-Wechsel laeuft gerade
	table<entity, float> lastBodySwap
	array<entity> foreignWeapons       // traegt Waffen, die nicht zum Koerper gehoeren (Expedition/Brute)
	array<entity> waitingForSafe       // Wechsel gewuenscht, aber gerade nicht sicher (Core laeuft usw.)
	table<entity, float> menuOpenUntil
	table<string, string> fallback // Ersatz, falls eine (Singleplayer-)Waffe im MP nicht geht
} file

void function WellenLoadouts_Init()
{
	// Expedition wie BT im Singleplayer: XO-16, Multi-Ziel-Raketen, Vortex, Elektro-Rauch, Burst Core
	WS_AddKit( "expedition", "vanguard", "#WS_KIT_EXPEDITION", "mp_titanweapon_xo16_shorty", "mp_titanweapon_shoulder_rockets", "mp_titanweapon_vortex_shield", "mp_titanability_smoke", "mp_titancore_amp_core", "melee_titan_punch_vanguard" )
	WS_AddKit( "ion", "ion", "#WS_KIT_ION", "mp_titanweapon_particle_accelerator", "mp_titanweapon_laser_lite", "mp_titanweapon_vortex_shield_ion", "mp_titanability_laser_trip", "mp_titancore_laser_cannon", "melee_titan_punch_ion" )
	WS_AddKit( "scorch", "scorch", "#WS_KIT_SCORCH", "mp_titanweapon_meteor", "mp_titanweapon_flame_wall", "mp_titanweapon_heat_shield", "mp_titanability_slow_trap", "mp_titancore_flame_wave", "melee_titan_punch_scorch" )
	WS_AddKit( "ronin", "ronin", "#WS_KIT_RONIN", "mp_titanweapon_leadwall", "mp_titanweapon_arc_wave", "mp_titanability_basic_block", "mp_titanability_phase_dash", "mp_titancore_shift_core", "melee_titan_sword" )
	WS_AddKit( "northstar", "northstar", "#WS_KIT_NORTHSTAR", "mp_titanweapon_sniper", "mp_titanweapon_dumbfire_rockets", "mp_titanability_tether_trap", "mp_titanability_hover", "mp_titancore_flight_core", "melee_titan_punch_northstar" )
	WS_AddKit( "tone", "tone", "#WS_KIT_TONE", "mp_titanweapon_sticky_40mm", "mp_titanweapon_tracker_rockets", "mp_titanability_particle_wall", "mp_titanability_sonar_pulse", "mp_titancore_salvo_core", "melee_titan_punch_tone" )
	WS_AddKit( "legion", "legion", "#WS_KIT_LEGION", "mp_titanweapon_predator_cannon", "mp_titanability_power_shot", "mp_titanability_gun_shield", "mp_titanability_ammo_swap", "mp_titancore_siege_mode", "melee_titan_punch_legion" )
	WS_AddKit( "brute", "vanguard", "#WS_KIT_BRUTE", "mp_titanweapon_rocketeer_rocketstream", "mp_titanweapon_shoulder_rockets", "mp_titanweapon_vortex_shield", "mp_titanability_hover", "mp_titancore_salvo_core", "melee_titan_punch_vanguard" ) // Brute wie im SP: Schweben auf G, Salvenkern

	file.fallback[ "mp_titanweapon_xo16_shorty" ] <- "mp_titanweapon_xo16_vanguard"
	file.fallback[ "mp_titanweapon_rocketeer_rocketstream" ] <- "mp_titanweapon_xo16_vanguard"
	file.fallback[ "mp_titanweapon_shoulder_rockets" ] <- "mp_titanweapon_salvo_rockets"
	file.fallback[ "mp_titanweapon_vortex_shield" ] <- "mp_titanweapon_vortex_shield_ion"
	file.fallback[ "mp_titanability_smoke" ] <- "mp_titanability_rearm"
	file.fallback[ "mp_titancore_amp_core" ] <- "mp_titancore_upgrade"
	file.fallback[ "mp_titancore_flight_core" ] <- "mp_titancore_salvo_core"
	file.fallback[ "melee_titan_sword" ] <- "melee_titan_punch_vanguard"

	AddCallback_OnReceivedSayTextMessage( WS_OnChatMessage )
	AddClientCommandCallback( "wellen_loadoutmenu", WS_ClientCommand_LoadoutMenu )
	AddCallback_OnPilotBecomesTitan( WS_OnPilotBecomesTitan )
	AddCallback_OnTitanBecomesPilot( WS_OnTitanBecomesPilot )
	AddCallback_OnClientDisconnected( WS_LoadoutsOnDisconnect )
}

void function WS_AddKit( string id, string body, string displayName, string primary, string ordnance, string defensive, string utility, string core, string melee )
{
	WS_TitanKit kit
	kit.id = id
	kit.body = body
	kit.displayName = displayName
	kit.primary = primary
	kit.ordnance = ordnance
	kit.defensive = defensive
	kit.utility = utility
	kit.core = core
	kit.melee = melee
	file.kits.append( kit )
}

void function WS_LoadoutsOnDisconnect( entity player )
{
	if ( player in file.wantedKit )
		delete file.wantedKit[ player ]
	if ( player in file.lastSwitch )
		delete file.lastSwitch[ player ]
	if ( player in file.lastBodySwap )
		delete file.lastBodySwap[ player ]
	file.foreignWeapons.removebyvalue( player )
	if ( player in file.padCursor )
		delete file.padCursor[ player ]
	if ( player in file.padApplyAt )
		delete file.padApplyAt[ player ]
	if ( player in file.menuOpenUntil )
		delete file.menuOpenUntil[ player ]
}

// =====================================================================
// Taste F1: Auswahlmenue (Auswahl mit den Zifferntasten 1-8)
// =====================================================================

const float WS_MENU_DURATION = 8.0

bool function WS_ClientCommand_LoadoutMenu( entity player, array<string> args )
{
	if ( !IsValid( player ) || !WS_LoadoutSwitchEnabled() )
		return true

	if ( player in file.menuOpenUntil && Time() < file.menuOpenUntil[ player ] )
		return true // Menue ist schon offen

	thread WS_LoadoutMenuThread( player )
	return true
}

void function WS_LoadoutMenuThread( entity player )
{
	player.EndSignal( "OnDestroy" )

	float endTime = Time() + WS_MENU_DURATION + 1.0
	file.menuOpenUntil[ player ] <- endTime

	array<string> names
	foreach ( WS_TitanKit kit in file.kits )
		names.append( kit.displayName )

	NSCreatePollOnPlayer( player, "#WS_LOADOUT_MENU", names, WS_MENU_DURATION )

	while ( Time() < endTime )
	{
		int choice = NSGetPlayerResponse( player )
		if ( choice >= 0 && choice < file.kits.len() )
		{
			file.menuOpenUntil[ player ] <- 0.0
			WS_RequestKit( player, file.kits[ choice ] )
			return
		}
		wait 0.1
	}

	file.menuOpenUntil[ player ] <- 0.0
}

// =====================================================================
// Chat
// =====================================================================

// Start-Loadout (Einstellung): wird beim ersten Einsteigen angelegt
void function WellenLoadouts_SetWantedIndex( entity player, int index )
{
	if ( index < 0 || index >= file.kits.len() )
		return
	file.wantedKit[ player ] <- file.kits[ index ].id
}

// =====================================================================
// Controller: Steuerkreuz rechts halten -> naechstes Loadout.
// Anzeige oben rechts, nach dem Loslassen wird es uebernommen.
// =====================================================================

const string WS_PAD_ID = "wellensystem_pad"
const float WS_PAD_APPLY_DELAY = 1.5

void function WellenLoadouts_PadCycle( entity player )
{
	if ( !IsValid( player ) || !WS_LoadoutSwitchEnabled() || file.kits.len() == 0 )
		return

	int cursor = -1
	if ( player in file.padCursor )
		cursor = file.padCursor[ player ]
	else if ( player in file.wantedKit )
	{
		foreach ( int i, WS_TitanKit k in file.kits )
			if ( k.id == file.wantedKit[ player ] )
				cursor = i
	}
	cursor = ( cursor + 1 ) % file.kits.len()

	bool firstStep = !( player in file.padApplyAt )
	file.padCursor[ player ] <- cursor
	file.padApplyAt[ player ] <- Time() + WS_PAD_APPLY_DELAY

	string text = file.kits[ cursor ].displayName + " (" + ( cursor + 1 ) + "/" + file.kits.len() + ")"
	if ( firstStep )
	{
		NSCreateStatusMessageOnPlayer( player, "LOADOUT", text, WS_PAD_ID )
		thread WS_PadApplyThread( player )
	}
	else
		NSEditStatusMessageOnPlayer( player, "LOADOUT", text, WS_PAD_ID )
}

void function WS_PadApplyThread( entity player )
{
	player.EndSignal( "OnDestroy" )
	while ( player in file.padApplyAt && Time() < file.padApplyAt[ player ] )
		wait 0.2

	NSDeleteStatusMessageOnPlayer( player, WS_PAD_ID )
	if ( !( player in file.padCursor ) )
		return

	int cursor = file.padCursor[ player ]
	delete file.padCursor[ player ]
	if ( player in file.padApplyAt )
		delete file.padApplyAt[ player ]

	WS_RequestKit( player, file.kits[ cursor ] )
}

// Einstellung "Loadout-Wechsel (F1/Chat)" an/aus
bool function WS_LoadoutSwitchEnabled()
{
	return GetCurrentPlaylistVarInt( "wellen_f1menue", 1 ) != 0
}

ClServer_MessageStruct function WS_OnChatMessage( ClServer_MessageStruct msg )
{
	if ( !WS_LoadoutSwitchEnabled() )
		return msg

	string text = msg.message.tolower()
	if ( text.len() < 2 || text.slice( 0, 1 ) != "!" )
		return msg

	array<string> parts = split( text.slice( 1 ), " " )
	if ( parts.len() == 0 )
		return msg

	string cmd = parts[ 0 ]
	if ( cmd == "loadout" && parts.len() > 1 )
		cmd = parts[ 1 ]

	entity player = msg.player

	if ( cmd == "loadouts" || cmd == "loadout" || cmd == "titan" )
	{
		msg.shouldBlock = true
		WS_ShowKitList( player )
		return msg
	}

	foreach ( WS_TitanKit kit in file.kits )
	{
		if ( kit.id != cmd )
			continue

		msg.shouldBlock = true
		WS_RequestKit( player, kit )
		return msg
	}

	return msg
}

void function WS_ShowKitList( entity player )
{
	string list = ""
	foreach ( WS_TitanKit kit in file.kits )
		list += "!" + kit.id + "  "

	NSSendAnnouncementMessageToPlayer( player, "#WS_LOADOUTS_CAPS", "#WS_TYPE_IN_CHAT " + list, < 0.3, 0.7, 1.0 >, 1, ANNOUNCEMENT_STYLE_QUICK )
	NSSendInfoMessageToPlayer( player, "#WS_OR_PRESS_F1" )
}

void function WS_RequestKit( entity player, WS_TitanKit kit )
{
	if ( !IsValid( player ) )
		return

	file.wantedKit[ player ] <- kit.id

	if ( !IsAlive( player ) || !player.IsTitan() )
	{
		NSSendInfoMessageToPlayer( player, "#WS_LOADOUT_SAVED " + kit.displayName )
		return
	}

	float last = ( player in file.lastSwitch ) ? file.lastSwitch[ player ] : -999.0
	float remaining = WS_LOADOUT_COOLDOWN - ( Time() - last )
	if ( remaining > 0 )
	{
		NSSendInfoMessageToPlayer( player, "#WS_LOADOUT_COOLDOWN " + string( int( remaining + 1 ) ) + "s" )
		return
	}

	// Core laeuft, Power Shot geladen, Exekution ...: warten, bis es sicher ist
	if ( WellenLoadouts_IsBusy( player ) )
	{
		NSSendInfoMessageToPlayer( player, "#WS_LOADOUT_WAIT " + kit.displayName )
		if ( !file.waitingForSafe.contains( player ) )
			thread WS_ApplyWhenSafe( player )
		return
	}

	WS_ApplyKit( player, kit )
}

// Darf man dem Spieler gerade Waffen/Titan wegnehmen?
// Mitten in Core, Power Shot, Exekution oder Einsteigen wuerden Original-
// Skripte sonst mit geloeschten Waffen weiterarbeiten oder Sperren
// (Aussteigen/Nahkampf) nie wieder aufheben.
bool function WellenLoadouts_IsBusy( entity player )
{
	if ( file.swappingBody.contains( player ) )
		return true
	if ( player.ContextAction_IsActive() || player.GetParent() != null )
		return true

	if ( !player.IsTitan() )
		return false

	entity soul = player.GetTitanSoul()
	if ( !IsValid( soul ) || soul.IsEjecting() || soul.IsDoomed() || TitanCoreInUse( player ) )
		return true

	entity active = player.GetActiveWeapon()
	if ( IsValid( active ) && active.IsWeaponOffhand() )
		return true

	foreach ( entity weapon in player.GetMainWeapons() )
	{
		array<string> mods = weapon.GetMods()
		if ( mods.contains( "LongRangePowerShot" ) || mods.contains( "CloseRangePowerShot" ) )
			return true
	}
	return false
}

void function WS_ApplyWhenSafe( entity player )
{
	player.EndSignal( "OnDestroy" )
	player.EndSignal( "OnDeath" )

	file.waitingForSafe.append( player )
	OnThreadEnd(
		function() : ( player )
		{
			file.waitingForSafe.removebyvalue( player )
		}
	)

	float giveUp = Time() + 30.0
	while ( player.IsTitan() && WellenLoadouts_IsBusy( player ) && Time() < giveUp )
		wait 0.2

	// ausgestiegen oder immer noch beschaeftigt: bleibt gemerkt (naechstes Einsteigen)
	if ( !player.IsTitan() || WellenLoadouts_IsBusy( player ) || !( player in file.wantedKit ) )
		return

	foreach ( WS_TitanKit kit in file.kits )
	{
		if ( kit.id == file.wantedKit[ player ] )
		{
			WS_ApplyKit( player, kit )
			return
		}
	}
}

// =====================================================================
// Anwenden
// =====================================================================

void function WS_OnPilotBecomesTitan( entity player, entity npcTitan )
{
	file.foreignWeapons.removebyvalue( player ) // jeder Titan steht mit eigenen Waffen da
	if ( !( player in file.wantedKit ) )
		return
	thread WS_ApplyWantedKitDelayed( player )
}

// Beim Aussteigen (und Schleudersitz/Exekution) wird der Titan zum NPC und
// bekommt alle Waffen kopiert. Fremde Waffen spielen bei NPCs Animationen ab,
// die der Monarch-Koerper nicht hat -> Absturz. Deshalb traegt der leere Titan
// Monarch-Waffen; beim Einsteigen kommt das gewaehlte Loadout zurueck.
void function WS_OnTitanBecomesPilot( entity player, entity titan )
{
	if ( !file.foreignWeapons.contains( player ) || !IsValid( titan ) )
		return
	file.foreignWeapons.removebyvalue( player )

	TakeAllWeapons( titan )
	WS_TryGiveMain( titan, "mp_titanweapon_xo16_vanguard" )
	WS_TryGiveOffhand( titan, "mp_titanweapon_salvo_rockets", OFFHAND_ORDNANCE )
	WS_TryGiveOffhand( titan, "mp_titanweapon_stun_laser", OFFHAND_SPECIAL )
	WS_TryGiveOffhand( titan, "mp_titanability_rearm", OFFHAND_TITAN_CENTER )
	WS_TryGiveOffhand( titan, "mp_titancore_upgrade", OFFHAND_EQUIPMENT )
	WS_TryGiveOffhand( titan, "melee_titan_punch_vanguard", OFFHAND_MELEE )
	titan.SetActiveWeaponByName( "mp_titanweapon_xo16_vanguard" )

	// wie im Original: der leere Titan benutzt Ordnance und Utility nicht
	foreach ( int slot in [ OFFHAND_ORDNANCE, OFFHAND_TITAN_CENTER ] )
	{
		entity offhand = titan.GetOffhandWeapon( slot )
		if ( IsValid( offhand ) )
			offhand.AllowUse( false )
	}
}

void function WS_ApplyWantedKitDelayed( entity player )
{
	player.EndSignal( "OnDestroy" )
	player.EndSignal( "OnDeath" )
	WaitFrame()

	if ( !player.IsTitan() || !( player in file.wantedKit ) )
		return

	foreach ( WS_TitanKit kit in file.kits )
	{
		if ( kit.id != file.wantedKit[ player ] )
			continue

		// falscher Titan (Auswahl geaendert, waehrend er schon dastand):
		// erst zu Ende einsteigen, dann wechseln
		if ( WS_NeedsBodySwap( player, kit ) )
		{
			if ( !file.waitingForSafe.contains( player ) )
				thread WS_ApplyWhenSafe( player )
			return
		}
		WS_ApplyKit( player, kit )
		return
	}
}

// Titan-Koerper, den der Spieler gewaehlt hat ("" = nichts gewaehlt -> Menue-Titan)
string function WellenLoadouts_GetWantedBody( entity player )
{
	if ( player in file.wantedKit )
	{
		foreach ( WS_TitanKit kit in file.kits )
			if ( kit.id == file.wantedKit[ player ] )
				return kit.body
	}
	return ""
}

bool function WS_NeedsBodySwap( entity player, WS_TitanKit kit )
{
	if ( GetTitanCharacterName( player ) == kit.body )
		return false
	// gerade erst gewechselt und trotzdem falsch: nicht endlos versuchen
	return !( player in file.lastBodySwap ) || Time() - file.lastBodySwap[ player ] > 4.0
}

// Wechselt den kompletten Titan: der Spieler wird kurz zum Piloten und steigt
// sofort in den neuen Titan um. Zustand in Prozent (Leben, Schild, Core) und
// Boss-Status bleiben erhalten.
void function WS_SwapBodyThread( entity player )
{
	player.EndSignal( "OnDestroy" )
	player.EndSignal( "OnDeath" )

	entity oldSoul = player.GetTitanSoul()
	vector origin = player.GetOrigin()
	vector angles = < 0, player.EyeAngles().y, 0 >
	float healthFrac = float( player.GetHealth() ) / float( player.GetMaxHealth() )
	int oldMaxHealth = player.GetMaxHealth()
	float shieldFrac = oldSoul.GetShieldHealthMax() > 0 ? float( oldSoul.GetShieldHealth() ) / float( oldSoul.GetShieldHealthMax() ) : 0.0
	float core = SoulTitanCore_GetNextAvailableTime( oldSoul )

	file.lastBodySwap[ player ] <- Time()
	file.swappingBody.append( player )
	player.SetInvulnerable()
	player.FreezeControlsOnServer()

	OnThreadEnd(
		function() : ( player )
		{
			file.swappingBody.removebyvalue( player )
			if ( IsValid( player ) )
			{
				player.ClearInvulnerable()
				player.UnfreezeControlsOnServer()
			}
		}
	)

	// raus aus dem alten Titan
	entity oldTitan = CreateAutoTitanForPlayer_ForTitanBecomesPilot( player )
	DispatchSpawn( oldTitan )
	float healthMult = float( oldMaxHealth ) / float( oldTitan.GetMaxHealth() ) // > 1 beim Boss
	TitanBecomesPilot( player, oldTitan )
	player.SetPetTitan( null )

	// neuer Titan an derselben Stelle (Loadout kommt ueber WS_ChooseTitanLoadout)
	entity newTitan = CreateAutoTitanForPlayer_FromTitanLoadout( player, GetTitanLoadoutForPlayer( player ), origin, angles )
	oldTitan.Destroy()
	DispatchSpawn( newTitan )
	newTitan.SetInvulnerable()
	newTitan.UnsetUsable()

	entity newSoul = newTitan.GetTitanSoul()
	WS_MoveBossStatus( oldSoul, newSoul )
	int newMaxHealth = int( newTitan.GetMaxHealth() * healthMult )
	newTitan.SetMaxHealth( newMaxHealth )
	newTitan.SetHealth( int( max( 1.0, newMaxHealth * healthFrac ) ) )

	wait 0.1 // kurz Pilot sein, damit das Cockpit des neuen Titans sauber aufgebaut wird

	if ( !IsAlive( newTitan ) )
		return

	player.SetOrigin( origin )
	PilotBecomesTitan( player, newTitan )
	if ( IsValid( newTitan ) )
		newTitan.Destroy() // PilotBecomesTitan laesst ein NPC-Titan-Objekt zurueck

	entity soul = player.GetTitanSoul()
	if ( IsValid( soul ) )
	{
		soul.SetShieldHealth( int( soul.GetShieldHealthMax() * shieldFrac ) )
		SoulTitanCore_SetNextAvailableTime( soul, core )
	}
}

void function WS_ApplyKit( entity player, WS_TitanKit kit )
{
	file.lastSwitch[ player ] <- Time()

	if ( WS_NeedsBodySwap( player, kit ) )
	{
		thread WS_SwapBodyThread( player ) // beim Einsteigen geht es in WS_OnPilotBecomesTitan weiter
		return
	}

	// echter Titan mit seinen eigenen Waffen: nichts zu tauschen
	bool nativeBody = kit.body == kit.id && GetTitanCharacterName( player ) == kit.body
	if ( nativeBody && !file.foreignWeapons.contains( player ) )
	{
		NSSendInfoMessageToPlayer( player, "Loadout: " + kit.displayName )
		return
	}
	file.foreignWeapons.removebyvalue( player )
	if ( !nativeBody )
		file.foreignWeapons.append( player )

	// alte Waffen weg
	foreach ( entity weapon in player.GetMainWeapons() )
		player.TakeWeaponNow( weapon.GetWeaponClassName() )

	array<int> slots = [ OFFHAND_ORDNANCE, OFFHAND_SPECIAL, OFFHAND_TITAN_CENTER, OFFHAND_EQUIPMENT, OFFHAND_MELEE ]
	foreach ( int slot in slots )
	{
		entity old = player.GetOffhandWeapon( slot )
		if ( IsValid( old ) )
			player.TakeOffhandWeapon( slot )
	}

	// neue Waffen geben (jede einzeln, damit ein Fehler nicht alles kaputt macht)
	int failures = 0
	string primaryGiven = kit.primary
	if ( WS_TryGiveMain( player, kit.primary ) > 0 )
	{
		primaryGiven = WS_GetFallback( kit.primary )
		failures += 1
		if ( primaryGiven == "" || WS_TryGiveMain( player, primaryGiven ) > 0 )
			primaryGiven = ""
	}
	failures += WS_TryGiveOffhandWithFallback( player, kit.ordnance, OFFHAND_ORDNANCE )
	failures += WS_TryGiveOffhandWithFallback( player, kit.defensive, OFFHAND_SPECIAL )
	failures += WS_TryGiveOffhandWithFallback( player, kit.utility, OFFHAND_TITAN_CENTER )
	failures += WS_TryGiveOffhandWithFallback( player, kit.core, OFFHAND_EQUIPMENT )
	if ( WS_TryGiveOffhand( player, kit.melee, OFFHAND_MELEE ) > 0 )
	{
		// Fallback: normaler Titan-Schlag
		failures += WS_TryGiveOffhand( player, "melee_titan_punch_vanguard", OFFHAND_MELEE )
	}

	try
	{
		if ( primaryGiven != "" )
			player.SetActiveWeaponByName( primaryGiven )
	}
	catch ( ex )
	{
	}

	if ( failures > 0 )
		NSSendInfoMessageToPlayer( player, "Loadout: " + kit.displayName + " - #WS_PARTIAL " + string( failures ) )
	else
		NSSendInfoMessageToPlayer( player, "Loadout: " + kit.displayName )

	printt( "[Wellensystem] Loadout " + kit.id + " fuer " + player.GetPlayerName() + ", Fehler: " + string( failures ) )
}

string function WS_GetFallback( string weaponName )
{
	if ( weaponName in file.fallback )
		return file.fallback[ weaponName ]
	return ""
}

// gibt eine Offhand-Waffe; klappt das nicht, wird der Ersatz versucht
// Rueckgabe: 0 = Original ok, 1 = Ersatz oder gar nichts
int function WS_TryGiveOffhandWithFallback( entity player, string weaponName, int slot )
{
	if ( WS_TryGiveOffhand( player, weaponName, slot ) == 0 )
		return 0
	string fb = WS_GetFallback( weaponName )
	if ( fb != "" )
		WS_TryGiveOffhand( player, fb, slot )
	return 1
}

int function WS_TryGiveMain( entity player, string weaponName )
{
	try
	{
		player.GiveWeapon( weaponName )
		return 0
	}
	catch ( ex )
	{
		printt( "[Wellensystem] Waffe fehlgeschlagen: " + weaponName, ex )
	}
	return 1
}

int function WS_TryGiveOffhand( entity player, string weaponName, int slot )
{
	try
	{
		player.GiveOffhandWeapon( weaponName, slot )
		return 0
	}
	catch ( ex )
	{
		printt( "[Wellensystem] Offhand fehlgeschlagen: " + weaponName + " (Slot " + string( slot ) + ")", ex )
	}
	return 1
}
