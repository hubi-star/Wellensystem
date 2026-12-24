// Wellensystem - Offline spielen (Server-Seite)
// "Offline spielen" im Hauptmenue setzt ws_offline auf 1. Northstar schaltet
// ns_auth_allow_insecure bei jedem Server-Start wieder aus, deshalb wird es hier
// (nach dem Reset, aber bevor sich der Spieler verbindet) wieder eingeschaltet.
global function WellenOffline_Init

void function WellenOffline_Init()
{
	if ( !GetConVarBool( "ws_offline" ) )
		return

	SetConVarBool( "ns_auth_allow_insecure", true )
	SetConVarBool( "ns_report_server_to_masterserver", false ) // nicht in die Serverliste
	print( "[Wellensystem] Offline-Modus: Anmeldung aus = " + GetConVarBool( "ns_auth_allow_insecure" ) )
}
