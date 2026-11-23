#!/usr/bin/osascript -l JavaScript

const windowCount = $.NSProcessInfo.processInfo.environment
  .objectForKey("RCMD_APP_WINDOW_COUNT");
if (windowCount && windowCount.js === "0") { "" } else {

const browser = Application("Google Chrome");
const rows = [];

browser.windows().forEach(window => {
  // Three bulk Apple events for the window instead of three per tab.
  let titles = [], urls = [], ids = [];
  try {
    titles = window.tabs.name();
    urls = window.tabs.url();
    ids = window.tabs.id();
  } catch (e) {
    window.tabs().forEach(tab => {
      titles.push(tab.name());
      try { urls.push(tab.url() || "") } catch (e) { urls.push("") }
      try { ids.push(tab.id()) } catch (e) { ids.push(null) }
    });
  }
  titles.forEach((title, index) => {
    const tabId = ids[index];
    // A row rcmd cannot key is a row it cannot focus, so it is left out
    // rather than given a positional id that looks stable.
    if (tabId === null || tabId === undefined || tabId === "") return;
    const url = urls[index] || "";
    rows.push(JSON.stringify({
      id: String(tabId),
      title: title,
      subtitle: url.replace(/^https?:\/\//, "").split("/")[0],
      icon: url,
    }));
  });
});

rows.join("\n")
}
