# DEsk 0.2.2 text input and IBus spike

DEsk 0.2.2 is a wlroots compositor with its own window manager. It implements the Wayland text-input-v3 server protocol and acts as the IBus (Intelligent Input Bus) client for text entry. A focused app creates a text input object and receives preedit and commit strings from DEsk. DEsk sends keys to IBus first and types only the keys IBus does not take. IBus is therefore needed as a daemon and engine set, but not as a compositor input-method service.

## Protocols and interfaces

Paths are relative to the DEsk checkout at `~/desk/DEsk`.

| Protocol or interface | Who provides it | Who consumes it | DEsk status |
| --- | --- | --- | --- |
| `zwp_text_input_manager_v3` and `zwp_text_input_v3` (text-input-v3) | DEsk, through wlroots `wlr_text_input_manager_v3` | Focused app, which creates the text input; DEsk, which acts as the input method (IM) | Provided and used |
| IBus private bus, `org.freedesktop.IBus`, `CreateInputContext` and `ProcessKeyEvent` | `ibus-daemon` | DEsk | DEsk is a client |
| fcitx5 session bus, `org.freedesktop.Fcitx5.Controller1` | `fcitx5` | DEsk | Label only, not an input path |
| sd-bus | systemd or libsystemd | DEsk | Used for IBus and fcitx5 |
| `zwp_input_method_manager_v2` (input-method-v2) | Not provided by DEsk | Would be an IM client or compositor | Not implemented; not needed by DEsk apps |
| `zwp_virtual_keyboard_manager_v1` | Not provided by DEsk | Would be an IM server | Not implemented; DEsk types through its seat |

## How DEsk reaches IBus

At startup, `desk_ime_init` (src/ime.c:709) looks for the IBus private bus. `ibus_address` (src/ime.c:226) uses `IBUS_ADDRESS` if set, else the newest file under `$XDG_CONFIG_HOME/ibus/bus`, falling back to `~/.config/ibus/bus`. It reads `IBUS_ADDRESS` and `IBUS_DAEMON_PID` from that file and checks that the daemon is still alive (src/ime.c:254-296).

`ibus_connect` (src/ime.c:299) opens an sd-bus client and asks `org.freedesktop.IBus` for `GlobalEngine`. It also watches `GlobalEngineChanged` (src/ime.c:177-185, 315-316). `desk_ime_tick` (src/ime.c:743-760) retries every 5 seconds, so DEsk recovers if IBus starts later.

When text entry begins, `desk_ime_typing_begin` (src/ime.c:517) creates an input context named `DEsk`, then calls `SetCapabilities` and `FocusIn` (src/ime.c:488-513). DEsk keeps the context path and listens for `CommitText`, `UpdatePreeditText`, `UpdatePreeditTextWithMode`, `ShowPreeditText`, `HidePreeditText`, `UpdateLookupTable`, and `ForwardKeyEvent` (src/ime.c:442-486).

Key routing happens in `ti_key_in` (src/wm.c:27867). It calls `desk_ime_typing_key` (src/ime.c:580), which sends `ProcessKeyEvent` to IBus. If IBus does not take a key on press, DEsk sends that key to the focused surface with `wlr_seat_keyboard_notify_key` (src/wm.c:28321). If IBus returns a key with `ForwardKeyEvent`, DEsk types it as typed (src/ime.c:477-486). A queue holds keys while IBus answers, and `ti_timeout` (src/wm.c:27571) releases them after 800 ms, so a slow engine cannot freeze the desk.

For preedit and commit, `on_ic_signal` (src/ime.c:442) receives IBus signals. DEsk sends preedit with `wlr_text_input_v3_send_preedit_string` and converts the IBus character cursor to a byte cursor (src/wm.c:27491-27507). It sends an empty preedit before a commit, then the commit string and `done` (src/wm.c:27483-27489). The app applies these in the order the protocol defines.

`ti_attach` (src/wm.c:27685) starts DEsk's IBus context when a text input becomes focused. `server_new_text_input` (src/wm.c:27765) registers the object and sends `enter` when its client has focus. `seat_kb_focus_change` (src/wm.c:27840) sends `leave` and `enter` as keyboard focus moves. `ti_detach` (src/wm.c:27703) resets and destroys the IBus context. `desk_type_text` (src/wm.c:32735) injects text through the same path for DEsk commands.

