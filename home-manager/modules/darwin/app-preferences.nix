{ lib, ... }:
let
  # Apps update themselves rather than through Homebrew: their updaters
  # migrate extensions/drivers and never downgrade, while a greedy
  # `brew upgrade` compares against the version brew recorded at install and
  # can roll a self-updated app back. Both keys pre-answer Sparkle's "check
  # automatically?" prompt. An app whose Info.plist sets
  # SUAllowsAutomaticUpdates = false still only checks and asks.
  sparkleApps = [
    "abnerworks.Typora"
    "app.soulver.mac"
    "com.colliderli.iina"
    "com.devon-technologies.think"
    "com.hegenberg.BetterTouchTool"
    "com.lowtechguys.Clop"
    "com.lowtechguys.rcmd"
    "com.pilotmoon.popclip"
    "com.tunabellysoftware.tgpro"
    "dev.kdrag0n.MacVirt"
  ];
  sparkleAutoUpdate = lib.genAttrs sparkleApps (_: {
    SUEnableAutomaticChecks = true;
    SUAutomaticallyUpdate = true;
  });

  # Clop stores enums and structs as JSON strings.
  json = builtins.toJSON;

  clopConversionRule = id: media: sources: target: {
    inherit id media sources;
    enabled = true;
    scope = "everywhere";
    target = {
      lossless = false;
    }
    // target;
  };
