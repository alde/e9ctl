# e9ctl

Configure the SOLAKAKA E9 MMO mouse on macOS. The vendor only ships a Windows
installer and a WebHID page; this talks to the same onboard memory directly.

## Build

```bash
make install        # release build into ~/.local/bin (PREFIX=... to change)
make test
```

`make test` works around a Command Line Tools quirk: without Xcode, SwiftPM
cannot find Swift Testing. See the comment in the [Makefile](Makefile).

The mouse's config channel sits on its keyboard interface, so macOS requires
**Input Monitoring** for whatever runs `e9ctl` (your terminal app): System Settings →
Privacy & Security → Input Monitoring.

## Use

```bash
e9ctl set lighting meteor-shower      # or: set lighting 6
e9ctl set polling-rate 1000
e9ctl set dpi 800,1600,3200 --active-stage 2
e9ctl set button 3 key:⇧⌘4
e9ctl set sleep 10
e9ctl get status                      # what the mouse reports: DPI stage, polling rate, sensor
e9ctl get config                      # what e9ctl last wrote to the mouse
e9ctl get buttons                     # button numbers and factory functions
e9ctl get functions                   # what a button can do
e9ctl get keys                        # key names for key:<chord> and macros
e9ctl get lighting-modes
e9ctl apply -f e9.json                # write a whole config file
e9ctl apply                           # rewrite the saved config, e.g. after a reset
e9ctl reset --yes                     # factory reset
```

`set` and `apply` accept `--dry-run`. `e9ctl set --help` lists every setting.
Settings live in the mouse, so `e9ctl` is only needed when changing them.

### The saved config

The mouse cannot report its button map or DPI stages back, and takes the
button map, power and sensor settings only as a whole. So e9ctl keeps a record
of what it wrote in `~/.config/e9ctl/config.json` (or `$XDG_CONFIG_HOME`).
`set button 3 ...` changes button 3 and rewrites the others from that record,
not from factory defaults. Every successful `set` and `apply` updates it,
section by section. If you change the mouse with another tool, run
`e9ctl apply -f` with a full config to bring the record back in line.

## Output

Output follows kubectl: `get` prints a table with upper-case headers and
`<none>` for empty cells, `apply` prints one `<section> configured` line per
section, and `-o json` gives JSON on both (lists are wrapped in `{"items": [...]}`).
`apply -f -` reads the config from stdin.

```console
$ e9ctl get status
CONNECTION   DPI-STAGE   POLLING-RATE   MAX-POLLING-RATE   LIGHTING             BATTERY   SENSOR
usb          2           250Hz          1000Hz             colorful-streaming   <none>    3311

$ e9ctl get status -o json | jq .pollingRate
250
```

`apply -o json` includes the exact frames written to the mouse, in hex.

### Terminal status (OSC 7501)

`apply` and `reset` report progress with the
[OSC 7501 Program Status Protocol](https://www.superlogical.com/rex/docs/build/program-status)
(revision 0.4): `working` with a percentage while writing, then `done` or
`error` before exiting, and `idle` if interrupted with Ctrl-C. Reports go to
stderr and only when stderr is a terminal, so pipes, files and CI logs never
see escape sequences, and stdout stays parseable. Terminals without support
ignore them.

## Config

`e9ctl defaults > e9.json` prints the factory settings as a starting point.

Every section is optional; only present sections are written.

```json
{
  "buttons": {
    "1": "key:f13",
    "2": "key:⇧⌘4",
    "8": "media:play-pause",
    "10": "macro:burst"
  },
  "macros": {
    "burst": { "mode": "repeat", "count": 3, "steps": ["tap:1@40", "tap:2@40"] }
  },
  "dpi": { "stages": [800, 1600, 3200], "activeStage": 2 },
  "pollingRate": 1000,
  "liftOffMillimetres": 1,
  "lighting": "breathing",
  "power": { "sleepMinutes": 10, "wakeOnMove": true, "lightsOffWhileMoving": false },
  "sensor": { "angleSnap": false, "motionSync": true, "rippleControl": false }
}
```

Key chords take macOS symbols (`key:⇧⌘4`) or words (`key:cmd+shift+4`,
with `ctrl`, `alt`/`option`, `shift`, `cmd`), or a mix. Output always uses the
symbols, in menu order (⌃⌥⇧⌘).

The firmware only accepts the whole button map at once and cannot report it
back, so when `buttons` is present, any button you leave out reverts to its
default. Button 13 (left click) cannot be remapped, and button 14 cannot run
macros; the vendor driver enforces the same.

Macro modes: `repeat` (the default; plays `count` times, default 1), `while-held`
(plays until the button is released) and `until-key-press` (plays until any key
is pressed). Steps are `down:<key>`,
`up:<key>`, `tap:<key>`, `wheel:up|down`, each with an optional `@<ms>` pause
afterwards (max 4095).

## Caveats

- Reverse-engineered from the vendor's web driver; see [PROTOCOL.md](PROTOCOL.md).
- The firmware ignores a command that reuses the previous sequence number, and
  acknowledges it anyway. `e9ctl` starts each run at a random number, so roughly
  one run in 256 may have its first command dropped. Re-running `apply` is
  harmless.
- Verified on a real E9 (wired), by reading the mouse's status back or watching
  its output: polling rate, lighting mode, DPI stage values and active stage,
  button remapping, macros (keys and delays), sleep time and wake-on-move.
  Lift-off distance, angle snap, motion sync and ripple control are accepted by
  the mouse, but their effect has not been measured. The 2.4G dongle is untested.
