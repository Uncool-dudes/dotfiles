{ lib, ... }:
let
  littlesnitch = "/Applications/Little Snitch.app/Contents/Components/littlesnitch";

  # Settings only. Rules come from modules/darwin-desktop/little-snitch/
  # allow.lsrules; profiles, subscriptions and network triggers from the
  # model snapshot (backup-little-snitch / restore-licenses). activeSilentMode
  # is left out: each profile sets its own.
  preferences = {
    networkFilterEnabled = true;
    respectMyPrivacy = true;

    # The CLI (this file, backup-little-snitch) and GUI scripting need these.
    allowCommandLineAccess = true;
    allowGUIScripting = true;

    allowGlobalEditing = false;
    allowProfileSwitching = true;
    allowRuleAndProfileEditing = true;
    allowSettingsEditing = true;

    automaticProfileSwitchingEnabled = true;
    automaticProfileSwitchingSaveGeoLocation = true;

    # Rules from subscriptions and prompts stay unapproved until reviewed, so
    # a pushed allow rule can't take effect silently.
    markNewRulesAsUnapproved = true;
    markNewBlocklistEntriesAsUnapproved = true;
    approveRulesAutomatically = true;

    # Connection alerts: no auto-confirm, Return confirms, rules are
    # permanent and scoped to the active profile, any port.
    confirmAutomatically = false;
    autoConfirmationAction = 1;
    autoConfirmationDelay = 45;
    confirmWithReturnKey = true;
    defaultRuleLifetimeForCreatingRulesInAlert = 0;
    useActiveProfileWhenCreatingRulesInAlert = true;
    useSpecificPortAndProtocolWhenCreatingRulesInAlert = false;
    preferPathBasedRules = false;

    dnsEncryptionEnabled = false;
    menuBarExtraIsShown = true;
    monitorHotKeyEnabled = true;
  };

  toValue = v: if builtins.isBool v then lib.boolToString v else toString v;

  writePreference = key: value: ''
    "${littlesnitch}" write-preference ${key} ${toValue value} >/dev/null \
      || echo "little-snitch: could not set ${key}" >&2
  '';
in
{
  # Activation runs as root, which the CLI requires. On a fresh install the
  # CLI refuses until terminal access is on (restore-licenses restores it with
  # the model), so failures warn instead of aborting the switch.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    if [ -x "${littlesnitch}" ] && "${littlesnitch}" read-preference allowCommandLineAccess >/dev/null 2>&1; then
      echo "applying Little Snitch preferences..."
      ${lib.concatStrings (lib.mapAttrsToList writePreference preferences)}
    else
      echo "skipping Little Snitch preferences: CLI missing or terminal access off" >&2
    fi
  '';
}
