/// What Apple's background services do, in words a user would use. Keyed by executable name.
enum SystemServices {
    struct Entry: Equatable {
        /// Replaces the process name, at most 22 characters, sentence case: "Spotlight index".
        var title: String
        /// What it does, at most 60 characters, no full stop: "Indexing file contents for search".
        var purpose: String
        /// What usually lies behind a high load, at most 70 characters. Mostly reasoned from the service's task, not measured.
        var trigger: String?
    }

    static let table: [String: Entry] = [
        // MARK: Core system
        "kernel_task": Entry(
            title: "macOS kernel",
            purpose: "Core of macOS, including drivers and network drives",
            trigger: "Disk, network or device activity; may also hold back a hot Mac"),
        "launchd": Entry(
            title: "Service starter",
            purpose: "Starts and supervises all other background services",
            trigger: "A service that keeps crashing and restarting"),
        "runningboardd": Entry(
            title: "App lifecycle",
            purpose: "Tracks which apps may run, sleep or be closed",
            trigger: "Many apps or helpers starting and quitting"),
        "UserEventAgent": Entry(
            title: "System event handler",
            purpose: "Reacts to system events and starts the matching service",
            trigger: nil),
        "notifyd": Entry(
            title: "System signals",
            purpose: "Passes short status signals between apps and services",
            trigger: "An app or service sending very many signals"),
        "distnoted": Entry(
            title: "App-to-app signals",
            purpose: "Passes notices between running apps",
            trigger: "An app sending or receiving very many notices"),
        "cfprefsd": Entry(
            title: "Settings storage",
            purpose: "Reads and saves the settings of apps and macOS",
            trigger: "An app that reads or writes its settings constantly"),
        "configd": Entry(
            title: "Network settings",
            purpose: "Keeps track of network and system configuration",
            trigger: "Switching networks or connecting a VPN"),
        "powerd": Entry(
            title: "Power management",
            purpose: "Manages sleep, wake and energy settings",
            trigger: nil),
        "thermalmonitord": Entry(
            title: "Temperature monitor",
            purpose: "Watches how warm the Mac gets",
            trigger: nil),
        "sysmond": Entry(
            title: "Activity data",
            purpose: "Supplies process figures to monitoring tools",
            trigger: "Activity Monitor or a similar tool is open"),
        "containermanagerd": Entry(
            title: "App data folders",
            purpose: "Creates and manages the private folders of apps",
            trigger: "Installing, updating or removing apps"),
        "containermanagerd_system": Entry(
            title: "System data folders",
            purpose: "Creates and manages private folders of system services",
            trigger: nil),
        "timed": Entry(
            title: "Clock sync",
            purpose: "Keeps the clock accurate using time servers",
            trigger: nil),
        "clocksyncd": Entry(
            title: "Precision clock",
            purpose: "Manages precise timing sources for apps and devices",
            trigger: nil),
        "dasd": Entry(
            title: "Background scheduler",
            purpose: "Decides when background jobs may run",
            trigger: "Many postponed jobs, often while the Mac is idle and charging"),
        "coreservicesd": Entry(
            title: "Core services",
            purpose: "Provides basic file and app services to macOS",
            trigger: nil),
        "backgroundtaskmanagementd": Entry(
            title: "Login items",
            purpose: "Keeps track of login items and background helpers",
            trigger: "Apps adding or changing background items"),
        "filecoordinationd": Entry(
            title: "File coordination",
            purpose: "Keeps apps from changing the same file at once",
            trigger: "Many synced or shared documents changing"),
        "revisiond": Entry(
            title: "Document versions",
            purpose: "Stores earlier versions of documents",
            trigger: "Saving large documents that keep versions"),
        "useractivityd": Entry(
            title: "Handoff and clipboard",
            purpose: "Hands activities and the clipboard to nearby devices",
            trigger: "Copying large items between your devices"),
        "pboard": Entry(
            title: "Clipboard",
            purpose: "Holds what you copy and paste",
            trigger: "Copying large images or files"),
        "talagentd": Entry(
            title: "Window restore",
            purpose: "Saves and restores the windows of apps",
            trigger: "Quitting or reopening apps with many windows"),
        "pkd": Entry(
            title: "App extensions",
            purpose: "Finds and manages extensions that come with apps",
            trigger: "Installing or updating apps"),
        "linkd": Entry(
            title: "App actions",
            purpose: "Collects actions apps offer to Siri and Shortcuts",
            trigger: "Installing or updating apps"),

        // MARK: Display and graphics
        "WindowServer": Entry(
            title: "Screen drawing",
            purpose: "Draws all windows, effects and displays",
            trigger: "Many windows, animations, video or high-resolution displays"),
        "Dock": Entry(
            title: "Dock",
            purpose: "Shows the Dock and Mission Control",
            trigger: "Window overviews, animations or changing app icons"),
        "WindowManager": Entry(
            title: "Stage Manager",
            purpose: "Arranges windows, including Stage Manager and tiling",
            trigger: "Moving, tiling or grouping windows"),
        "loginwindow": Entry(
            title: "Login session",
            purpose: "Handles login, logout and the lock screen",
            trigger: nil),
        "ControlCenter": Entry(
            title: "Control Center",
            purpose: "Shows Control Center and its menu bar items",
            trigger: nil),
        "SystemUIServer": Entry(
            title: "Menu bar extras",
            purpose: "Shows some status icons in the menu bar",
            trigger: nil),
        "MenuBarAgent": Entry(
            title: "Menu bar",
            purpose: "Provides functions of the menu bar",
            trigger: nil),
        "MTLCompilerService": Entry(
            title: "Graphics compiler",
            purpose: "Prepares graphics code for the graphics chip",
            trigger: "First start of a game or graphics app, or after an update"),
        "MTLAssetUpgraderD": Entry(
            title: "Graphics code update",
            purpose: "Rebuilds saved graphics code for this Mac",
            trigger: "Usually after a macOS update"),
        "corebrightnessd": Entry(
            title: "Screen brightness",
            purpose: "Manages Night Shift and screen brightness",
            trigger: nil),
        "WallpaperAgent": Entry(
            title: "Wallpaper",
            purpose: "Shows the desktop picture",
            trigger: "Moving or changing wallpapers"),
        "WallpaperAerialsExtension": Entry(
            title: "Aerial wallpaper",
            purpose: "Provides the moving landscape wallpapers",
            trigger: "Playing or downloading an aerial wallpaper"),
        "WallpaperMacintoshExtension": Entry(
            title: "Macintosh wallpaper",
            purpose: "Provides the animated Macintosh wallpaper",
            trigger: "The animation is playing on the desktop or lock screen"),
        "legacyScreenSaver": Entry(
            title: "Screen saver",
            purpose: "Runs older or third-party screen savers",
            trigger: "A screen saver with demanding graphics"),
        "UIKitSystem": Entry(
            title: "iPad app support",
            purpose: "Supports iPhone and iPad style apps on the Mac",
            trigger: "Running iPad apps or apps built like them"),
        "ViewBridgeAuxiliary": Entry(
            title: "Embedded windows",
            purpose: "Shows parts of one app inside another",
            trigger: nil),
        "CGPDFService": Entry(
            title: "PDF processing",
            purpose: "Handles PDF content in a separate process",
            trigger: "Opening or previewing PDF files"),
        "ImageIOXPCService": Entry(
            title: "Image decoding",
            purpose: "Reads image files in a separate process",
            trigger: "Opening or previewing many images"),
        "universalaccessd": Entry(
            title: "Accessibility",
            purpose: "Provides accessibility functions such as zoom",
            trigger: "Accessibility features in use"),
        "AXVisualSupportAgent": Entry(
            title: "Accessibility visuals",
            purpose: "Supports visual accessibility features",
            trigger: "Visual accessibility features in use"),

        // MARK: Search
        "mds": Entry(
            title: "Spotlight",
            purpose: "Coordinates the search index of your disks",
            trigger: "Many new or changed files, or a newly connected disk"),
        "mds_stores": Entry(
            title: "Spotlight index",
            purpose: "Stores and updates the file search index",
            trigger: "Many new or changed files, or after a macOS update"),
        "mdworker": Entry(
            title: "Spotlight reader",
            purpose: "Reads files so that they can be searched",
            trigger: "Many new or changed files"),
        "mdworker_shared": Entry(
            title: "Spotlight reader",
            purpose: "Reads files so that they can be searched",
            trigger: "Many new or changed files"),
        "mdbulkimport": Entry(
            title: "Spotlight reader",
            purpose: "Adds many files to the search index at once",
            trigger: "Many new or changed files, or an index rebuild"),
        "corespotlightd": Entry(
            title: "App content index",
            purpose: "Makes content from apps searchable",
            trigger: "Mail, messages, notes or other app content changing"),
        "managedcorespotlightd": Entry(
            title: "App content index",
            purpose: "Makes content from apps searchable",
            trigger: "App content changing"),
        "spotlightknowledged": Entry(
            title: "Spotlight knowledge",
            purpose: "Analyzes content to improve search",
            trigger: "New content, often processed while the Mac is idle"),
        "spotlightknowledged.updater": Entry(
            title: "Spotlight knowledge",
            purpose: "Updates the analyzed content used for search",
            trigger: "New content, often processed while the Mac is idle"),
        "spotlightknowledged.importer": Entry(
            title: "Spotlight knowledge",
            purpose: "Reads documents to improve search",
            trigger: "New documents, often processed while the Mac is idle"),
        "hybridsearchd": Entry(
            title: "On-device search",
            purpose: "Powers search in your content on this Mac",
            trigger: nil),
        "filederivatived": Entry(
            title: "Text extraction",
            purpose: "Extracts text from files for search and intelligence",
            trigger: "Many new or changed documents"),
        "Spotlight": Entry(
            title: "Spotlight search",
            purpose: "Shows the search window and its results",
            trigger: "Typing a search"),
        "parsecd": Entry(
            title: "Search suggestions",
            purpose: "Fetches Siri and Spotlight suggestions",
            trigger: nil),
        "CSExattrCryptoService": Entry(
            title: "Spotlight privacy",
            purpose: "Protects private file details used for search",
            trigger: nil),
        "textunderstandingd": Entry(
            title: "Text understanding",
            purpose: "Analyzes the text of documents",
            trigger: "New documents or messages"),

        // MARK: Apps, icons, previews
        "lsd": Entry(
            title: "App registry",
            purpose: "Knows which apps exist and which files they open",
            trigger: "Installing or updating apps, or a disk with many apps"),
        "launchservicesd": Entry(
            title: "Running apps list",
            purpose: "Keeps track of the apps that are running",
            trigger: "Apps starting and quitting"),
        "iconservicesagent": Entry(
            title: "App icons",
            purpose: "Creates icons for apps and files",
            trigger: "Folders with many different icons, or newly installed apps"),
        "iconservicesd": Entry(
            title: "App icons",
            purpose: "Stores icons so that they show up quickly",
            trigger: "Newly installed or updated apps"),
        "com.apple.quicklook.ThumbnailsAgent": Entry(
            title: "File thumbnails",
            purpose: "Creates small previews of files",
            trigger: "Folders with many images, videos or documents"),
        "QuickLookUIService": Entry(
            title: "Quick Look",
            purpose: "Shows file previews in the Finder and other apps",
            trigger: "Previewing large files"),
        "QuickLookSatellite": Entry(
            title: "Quick Look",
            purpose: "Creates file previews in a separate process",
            trigger: "Previewing large or many files"),
        "com.apple.appkit.xpc.openAndSavePanelService": Entry(
            title: "Open and save dialogs",
            purpose: "Shows the windows for opening and saving files",
            trigger: "Large folders or slow network drives in the dialog"),
        "CoreServicesUIAgent": Entry(
            title: "System dialogs",
            purpose: "Shows system messages such as warnings on opening files",
            trigger: "Opening newly downloaded apps"),
        "fontd": Entry(
            title: "Fonts",
            purpose: "Makes installed fonts available to apps",
            trigger: "Many fonts, or installing and removing fonts"),
        "AppleSpell": Entry(
            title: "Spelling check",
            purpose: "Checks spelling and grammar as you write",
            trigger: "Writing or opening long texts"),
        "CursorUIViewService": Entry(
            title: "Text cursor hints",
            purpose: "Shows small hints next to the text cursor",
            trigger: "Switching keyboard layouts or dictating"),
        "CharacterPalette": Entry(
            title: "Emoji and symbols",
            purpose: "Shows the emoji and symbol picker",
            trigger: nil),
        "siriactionsd": Entry(
            title: "Shortcuts",
            purpose: "Runs and syncs your shortcuts",
            trigger: "A shortcut or automation is running"),
        "chronod": Entry(
            title: "Widgets",
            purpose: "Updates widgets on the desktop and elsewhere",
            trigger: "Many widgets refreshing"),
        "replicatord": Entry(
            title: "Remote widgets",
            purpose: "Syncs widgets and data from your other devices",
            trigger: nil),
        "liveactivitiesd": Entry(
            title: "Live Activities",
            purpose: "Keeps live status displays up to date",
            trigger: nil),

        // MARK: iCloud and sync
        "cloudd": Entry(
            title: "iCloud sync",
            purpose: "Syncs app data with iCloud",
            trigger: "Many changes in apps that use iCloud, such as Photos or Notes"),
        "bird": Entry(
            title: "iCloud Drive",
            purpose: "Syncs files with iCloud Drive",
            trigger: "Many new or changed files in iCloud Drive"),
        "fileproviderd": Entry(
            title: "Cloud storage",
            purpose: "Connects cloud storage such as iCloud Drive to the Finder",
            trigger: "Uploading, downloading or checking many cloud files"),
        "com.apple.CloudDocs.iCloudDriveFileProvider": Entry(
            title: "iCloud Drive",
            purpose: "Connects iCloud Drive to the Finder",
            trigger: "Uploading, downloading or checking many files"),
        "FPCKService": Entry(
            title: "Cloud storage check",
            purpose: "Checks the state of cloud storage folders",
            trigger: nil),
        "ContainerMetadataExtractor": Entry(
            title: "iCloud app folders",
            purpose: "Reads details about app folders in iCloud Drive",
            trigger: nil),
        "nsurlsessiond": Entry(
            title: "Background transfers",
            purpose: "Downloads and uploads files for apps in the background",
            trigger: "Large downloads or uploads by an app or by macOS"),
        "syncdefaultsd": Entry(
            title: "Settings sync",
            purpose: "Syncs small app settings through iCloud",
            trigger: nil),
        "icloudmailagent": Entry(
            title: "iCloud Mail features",
            purpose: "Supports iCloud Mail, including sorting messages",
            trigger: nil),

        // MARK: Accounts
        "accountsd": Entry(
            title: "Internet accounts",
            purpose: "Manages your iCloud, mail and other accounts",
            trigger: "Signing in, or an account that has problems signing in"),
        "akd": Entry(
            title: "Apple Account sign-in",
            purpose: "Handles sign-in with your Apple Account",
            trigger: "Signing in, or repeated sign-in attempts"),
        "amsaccountsd": Entry(
            title: "Store account",
            purpose: "Manages the account for Apple's stores and media",
            trigger: nil),
        "familycircled": Entry(
            title: "Family Sharing",
            purpose: "Manages Family Sharing",
            trigger: nil),
        "opendirectoryd": Entry(
            title: "Users and directory",
            purpose: "Looks up users, groups and passwords",
            trigger: "Many lookups, or a slow company or school directory"),
        "identityservicesd": Entry(
            title: "iMessage and FaceTime",
            purpose: "Links your devices for messages, calls and Handoff",
            trigger: nil),

        // MARK: Photos and media analysis
        "photolibraryd": Entry(
            title: "Photos library",
            purpose: "Manages the photo library",
            trigger: "Importing, editing or syncing many photos"),
        "photoanalysisd": Entry(
            title: "Photo analysis",
            purpose: "Finds people, scenes and memories in your photos",
            trigger: "New photos, usually while the Mac is idle"),
        "mediaanalysisd": Entry(
            title: "Media analysis",
            purpose: "Analyzes photos and videos for text, objects and people",
            trigger: "Many new photos or videos, or after a macOS update"),
        "cloudphotod": Entry(
            title: "iCloud Photos",
            purpose: "Syncs your photos and videos with iCloud",
            trigger: "Many new or edited photos and videos"),
        "com.apple.photos.ImageConversionService": Entry(
            title: "Photo conversion",
            purpose: "Converts photos to another format",
            trigger: "Importing, sharing or exporting photos"),
        "com.apple.photos.VideoConversionService": Entry(
            title: "Video conversion",
            purpose: "Converts videos to another format",
            trigger: "Importing, sharing or exporting videos"),

        // MARK: Intelligence, Siri and suggestions
        "TGOnDeviceInferenceProviderService": Entry(
            title: "Apple Intelligence",
            purpose: "Runs Apple's language model on this Mac",
            trigger: "Writing tools, summaries or an app using Apple's model"),
        "GenerativeExperiencesSafetyInferenceProvider": Entry(
            title: "Intelligence safety",
            purpose: "Checks Apple Intelligence content for safety",
            trigger: "Apple Intelligence features in use"),
        "privatecloudcomputed": Entry(
            title: "Private Cloud Compute",
            purpose: "Sends encrypted requests to Apple Intelligence servers",
            trigger: "Apple Intelligence features in use"),
        "modelmanagerd": Entry(
            title: "Model manager",
            purpose: "Loads and runs AI models on this Mac",
            trigger: "Apple Intelligence or apps using Apple's models"),
        "modelcatalogd": Entry(
            title: "Model storage",
            purpose: "Manages the AI models stored on this Mac",
            trigger: "Downloading or updating AI models"),
        "generativeexperiencesd": Entry(
            title: "Writing and summaries",
            purpose: "Powers summaries and writing help",
            trigger: "Summaries or writing tools in use"),
        "textcomposerd": Entry(
            title: "Writing tools",
            purpose: "Powers writing help on this Mac",
            trigger: "Writing tools in use"),
        "naturallanguaged": Entry(
            title: "Text correction",
            purpose: "Checks and improves text for apps",
            trigger: nil),
        "imageplaygroundd": Entry(
            title: "Image Playground",
            purpose: "Creates images and prepares what is needed for them",
            trigger: "Creating images"),
        "intelligenceplatformd": Entry(
            title: "Personal knowledge",
            purpose: "Builds an on-device overview of your content",
            trigger: "New content, often processed while the Mac is idle"),
        "knowledgeconstructiond": Entry(
            title: "Personal knowledge",
            purpose: "Analyzes content for an on-device overview",
            trigger: "New content, often processed while the Mac is idle"),
        "IntelligencePlatformComputeService": Entry(
            title: "Personal knowledge",
            purpose: "Processes data for an on-device overview of your content",
            trigger: nil),
        "intelligencetasksd": Entry(
            title: "Intelligence upkeep",
            purpose: "Runs background jobs for Apple Intelligence data",
            trigger: nil),
        "aned": Entry(
            title: "Neural Engine",
            purpose: "Manages the chip that runs AI models",
            trigger: "Apps or macOS features using AI models"),
        "ANECompilerService": Entry(
            title: "Neural Engine setup",
            purpose: "Prepares AI models for the Neural Engine",
            trigger: "First use of a model, or after an update"),
        "mlhostd": Entry(
            title: "Learning tasks",
            purpose: "Runs background machine learning jobs",
            trigger: nil),
        "triald": Entry(
            title: "Feature trials",
            purpose: "Downloads feature settings and models from Apple",
            trigger: "New settings or models being downloaded"),
        "triald_system": Entry(
            title: "Feature trials",
            purpose: "Downloads feature settings and models from Apple",
            trigger: "New settings or models being downloaded"),
        "Siri": Entry(
            title: "Siri",
            purpose: "Shows Siri and its answers",
            trigger: "Using Siri"),
        "assistantd": Entry(
            title: "Siri requests",
            purpose: "Handles requests to Siri",
            trigger: "Using Siri or dictation"),
        "assistant_service": Entry(
            title: "Siri actions",
            purpose: "Carries out actions for Siri",
            trigger: "Using Siri"),
        "siriknowledged": Entry(
            title: "Siri knowledge",
            purpose: "Gathers names and terms that Siri should know",
            trigger: "Contacts, apps or other personal content changing"),
        "sirittsd": Entry(
            title: "Siri voice",
            purpose: "Speaks with the Siri voice",
            trigger: "Siri or read-aloud functions speaking"),
        "corespeechd": Entry(
            title: "Voice trigger",
            purpose: "Handles the Siri voice trigger and speech input",
            trigger: "Voice activation or speech input in use"),
        "localspeechrecognition": Entry(
            title: "Speech recognition",
            purpose: "Turns speech into text on this Mac",
            trigger: "Dictation, captions or transcription"),
        "com.apple.siri.embeddedspeech": Entry(
            title: "Speech recognition",
            purpose: "Turns speech into text on this Mac",
            trigger: "Dictation, Siri or transcription"),
        "speechmaintenanced": Entry(
            title: "Speech upkeep",
            purpose: "Keeps speech recognition data up to date",
            trigger: nil),
        "translationd": Entry(
            title: "Translation",
            purpose: "Translates text and speech",
            trigger: "Translating text or web pages"),
        "suggestd": Entry(
            title: "Smart suggestions",
            purpose: "Finds contacts, events and more in mail and messages",
            trigger: "New mail and messages, or a large mailbox"),
        "duetexpertd": Entry(
            title: "App suggestions",
            purpose: "Predicts which apps and actions you may want next",
            trigger: nil),
        "coreduetd": Entry(
            title: "Usage patterns",
            purpose: "Records how the Mac is used for suggestions",
            trigger: nil),
        "knowledge-agent": Entry(
            title: "Usage patterns",
            purpose: "Records usage and contacts for suggestions",
            trigger: nil),
        "contextstored": Entry(
            title: "Usage context",
            purpose: "Tracks what is currently going on for suggestions",
            trigger: nil),
        "ContextStoreAgent": Entry(
            title: "Usage context",
            purpose: "Tracks what is currently going on for suggestions",
            trigger: nil),
        "BiomeAgent": Entry(
            title: "Activity history",
            purpose: "Processes activity data for suggestions on this Mac",
            trigger: nil),
        "biomed": Entry(
            title: "Activity history",
            purpose: "Processes activity data for suggestions on this Mac",
            trigger: nil),
        "SetStoreUpdateService": Entry(
            title: "Suggestion data",
            purpose: "Updates shared data used for Siri and suggestions",
            trigger: nil),
        "UsageTrackingAgent": Entry(
            title: "App usage",
            purpose: "Records how long apps are used",
            trigger: nil),
        "ScreenTimeAgent": Entry(
            title: "Screen Time",
            purpose: "Tracks usage and applies Screen Time limits",
            trigger: nil),

        // MARK: Security and privacy
        "trustd": Entry(
            title: "Certificate checks",
            purpose: "Checks certificates of websites and apps",
            trigger: "Many new secure connections or apps being checked"),
        "syspolicyd": Entry(
            title: "App security check",
            purpose: "Checks apps before they are allowed to run",
            trigger: "New or updated apps, or tools starting many programs"),
        "xprotectd": Entry(
            title: "Malware protection",
            purpose: "Detects and blocks known malware",
            trigger: "New apps, or a routine scan"),
        "XprotectService": Entry(
            title: "Malware check",
            purpose: "Checks files for known malware",
            trigger: "Opening new or changed apps and downloads"),
        "XProtect": Entry(
            title: "Malware scan",
            purpose: "Scans for and removes known malware",
            trigger: "A routine scan, usually while the Mac is not in use"),
        "XProtectRemediator": Entry(
            title: "Malware scan",
            purpose: "Looks for one family of known malware and removes it",
            trigger: "A routine scan, usually while the Mac is not in use"),
        "XProtectPluginService": Entry(
            title: "Malware scan",
            purpose: "Helps scan for known malware",
            trigger: "A routine scan, usually while the Mac is not in use"),
        "tccd": Entry(
            title: "Privacy permissions",
            purpose: "Checks which apps may use camera, files and more",
            trigger: "Apps asking for access again and again"),
        "securityd": Entry(
            title: "Keychain and keys",
            purpose: "Supports the keychain and encryption",
            trigger: "Apps reading many passwords or keys"),
        "secd": Entry(
            title: "Keychain",
            purpose: "Stores passwords and keys, and syncs them",
            trigger: "Keychain sync, or apps reading many passwords"),
        "authd": Entry(
            title: "Permission requests",
            purpose: "Checks requests for administrator rights",
            trigger: "Installing software or changing protected settings"),
        "SecurityAgent": Entry(
            title: "Password prompt",
            purpose: "Shows the window that asks for a password",
            trigger: nil),
        "coreauthd": Entry(
            title: "Touch ID and password",
            purpose: "Confirms your identity for apps",
            trigger: "Unlocking with Touch ID or a password"),
        "amfid": Entry(
            title: "Code signature check",
            purpose: "Checks that programs have not been altered",
            trigger: "New or updated programs starting"),
        "endpointsecurityd": Entry(
            title: "Security software link",
            purpose: "Manages the interface for security software",
            trigger: nil),
        "ctkd": Entry(
            title: "Smart cards",
            purpose: "Manages smart cards and security tokens",
            trigger: "A smart card or security token in use"),
        "socketfilterfw": Entry(
            title: "Firewall",
            purpose: "Decides which apps accept incoming connections",
            trigger: "Many incoming connections"),
        "com.apple.Safari.SafeBrowsing.Service": Entry(
            title: "Safe browsing list",
            purpose: "Updates the list of dangerous websites",
            trigger: nil),
        "transparencyd": Entry(
            title: "Contact verification",
            purpose: "Verifies the identity of message contacts",
            trigger: nil),
        "frauddefensed": Entry(
            title: "Fraud protection",
            purpose: "Looks for signs of fraud and spam",
            trigger: nil),
        "ciphermld": Entry(
            title: "Private lookups",
            purpose: "Looks things up online without revealing the request",
            trigger: nil),

        // MARK: Backup, disks and files
        "backupd": Entry(
            title: "Time Machine",
            purpose: "Backs up your files",
            trigger: "A backup is running or being prepared"),
        "backupd-helper": Entry(
            title: "Time Machine schedule",
            purpose: "Plans and starts Time Machine backups",
            trigger: "A backup is due"),
        "fseventsd": Entry(
            title: "File change log",
            purpose: "Notes which folders have changed",
            trigger: "Many files being created, changed or deleted"),
        "diskarbitrationd": Entry(
            title: "Disk connections",
            purpose: "Connects and ejects disks",
            trigger: "Connecting disks or opening disk images"),
        "storagekitd": Entry(
            title: "Disk management",
            purpose: "Carries out disk operations and tracks disks",
            trigger: "Disk Utility, or disks being connected"),
        "apfsd": Entry(
            title: "Disk format service",
            purpose: "Manages disks in Apple's file format",
            trigger: nil),
        "diskimagesiod": Entry(
            title: "Disk images",
            purpose: "Reads and writes opened disk images",
            trigger: "A disk image, simulator or virtual disk in use"),
        "fskitd": Entry(
            title: "File system add-ons",
            purpose: "Connects disks that use add-on file systems",
            trigger: "Using such a disk"),
        "com.apple.fskit.exfat": Entry(
            title: "ExFAT disks",
            purpose: "Reads and writes disks in ExFAT format",
            trigger: "Copying files to or from a USB drive or memory card"),
        "fsck_apfs": Entry(
            title: "Disk check",
            purpose: "Checks and repairs disks in Apple's file format",
            trigger: "Disk Utility, a backup disk check or an improper eject"),
        "fsck_hfs": Entry(
            title: "Disk check",
            purpose: "Checks and repairs disks in the older Mac format",
            trigger: "Connecting a disk that was not ejected properly"),
        "fsck_exfat": Entry(
            title: "Disk check",
            purpose: "Checks and repairs ExFAT disks",
            trigger: "Connecting a disk that was not ejected properly"),
        "fsck_msdos": Entry(
            title: "Disk check",
            purpose: "Checks and repairs FAT disks",
            trigger: "Connecting a disk that was not ejected properly"),
        "deleted": Entry(
            title: "Free space manager",
            purpose: "Clears files that can be removed when space is low",
            trigger: "Little free disk space"),
        "StorageManagementService": Entry(
            title: "Storage overview",
            purpose: "Works out what is using disk space",
            trigger: "Storage settings are open"),
        "DesktopServicesHelper": Entry(
            title: "Finder file operations",
            purpose: "Copies, moves or deletes files that need permission",
            trigger: "Large file operations in the Finder"),
        "NetAuthSysAgent": Entry(
            title: "Network drives",
            purpose: "Connects network drives",
            trigger: "Connecting to a file server"),
        "smbd": Entry(
            title: "File sharing",
            purpose: "Lets other computers open files on this Mac",
            trigger: "Another computer copying files to or from this Mac"),

        // MARK: Updates, installation and App Store
        "softwareupdated": Entry(
            title: "Software Update",
            purpose: "Finds, downloads and installs macOS updates",
            trigger: "An update is being checked, downloaded or prepared"),
        "com.apple.MobileSoftwareUpdate.UpdateBrainService": Entry(
            title: "macOS update",
            purpose: "Prepares and installs a macOS update",
            trigger: "An update is being prepared or installed"),
        "mobileassetd": Entry(
            title: "System downloads",
            purpose: "Downloads extra macOS content such as voices and models",
            trigger: "New voices, models or other system content"),
        "com.apple.MobileAsset.DownloadService.Builtin": Entry(
            title: "System downloads",
            purpose: "Downloads extra macOS content",
            trigger: "New voices, models or other system content"),
        "STExtractionService.privileged": Entry(
            title: "System unpacking",
            purpose: "Unpacks downloaded system content",
            trigger: "A system download is being installed"),
        "installd": Entry(
            title: "App installer",
            purpose: "Installs software packages",
            trigger: "Installing or updating software"),
        "system_installd": Entry(
            title: "System installer",
            purpose: "Installs Apple's software packages",
            trigger: "Installing or updating Apple software"),
        "appstored": Entry(
            title: "App Store",
            purpose: "Handles App Store downloads and updates",
            trigger: "Downloading or updating apps"),
        "appstoreagent": Entry(
            title: "App Store",
            purpose: "Supports App Store downloads and updates",
            trigger: "Downloading, updating or checking for apps"),
        "AssetCache": Entry(
            title: "Content caching",
            purpose: "Stores Apple downloads for other devices nearby",
            trigger: "Other devices downloading updates through this Mac"),
        "systemmigrationd": Entry(
            title: "Migration Assistant",
            purpose: "Transfers data from another Mac or backup",
            trigger: "A transfer is running"),
        "uarpd": Entry(
            title: "Accessory updates",
            purpose: "Manages updates for accessories",
            trigger: "Updating AirPods or other accessories"),

        // MARK: Audio, video and camera
        "coreaudiod": Entry(
            title: "Sound",
            purpose: "Plays and records the sound of all apps",
            trigger: "Playback, calls, recording or audio add-ons"),
        "audiomxd": Entry(
            title: "Audio routing",
            purpose: "Decides which device plays the sound",
            trigger: nil),
        "audioanalyticsd": Entry(
            title: "Audio statistics",
            purpose: "Collects data about audio use",
            trigger: nil),
        "com.apple.audio.Core-Audio-Driver-Service": Entry(
            title: "Audio drivers",
            purpose: "Runs drivers for audio devices",
            trigger: "An audio device or virtual sound device in use"),
        "AUHostingServiceXPC": Entry(
            title: "Audio plug-ins",
            purpose: "Runs audio effects and instruments",
            trigger: "Music or audio software using plug-ins"),
        "AUHostingServiceXPC_arrow": Entry(
            title: "Audio plug-ins",
            purpose: "Runs audio effects and instruments",
            trigger: "Music or audio software using plug-ins"),
        "mediaremoted": Entry(
            title: "Media controls",
            purpose: "Connects play and pause controls to media apps",
            trigger: nil),
        "MediaRemoteUIService": Entry(
            title: "Now Playing",
            purpose: "Shows what is currently playing",
            trigger: nil),
        "VTDecoderXPCService": Entry(
            title: "Video playback",
            purpose: "Decodes video for apps",
            trigger: "Playing or editing video, or a video call"),
        "VTEncoderXPCService": Entry(
            title: "Video encoding",
            purpose: "Compresses video for apps",
            trigger: "Exporting video, a video call or screen recording"),
        "avconferenced": Entry(
            title: "Audio and video calls",
            purpose: "Handles sound and picture in calls",
            trigger: "A FaceTime call or screen sharing"),
        "cameracaptured": Entry(
            title: "Camera",
            purpose: "Delivers the camera picture to apps",
            trigger: "An app is using the camera"),
        "UVCAssistant": Entry(
            title: "USB camera",
            purpose: "Connects USB cameras",
            trigger: "A USB camera in use"),
        "appleh16camerad": Entry(
            title: "Built-in camera",
            purpose: "Runs the built-in camera",
            trigger: "An app is using the camera"),
        "ContinuityCaptureAgent": Entry(
            title: "iPhone as camera",
            purpose: "Lets the Mac use an iPhone as a camera",
            trigger: "An iPhone is used as a camera"),
        "replayd": Entry(
            title: "Screen recording",
            purpose: "Records or shares the screen for apps",
            trigger: "Screen recording or sharing"),
        "screencaptureui": Entry(
            title: "Screenshots",
            purpose: "Shows the screenshot and recording controls",
            trigger: "Taking screenshots or recording the screen"),
        "AirPlayXPCHelper": Entry(
            title: "AirPlay",
            purpose: "Sends sound and video to other devices",
            trigger: "Playing to a TV or speaker"),
        "AirPlay Receiver": Entry(
            title: "AirPlay to this Mac",
            purpose: "Receives sound and video from other devices",
            trigger: "Another device playing on this Mac"),
        "AMPLibraryAgent": Entry(
            title: "Music and TV library",
            purpose: "Manages the library of the Music and TV apps",
            trigger: "A large library, or changes to it"),
        "AMPDevicesAgent": Entry(
            title: "iPhone and iPad sync",
            purpose: "Syncs and backs up connected devices",
            trigger: "Syncing or backing up a device"),
        "itunescloudd": Entry(
            title: "Media library sync",
            purpose: "Syncs music and media with Apple's services",
            trigger: nil),

        // MARK: Networking and wireless
        "mDNSResponder": Entry(
            title: "Internet name lookup",
            purpose: "Finds the addresses of websites and nearby devices",
            trigger: "An app making very many connections"),
        "airportd": Entry(
            title: "Wi-Fi",
            purpose: "Manages Wi-Fi connections",
            trigger: "Searching for or switching networks"),
        "com.apple.DriverKit-AppleBCMWLAN": Entry(
            title: "Wi-Fi driver",
            purpose: "Runs the Wi-Fi hardware",
            trigger: "Large transfers over Wi-Fi"),
        "com.apple.AppleSunriseWLAN": Entry(
            title: "Wi-Fi driver",
            purpose: "Runs the Wi-Fi hardware",
            trigger: "Large transfers over Wi-Fi"),
        "wifip2pd": Entry(
            title: "Direct Wi-Fi links",
            purpose: "Connects nearby Apple devices directly over Wi-Fi",
            trigger: "AirDrop, AirPlay or other nearby connections"),
        "WirelessRadioManagerd": Entry(
            title: "Wireless coordination",
            purpose: "Coordinates the Mac's wireless hardware",
            trigger: nil),
        "bluetoothd": Entry(
            title: "Bluetooth",
            purpose: "Manages Bluetooth devices",
            trigger: "Searching for devices, or Bluetooth audio"),
        "audioaccessoryd": Entry(
            title: "AirPods, headphones",
            purpose: "Connects AirPods and other headphones",
            trigger: nil),
        "apsd": Entry(
            title: "Push notifications",
            purpose: "Receives push messages for apps from Apple",
            trigger: nil),
        "rapportd": Entry(
            title: "Nearby devices",
            purpose: "Connects your Apple devices with each other",
            trigger: nil),
        "sharingd": Entry(
            title: "AirDrop and Handoff",
            purpose: "Handles AirDrop, Handoff and other sharing",
            trigger: "Sending or receiving files with AirDrop"),
        "nearbyd": Entry(
            title: "Device distance",
            purpose: "Measures how close other devices are",
            trigger: nil),
        "AirDrop": Entry(
            title: "AirDrop",
            purpose: "Shows the AirDrop window",
            trigger: nil),
        "AirDropUI": Entry(
            title: "AirDrop",
            purpose: "Shows incoming and outgoing AirDrop transfers",
            trigger: "Sending or receiving files with AirDrop"),
        "symptomsd": Entry(
            title: "Network diagnostics",
            purpose: "Watches the quality of network connections",
            trigger: "Unstable or frequently changing connections"),
        "nesessionmanager": Entry(
            title: "VPN and filters",
            purpose: "Starts and manages VPNs and network filters",
            trigger: "Connecting a VPN"),
        "neagent": Entry(
            title: "VPN and filters",
            purpose: "Runs add-ons for VPNs and network filters",
            trigger: "A VPN or content filter in use"),
        "networkserviceproxy": Entry(
            title: "Network relay",
            purpose: "Sends some traffic through relays such as Private Relay",
            trigger: nil),
        "InternetSharing": Entry(
            title: "Internet Sharing",
            purpose: "Shares this Mac's connection with other devices",
            trigger: "Other devices going online through this Mac"),
        "screensharingd": Entry(
            title: "Screen Sharing",
            purpose: "Lets others see or control this Mac's screen",
            trigger: "Someone is connected to this Mac"),
        "SidecarRelay": Entry(
            title: "Sidecar",
            purpose: "Connects an iPad as a second display",
            trigger: "An iPad is used as a display"),
        "UniversalControl": Entry(
            title: "Universal Control",
            purpose: "Shares mouse and keyboard with nearby devices",
            trigger: nil),
        "usbmuxd": Entry(
            title: "iPhone connection",
            purpose: "Exchanges data with connected iPhones and iPads",
            trigger: "Syncing, backing up or developing with a device"),
        "remotepairingd": Entry(
            title: "Device pairing",
            purpose: "Pairs iPhones, iPads and Macs with each other",
            trigger: nil),
        "hidd": Entry(
            title: "Mouse and keyboard",
            purpose: "Handles input from mouse, trackpad and keyboard",
            trigger: "Fast pointer movement or a very active input device"),
        "gamepolicyd": Entry(
            title: "Game Mode",
            purpose: "Gives running games more performance",
            trigger: "A game is running"),

        // MARK: Location and Find My
        "locationd": Entry(
            title: "Location Services",
            purpose: "Works out where the Mac is",
            trigger: "Maps, weather or other apps using your location"),
        "routined": Entry(
            title: "Significant places",
            purpose: "Learns places you visit often",
            trigger: nil),
        "milod": Entry(
            title: "Indoor position",
            purpose: "Estimates where in a place the Mac is",
            trigger: nil),
        "searchpartyd": Entry(
            title: "Find My network",
            purpose: "Helps locate your devices and items",
            trigger: nil),
        "searchpartyuseragent": Entry(
            title: "Find My network",
            purpose: "Helps locate your devices and items",
            trigger: nil),
        "com.apple.geod": Entry(
            title: "Map data",
            purpose: "Loads maps, places and routes for apps",
            trigger: "Maps in use, or an app looking up places"),

        // MARK: Mail, calendar, contacts, messages, home
        "maild": Entry(
            title: "Mail in background",
            purpose: "Handles mail when the Mail app is not in front",
            trigger: "Fetching or processing many messages"),
        "exchangesyncd": Entry(
            title: "Exchange sync",
            purpose: "Syncs mail and calendars with Exchange servers",
            trigger: "A large mailbox, or problems reaching the server"),
        "dataaccessd": Entry(
            title: "Calendar sync",
            purpose: "Syncs calendars with online accounts",
            trigger: "Large calendars, or an account that fails to connect"),
        "calaccessd": Entry(
            title: "Calendar data",
            purpose: "Provides calendar entries to apps",
            trigger: "Large calendars, or apps reading many events"),
        "remindd": Entry(
            title: "Reminders",
            purpose: "Stores and syncs reminders",
            trigger: "Large or shared lists being synced"),
        "contactsd": Entry(
            title: "Contacts",
            purpose: "Manages your contacts",
            trigger: "Contacts being synced or read by many apps"),
        "AddressBookSourceSync": Entry(
            title: "Contacts sync",
            purpose: "Syncs contacts with online accounts",
            trigger: "A large address book, or an account with problems"),
        "contactsdonationagent": Entry(
            title: "Contact suggestions",
            purpose: "Shares contact details with other macOS features",
            trigger: nil),
        "imagent": Entry(
            title: "Messages",
            purpose: "Sends and receives messages",
            trigger: "Many messages arriving or being synced"),
        "IMDPersistenceAgent": Entry(
            title: "Message history",
            purpose: "Stores your message history",
            trigger: "Messages being synced, searched or deleted"),
        "callservicesd": Entry(
            title: "Phone and FaceTime",
            purpose: "Handles phone and FaceTime calls",
            trigger: "A call is active"),
        "MacInCallService": Entry(
            title: "Call window",
            purpose: "Shows the controls during calls",
            trigger: "A call is active"),
        "peopled": Entry(
            title: "People",
            purpose: "Provides status of family and friends to widgets",
            trigger: nil),
        "homed": Entry(
            title: "Smart home",
            purpose: "Controls smart home accessories",
            trigger: "Accessories changing state, or home data being synced"),
        "studentd": Entry(
            title: "Classroom",
            purpose: "Supports the Classroom app in schools",
            trigger: nil),
        "usernoted": Entry(
            title: "Notifications",
            purpose: "Delivers notifications from apps",
            trigger: "Many notifications arriving"),
        "NotificationCenter": Entry(
            title: "Notification Center",
            purpose: "Shows notifications and widgets",
            trigger: "Many notifications or widgets"),
        "donotdisturbd": Entry(
            title: "Focus",
            purpose: "Manages Focus and Do Not Disturb",
            trigger: nil),

        // MARK: Safari and web content
        "com.apple.WebKit.WebContent": Entry(
            title: "Web page",
            purpose: "Shows a web page in Safari or another app",
            trigger: "A demanding page, web app or animation"),
        "com.apple.WebKit.WebContent.EnhancedSecurity": Entry(
            title: "Web page (protected)",
            purpose: "Shows a web page with extra protection",
            trigger: "A demanding page, web app or animation"),
        "com.apple.WebKit.WebContent.CaptivePortal": Entry(
            title: "Web page (protected)",
            purpose: "Shows a web page with extra protection",
            trigger: "A demanding page, web app or animation"),
        "com.apple.WebKit.GPU": Entry(
            title: "Web graphics",
            purpose: "Draws graphics and video of web pages",
            trigger: "Video, animations or games on web pages"),
        "com.apple.WebKit.Networking": Entry(
            title: "Web downloads",
            purpose: "Loads web pages for Safari and other apps",
            trigger: "Downloads, streaming or pages with much content"),
        "com.apple.Safari.History": Entry(
            title: "Safari history",
            purpose: "Stores and syncs your browsing history",
            trigger: nil),
        "SafariBookmarksSyncAgent": Entry(
            title: "Safari sync",
            purpose: "Syncs bookmarks and tabs through iCloud",
            trigger: nil),
        "swcd": Entry(
            title: "App and website links",
            purpose: "Links apps with their websites, for example for logins",
            trigger: "Installing or updating apps"),

        // MARK: Logs, diagnostics and statistics
        "logd": Entry(
            title: "System log",
            purpose: "Collects log messages from apps and macOS",
            trigger: "An app or service writing very many log messages"),
        "diagnosticd": Entry(
            title: "Live log",
            purpose: "Shows log messages as they happen",
            trigger: "Console or a developer tool is open"),
        "syslogd": Entry(
            title: "Older system log",
            purpose: "Collects log messages from older programs",
            trigger: "A program writing very many log messages"),
        "ReportCrash": Entry(
            title: "Crash reports",
            purpose: "Writes a report when an app crashes",
            trigger: "An app that keeps crashing"),
        "spindump": Entry(
            title: "Hang reports",
            purpose: "Records what was going on when an app hung",
            trigger: "An app is not responding or uses very much CPU"),
        "sysdiagnose": Entry(
            title: "Diagnostic report",
            purpose: "Collects a large report about the whole Mac",
            trigger: "A report was requested, for example by key combination"),
        "osanalyticshelper": Entry(
            title: "Diagnostic data",
            purpose: "Writes reports for diagnostics and statistics",
            trigger: "Apps crashing or hanging"),
        "analyticsd": Entry(
            title: "Usage statistics",
            purpose: "Collects diagnostic and usage data",
            trigger: nil),
        "SubmitDiagInfo": Entry(
            title: "Diagnostic upload",
            purpose: "Sends diagnostic data to Apple if you agreed to it",
            trigger: nil),
        "systemstats": Entry(
            title: "Energy statistics",
            purpose: "Records how much energy the Mac uses",
            trigger: nil),
        "PerfPowerServices": Entry(
            title: "Energy statistics",
            purpose: "Records energy and performance data",
            trigger: nil),
        "coresymbolicationd": Entry(
            title: "Crash report details",
            purpose: "Prepares readable names for crash and performance reports",
            trigger: "After a macOS update, or while reports are written"),
        "rtcreportingd": Entry(
            title: "Usage reporting",
            purpose: "Collects diagnostic and usage data",
            trigger: nil),

        // MARK: Printing and scanning
        "cupsd": Entry(
            title: "Printing",
            purpose: "Manages printers and print jobs",
            trigger: "Printing, or a job that is stuck"),

        // MARK: Virtual machines and developer tools
        "com.apple.Virtualization.VirtualMachine": Entry(
            title: "Virtual machine",
            purpose: "Runs another system, for example for Docker or Linux",
            trigger: "Work being done inside the virtual machine"),
        "oahd": Entry(
            title: "Rosetta",
            purpose: "Translates apps made for Intel Macs",
            trigger: "First start of an Intel app, or after an update"),
        "oahd-helper": Entry(
            title: "Rosetta",
            purpose: "Translates apps made for Intel Macs",
            trigger: "First start of an Intel app, or after an update"),
        "com.apple.CoreSimulator.CoreSimulatorService": Entry(
            title: "Device simulator",
            purpose: "Manages simulated iPhones, iPads and other devices",
            trigger: "A simulator is starting or running"),
        "SimRenderServer": Entry(
            title: "Simulator graphics",
            purpose: "Draws the screen of simulated devices",
            trigger: "A simulator is running"),
        "SimMetalHost": Entry(
            title: "Simulator graphics",
            purpose: "Runs graphics code for simulated devices",
            trigger: "An app with demanding graphics in a simulator"),
        "simdiskimaged": Entry(
            title: "Simulator storage",
            purpose: "Provides the system images for simulated devices",
            trigger: "Installing or starting a simulator"),
        "CoreDeviceService": Entry(
            title: "Developer devices",
            purpose: "Connects Xcode with iPhones and other devices",
            trigger: "Installing or debugging an app on a device"),
        "DTServiceHub": Entry(
            title: "Instruments",
            purpose: "Collects measurements for Apple's developer tools",
            trigger: "Measuring an app with Instruments or Xcode"),
    ]
}
