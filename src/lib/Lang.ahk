; Taskbar Pull - user interface text in English and French.
; Language "auto" follows the Windows display language (French for any fr-* language).

global Strings := Map()

LangCode() {
    if (IsObject(S) && S.HasOwnProp("Language") && (S.Language = "en" || S.Language = "fr"))
        return S.Language
    return (DllCall("GetUserDefaultUILanguage", "ushort") & 0x3FF) = 0x0C ? "fr" : "en"
}

; T("key", args*) returns the text in the current language, with {1}, {2}... filled in
T(key, args*) {
    if !Strings.Count
        LangInit()
    if !Strings.Has(key)
        return key
    s := Strings[key][LangCode() = "fr" ? 2 : 1]
    for i, a in args
        s := StrReplace(s, "{" i "}", a)
    return s
}

LangInit() {
    L(k, en, fr) => Strings[k] := [en, fr]
    ; ---- first run
    L("fr.title", "Welcome to Taskbar Pull", "Bienvenue dans Taskbar Pull")
    L("fr.intro", "Click a window's button on the taskbar of any screen, and the window comes to that screen, whether it is minimized, maximized or behind other windows, even from the thumbnails of a grouped button."
        , "Cliquez sur le bouton d'une fenêtre dans la barre des tâches de n'importe quel écran : la fenêtre vient sur cet écran, qu'elle soit réduite, agrandie ou derrière d'autres fenêtres, même depuis les miniatures d'un bouton groupé.")
    L("fr.choose", "Choose how it works", "Choisissez son fonctionnement")
    L("fr.note", "Nothing changes until you select Start. You can change these choices at any time from the Taskbar Pull icon in the notification area."
        , "Rien ne change tant que vous n'avez pas choisi Démarrer. Vous pourrez modifier ces choix à tout moment depuis l'icône de Taskbar Pull dans la zone de notification.")
    L("fr.start", "&Start", "&Démarrer")
    L("fr.cancel", "Cancel", "Annuler")
    ; ---- options (first run and settings)
    L("opt.alt", "Alt+&click", "Alt+&clic")
    L("opt.alt.d", "Hold Alt and click a window's taskbar button to bring the window to that screen."
        , "Maintenez Alt et cliquez sur le bouton d'une fenêtre dans la barre des tâches pour l'amener sur cet écran.")
    L("opt.plain", "&Plain click", "Clic &simple")
    L("opt.plain.d", "Click or tap a taskbar button to bring the window to that screen."
        , "Cliquez ou appuyez sur un bouton de la barre des tâches pour afficher la fenêtre sur cet écran.")
    L("opt.all", "On e&very screen, including screens connected later", "Sur t&ous les écrans, y compris ceux branchés plus tard")
    L("opt.chosen", "&Only on these screens", "&Uniquement sur ces écrans")
    L("opt.startup", "Start with &Windows", "Lancer au démarrage de &Windows")
    L("opt.startup.d", "Taskbar Pull starts when you sign in to Windows.", "Taskbar Pull démarre à l'ouverture de votre session Windows.")
    L("opt.startup.admin", "Admin mode starts Taskbar Pull when you sign in.", "Le mode administrateur démarre Taskbar Pull à l'ouverture de session.")
    L("opt.enabled", "&Enabled", "&Activé")
    L("opt.enabled.d", "When it is off, taskbar clicks work the usual Windows way."
        , "Désactivé, les clics dans la barre des tâches fonctionnent comme d'habitude dans Windows.")
    L("opt.logging", "&Keep a log", "Te&nir un journal")
    L("opt.logging.d", "Saves a daily activity file on this PC to help solve problems. Files older than {1} days are removed."
        , "Enregistre chaque jour un fichier d'activité sur ce PC pour aider à résoudre les problèmes. Les fichiers de plus de {1} jours sont supprimés.")
    L("opt.arm", "Wait &time", "&Temps d'attente")
    L("opt.arm.d", "How long a taskbar click waits for the window to open or for you to pick a thumbnail."
        , "Durée pendant laquelle un clic dans la barre des tâches attend que la fenêtre s'ouvre ou que vous choisissiez une miniature.")
    L("opt.seconds", "{1} seconds", "{1} secondes")
    L("opt.lang", "&Language", "&Langue")
    L("opt.lang.d", "The language of Taskbar Pull's windows and menu.", "La langue des fenêtres et du menu de Taskbar Pull.")
    L("opt.lang.auto", "Automatic (Windows language)", "Automatique (langue de Windows)")
    ; ---- screens in plain words
    L("scr.main", "Main screen", "Écran principal")
    L("scr.left", "Left of the main screen", "À gauche de l'écran principal")
    L("scr.right", "Right of the main screen", "À droite de l'écran principal")
    L("scr.above", "Above the main screen", "Au-dessus de l'écran principal")
    L("scr.below", "Below the main screen", "Sous l'écran principal")
    L("scr.left2", "Further left", "Plus à gauche")
    L("scr.right2", "Further right", "Plus à droite")
    L("scr.above2", "Further up", "Plus haut")
    L("scr.below2", "Further down", "Plus bas")
    L("scr.scale", "{1}% scaling", "mise à l'échelle {1} %")
    L("scr.off", "Not connected", "Non branché")
    L("scr.n", "Screen {1}", "Écran {1}")
    ; ---- settings window
    L("set.title", "Taskbar Pull settings", "Paramètres de Taskbar Pull")
    L("set.head", "Settings", "Paramètres")
    L("set.tabs", "&General|Game g&uard|A&dvanced", "&Général|Protection des &jeux|A&vancé")
    L("set.clicks", "Taskbar clicks", "Clics dans la barre des tâches")
    L("set.guard.intro", "Taskbar Pull never sends a keystroke to a full-screen window or to the games below."
        , "Taskbar Pull n'envoie jamais de frappe de touche à une fenêtre en plein écran ni aux jeux ci-dessous.")
    L("set.guard.why", "After an Alt+click, it sends one invisible keystroke so that letting go of Alt doesn't open the window's menu. Games never receive it."
        , "Après un Alt+clic, il envoie une frappe invisible pour que relâcher Alt n'ouvre pas le menu de la fenêtre. Les jeux ne la reçoivent jamais.")
    L("set.guard.exes", "Game p&rograms", "&Programmes de jeux")
    L("set.guard.exes.d", "One program name per line, for example game.exe.", "Un nom de programme par ligne, par exemple jeu.exe.")
    L("set.guard.paths", "Game &folders", "&Dossiers de jeux")
    L("set.guard.paths.d", "One folder per line. Every program inside these folders counts as a game."
        , "Un dossier par ligne. Tout programme situé dans ces dossiers compte comme un jeu.")
    L("set.guard.reset", "Re&set to defaults", "&Rétablir les valeurs par défaut")
    L("set.admin", "Ad&min mode", "Mode ad&ministrateur")
    L("set.admin.d", "Also moves windows of apps that run as administrator. Windows asks for your permission, then Taskbar Pull starts with administrator rights when you sign in."
        , "Déplace aussi les fenêtres des applications lancées en administrateur. Windows vous demande l'autorisation, puis Taskbar Pull démarre avec les droits administrateur à l'ouverture de session.")
    L("set.admin.store", "Admin mode isn't available in the Microsoft Store version.", "Le mode administrateur n'est pas disponible dans la version Microsoft Store.")
    L("set.startup.store", "Windows manages this setting for apps from the Microsoft Store.", "Windows gère ce réglage pour les applications du Microsoft Store.")
    L("set.startup.open", "Open startup sett&ings", "Ouvrir les paramètr&es de démarrage")
    L("set.ok", "OK", "OK")
    L("set.cancel", "Cancel", "Annuler")
    L("set.apply", "&Apply", "Appli&quer")
    L("set.logs", "Ope&n log folder", "Ouvr&ir le dossier du journal")
    L("set.admin.failed", "Admin mode could not be turned on: {1}", "Impossible d'activer le mode administrateur : {1}")
    L("set.admin.offfailed", "Admin mode could not be turned off: {1}", "Impossible de désactiver le mode administrateur : {1}")
    L("set.admin.cancelled", "the permission request was cancelled.", "la demande d'autorisation a été annulée.")
    L("set.admin.error", "Windows could not set it up. The log has the details.", "Windows n'a pas pu le mettre en place. Le journal contient les détails.")
    L("set.store.disabledbyuser", "Start with Windows is turned off in Windows Settings. You can turn it on in Settings > Apps > Startup."
        , "Le lancement au démarrage est désactivé dans les Paramètres de Windows. Vous pouvez l'activer dans Paramètres > Applications > Démarrage.")
    ; ---- tray
    L("tray.enabled", "&Enabled", "&Activé")
    L("tray.settings", "&Settings…", "&Paramètres…")
    L("tray.logs", "Open &log folder", "Ouvrir le dossier du &journal")
    L("tray.about", "&About", "À &propos")
    L("tray.exit", "E&xit", "&Quitter")
    L("tip.on", "Taskbar Pull: on`n{1}", "Taskbar Pull : activé`n{1}")
    L("tip.off", "Taskbar Pull: off", "Taskbar Pull : désactivé")
    L("tip.alt", "Alt+click", "Alt+clic")
    L("tip.plain.all", "click on every screen", "clic sur tous les écrans")
    L("tip.plain.some", "click on {1}", "clic sur {1}")
    L("tip.admin", "admin mode", "mode administrateur")
    ; ---- about
    L("about.title", "About Taskbar Pull", "À propos de Taskbar Pull")
    L("about.version", "Version {1}", "Version {1}")
    L("about.store", " (Microsoft Store)", " (Microsoft Store)")
    L("about.desc", "Brings a window to the screen whose taskbar you click.", "Amène une fenêtre sur l'écran dont vous cliquez la barre des tâches.")
    L("about.licence", "Free and open source, under the MIT licence.", "Libre et gratuit, sous licence MIT.")
    L("about.ok", "OK", "OK")
    ; ---- switches
    L("ui.on", "On", "Activé")
    L("ui.off", "Off", "Désactivé")
    ; ---- messages
    L("msg.running", "Taskbar Pull is already running. Its settings are open.", "Taskbar Pull est déjà lancé. Ses paramètres sont ouverts.")
}
