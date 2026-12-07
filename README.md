# Ultravox Client SDK (Godot)

This is an unofficial Godot client library for [Ultravox](https://ultravox.ai). It lets games and apps built
with Godot 4.5+ hold real-time voice conversations with Ultravox agents. For example, an NPC can
talk with the player, with its voice playing from the NPC's position in the world.

[![Godot Asset Library](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fgodotengine.org%2Fasset-library%2Fapi%2Fasset%2F5650&query=%24.version_string&prefix=v&label=Godot%20Asset%20Library&color=orange)](https://godotengine.org/asset-library/asset/5650)

The SDK is a pure GDScript addon built on the
[godot-livekit](https://github.com/NodotProject/godot-livekit) GDExtension, which provides the
WebRTC transport Ultravox calls use.

## Platform support

| Platform | Status |
| --- | --- |
| Linux (x86_64), Windows (x86_64), macOS (arm64, x86_64) | Supported (Linux is tested). godot-livekit's release builds need macOS 12.3 or later, and on Linux, glibc 2.38 or later (e.g. Ubuntu 24.04) and PipeWire, Wayland, and X11 client libraries. |
| Web | Supported (tested in Chrome). See [Web exports](#web-exports). |
| Android (arm64, x86_64), iOS (arm64) | godot-livekit supports these as of v0.4.0, so this SDK should work, but it hasn't been tested on them yet. See godot-livekit's [Android and iOS](https://github.com/NodotProject/godot-livekit#android-and-ios) setup. |

## Installation

1. Install godot-livekit (v0.4.0 or later): in the Godot editor's **AssetLib** tab, search for
   **Godot LiveKit** and install it. (Alternatively, download `godot-livekit-release.zip` from its
   [releases](https://github.com/NodotProject/godot-livekit/releases) and copy its
   `addons/godot-livekit` folder into your project's `addons/` folder.)
2. Install this SDK the same way: search the **AssetLib** tab for **Ultravox SDK**. (Alternatively,
   copy this repository's `addons/ultravox` folder into your project's `addons/` folder.)
3. Enable **Project Settings > Audio > Driver > Enable Input** so calls can use the microphone.
4. Optionally enable the Ultravox plugin (**Project > Project Settings > Plugins**). The plugin
   only warns about missing setup; the SDK works without it.
5. Restart the editor so the GDExtension loads.

On macOS, exported games also need a microphone usage description. Set it under **Export >
macOS > Privacy > Microphone Usage Description**.

### Echo cancellation

The SDK removes the agent's voice, and any other game audio, from the player's microphone, so the
agent doesn't hear and respond to itself when the player isn't using headphones. This needs
godot-livekit v0.4.0 or later. With older versions, the SDK warns that it's unavailable. In web
exports, the browser does this instead.

### Web exports

- In the Web export preset, enable **Extensions Support** and leave **Thread Support** off, as
  godot-livekit's web build requires.
- Browsers only allow microphone access on pages served over HTTPS (or from `localhost`), and ask
  the player for permission when a call starts.
- Browsers don't start a page's audio until the player has clicked or pressed a key on it, so
  start calls after that, e.g. from a Join button. Until then, a call has no audio.
- The browser applies its own echo cancellation, noise suppression, and gain control to the
  microphone, whatever the session's settings for these are.

## Quick start

Add an `UltravoxSession` node to your scene, then join a call:

```gdscript
@onready var session: UltravoxSession = $UltravoxSession

func _ready() -> void:
    session.status_changed.connect(func(status): print("Status: ", UltravoxSession.Status.keys()[status]))
    session.transcripts_changed.connect(func(): print(session.transcripts.back()))
    session.join_call(join_url)
```

The session leaves its call automatically when it leaves the scene tree.

Join URLs come from creating a call with the Ultravox API. Create calls on your server to avoid
leaking your API key. See the [docs](https://docs.ultravox.ai) for more info.

## Signals

- `status_changed(status)`: the session's status changed.
- `transcripts_changed`: a transcript was added or updated. Read them from `session.transcripts`.
- `data_message(event)`: any [data message](https://docs.ultravox.ai/datamessages) was received,
  including those the SDK handles itself. Call `event.prevent_default()` to suppress the SDK's
  handling of the message (`event.message` is the parsed message).
- `error(message)`: the session ended unexpectedly, for example because the network dropped the
  call's media connection. Emitted immediately before the session's final `status_changed`
  signals. Not emitted when a call ends normally.
- `mic_muted_changed(muted)` / `speaker_muted_changed(muted)`: mute state changed.

Methods that can fail (such as `join_call` and `send_text`) return a Godot `Error` and log the
reason with `push_error`.

## Session status

`session.status` is one of the `UltravoxSession.Status` values:

| Status | Description |
| --- | --- |
| `DISCONNECTED` | The session is not connected and not attempting to connect. This is the initial state. |
| `DISCONNECTING` | The client is disconnecting from the session. |
| `CONNECTING` | The client is attempting to connect to the session. |
| `IDLE` | The server has disconnected from the call. |
| `LISTENING` | The client is connected and the server is listening for voice input. |
| `THINKING` | The client is connected and the server is considering its response. The user can still interrupt. |
| `SPEAKING` | The client is connected and the server is playing response audio. The user can interrupt as needed. |

## Transcripts

`session.transcripts` holds `UltravoxTranscript` objects with these fields:

- `text`: the possibly-incomplete text of an utterance.
- `is_final`: whether the text is complete or the utterance is ongoing.
- `speaker`: `UltravoxTranscript.Role.USER` or `.AGENT`.
- `medium`: `UltravoxTranscript.Medium.VOICE` or `.TEXT`.
- `ordinal`: the transcript's position in the conversation.

## Agent audio and positional voices

By default, agent audio plays through an internal `AudioStreamPlayer` on the `agent_audio_bus`
bus (`Master` by default). To place the voice in the world, set `agent_audio_player` to an
`AudioStreamPlayer2D` or `AudioStreamPlayer3D`, for example one attached to an NPC:

```gdscript
session.agent_audio_player = $Npc/VoicePlayer  # an AudioStreamPlayer3D
```

The SDK replaces that player's stream during calls. `session.get_agent_level()` and
`session.get_mic_level()` return current audio levels from 0 to 1. Use them for speech
indicators or simple mouth animation. The agent level is measured as the agent is heard, so it
includes the player's volume and its distance attenuation: a faraway NPC's level is low.

Calls keep running while the game is paused, whatever the session's `process_mode`, and so does
the default agent player. An `agent_audio_player` you provide follows its own `process_mode`.

## Client tools

Register implementations for
[client tools](https://docs.ultravox.ai/tools/custom/client-tools) the call's agent may use.
The implementation receives the tool's parameters as a `Dictionary`. It returns a `String`
result, or a `Dictionary` with `"result"` and `"responseType"` keys and optional
`"agentReaction"` (an `UltravoxSession.AgentReaction`) and `"updateCallState"` keys. To report a
failure, return `{"error": "some message"}`. Implementations can be coroutines that use `await`.

```gdscript
session.register_tool_implementation("openDoor", func(params: Dictionary) -> String:
    var door := get_node(params["doorName"])
    await door.open()
    return "The door is open."
)
```

## Other methods

- `send_text(text, urgency, placement)`: sends a user message via text. `urgency` is an
  `UltravoxSession.TextMessageUrgency` and `placement` is an
  `UltravoxSession.TextMessagePlacement`. Both default to the server's defaults.
- `set_output_medium(medium)`: switches the agent between voice and text output
  (`UltravoxTranscript.Medium`).
- `send_data(message)`: sends any [data message](https://docs.ultravox.ai/datamessages).
- `mute_mic()`, `unmute_mic()`, `toggle_mic_mute()`, `is_mic_muted` (settable): control the user's mic.
- `mute_speaker()`, `unmute_speaker()`, `toggle_speaker_mute()`, `is_speaker_muted` (settable): control
  the agent's audio.

## Configuration

These are set on the `UltravoxSession` node, most of them in the Inspector:

- `additional_messages`: extra data message types to receive (e.g. `["debug"]`).
- `agent_audio_player` and `agent_audio_bus`: see above.
- `echo_cancellation`, `noise_suppression`, `auto_gain_control`: WebRTC audio processing for
  the mic (all on by default; each requires godot-livekit v0.4.0 or later, and the browser
  handles them in web exports).
- `mic_stream`: the `AudioStream` that provides the user's audio. Defaults to an
  `AudioStreamMicrophone`. Set it to another stream to feed the call recorded or generated audio.

## Differences from the web SDK

- Agent video tracks are not supported.
- WebRTC configuration (e.g. forcing TURN relay) isn't supported because godot-livekit doesn't
  expose it.

## Example

`example/example.tscn` (this project's main scene) is a minimal call UI. Paste a call's joinUrl
and press Join. If the call includes a `changeBackgroundColor` client tool with a `color`
parameter, the agent can recolor the scene.

## Development

```shell
scripts/setup.sh      # installs godot-livekit and GUT into addons/
scripts/test.sh       # runs all tests headlessly (set GODOT to your Godot binary if it isn't `godot`)
scripts/test_web.sh   # runs the integration tests in a web export, in headless Chrome
```

Unit tests run against an in-memory room backend and a local websocket server. Integration tests
(`test/integration`) make real calls. They run only when `ULTRAVOX_API_KEY` is set, which can
come from a `.env` file at the repo root, and they cost a few cents per run.

`scripts/test_web.sh` needs Godot's web export templates, `google-chrome`, and `python3`. It only
runs the integration tests, since the unit tests' local websocket server isn't available on the
web.

### Releasing

1. Update the version in `addons/ultravox/plugin.cfg` and `UltravoxSession.SDK_VERSION` (a unit
   test checks they match), and merge that to `main`.
2. Tag the merge commit with the version and push the tag, e.g. `git tag v0.1.1 && git push origin v0.1.1`.
   The release workflow checks the tag matches `plugin.cfg`, runs the tests, and publishes a
   GitHub release.
3. Once the release is published, edit the
   [Asset Library listing](https://godotengine.org/asset-library/asset/5650): set its version to
   the new version and its download commit to the tagged commit, then submit the edit for review.
