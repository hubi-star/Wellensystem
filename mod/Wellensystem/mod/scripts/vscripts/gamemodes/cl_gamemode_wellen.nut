// Wellensystem - Client: Taste F1 oeffnet das Titan-Loadout-Menue
global function ClGamemodeWellen_Init

void function ClGamemodeWellen_Init()
{
	RegisterButtonPressedCallback( KEY_F1, WS_OnLoadoutKeyPressed )
}

void function WS_OnLoadoutKeyPressed( var button )
{
	entity player = GetLocalClientPlayer()
	if ( !IsValid( player ) )
		return
	player.ClientCommand( "wellen_loadoutmenu" )
}
