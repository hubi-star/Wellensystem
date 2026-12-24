// Wellensystem - Menue: Modi in die Kategorie "PvE" einsortieren (statt "Unbekannt")
global function WellenUI_Init

void function WellenUI_Init()
{
	NSSetModeCategory( "wellen", eModeMenuModeCategory.PVE )
	NSSetModeCategory( "wellen10", eModeMenuModeCategory.PVE )
	NSSetModeCategory( "dauerangriff", eModeMenuModeCategory.PVE )
	NSSetModeCategory( "titanansturm", eModeMenuModeCategory.PVE )
	NSSetModeCategory( "bossrush", eModeMenuModeCategory.PVE )
	NSSetModeCategory( "pilotenjagd", eModeMenuModeCategory.PVE )
	NSSetModeCategory( "einzelkaempfer", eModeMenuModeCategory.PVE )
	NSSetModeCategory( "allegegenalle", eModeMenuModeCategory.PVE )
	NSSetModeCategory( "alleaufdich", eModeMenuModeCategory.PVE )

	thread WS_OfflineOfferThink()
}

// ---------------------------------------------------------------------
// Offline spielen: Schlaegt die Anmeldung beim Northstar-Server fehl
// (kein Internet), wird statt der Fehlermeldung "Offline spielen" angeboten.
// ---------------------------------------------------------------------
void function WS_OfflineOfferThink()
{
	while ( true )
	{
		WaitFrame()

		// wieder online angemeldet -> Offline-Modus beenden
		if ( NSWasAuthSuccessful() && GetConVarBool( "ws_offline" ) )
			SetConVarBool( "ws_offline", false )

		if ( !WS_IsLocalAuthErrorOpen() )
			continue

		string reason = NSGetAuthFailReason()
		CloseAllDialogs()

		DialogData dialogData
		dialogData.header = "#WS_OFFLINE_TITLE"
		dialogData.message = Localize( "#WS_OFFLINE_TEXT" ) + "\n\n(" + reason + ")"
		AddDialogButton( dialogData, "#WS_OFFLINE_YES", WS_StartOffline )
		AddDialogButton( dialogData, "#CANCEL" )
		AddDialogFooter( dialogData, "#A_BUTTON_SELECT" )
		AddDialogFooter( dialogData, "#B_BUTTON_BACK" )
		OpenDialog( dialogData )
	}
}

// Ist gerade die Fehlermeldung von "Northstar starten" im Hauptmenue offen?
bool function WS_IsLocalAuthErrorOpen()
{
	if ( uiGlobal.activeMenu == null || !IsDialog( uiGlobal.activeMenu ) )
		return false
	if ( GetTopNonDialogMenu() != GetMenu( "MainMenu" ) )
		return false
	if ( NSIsAuthenticatingWithServer() || NSWasAuthSuccessful() )
		return false

	DialogData current = uiGlobal.menuData[ uiGlobal.activeMenu ].dialogData
	return current.header == "#ERROR" && current.message == NSGetAuthFailReason()
}

void function WS_StartOffline()
{
	SetConVarString( "communities_hostname", "" )
	SetConVarBool( "ws_offline", true ) // wird in _wellen_offline.nut ausgewertet
	if ( GetConVarString( "mp_gamemode" ) == "solo" )
		SetConVarString( "mp_gamemode", "tdm" )
	ClientCommand( "setplaylist tdm" )
	ClientCommand( "map mp_lobby" )
}
