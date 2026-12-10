# Debug console and macro execution

Open or close the HUD console with F8. Enter a command in the input field and press Enter or the execute button.

- `/help` lists the registered Sparkle CommandParser commands.
- `/macro --file=macros/camera-rotation.macro` starts a scenario.
- `/stop` cancels the scenario and releases simulated keys.
- `/click-widget --widget=main-menu/home/new-game` clicks the visible center of a named widget, using the normal Sparkle mouse events.
- `/click-at 480 270` clicks pixel coordinates relative to the game viewport.
- `/type-text --text=MacroTest` sends text-input events to the focused widget (one parser token).
- `/wait-world-ready` waits until the game requested through the UI is ready.
- `/teleport 5.5 0 1.5` requests a teleport and waits for streaming without blocking updates.

A macro may invoke another macro using the same /macro command. Relative paths in a macro are resolved relative to its containing file. Recursive calls are rejected. The caller resumes when the nested file completes. Legacy positional commands are accepted alongside slash-prefixed commands.

Wait durations use elapsed simulation time, and world readiness is a condition evaluated on subsequent updates. The shared `common/enter-new-game.macro` clicks New game, clicks the name field, types a name, clicks Create, and waits for streaming. It starts from the main menu; it no longer bypasses the form. Named widget paths are independent of translations and window size. Automated runs use a temporary save directory, whereas the live game uses the regular save directory. Synthetic input is delivered to Sparkle widget dispatch, not to the operating system cursor. The automated runner drives the same GameWidget and command runtime with deterministic update intervals. Snapshot and GIF capture remain automated-runner-only; in the live console these commands report that capture is skipped. Console and macro runtime are compiled only in Debug.
