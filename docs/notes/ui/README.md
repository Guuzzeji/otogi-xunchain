# UI notes

Notes on the game's in-game menus (RmlUi): hosting, input, the F1 debug menu, the F10 pause menu and the metrics overlay.

- [rmlui-in-game.md](rmlui-in-game.md): how RmlUi is built and hosted inside the game (contexts, GL state, sizing, cost).
- [menu-input-and-pads.md](menu-input-and-pads.md): keyboard, mouse and pad input to the RmlUi menus, focus and navigation.
- [testing-menus-by-script.md](testing-menus-by-script.md): driving the menus with PostMessage, screenshots and the Steam Deck window size.
- [debug-menu.md](debug-menu.md): the F1 debug menu's Render, Memory and Cheats tabs.
- [debug-menu-cost.md](debug-menu-cost.md): why the open F1 menu dropped frames on D3D11 (issue #41) and the texture fix.
- [cheats-and-addresses.md](cheats-and-addresses.md): guest addresses the Cheats tab writes, and what was tested.
- [pause-menu.md](pause-menu.md): the F10 pause menu's Main, Settings and Confirm views, and how the hold stops the sound.
- [quit-to-launcher.md](quit-to-launcher.md): Quit to launcher and Quit to desktop, and the single-instance launcher.
- [pause-menu.md](pause-menu.md): the F10 pause menu's Main, Settings and Confirm views.
- [quit-to-launcher.md](quit-to-launcher.md): Quit to launcher and Quit to desktop, the single-instance launcher, and the launcher starting the game again after a quit with a controller.
- [pause-menu-settings-rows.md](pause-menu-settings-rows.md): how settings.ini becomes the settings form and how changes apply.
- [metrics-overlay.md](metrics-overlay.md): the corner frame rate and timing overlay (`metrics`).