in
{
  # Per-app settings captured from a configured machine. Window frames,
  # timestamps, launch counters, Sparkle state and license/Paddle keys are left
  # out: they're app state, not choices.
  system.defaults.CustomUserPreferences = lib.mkMerge [
    sparkleAutoUpdate
    {
      # Triggers live in modules/darwin-desktop/bettertouchtool/*.bttpreset,
      # imported by hand; this setting isn't part of a preset export.
      "com.hegenberg.BetterTouchTool" = {
        BTTFocusFollowsMouseEnabled = true;
      };

      # Enterprise policies (chromeenterprise.google/policies). Written as user
      # defaults, not an MDM profile, so Brave applies them at the
      # "recommended" level: they set the default, brave://policy shows them,
      # and mandatory-only policies are ignored. Extensions: brave.nix.
      "com.brave.Browser" = {
        # 1Password owns passwords, passkeys, cards and addresses.
        PasswordManagerEnabled = false;
        AutofillAddressEnabled = false;
        AutofillCreditCardEnabled = false;
        # defaultbrowser in login-items.nix picks the default browser.
        DefaultBrowserSettingEnabled = false;
        PromptForDownloadLocation = false;
        DownloadDirectory = "~/Downloads";
        # Brave's own extras (support.brave.app Group Policy); Claude extension
        # covers AI chat.
        BraveRewardsDisabled = true;
        BraveWalletDisabled = true;
        BraveVPNDisabled = true;
        BraveAIChatEnabled = false;
      };

      # "Show features for web developers": Develop menu + Web Inspector.
      # Sandboxed container plist; writing it needs Full Disk Access for the
      # terminal running the switch (Ghostty has it).
      "com.apple.Safari" = {
        IncludeDevelopMenu = true;
        WebKitDeveloperExtrasEnabledPreferenceKey = true;
        "WebKitPreferences.developerExtrasEnabled" = true;
      };
      "com.apple.Safari.SandboxBroker".ShowDevelopMenu = true;

      # Sandboxed: `defaults` resolves this domain to the app's container plist.
      # Keka writes every setting on first launch, so these are its full
      # settings, not just the ones changed from its defaults.
      "com.aone.keka" = {
        "7zzComposeOnCompression" = true;
        "7zzDecomposeOnExtraction" = true;
        ActivateOnNewOperation = true;
        AlwaysAskCompressionPassword = false;
        AppearanceCustomDockTile = true;
        AppearanceDifferentiateTasksCountInDock = false;
        AppearanceShowDockIcon = 0;
        AppearanceSquishFaceInDock = true;
        ApplyQuarantineAfterExtraction = true;
        ArchiveSingle = false;
        AskZipUsingAES = true;
        BackgroundQoSOnBattery = false;
        CalculateMD5 = false;
        CreateSFX = false;
        CustomNameMultipleFiles = "";
        CustomNameSingleFile = "";
        DMGFormat = 0;
        DefaultActionToPerform = 0;
        DefaultExtractLocationController = 2;
        DefaultExtractLocationSet = "";
        DefaultFormat = "ZSTD";
        DefaultMethod = 3;
        DefaultNameController = 1;
        DefaultSaveLocationController = 2;
        DefaultSaveLocationSet = "";
        DefaultSoundCompression = 1;
        DefaultSoundExtraction = 2;
        DeleteAfterCompression = false;
        DeleteAfterExtraction = true;
        Encryption = true;
        ExcludeMacForks = true;
        ExportPassword = false;
        ExtractOnIntermediateFolder = false;
        ExtractionExcludeMacForks = true;
        ExtractionFolderRenameExtension = true;
        FallbackOption = 0;
        FinderAfterCompression = true;
        FinderAfterExtraction = true;
        ForceHFSDMG = true;
        ForceTarballOnCompressionOnly = true;
        IgnoreGZIPName = false;
        KeepExtension = 0;
        KekaAskBeforeCancel = true;
        LimitThreads = false;
        MaximumThreads = 0;
        QoS = -1;
        QueueCompression = true;
        QueueCompressionLimit = 1;
        QueueExtraction = true;
        QueueExtractionLimit = 2;
        QueueGlobal = true;
        QueueGlobalLimit = 2;
        RemoveBadPasswordExtraction = true;
        RemoveIncompleteExtraction = false;
        RemoveKekaQuarantineIfPossible = true;
        ResizableWindows = false;
        RetryPassword = true;
        ReusePassword = true;
        SetAsDefaultApp = true;
        SetModificationDateAfterExtraction = false;
        ShowCompressionPassword = false;
        ShowExtractionPassword = false;
        SilentlyIgnoreTrailingGarbage = true;
        SkipQuarantineSlowdownDetection = false;
        SolidArchive = true;
        TarballSupport = true;
        UnifiedToolbar = true;
        UnrarWithP7ZIP = false;
        UnzipWithUNAR = true;
        UseCustomNameWithMultipleFiles = true;
        UseDefaultPasswordOnAdvancedWindow = false;
        UseDefaultPasswordOnCompressions = false;
        UseDefaultPasswordOnExtractions = false;
        UseHapticFeedback = true;
        UseISO9660 = false;
        UseLongTarballExtension = true;
        UseMultithreadLzip = true;
        UseParentName = false;
        VerifyCompression = false;
        ZipUsingAES = false;
      };

      # Only keys that differ from the app's bundled Defaults.plist. Fan curves
      # (autoConfigs*) are NSKeyedArchiver blobs and stay app-managed.
      "com.tunabellysoftware.tgpro" = {
        autoBoostGradualTime = 28;
        # Login items own launch-at-login (modules/darwin-desktop/login-items.nix).
        launchOnLogin = false;
        showAppIcon = false;
        showFanInMenuBar = false;
        showTemp2InMenuBar = false;
        # Default 2s; 5s still tracks heat fine and polls SMC less often.
        updateIntervalSecs = 5;
        useAutoBoostInsteadOfAutoMax = true;
        useShorterTitles = true;
      };

      # OrbStack
      "dev.kdrag0n.MacVirt" = {
        global_holdToQuit = true;
        global_showMenubarExtra = false;
        global_stayInBackground2 = true;
        terminal_defaultApp = "com.mitchellh.ghostty";
      };

      # Extensions sync through iCloud, not from here.
      "com.pilotmoon.popclip" = {
        EnableICloudSync = true;
        PopupColor = "dark";
        ShowInMenuBar = false;
      };

      # Built-in pipelines are seeded by the app and stay out.
      "com.lowtechguys.Clop" = {
        audioCompression = json {
          factor = 34;
          tier = "custom";
        };
        imageCompression = json {
          factor = 30;
          tier = "custom";
        };
        videoCompression = json {
          factor = 50;
          tier = "fast";
        };
        compactResultActions = map json [
          "downscale"
          "compression"
          "crop"
          "quickLook"
          "restoreOptimise"
          "showInFinder"
          "saveAs"
          "copyToClipboard"
          "share"
        ];
        floatingResultActions = map json [
          "downscale"
          "restoreOptimise"
          "compression"
          "targetSize"
          "share"
          "sendSecurely"
        ];
        conversionRules = map json [
          # WebP over JPEG: smaller at the same quality. WebP and AVIF inputs
          # stay as they are.
          (clopConversionRule "84F2AA6B-2B07-457C-83E5-E07043B84343" "image" [ "heic" "bmp" ] {
            format = "webp";
          })
          (clopConversionRule "B5FF9BDD-0C5C-4703-AE71-E7720EB00F85" "image" [ "tiff" ] { format = "png"; })
          (clopConversionRule "F55F97F9-77F4-4404-A5EA-BC85F4F36BF3" "video" [ "mov" "webm" "mpeg" "mpeg2" ] {
            # About 40% smaller than H.264; every Apple device plays it.
            codec = "hevc";
            format = "mp4";
          })
          # FLAC stays lossless: AAC would throw that away for good.
          (clopConversionRule "AA00269B-18DC-483D-8824-09954548FDDD" "audio" [ "aiff" ] {
            format = "aac";
          })
          (clopConversionRule "D553CFB8-14DB-4F41-9DE4-B48D58538C54" "audio" [ "wav" ] { format = "mp3"; })
        ];
        formatsToConvertToAAC = map json [
          {
            constantIndex = 95;
            identifier = "public.aiff-audio";
          }
        ];
        # Pre-rules lists, kept in step with conversionRules above.
        formatsToConvertToJPEG = [ ];
        formatsToConvertToMP4 = map json [
          {
            constantIndex = 87;
            identifier = "public.mpeg-2-video";
          }
          "org.webmproject.webm"
          {
            constantIndex = 86;
            identifier = "public.mpeg";
          }
          {
            constantIndex = 85;
            identifier = "com.apple.quicktime-movie";
          }
        ];
        # Only where screenshots save (system.nix screencapture.location): files landing on the Desktop (downloads,
        # exports) shouldn't be recompressed unasked.
        dirsHideFloatingResult = [ ];
        imageDirs = [ "~/screenshots" ];
        videoDirs = [ "~/screenshots" ];
        showMenubarIcon = false;
        workdir = "~/Library/Caches/Clop";
      };

      "app.soulver.mac" = {
        KeyboardShortcuts_toggleQuickSoulver = builtins.toJSON {
          carbonKeyCode = 49; # Space
          carbonModifiers = 2048; # Opt
        };
        SV_DEFAULT_SHEETBOOK_LOCATION = "SV_SHEETBOOK_LOCAL";
        SV_ICLOUD_SYNC_ENABLED = true;
        SV_QUICKSOULVER_SHOWS_IN_MENU_BAR = false;
      };
    }
  ];
}
