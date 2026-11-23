#!/usr/bin/osascript -l JavaScript

const wanted = String(ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey('RCMD_ITEM_ID')));

const browser = Application("Google Chrome");
browser.includeStandardAdditions = true;

const windows = browser.windows();
for (let w = 0; w < windows.length; w++) {
  const window = windows[w];
  let ids = [];
  try {
    ids = window.tabs.id();
  } catch (e) {
    ids = window.tabs().map(tab => {
      try { return tab.id() } catch (e) { return null }
    });
  }
  const index = ids.findIndex(id => String(id) === wanted);
  if (index < 0) continue;
  window.activeTabIndex = index + 1;
  window.index = 1;
  browser.activate();
  break;
}
