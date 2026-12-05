# userChrome.css for Zen: no background behind the page, so a page without
# one of its own shows the blurred wallpaper. Needs the pref
# browser.tabs.allow_transparent_browser. Used by zen-browser.nix and t3.nix.
''
  #tabbrowser-tabpanels, #tabbrowser-tabbox, .browserContainer,
  .browserStack, browser[type="content"], #zen-tabbox-wrapper,
  .browserSidebarContainer {
    background: transparent !important;
    background-color: transparent !important;
  }
''
