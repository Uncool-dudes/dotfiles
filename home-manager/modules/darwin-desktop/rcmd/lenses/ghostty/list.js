#!/usr/bin/osascript -l JavaScript

// One row per tab, not per split: a tab is what gets switched to, and its
// splits share one title anyway.

// Ghostty with ZERO windows blocks `windows()` past any timeout,
// while `version()` answers in 60ms, so the lens failed on every
// refresh and eventually parked. rcmd counts the app's on-screen
// windows without asking the app, and this refuses to ask when the
// answer is already known ([lens.window-count]).
const windowCount = $.NSProcessInfo.processInfo.environment
  .objectForKey("RCMD_APP_WINDOW_COUNT");
if (windowCount && windowCount.js === "0") { "" } else {

const ghostty = Application("Ghostty");
const home = $.NSHomeDirectory().js;
const rows = [];

const shortenHome = path => path.indexOf(home) === 0 ? "~" + path.slice(home.length) : path;

ghostty.windows().forEach(window => {
  window.tabs().forEach(tab => {
    let directory = "";
    try { directory = tab.focusedTerminal().workingDirectory() || "" } catch (e) {}

    rows.push(JSON.stringify({
      id: tab.id(),
      title: tab.name(),
      subtitle: shortenHome(directory) || "Ghostty",
    }));
  });
});

rows.join("\n")
}
