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
}
