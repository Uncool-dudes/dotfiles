#!/usr/bin/osascript -l JavaScript

const tabId = ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey('RCMD_ITEM_ID'));

const ghostty = Application("Ghostty");
ghostty.includeStandardAdditions = true;

// Focusing the tab's focused split selects the tab and raises its window in
// one call, and lands on the split that was last used there.
ghostty.windows().forEach(window => {
  window.tabs().forEach(tab => {
    if (tab.id() === tabId) ghostty.focus(tab.focusedTerminal());
  });
});
ghostty.activate();
