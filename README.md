# Polski 🇵🇱

An [Omarchy](https://omarchy.org) shell plugin for learning Polish a few seconds at a time, aimed at an exchange semester in Kielce. The phrases include the UJK university, MZK buses, the Rynek, Kadzielnia and the train to Kraków.

- **Bar:** shows a Polish phrase. Hover to see its meaning and the countdown to your trip.
  - Left click: open the card.
  - Right click: hear the phrase (active mode) or show another one (quiet mode).
  - Middle click: switch mode.
- **Micro-challenges:** arrive every 45 minutes of *real* use. Minutes away from the keyboard don't count.
  - They are postponed while something is fullscreen or another app is using the microphone (for example, during a call).
- **Active mode** (desktop): press `Super+Alt+P`, say the phrase, and press it again.
  - OpenAI transcribes what you said, scores it, gives you a one-line pronunciation tip, and plays the phrase in a native voice.
- **Quiet mode** (laptop, in class): no sound and no microphone. Think of the answer, reveal it, and rate yourself.
- The mode is picked automatically: a machine with a battery is quiet, one without is active. Override it with `polski mode active|quiet|auto`.
- Spaced repetition decides what comes next: phrases you miss come back sooner. 111 phrases are grouped in 4 phases: sounds and greetings, survival, social, and full sentences.

## Install

Requirements: Omarchy, Python 3, PipeWire (`pw-record`), and `mpv` or `ffplay`. There are no Python packages to install.

```bash
cp .env.example .env    # add your OPENAI_API_KEY (needed for voice; quiet mode works without it)
./install.sh
```

`install.sh` does three things:
- links `polski` into `~/.local/bin`
- copies the plugin into `~/.config/omarchy/plugins/zezenta.polski` and puts it on the bar
- adds `Super+Alt+P` to `~/.config/hypr/bindings.lua` (after backing the file up)

## Settings: `~/.config/polski/config.json`

```json
{ "travel_date": "2027-03-01", "gender": "m", "interval_minutes": 45, "new_per_day": 6 }
```

- `gender`: `"m"` or `"f"`. Some Polish phrases change with the speaker's gender (*studentem*/*studentką*, *zgubiłem*/*zgubiłam*).
- `openai`: overrides the models. The defaults are `gpt-4o-transcribe`, `gpt-5-mini` and `gpt-4o-mini-tts` with the voice `coral`.
- Your own phrases go in `~/.config/polski/custom.json`. You can also add them from the command line:
  `polski add "Gdzie jest Żabka?" "Where is a Żabka?" "GJEH yest ZHAHB-kah"`

Progress is stored in `~/.local/state/polski/progress.db`, and spoken audio is cached in `~/.cache/polski/`.
