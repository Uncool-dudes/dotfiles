// Surfingkeys config, linked to ~/.surfingkeys.js by chrome.nix. Read on every
// page load: edit, then reload the page.
// API: https://github.com/brookhong/Surfingkeys/blob/master/docs/API.md

// Vimium's history and tab keys, so muscle memory carries over. Costs
// Surfingkeys' own L (regional hints); `;` prefixed keys stay as they are.
api.map("H", "S"); // back
api.map("L", "D"); // forward
api.map("J", "E"); // tab left
api.map("K", "R"); // tab right

// Home-row hint letters, as in Vimium.
api.Hints.setCharacters("asdfghjkl");

settings.omnibarPosition = "middle";
settings.focusFirstCandidate = true;
