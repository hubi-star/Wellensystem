// Wellensystem - Client: Taste F1 oeffnet das Titan-Loadout-Menue, FFA-Anzeige,
// Controller: Steuerkreuz rechts GEDRUECKT HALTEN (kurz tippen bleibt normal)
global function ClGamemodeWellen_Init

const float WS_PAD_HOLD_TIME = 0.5    // so lange halten, bis die Mod-Funktion ausloest
const float WS_PAD_REPEAT_TIME = 0.8  // weiter halten = alle 0.8 s ein Schritt

struct
{
	bool padHeld = false
	int padPressId = 0
} file

void function ClGamemodeWellen_Init()
{
	// Alle gegen Alle ist ein FFA-Modus (16 Teams): FFA-Punkteanzeige verwenden,
	// sonst stuerzt die normale Team-Anzeige ab (wie bei Northstars Gun Game / TFFA)
	if ( GAMETYPE == GAMEMODE_ALLEGEGENALLE )
		ClGameState_RegisterGameStateAsset( $"ui/gamestate_info_ffa.rpak" )

	RegisterButtonPressedCallback( KEY_F1, WS_OnLoadoutKeyPressed )

	// Controller: Steuerkreuz rechts halten
	RegisterButtonPressedCallback( BUTTON_DPAD_RIGHT, WS_OnPadPressed )
	RegisterButtonReleasedCallback( BUTTON_DPAD_RIGHT, WS_OnPadReleased )
}

void function WS_OnPadPressed( var button )
{
	file.padHeld = true
	file.padPressId++
	thread WS_PadHoldThread( file.padPressId )
}

void function WS_OnPadReleased( var button )
{
	file.padHeld = false
}

void function WS_PadHoldThread( int pressId )
{
	wait WS_PAD_HOLD_TIME
	while ( file.padHeld && file.padPressId == pressId )
	{
		entity player = GetLocalClientPlayer()
		if ( IsValid( player ) )
			player.ClientCommand( "wellen_pad" )
		wait WS_PAD_REPEAT_TIME
	}
}

void function WS_OnLoadoutKeyPressed( var button )
{
	entity player = GetLocalClientPlayer()
	if ( !IsValid( player ) )
		return
	player.ClientCommand( "wellen_loadoutmenu" )
}
