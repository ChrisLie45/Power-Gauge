# Tests, CI and releases: `TestModes/`, `scripts/test.sh`, `Tests/`, `.github/`

## Test modes

Test modes are flags of the app itself; `main.swift` calls `TestModes.run()` before the app
starts, right after `Usage.printIfAsked()` handles `--help`. The main ones:

| Flag | What it does |
|---|---|
| `--parse` | Reads a powermetrics sample |
| `--csv-check` | Records a sample stream to CSV |
| `--survey-check` | Replays a throttle survey |
| `--kernel-windows`, `--kernel-check` | Made-up and this Mac's kernel readings |
| `--snapshot` | The dashboard with made-up readings, to a PNG; `--light`, `--dark`, `--hover`, `--mac-pro`… |
| `--app-check` | The real `AppDelegate` offscreen, with a stand-in for powermetrics, through starting, falling back, recording, stopping and quitting |
| `--gpu-check`, `--smc`, `--report` | Live readings, for hardware work |
| `--chip-keys` | Each Apple Silicon chip's SMC temperature keys |
| `--gpu-load` | Keeps a GPU busy, to load it while watching the readings |

None needs a password, shows anything on screen, or touches saved settings. Look at UI changes
offscreen with `--snapshot`, not screenshots; there are no picture tests.

## `scripts/test.sh`

- **Runs** the test modes and compares their output with `Tests/expected/`. The script's header
  lists every test. Output goes to `build/tests/`.
- **Child checks:** the kernel, root-script and app checks must exit successfully and report
  results. A crash, an empty report or an AppKit constraint conflict fails the suite.
- **On any Mac:** the tests of Intel readings name Intel's platform, so they give the same
  output on a Mac with Apple Silicon, which runs the app's arm64 slice. To test the x86_64 slice
  there, run the script under Rosetta: `arch -x86_64 scripts/test.sh --no-build`.
- **`--platform intel`** goes with `--stream` to read an Intel Mac's samples as one, whatever Mac
  reads them; the print tests pass it.
- **`--update`** re-records the expected output, for intended changes only.
- **Test data:** `Tests/fixtures/` holds real powermetrics samples and two throttle surveys (a
  2019 and a 2014 MacBook Pro), recorded with `scripts/throttle-survey.sh`. They are the evidence
  for the throttling rules ([throttling.md](throttling.md)). `Tests/fixtures/apple-silicon/`
  holds an M1 Max's samples, idle and with every core and the GPU busy, which `--parse` and
  `--csv-check` read with `--platform apple-silicon`; there is no Apple Silicon survey yet. The
  SMC's readings in the Apple Silicon recording are made up, and `chip-keys` checks the table
  of each chip's temperature keys, since the SMC itself can't be tested on a build server.

## CI

`.github/workflows/build.yml` checks the style, builds the universal app, and runs the tests on a
macOS 26 Intel runner. It then tests the same build on macOS 15 Intel, and on macOS 26 with Apple
Silicon, which runs the arm64 slice. A release needs all three to pass. Build and test jobs have
read-only repository access; only the release job can write tags and releases.

## Releases

When a push to `main` passes CI and the version in `Resources/Info.plist`
(`CFBundleShortVersionString`) has no release yet, that version is released. The commit is
tagged `v<version>`, `Power-Gauge-<version>.zip` (made with `ditto`) is attached, and the notes
are `.github/release-notes.md` followed by GitHub's generated list of changes. To release, raise
the version and push.
