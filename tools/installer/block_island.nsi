; The Windows installer. tools/make_installer.py builds it, on Linux or Windows, and signs it.
;
; It installs for the Windows account that runs it, without administrator rights, so that a linked PC
; can bring itself up to date (see game/net/updates.gd). Islands, players and links live in
; %APPDATA%\KidsBlocks. Nothing here ever touches that folder.
;
; The game starts it with /UPDATE: no questions, only a bar, and then the game opens again.

Unicode true
SetCompressor /SOLID lzma
!include MUI2.nsh
!include LogicLib.nsh
!include FileFunc.nsh

!define NAME "Block Island"
!define EXE "BlockIsland.exe"
!define SETUP "BlockIslandSetup.exe"
!define CREDITS "Credits and licenses.txt"
!define UNINSTALL "Software\Microsoft\Windows\CurrentVersion\Uninstall\BlockIsland"
!define RULE "Block Island (home network)"

Name "${NAME}"
OutFile "${OUT}"
RequestExecutionLevel user
ManifestDPIAware true
InstallDir "$LOCALAPPDATA\Programs\Block Island"
InstallDirRegKey HKCU "Software\Block Island" "Folder"
VIProductVersion "1.0.0.${BUILD}"
VIAddVersionKey ProductName "${NAME}"
VIAddVersionKey FileDescription "${NAME}"
VIAddVersionKey FileVersion "${BUILD}"
VIAddVersionKey LegalCopyright ""

!define MUI_ICON "${GAME}/icon.ico"
!define MUI_UNICON "${GAME}/icon.ico"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${EXE}"
!define MUI_CUSTOMFUNCTION_GUIINIT onWindow

!define MUI_PAGE_CUSTOMFUNCTION_PRE skipInUpdate
!insertmacro MUI_PAGE_DIRECTORY
!define MUI_PAGE_CUSTOMFUNCTION_PRE skipInUpdate
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES
!define MUI_PAGE_CUSTOMFUNCTION_PRE skipInUpdate
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "Spanish"

LangString GameName ${LANG_ENGLISH} "The game"
LangString GameName ${LANG_SPANISH} "El juego"
LangString DesktopName ${LANG_ENGLISH} "Picture on the desktop"
LangString DesktopName ${LANG_SPANISH} "Icono en el escritorio"
LangString FirewallName ${LANG_ENGLISH} "Let the PCs at home see each other"
LangString FirewallName ${LANG_SPANISH} "Que los PC de casa se vean entre sí"
LangString FirewallText ${LANG_ENGLISH} "Allows the game in the Windows firewall, only for private networks and only for PCs on the same network. Windows asks for an administrator."
LangString FirewallText ${LANG_SPANISH} "Permite el juego en el firewall de Windows, solo en redes privadas y solo para los PC de la misma red. Windows pide un administrador."
LangString StillOpen ${LANG_ENGLISH} "Block Island is open. Close the game and click Retry."
LangString StillOpen ${LANG_SPANISH} "Block Island está abierto. Cierra el juego y pulsa Reintentar."
LangString NotCopied ${LANG_ENGLISH} "The game could not be written to this folder. The version from before is still there."
LangString NotCopied ${LANG_SPANISH} "No se pudo guardar el juego en esta carpeta. La versión de antes sigue ahí."
LangString Kept ${LANG_ENGLISH} "The game is gone. The islands and players are still in this folder, in case you install it again:"
LangString Kept ${LANG_SPANISH} "El juego se ha quitado. Las islas y los jugadores siguen en esta carpeta, por si lo instalas otra vez:"

Var Update  ; "1" when the game started this

Function .onInit
  StrCpy $Update "0"
  ${GetParameters} $0
  ClearErrors
  ${GetOptions} $0 "/UPDATE" $1
  ${IfNot} ${Errors}
    StrCpy $Update "1"
    SetAutoClose true
    ReadEnvStr $1 "BLOCK_ISLAND_FOLDER"
    ${If} $1 != ""
      StrCpy $INSTDIR $1
    ${EndIf}
  ${EndIf}
FunctionEnd

Function onWindow
  ${If} $Update == "1"
    BringToFront
  ${EndIf}
FunctionEnd

Function skipInUpdate
  ${If} $Update == "1"
    Abort
  ${EndIf}
FunctionEnd

