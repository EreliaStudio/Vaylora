# Debug console and macro execution

Open or close the HUD console with F8. Enter a command in the input field and press Enter or the execute button.

- `/help` lists the registered Sparkle CommandParser commands.
- `/macro --file=macros/camera-rotation.macro` starts a scenario.
- `/stop` cancels the scenario and releases simulated keys.
- `/click-widget --widget=main-menu/home/new-game` clicks the visible center of a named widget, using the normal Sparkle mouse events.
- `/click-at 480 270` clicks pixel coordinates relative to the game viewport.
- `/type-text --text=MacroTest` sends text-input events to the focused widget (including spaces).
- `/wait-event --name=world.ready --failure=world.load-failed` waits for a named debug event, optionally aborting on a failure event.
- `/teleport 5.5 0 1.5` requests a teleport and waits for streaming without blocking updates.

A macro may invoke another macro using the same /macro command. Relative paths in a macro are resolved relative to its containing file. Recursive calls are rejected. The caller resumes when the nested file completes. Legacy positional commands are accepted alongside slash-prefixed commands.

Wait durations use elapsed simulation time. Event waits yield to the game loop and time out after 30 seconds of real time. The shared `common/enter-new-game.macro` clicks New game, clicks the name field, types a name, clicks Create, and waits for streaming. It starts from the main menu; it no longer bypasses the form. Named widget paths are independent of translations and window size. Automated runs use a temporary save directory, whereas the live game uses the regular save directory. Synthetic input is delivered to Sparkle widget dispatch, not to the operating system cursor. The automated runner drives the same GameWidget and command runtime with deterministic update intervals. Snapshot and GIF capture remain automated-runner-only; in the live console these commands report that capture is skipped. Console and macro runtime are compiled only in Debug.

## Instrumenting gameplay with debug events

Include `services/macro_event_service.hpp` and emit an event after the relevant state has been committed:

```cpp
VLR_MACRO_EVENT("world.ready");
```

A scenario can consume that event with:

```text
/wait-event --name=world.ready
```

No event registration or game-specific parser command is required. Names are case-sensitive. Each root scenario starts with a snapshot of the event counters; events from before that snapshot are ignored. Events emitted during the scenario are buffered even if the wait has not been reached yet. Each wait consumes one occurrence of the specified event, and nested macros share the same cursor. The service uses Sparkle ProtectedData so worker threads can safely emit events. On a matching optional failure event the scenario aborts with the event name. Stopping or finishing a scenario discards its cursor. In Release, the emission macro expands to a no-op without evaluating the argument, and the service itself is not declared or compiled.

The `gifshot-ui` command records the full widget tree, including menus and the debug console. `gifshot` continues to capture the world only. The demo scenarios use synthetic input to exercise the actual new-game form, console submission, and exploration across chunk boundaries. During asynchronous barriers, UI captures continue while simulation time is held for deterministic assertions. Synthetic console submissions are queued into the current scenario before the next macro line; ordinary live submissions remain rejected while a macro is running (except `/stop`).

## Step-by-step visual review

Use `snapshot-ui NewGame/01-main-menu.png` in an automated macro to capture the entire game widget tree as a PNG, including menus, console and HUD. Paths are relative to the capture directory; parent directories are created automatically. `snapshot` remains world-only for existing scenarios. The CI publishes the numbered images under `NewGame/`, `ConsoleTeleport/` and `ChunkStreaming/` in Gameplay-Captures. Existing movement GIF tests remain available. The after-create-click screenshot records the actual state at that moment; it does not require a dedicated loading screen to exist.
