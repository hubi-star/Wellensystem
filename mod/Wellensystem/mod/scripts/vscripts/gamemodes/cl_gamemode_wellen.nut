// Wellensystem - Client: Taste F1 oeffnet das Titan-Loadout-Menue, FFA-Anzeige
global function ClGamemodeWellen_Init

void function ClGamemodeWellen_Init()
{
	// Alle gegen Alle ist ein FFA-Modus (16 Teams): FFA-Punkteanzeige verwenden,
	// sonst stuerzt die normale Team-Anzeige ab (wie bei Northstars Gun Game / TFFA)
	if ( GAMETYPE == GAMEMODE_ALLEGEGENALLE )
		ClGameState_RegisterGameStateAsset( $"ui/gamestate_info_ffa.rpak" )

	RegisterButtonPressedCallback( KEY_F1, WS_OnLoadoutKeyPressed )
}

void function WS_OnLoadoutKeyPressed( var button )
{
	entity player = GetLocalClientPlayer()
	if ( !IsValid( player ) )
		return
	player.ClientCommand( "wellen_loadoutmenu" )
}
