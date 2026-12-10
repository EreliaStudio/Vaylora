# Debug console and macro execution

Open or close the HUD console with F8. Enter a command in the input field and press Enter or the execute button.

- `/help` lists the registered Sparkle CommandParser commands.
- `/macro --file=macros/camera-rotation.macro` starts a scenario.
- `/stop` cancels the scenario and releases simulated keys.
- `/enter-new-game` loads the configured world template through the same game transition used by the menu.
- `/teleport 5.5 0 1.5` requests a teleport and waits for streaming without blocking updates.

A macro may invoke another macro using the same /macro command. Relative paths in a macro are resolved relative to its containing file. Recursive calls are rejected. The caller resumes when the nested file completes. Legacy positional commands are accepted alongside slash-prefixed commands.

Wait durations use elapsed simulation time, and world readiness is a condition evaluated on subsequent updates. The automated runner drives the same GameWidget and command runtime with deterministic update intervals. Snapshot and GIF capture remain automated-runner-only; in the live console these commands report that capture is skipped. Console and macro runtime are compiled only in Debug.
