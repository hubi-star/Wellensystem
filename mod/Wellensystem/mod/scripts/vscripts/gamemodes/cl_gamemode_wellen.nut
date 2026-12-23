// Wellensystem - Client: Taste F1 oeffnet das Titan-Loadout-Menue, FFA-Anzeige,
// Controller: Steuerkreuz rechts GEDRUECKT HALTEN (kurz tippen bleibt normal)
global function ClGamemodeWellen_Init

const float WS_PAD_HOLD_TIME = 0.5    // so lange halten, bis die Mod-Funktion ausloest
const float WS_PAD_REPEAT_TIME = 0.8  // weiter halten = alle 0.8 s ein Schritt

struct
{
	bool padHeld = false
	int padPressId = 0

	// Tastenkombinationen fuer die Boss-Frage (damit man nicht aus Versehen waehlt)
	bool ctrlHeld = false
	bool leftStickHeld = false
	bool rightStickHeld = false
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

	// Boss-Frage: Strg + J = Ja, Strg + N = Nein, Controller: beide Sticks druecken = Ja
	RegisterButtonPressedCallback( KEY_LCONTROL, WS_OnCtrlPressed )
	RegisterButtonReleasedCallback( KEY_LCONTROL, WS_OnCtrlReleased )
	RegisterButtonPressedCallback( KEY_RCONTROL, WS_OnCtrlPressed )
	RegisterButtonReleasedCallback( KEY_RCONTROL, WS_OnCtrlReleased )
	RegisterButtonPressedCallback( KEY_J, WS_OnKeyJ )
	RegisterButtonPressedCallback( KEY_N, WS_OnKeyN )
	RegisterButtonPressedCallback( BUTTON_STICK_LEFT, WS_OnLeftStickPressed )
	RegisterButtonReleasedCallback( BUTTON_STICK_LEFT, WS_OnLeftStickReleased )
	RegisterButtonPressedCallback( BUTTON_STICK_RIGHT, WS_OnRightStickPressed )
	RegisterButtonReleasedCallback( BUTTON_STICK_RIGHT, WS_OnRightStickReleased )
}

void function WS_SendBossAnswer( string cmd )
{
	entity player = GetLocalClientPlayer()
	if ( IsValid( player ) )
		player.ClientCommand( cmd )
}

void function WS_OnCtrlPressed( var button )
{
	file.ctrlHeld = true
}

void function WS_OnCtrlReleased( var button )
{
	file.ctrlHeld = false
}

void function WS_OnKeyJ( var button )
{
	if ( file.ctrlHeld )
		WS_SendBossAnswer( "wellen_boss_ja" )
}

void function WS_OnKeyN( var button )
{
	if ( file.ctrlHeld )
		WS_SendBossAnswer( "wellen_boss_nein" )
}

void function WS_OnLeftStickPressed( var button )
{
	file.leftStickHeld = true
	if ( file.rightStickHeld )
		WS_SendBossAnswer( "wellen_boss_ja" )
}

void function WS_OnLeftStickReleased( var button )
{
	file.leftStickHeld = false
}

void function WS_OnRightStickPressed( var button )
{
	file.rightStickHeld = true
	if ( file.leftStickHeld )
		WS_SendBossAnswer( "wellen_boss_ja" )
}

void function WS_OnRightStickReleased( var button )
{
	file.rightStickHeld = false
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