For app windows, DEsk passes no lookup callback to IBus, so IBus shows its own candidate window. DEsk gives IBus the cursor rectangle with `desk_ime_typing_cursor` (src/wm.c:27626) and places IM windows under it. For DEsk's own text fields, DEsk passes a lookup callback and shows candidates itself; see `include/ime.h:19-31`.

If IBus is absent, `desk_ime_typing_begin` returns false and callers type keys themselves (src/ime.c:517-525). DEsk does not use fcitx5 as an input engine. It asks fcitx5 only for its current input method label (src/ime.c:635-710).

## What a focused application must do

The app must create a `zwp_text_input_v3` object from the `zwp_text_input_manager_v3` global and use it for a text field. It calls `enable` when that text field gains focus and `disable` when focus leaves the text field. It must handle `enter`, `leave`, `preedit_string`, `commit_string`, and `done`.

On preedit, DEsk sends the composing text and the cursor in bytes. The app or its toolkit IM shows the composing text inline, with the cursor at that offset. On commit, DEsk sends an empty preedit, the committed string, and `done`. The app replaces the preedit with a caret, inserts the commit string at the caret, and clears the composing text.

Toolkits:

- GTK3 (GIMP Toolkit): use the Wayland text-input-v3 support in GTK. GTK creates and enables the text input and renders the preedit and commit. DEsk is the IM behind it.
- GTK4: the same model with GTK4's Wayland text-input support. Use a GTK4 build with Wayland text input enabled.
- Qt (a cross-platform C++ toolkit): use the Qt Wayland text-input-v3 plugin in a Qt text control. Qt creates the object and routes the events to the widget.
- Terminal: the terminal emulator must create a text input for the active pane and route preedit and commit to its terminal widget. A terminal without text-input-v3 support will not show preedit.

The app does not implement an input method and must not start its own IBus client for the same text field. DEsk is the IBus client. Xwayland apps do not get this path; they use the X Input Method (XIM) or X Keyboard Extension (XKB).

## U7 go/no-go

Go. Add the IBus stack, `ibus-gtk4`, `ibus-typing-booster`, `emoji-picker`, and the Korean, Japanese, and Chinese engines. One reason: DEsk is already its own IBus client (src/ime.c:517-760), so the packages supply the daemon and engines DEsk needs without a new compositor protocol.

## U7 test plan

Language: Korean. Engine: ibus-hangul. Candidate window: a plain text entry window that DEsk can focus.

1. Use a GL/DRM host (a GPU with a direct rendering manager device) and a real keyboard. Do not use pixman or a virtual display for the functional checks.
2. Start the DEsk session and let `ibus-daemon` and `ibus-hangul` start. Confirm the engine is selected.
3. Focus the candidate window. Type Hangul jamo and check that preedit appears and commit inserts the wanted syllable.
4. Repeat in one GTK app, one Qt app, and one terminal app. Check caret placement, backspace, and mode switch in each.
5. Record the result as functional only on a GL/DRM host with a real keyboard. A pixman or headless run can only prove that `ibus-daemon` starts and that DEsk connects to it. It cannot test key routing, preedit, or commit.

## Known limits

- DEsk does not implement `zwp_input_method_manager_v2` or `zwp_virtual_keyboard_manager_v1`. Apps that require those protocols need a different session or a DEsk change.
- DEsk supports IBus only. fcitx5 is label-only; there is no fcitx5 input path in this spike.
- Xwayland apps do not use the text-input-v3 path. They get normal X keys and XIM or XKB.
- Terminal preedit depends on the terminal emulator's text-input-v3 support. Some terminals show no preedit and may lose composed text.
- Candidate placement depends on the app sending a cursor rectangle. Apps that do not send one may place candidates at a default position.
- A slow IBus engine can delay typing. The key queue has an 800 ms timeout, so keys are released rather than blocked forever, but a composing key can be lost.
- This is a spike document. It changes no package and no image.