; Windows does not let anybody write to a program that is running.
Function waitForGame
  StrCpy $0 0
  ${Do}
    ${IfNot} ${FileExists} "$INSTDIR\${EXE}"
      ${Break}
    ${EndIf}
    ClearErrors
    FileOpen $1 "$INSTDIR\${EXE}" a
    ${IfNot} ${Errors}
      FileClose $1
      ${Break}
    ${EndIf}
    Sleep 500
    IntOp $0 $0 + 1
    ${If} $0 > 60
    ${OrIf} $Update == "0"
    ${AndIf} $0 > 4
      ${If} $Update == "1"
        Quit  ; the game tries again at its next start
      ${EndIf}
      MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "$(StillOpen)" /SD IDCANCEL IDRETRY again
      Abort
      again:
      StrCpy $0 0
    ${EndIf}
  ${Loop}
FunctionEnd

Section "$(GameName)" SecGame
  SectionIn RO
  Call waitForGame
  SetOutPath "$INSTDIR"
  ; First all of it under another name, then swap: a full disk or a power cut leaves the old game working.
  ClearErrors
  File "/oname=BlockIsland.new" "${PROGRAM}"
  ${IfNot} ${Errors}
    Delete "$INSTDIR\${EXE}"
    Rename "$INSTDIR\BlockIsland.new" "$INSTDIR\${EXE}"
  ${EndIf}
  ${If} ${Errors}
    Delete "$INSTDIR\BlockIsland.new"
    MessageBox MB_OK|MB_ICONSTOP "$(NotCopied)" /SD IDOK
    Abort
  ${EndIf}
  ; The game gives this very file to the linked PCs.
  ${If} $EXEPATH != "$INSTDIR\${SETUP}"
    CopyFiles /SILENT "$EXEPATH" "$INSTDIR\${SETUP}"
  ${EndIf}
  ; "try": a text that cannot be written must not stop an update.
  SetOverwrite try
  File "/oname=${CREDITS}" "${NOTICES}"
  SetOverwrite on
  CreateDirectory "$SMPROGRAMS"
  CreateShortcut "$SMPROGRAMS\${NAME}.lnk" "$INSTDIR\${EXE}"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  WriteRegStr HKCU "Software\Block Island" "Folder" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayName" "${NAME}"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayVersion" "${BUILD}"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayIcon" "$INSTDIR\${EXE}"
  WriteRegStr HKCU "${UNINSTALL}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNINSTALL}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNINSTALL}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL}" "NoRepair" 1
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  WriteRegDWORD HKCU "${UNINSTALL}" "EstimatedSize" $0
SectionEnd

; An update leaves these two as they are.
Section "$(DesktopName)" SecDesktop
  ${If} $Update == "0"
    CreateShortcut "$DESKTOP\${NAME}.lnk" "$INSTDIR\${EXE}"
  ${EndIf}
SectionEnd

Section "$(FirewallName)" SecFirewall
  ${If} $Update == "0"
  ${AndIfNot} ${Silent}
    ExecShellWait "runas" "$SYSDIR\netsh.exe" 'advfirewall firewall add rule name="${RULE}" dir=in action=allow profile=private remoteip=localsubnet program="$INSTDIR\${EXE}"' SW_HIDE
  ${EndIf}
SectionEnd

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SecFirewall} "$(FirewallText)"
!insertmacro MUI_FUNCTION_DESCRIPTION_END

Function .onInstSuccess
  ${If} $Update == "1"
    Exec '"$INSTDIR\${EXE}"'
  ${EndIf}
FunctionEnd

; The version from before still works, so open that one.
Function .onInstFailed
  ${If} $Update == "1"
  ${AndIf} ${FileExists} "$INSTDIR\${EXE}"
    Exec '"$INSTDIR\${EXE}"'
  ${EndIf}
FunctionEnd

Section "Uninstall"
  ClearErrors
  Delete "$INSTDIR\${EXE}"
  ${If} ${Errors}
    MessageBox MB_OK|MB_ICONEXCLAMATION "$(StillOpen)" /SD IDOK
    Abort
  ${EndIf}
  Delete "$INSTDIR\${SETUP}"
  Delete "$INSTDIR\${CREDITS}"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"  ; only if nothing else is in it
  Delete "$SMPROGRAMS\${NAME}.lnk"
  Delete "$DESKTOP\${NAME}.lnk"
  DeleteRegKey HKCU "${UNINSTALL}"
  DeleteRegKey HKCU "Software\Block Island"
  MessageBox MB_OK "$(Kept)$\n$APPDATA\KidsBlocks" /SD IDOK
SectionEnd
