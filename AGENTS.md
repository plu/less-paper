# Conventions

Instructions for any AI agent working in this repository.

## Comment Style

**Never write `///` doc comments. Never write `/** ... */` doc comments. Only ever `//`.**

This applies everywhere — types, properties, methods, initialisers, test helpers. No exceptions,
including when adding to a file that still contains old-style doc comments.

Comment only when something is **exceptional** — when a future reader would otherwise stop and
wonder why the code is the way it is. A comment earns its place by explaining a non-obvious
constraint, a subtle trap, or a decision that looks wrong until you know the reason.

```swift
// Reading state at delivery rather than capturing it: a keystroke would otherwise report a
// search type the user has since changed.
case .searchDebounced:
    return .runFilterUpdated(state)
```

Do **not** restate what the code already says:

```swift
// Wrong — adds nothing.
/// The current sort direction
private let direction: SortDirection
```

## `@ViewAction` views send with `send`, never `store.send`

In a view annotated `@ViewAction(for:)`, the macro generates a `send` that wraps the action in
`.view(…)`. Calling `store.send` there compiles but emits:

> Do not use 'store.send' directly when using '@ViewAction'

It applies to `task` and other modifiers too, not just button actions — the trailing `.finish()`
works the same either way:

```swift
// Wrong — warns.
.task { await store.send(.view(.onAppear)).finish() }

// Right.
.task { await send(.onAppear).finish() }
```

Views without the macro — `DocumentBulkEditGenericValueView` is one, because it is generic — keep
using `store.send(.view(…))`. Check for the annotation before copying a line between views.

A local build is warning-tolerant, so a new warning is easy to miss. When touching a view, skim the
build output for its file — **on CI the same warning is an error**, see
[Warnings are errors, but only on CI](#warnings-are-errors-but-only-on-ci).

## Confirmations use `ConfirmationPopupView`, never the system dialog

**Never use `.confirmationDialog`, `.alert`, or `ConfirmationDialogState`.** Every confirmation in
this app goes through `PopupPresenter` and `ConfirmationPopupView`.

The system dialog is not just off-brand — inside a presented sheet it renders as a clipped popover
anchored to the wrong edge, and the cancel button can be pushed off screen entirely. The custom
popup is presented by `PopupPresenter` above everything and is unaffected.

The shape is a `@DependencyClient` presenter that returns whether the user confirmed, with the
reducer awaiting it inside an effect. `DocumentDeleteConfirmationPresenter` and
`DocumentNoteDeleteConfirmationPresenter` are the two to copy:

```swift
// Wrong — off-brand, and clipped inside a sheet.
state.destination = .confirmation(.confirmDelete(name: state.tag.name))

// Right.
return .runConfirmDelete(noteId: noteId)
```

```swift
static func runConfirmDelete(noteId: Note.Id) -> Self {
    @Dependency(\.documentNoteDeleteConfirmation.present)
    var presentConfirmation

    return .run { send in
        guard await presentConfirmation() else {
            return
        }
        await send(.deleteConfirmed(noteId))
    }
    .cancellable(id: CancelID.confirmDelete)
}
```

For the common case — deleting a named record — there is one shared presenter already:
`Components/Popup/DeleteConfirmationPresenter.swift`. It takes the entity title and the record's
name and renders `Delete tag` over `Do you really want to delete "Inbox"?`:

```swift
@Dependency(\.deleteConfirmation.present)
var presentConfirmation

guard await presentConfirmation(.deleteTag, name) else {
    return
}
```

Reach for that first. Write a presenter of your own only when the popup needs custom content, as
`DocumentBulkEditConfirmationPresenter` does.

## Every module owns its strings

Each framework module carries its own `Modules/<Name>/Resources/Localizable.xcstrings`. **There is
no shared catalogue.** A new user-facing string goes into the catalogue of the module that displays
it, in both `en` and `de`, with `"extractionState": "manual"`, keys sorted alphabetically.

One catalogue used to be globbed into all ~30 framework targets, which made every new string dirty
every target: a PR touching one module took 222s, the same PR plus one string took 1711s. The split
is what removed that, and anything that reintroduces a shared catalogue brings the 1711s back.

**A module can only use the strings in its own catalogue.** `STRING_CATALOG_GENERATE_SYMBOLS`
emits `LocalizedStringResource.cancel` as `internal` to whichever target compiles the catalogue, so
no symbol crosses a module boundary. Two modules that both show *Cancel* each get their own `cancel`
key — **the duplication is the design, not an oversight.** It measures 1.30x across the project,
and it is what buys back the rebuild time without giving up symbol generation.

The compiler catches a string you have not added, but says it two different ways:

```
// No other module defines it.
error: type 'LocalizedStringResource' has no member 'save'

// Another module does define it — same problem, different message.
error: 'import' is inaccessible due to 'internal' protection level
```

Both mean: add the key to *this* module's catalogue. Copy the entry verbatim from whichever module
already has it, translation included, so the two do not drift.

Three more things worth knowing:

- **The catalogue reaches the target through the buildable folder, not a `resources:` glob.**
  `Module+Targets.swift` sets `resources` only for `.app`; frameworks pick the file up because
  `Modules/<Name>` is a synchronized folder. Creating the file is the whole job — no manifest edit.
- **Modules with no user-facing text have no catalogue at all** — `ApiImplementation`,
  `ImageFeature`, `Logging`, `SnapshotSupport` and the test-support modules. Do not add an empty one
  for symmetry; that puts the module back on the rebuild path for every string change.
- **The symbol is derived from the key, not equal to it.** `asnType.equals` becomes
  `.asnTypeEquals`, and a key that collides with a keyword is declared backticked (`` `import` ``)
  while the call site stays `Text(.import)`. Anything grepping for usages has to account for both,
  and for `Label(.edit, systemImage:)` — a resource in first position, which is what an earlier
  audit missed when it wrongly concluded `edit` and `Tag` were dead.

**`@testable import` re-exposes those internal symbols**, so a test target that `@testable import`s
two modules which both define `cancel` gets an ambiguity error rather than a missing-member one.
Every test module imports exactly one product module today except `ApiImplementationTests` and
`DocumentsFeatureTests`, and neither of those uses a string symbol. Keep it that way; if a test
needs one, reach for it through the single module under test.

Finally, a log line to ignore. Any build that compiles more than one catalogue prints, once or
twice per catalogue-owning target:

```
Internal Error: DecodingError.dataCorrupted: Data was corrupted. Debug description: Corrupted JSON. Underlying error: unexpected end of file
```

It is **not** a broken catalogue and it fails nothing. It appeared with the split, so it is new, but
it was chased down: `xcstringstool compile` and `generate-symbols` both exit 0 on every catalogue,
a single-catalogue build (`Components` alone) prints it zero times, and the built framework carries
the full key set — `ServersFeature.framework` ships all 23 keys in both `en.lproj` and `de.lproj`
with the right German values. It is Xcode's build system logging against itself when several
`CompileXCStrings` tasks run in parallel. Don't spend an afternoon on it.

## UI tests never mutate global server state

UI tests live in `AppUITests` and drive the real app against paperless-ngx. Each test creates its own
Paperless user, so every tag, correspondent, document type, storage path and saved view it creates is
owned by that user and invisible to every other test. The list a test opens starts empty.

`ShareApp` is the only harness app left, and it is permanent — it stands in for the share extension,
which XCUITest can otherwise reach only through another app's share sheet. **Do not add another
harness app.** A new feature gets a journey here instead.

**Never write a helper that deletes all of something.** `deleteAllTags()` and its kind are why the
old per-feature harness suites could not run in parallel, and they are gone.

Two exceptions, both probed against paperless-ngx 3.0.5:

- **Custom fields have no owner** and are global — every user sees every custom field. Namespace
  them by name (`uit-<id>-<label>`) and never assert on the total count of the custom field list.
- **Documents consumed from `docker/consume/` have no owner** and form a shared read-only corpus.
  Read from it freely; a test that needs to *modify* a document must upload its own first, with
  `Fixtures.uploadDocument(titled:token:)`. Pass the **test user's** token, never admin's: paperless
  owns a document to whoever created it, so an admin-owned document is invisible to the user the
  journey runs as. Delete it in `tearDown` — deleting the user does not cascade to its objects.

One trap that is not about ownership: **never delete the seeded server in a journey.** It is the
server the app is running on, so removing it logs the app out mid-test. A journey that needs to
exercise deletion adds a second server and deletes that one.

Tests always launch with a `UITestConfiguration`, even the onboarding journey that starts without a
server. Launching with no configuration at all would let the app read whatever `servers.json` the
simulator happens to hold, which is how a developer machine and a clean CI runner end up
disagreeing.

## Claude uses the dev instance at `192.168.64.1:8000`, and Docker only through the host

**Never run `mise run docker:start` or `colima` here.** Claude works from an Apple Virtual Machine
(`hw.model` is `VirtualMac2,1`, `kern.hv_support` is `0`), so colima's own VM cannot boot: *"Virtualization
is not available on this hardware"*. That has not changed and will not.

**`docker` itself can work, when the host forwards its socket in.** The host runs colima; forwarding
its socket over SSH gives this VM a working Docker CLI with no runtime of its own:

```bash
# On the host, once per session. -R, not -L: the socket is bound on the remote side, which is here.
ssh -fN -R /Users/admin/docker-host.sock:/Users/plu/.colima/default/docker.sock admin@<vm-ip>

# Here
export DOCKER_HOST=unix:///Users/admin/docker-host.sock
```

`sshd` refuses to bind over an existing file and `StreamLocalBindUnlink` is off by default, so a
dropped connection leaves a stale socket that makes the next attempt fail with *"cannot bind"*.
Delete it and reconnect.

**Containers started this way run on the host, not in this sandbox.** They share the host's ports,
disk and colima state — including the two paperless stacks that are always up:

| Project | Port | What it is |
|---|---|---|
| `paperless-dev` | 8000 | the instance every local test targets |
| `paperless-ci` | 9000 | what CI targets |

Both are someone else's working environment. Use a distinct `-p` project name, pick a port that is
free (8000, 8010, 9000 and 9010 are taken), and do not restart or remove a container you did not
create without saying so first.

Use the **dev instance running on the host** instead, at `http://192.168.64.1:8000` —
`192.168.64.1` is the host as seen from inside the VM, and `localhost` is not. Point the tests at it
by exporting `TUIST_PAPERLESS_TEST_URL`, which `Module+InfoPlists.swift` bakes into every bundle's
`PAPERLESS_TEST_URL` key, where `URL.testValue()` reads it. It otherwise defaults to the
`paperless-ci` instance at `http://localhost:9000`, and every test fails on a connection refused:

```bash
export TUIST_PAPERLESS_TEST_URL=http://192.168.64.1:8000
mise exec -- tuist generate --no-open
```

It is read at **generate** time, not at run time, so a `tuist test` after a generate that did not
carry the variable still targets port 9000. Export it for both.

This overrides the usual rule that verification runs against `paperless-ci` on port 9000: that
instance only exists where Docker does. Tests still create and delete their own users, so they are
as safe against the dev instance as against the CI one — but its data is real, so the "never mutate
global server state" rule above matters more here, not less.

## `gh` and `git push` authenticate through fnox

There is no `gh auth login` credential store on this machine and no git credential helper. Both
tools authenticate with `GH_TOKEN`, a fine-grained PAT kept in the **global** fnox config at
`~/.config/fnox/config.toml` — not in this repo's `fnox.toml`. The token is scoped to
`plu/less-paper` alone (contents, issues and pull requests read-write; actions and checks read), so
anything outside this repository comes back `403`. Pushing a change under `.github/workflows/` does
work: the `workflow` scope restriction applies to classic OAuth tokens, not to a fine-grained PAT's
contents write.

`~/.zshrc` sources `~/.env.sh`, which runs `eval "$(fnox activate zsh)"`. That hooks directory
changes and exports every secret in fnox's **default** profile, which is why `gh` just works in a
terminal — and, because an agent's shell here is initialised from the same profile, why `gh`,
`fnox` and `$GH_TOKEN` are all available there too, unwrapped. Wrapping in
`mise exec -- fnox exec --` is harmless and remains correct for a shell that was not initialised
that way.

`git push` needs more than the variable — git does not read `GH_TOKEN`, so it prompts for a
username and hangs until it times out into GitHub's device flow. Hand it a credential helper for
the single command:

```bash
GIT_TERMINAL_PROMPT=0 mise exec -- fnox exec -- git \
  -c 'credential.helper=!f(){ echo username=x-access-token; echo "password=$GH_TOKEN"; };f' \
  push -u origin <branch>
```

`GIT_TERMINAL_PROMPT=0` turns a credential failure into an immediate error instead of a hang.

When every call starts returning `403`, the PAT has expired. Re-mint it at
<https://github.com/settings/personal-access-tokens> and store it with
`cd ~ && fnox set --global GH_TOKEN`.

## Tasks read secrets from the environment, never with `fnox get`

No mise task calls `fnox get`. Every one reads a plain environment variable — `$ALTOOL_KEY_ID`,
`$DISTRIBUTION_CERTIFICATE`, `$TUIST_TOKEN` — and something upstream is responsible for putting it
there. Locally that is `fnox activate`'s directory hook, which exports the **default** profile on
entering the repository. In CI it is an explicit wrapper on the workflow step:

```yaml
- run: fnox exec -P ci -- mise ci:test:unit
```

**Only steps that need something are wrapped.** `ci:clean`, `simulators:prepare`, `metadata:lint`,
`release:resolve` and `release:tag` need no secret and invoke no `tuist`, so they stay bare and are
handed no credentials. Every step that runs `tuist` is wrapped, whether or not it needs the token
today: `tuist cache` talks to the server, and unauthenticated it fails rather than quietly warming
nothing.

**`TUIST_TOKEN` lives in the `ci` profile rather than the default one, and that placement is
load-bearing.** Tuist reads `TUIST_TOKEN` from the environment for every server operation, so in the
default profile it would sit in every shell opened in this repository and shadow the developer's own
`tuist auth login` session. Profiles inherit the top-level `[secrets]`, so `-P ci` still carries the
App Store Connect keys and the certificates — `fnox profiles` reports 16 secrets for `ci` against 15
for `default`. Writing to it needs the profile named:

```bash
fnox set --write-profile ci TUIST_TOKEN
```

Any secret a tool picks up from the environment by itself belongs in a non-default profile for the
same reason.

**Every workflow that runs `fnox exec` sets `FNOX_IF_MISSING: error` in its top-level `env`.** By
default fnox only warns about a secret it cannot decrypt and runs the command with that variable
unset, so the step fails later with an `unbound variable` that points nowhere near the cause. This
happened when the keys moved to post-quantum `age1pq1…` recipients while `mise.toml` still pinned a
fnox older than 1.52, the first release that reads `AGE-SECRET-KEY-PQ-1…` identities. Keep fnox at
1.52 or newer, and give any new workflow that calls `fnox exec` the same settings.

Those workflows also set `FNOX_CONFIG_DIR: /nonexistent` and `FNOX_AGE_KEY_FILE:
~/.config/fnox/age.txt`. fnox always layers the global `~/.config/fnox/config.toml` on top of the
project config, and on the runner that file holds secrets for other projects, encrypted to keys the
runner does not have. Under `error` those secrets would fail every step. fnox has no switch to skip the
global config, so `FNOX_CONFIG_DIR` points at a directory that has none. That also hides the default
identity, which lives in the same directory, so the key file is named explicitly.

## A pull request title is a commit message

**Every PR title takes a Conventional Commits prefix** — `feat:`, `fix:`, `docs:`, `chore:`,
`refactor:` — in the same voice as the commits inside it.

This is not tidiness. Pull requests here are **squash merged**, so the PR title *becomes* the commit
message on `main`, permanently, with the number appended. `git log origin/main` is a list of PR
titles:

```
feat: a tip jar in Settings (#28)
feat: open a document from a lesspaper:// link (#27)
chore: bump jdx/mise-action to v4 (#26)
```

Write the title as the line you want in that log, not as a headline for the PR page. A title that
reads well on GitHub and badly in `git log` is the wrong way round: the page is temporary and the
log is forever.

**One title in that history is already wrong** — `Give every module its own string catalogue (#29)`
— because it was written as a headline. It cannot be fixed now without rewriting `main`, which is
why it is worth getting right the first time rather than at review.

The prefix should match what the change is, not which branch it came from: a branch named
`chore/…` holding a user-visible fix still gets `fix:`.

## The App Store listing lives in `fastlane/metadata`

Downloaded from App Store Connect, committed, and uploaded by `deliver`, so changing a description
is a diff someone can review rather than a form with no history.

| Task | Does |
|---|---|
| `mise run metadata:lint` | checks every field against Apple's published limits — no API call |
| `mise run metadata:download` | overwrites the local files with what the store currently shows |
| `mise run metadata:release-notes` | renders the gitignored `release_notes.txt` from `changelogs/<version>.txt`, and refuses a `release:notes` draft |
| `mise run metadata:upload` | rewrites the listing text; screenshots and binary untouched |

The What's New is committed **per version** under `changelogs/`, never as `release_notes.txt` —
editing one shared file rewrites what the release currently in review says it contains, which has
happened. See [docs/releasing.md](docs/releasing.md).

**`fnox set KEY -d "description"` with piped stdin silently discards the value.** It stores the
description, prints `✓ Set secret`, and leaves the entry with no `value` field — after which
`fnox get` returns nothing. Set the value first, and add a description separately if one is wanted.

**A missing secret is not an error to `fnox get`.** It exits `0`, prints nothing, and warns on
stderr, so anything checking only the exit code will happily write an empty file.

Three things that cost time to work out, all of which fail quietly:

- **`download_metadata` needs `--force`.** It calls `UI.confirm` before overwriting local files, and
  a non-interactive shell never answers — so it exits `0` having written nothing, which looks exactly
  like an app with no metadata.
- **`deliver`'s `verify_only` cannot check metadata on its own.** It hashes a binary, so without one
  it dies with `no implicit conversion of nil into String`. `metadata:lint` exists because of this.
- **`review_information` is gitignored and comes from fnox.** It holds a demo account password, a
  phone number and an email address, and this repository is public. The seven `ASC_REVIEW_*` secrets
  are written into those files by `mise run metadata:review-info`, which `metadata:upload` runs
  first — so an upload carries the contact details without them ever being committed. Setting some
  and not others is an error rather than a half-filled contact card; setting none is fine, and
  `deliver` then leaves that section of the listing alone.

## Errors go to a local log the user can share

`Logging` holds a `LogClient` dependency over a `LogWriter` actor; `DiagnosticsFeature` is the screen
in Settings that reads, shares and clears it. Nothing leaves the device unless someone taps share.

| Task | Does |
|---|---|
| `log.error(_:category:)` | records, from any feature |
| Settings → Diagnostics | read, share via `ShareLink`, clear behind a confirmation |

- **`os_log` is not the shareable record, and could not be.** `OSLogStore.local()` is unavailable on
  iOS — the compiler rejects it — so the only scope an app can open is `.currentProcessIdentifier`,
  which reads the current process and nothing else. A relaunch leaves an empty log, and a relaunch is
  what people do after the app misbehaves. Every line still goes to `os_log` for Xcode and Console;
  the file is what gets shared.
- **No hostname is ever written to the log.** Not redacted, not truncated, not hashed: absent. A
  user sending this file to support is sending it to a stranger, and the address of their document
  archive identifies them. URLs reach the log only through `LogRedaction`, which keeps the path and
  the harmless query values and drops the host — and `LogWriter.record` runs
  `LogRedaction.redact(message:)` over every line it writes, so a message that carries a URL nobody
  passed through `redact(_ url:)` is caught anyway. That last part is not belt and braces: printing
  a bridged `URLError` renders its `userInfo`, which holds the full failing URL, so an error
  description no call site composed will otherwise leak one.
- **Bodies are never written.** One line per *failed* API request — method, redacted path, status,
  response size — plus errors and warnings. Successful requests are not recorded: a working app
  makes hundreds of them and they bury the lines that matter. `LogRedaction` strips
  credential-shaped query values and never writes a header value. Its tests are the ones that
  matter: a denylist with no test is a rule that silently stops working.
- **The file is capped at 10,000 lines**, one file with no rotation, trimmed on write rather than on
  a timer — and above the cap plus a tenth, so appending a line past the cap does not rewrite the
  whole file. It lives in caches so the system can reclaim it. Diagnostics must never be why a
  document cannot be saved.

## A green test run is not a green build

`xcodebuild test` checks none of what `mise run ci:lint` checks, and CI runs both. **Run
`mise run ci:lint` before pushing**, not just the schemes you touched.

A hand-typed run carries none of the flags `mise/scripts/run_tests.sh` does, and
`-collect-test-diagnostics never` is the one that costs ten minutes per failing run to leave out —
so type the whole thing: `export TUIST_PAPERLESS_TEST_URL=http://192.168.64.1:8000 && mise exec --
sh -c 'tuist test DocumentsFeature -d "$TEST_SIMULATOR" -o "$TEST_SIMULATOR_OS"
--no-selective-testing -- -testLanguage en -testRegion DE -collect-test-diagnostics never'`.

It is five steps under `set -eou pipefail`, so **the first failure hides every one after it**:

| Step | Fixed by |
|---|---|
| `swiftformat --lint .` | `mise run format` |
| `swiftlint --strict --quiet` | `mise run format` (it runs `--fix` first) |
| `mise/scripts/attribute_blank_lines.py --check` | `mise run format` |
| `tuist install` | — |
| `tuist inspect dependencies --only implicit` | declaring the dependency by hand |

The first three are mechanical: run the formatter and they go away. Note that SwiftLint's `--fix`
makes real edits, not only whitespace — it rewrites `aspectRatio(contentMode: .fit)` to
`scaledToFit()`, for instance — so run the tests for anything it touched rather than assuming a
formatter cannot change behaviour.

**The last step is the one tests cannot catch.** A target that uses a module it does not declare —
reaching it transitively through one it does — compiles, links and passes every test. Only Tuist
objects. It bites test targets hardest, because a dependency list written from a plan rather than
from the imports the tests actually need looks right until this check runs. The fix is a line in
`Module+Dependencies.swift`; the error names the target and the missing module.

Because of the masking, a formatting failure and a dependency failure look identical from the CI
summary: one red lint step. Fix the formatting, run it again, and expect a second failure rather
than assuming you are done.

## Warnings are errors, but only on CI

`SWIFT_TREAT_WARNINGS_AS_ERRORS` and `GCC_TREAT_WARNINGS_AS_ERRORS` are switched on by
`SettingsDictionary.default` whenever `TUIST_WARNINGS_AS_ERRORS` is set, and `ci.yml` sets it on the
three steps that compile: `ci:test:unit`, `ci:test:ui` and `ci:build`. Locally it is unset, because a
build that goes red for an unused binding you are halfway through typing is worse than the warning.

**So the way to reproduce a CI-only warning failure is to export the variable and regenerate**, not
to look harder at a local build:

```
TUIST_WARNINGS_AS_ERRORS=true mise exec -- tuist generate --no-open
```

It is read at **generate** time, like `TUIST_PAPERLESS_TEST_URL` — a `tuist build` after a generate
that did not carry it builds warning-tolerant, and regenerating without it puts you back.

Three things about where it is applied, each deliberate:

- **Project base settings, not an xcodebuild command-line override.** A `-- SWIFT_TREAT_WARNINGS_AS_ERRORS=YES`
  passed through `tuist test` would reach the external package targets too, and a warning in
  somebody else's source is not one this repository can fix.
- **It changes every first-party target's fingerprint, and that is free.** `tuist cache` warms
  `only-external` (Tuist.swift says why), so the shared cache never sees these settings; selective
  testing compares CI runs against other CI runs, which all carry the flag.
- **`ci:build` gets it as well, even though a failure there blocks a TestFlight upload.** It is the
  only step that compiles Release, so a warning that appears only under optimisation has nowhere
  else to be caught.

## The simulator is declared once, and `simulators:prepare` creates it

`TEST_SIMULATOR` and `TEST_SIMULATOR_OS` in `mise.toml` are the only place the device is named.
`mise/scripts/run_tests.sh` and `mise/tasks/screenshots/frame` pass both to `tuist test` as `-d`
and `-o`; `fastlane/Snapfile` reads `TEST_SIMULATOR_OS` for its `ios_version`;
`mise/tasks/simulators/prepare` creates that exact pairing when it is missing, along with the
App Store sizes from `fastlane/Snapfile`. Adding a device the repository drives by name means
adding it to `required_devices` there too — Tuist and fastlane both resolve by exact name and
neither creates anything.

**The Snapfile's `ios_version` matters for the same reason `tuist test` gets `-o`.** Without it
fastlane resolves `iPhone 17 Pro Max` by name alone, and a machine holding two runtimes has that
name twice — so a capture runs at whichever system-UI vintage it happened to pick and goes green
doing it. It is `ENV.fetch`, not a literal, so a run outside mise fails loudly rather than
guessing.

**The iOS version is pinned, and it tracks `Tuist.swift`'s `compatibleXcodeVersions`.** Xcode 27.2
ships iOS 27.2, so an Xcode bump is several edits, not one: `compatibleXcodeVersions`,
`TEST_SIMULATOR_OS` (and `DUO_SIMULATOR_OS`, when the Duo's runtime moves too) in `mise.toml`,
`lastXcodeUpgradeCheck` in `Workspace.swift`, and a re-record of every snapshot scheme. The pin is not
tidiness: the snapshot references were recorded on this runtime, and a machine carrying a second
iOS would otherwise let xcodebuild choose — turning every view test red for a reason nobody would
look for in a device list.

**The iPhone Duo is the one device on another runtime, and that is Apple's doing, not drift.**
Xcode ships a runtime for the Duo alone — `simctl create` refuses every other device on it with
*"Incompatible device"* — so the Duo gets its own pin, `DUO_SIMULATOR_OS`. Since Xcode 27.2 both
runtimes report the same version, iOS 27.2, which makes a lookup by version alone ambiguous:
`simctl` lists the Duo's runtime first, so `simulators:prepare` and `preview:record` pick the runtime
by version *and* by the device it must support. The Snapfile's `ios_version` is one value for all its
devices, so the `screenshots` lane captures in two passes, the Duo on its own pin; a single pass
would not find it on a runtime that lacks it and fastlane would take whatever iOS it does find it
on, warning and carrying on. Its App
Store set is required from April 2027 and fills only the `APP_IPHONE_DUO` slot, which deliver knows
from fastlane 2.241.1 — hence the floor in the `Gemfile`. When a general iOS runtime that also
supports the Duo arrives, fold `DUO_SIMULATOR_OS` back into `TEST_SIMULATOR_OS` and drop the second
pass.

Two failures are deliberate rather than papered over. A missing **runtime** and a missing **device
type** both stop the run and print what is available, because the alternative is rendering
snapshots and App Store captures at the wrong size and going green doing it. `xcodebuild
-downloadPlatform iOS` fixes the first; the second means the runner's Xcode is older than the
repository expects.

Before this existed, a runner that had just taken an Xcode upgrade failed with `Could not find a
suitable device for iOS, device name iPhone 17 Pro` — the upgrade installs a new runtime and leaves
the old devices behind on the old one. `simctl delete unavailable` at the top of the task is what
clears those, and it matters beyond tidiness: an orphaned device keeps its name while being
unbootable, which is enough for a by-name lookup to find it and fail.

## Recording a snapshot reference

References live under `Snapshots/`, and `SNAPSHOT_RECORD` decides whether a run writes them. To
re-record one scheme:

```sh
mise run snapshots:record Components              # a whole scheme
mise run snapshots:record Components --only ComponentsTests/ColorTests
```

**The run ends in `TEST FAILED`, and that is the success case.** In record mode
swift-snapshot-testing writes the reference and then raises "Record mode is on" on every assertion,
so every snapshot test that ran is a failed test. The task inverts that for you: it reads the result
bundle, prints what changed, and *fails* on the two ways a run can record nothing while looking
fine — no test ran at all (the build stopped short), or tests ran and none failed (the scheme has no
snapshot tests, or `--only` selected none). Recording nothing while reporting success is the trap
this whole area sets.

`SNAPSHOT_RECORD` reaches the test process through xcodebuild, which copies every variable in its
own environment named `TEST_RUNNER_<NAME>` into the test process as `<NAME>`. Two ways to get that
wrong, both of which record nothing and then *pass*:

- `SNAPSHOT_RECORD=all tuist test` — no `TEST_RUNNER_` prefix, so nothing forwards it. The test
  bundle is launched by xcodebuild, not by your shell.
- `tuist test … -- TEST_RUNNER_SNAPSHOT_RECORD=all` — after `--` this is an argument, and xcodebuild
  parses it as a build setting override rather than an environment variable. The prefix only works
  on a variable exported *before* the command. This form is the one that was tried in #9, and it is
  why this file claimed for weeks that passing it on the command line does not work at all.

Selective testing has to be off, which the task handles. It picks targets by fingerprint, and a
scheme whose sources have not changed — the normal case, since a stale reference is usually the only
thing that has — is skipped entirely, recording nothing and exiting 0.

The scheme variable in `Tuist/ProjectDescriptionHelpers/Extensions/Dictionary+Extensions.swift` is
declared with `isEnabled: false` and stays that way. It is there for recording from inside Xcode,
where there is no `TEST_RUNNER_` route: tick it in the scheme editor, run, untick it. The generated
project is not committed, so that tick is local and temporary — but the declaration is committed, so
never flip `isEnabled` there to get a recording done.

A test with **no** reference yet is a different case: swift-snapshot-testing writes one on the first
run and fails, and the second run passes against it. Nothing had to be enabled, so nothing warns
you — **look at what was recorded before trusting it**. A reference records whatever the code
produced, bug included; that is how 14 German references were recorded showing English captions.

## App Store screenshots run on fixtures, never a server

The pipeline is three stages, separated because they differ by three orders of magnitude in cost:

| Stage | Command | Cost | Output |
|---|---|---|---|
| Record | `mise run screenshots:capture` | ~1 hour | `Screenshots/Captures/` — **committed** |
| Frame | `mise run screenshots:frame` | ~5 seconds | `fastlane/screenshots/` — generated |
| Upload | `mise run ci:screenshots:upload` | minutes | App Store Connect |

Each has a manual GitHub Action of its own, and Frame also runs on any pull request touching
`Modules/MarketingKit`, the captures or the string catalog.

**The captures are committed, so changing a caption costs seconds rather than an hour.** They are
the expensive artefact and everything downstream of them is cheap. The cost of that choice: each
re-record stores 48 new LFS blobs, so re-record when the app's UI has moved, not out of habit.

Being committed is also why **a failed Record puts them back**. The fastlane lane deletes all 48
before it builds and restores nothing when the build fails, so a failure with no connection to them
— a missing scheme, a simulator that would not boot — used to leave the deletions in the working
tree, staged for whoever ran `git add -A` next. Both capture tasks now hold a copy and restore it
unless the run gets all the way through `verify_captures.py`. The verifier still guards the other
direction, a run that reports success having recorded nothing.

**Record needs the generated workspace and the gems, and both tasks now arrange that themselves.**
`capture_screenshots` drives xcodebuild rather than tuist, so nothing downstream of it creates
`LessPaper.xcworkspace` — and `tuist test` leaves behind a workspace focused on the scheme it ran,
which is what `mise run snapshots:record` does and which has no `Snapshots` scheme in it. Running
Record after a snapshot re-record therefore used to fail with `does not contain a scheme named
"Snapshots"`. Locally it also assumed `bundle install` had been run, and died in bundler naming
fastlane itself when it had not.

Record drives the real app through the seven App Store screens on every device and language Apple
requires. It needs no paperless instance: the app is launched with `SNAPSHOT_MODE=true`, which swaps
the API use cases for the payloads in `Screenshots/Fixtures` and the thumbnails in
`Screenshots/Thumbnails`.

`SnapshotBootstrap.swift`'s `getDocuments` stub also honours a `.titleContent` filter rule now,
narrowing the corpus by a case-insensitive substring match on the title. Every other filter rule
still falls through unhandled — this one exists because the preview pipeline below drives a typed
search, and a stub that ignored the query would type it and then show the same list, recording a
filter that visibly does nothing.

Those fixtures are the raw API responses, downloaded once from a seeded instance by
`mise run screenshots:fixtures -- --url <instance>`. **Re-fetch them rather than editing them** —
they are the seed's output, and hand-edits are lost on the next fetch. Something the fixtures should
show but the seed does not is a change to `docker/seed/seed.json`, followed by a re-seed and a
re-fetch.

Both are read from the repository, not bundled, so nothing screenshot-shaped ships in a release
build. That limits screenshot mode to a simulator, which is where it runs.

Both languages show the same documents, curated in `SnapshotCorpus` — the eight with a real PDF in
`docker/data`. The seed's German paperwork is generated filler, whose thumbnails photograph as a
blank sheet. `SnapshotNames` translates the tags, document types and storage paths instead, so the
German screenshots read Möbel and Aufbauanleitung over the same manuals.

`SnapshotCorpus` also decides which thumbnails are worth keeping: `fetch_fixtures.py` downloads only
the documents it names, and clears the directory first.

Uploading is gated behind an `upload` input that defaults to false, because it rewrites what the App
Store shows. It sends **screenshots and nothing else** — the binary still ships through `altool` in
`mise/tasks/ci/upload`, so the two cannot race. Record likewise never pushes to `main`: it opens a
pull request, so a change to what the store will show gets reviewed like any other.

Framing is `MarketingKit`, a SwiftUI view rendered with `ImageRenderer` at a stated size. It
replaced fastlane's frameit, which silently produced plausible images of the wrong size. Two things
to know about it:

- **The caption is resolved eagerly to a `String` with a locale the caller states.**
  `Text(LocalizedStringResource)` resolves through the environment's locale, so a resource carrying
  its own locale is ignored — and one render loop writing both languages then puts English captions
  on the German screenshots. It shipped that way once.
- **The render is asked for with a `.marketing-render` marker file, not an environment variable.**
  That was chosen on the belief that `TEST_RUNNER_`-prefixed variables do not reach the test process
  here. They do — see "Recording a snapshot reference" above — so this could be a variable, and the
  marker is a workaround for a problem that was never there. It works, and `mise run
  screenshots:frame` writes it and removes it again, so it stays until something else makes it worth
  changing.

The README shows `docs/images/screenshots.png`, a strip of four English iPhone screens rebuilt by
`mise run screenshots:readme` after a re-frame. It is the one committed PNG kept **out** of LFS, so
that it renders wherever the README is read.

`Screenshots/contact_sheet.py` tiles a directory of screenshots into one image for a workflow's step
summary. It needs Homebrew's ImageMagick (`brew install imagemagick`), which is not a mise tool
because the only backends for it build from source.

## The App Store preview video is recorded, never assembled

Structurally the same pipeline as screenshots, one stage shorter because there is no separate framing
step:

| Stage | Command | Cost | Output |
|---|---|---|---|
| Record | `mise run preview:record [locale]` | ~1 minute | `fastlane/app_previews/<locale>/01_IPHONE_67.mp4` — **committed** |
| Upload | `mise run preview:upload` | minutes | App Store Connect |

`mise run ci:preview:record` records every language the listing has, deriving them from the locale
directories under `fastlane/metadata` rather than holding its own list — the same reason
`verify_captures.py` reads the Snapfile instead of copying the matrix. It is the CI entry point
behind `.github/workflows/preview-record.yml`,
manual-only and shaped like `screenshots-record.yml`: it opens a pull request with the new `.mp4`
rather than pushing to `main`, because a re-record changes what the store shows and deserves the same
look a code change gets. The `.mp4` is LFS (`.gitattributes`), same as the PNGs it sits beside.

Record drives one choreographed journey — `AppPreviewTests` — through the app under the same
`SNAPSHOT_MODE` fixtures the screenshots use, while `simctl io recordVideo` captures the simulator
from outside. The two sides are stitched by markers the test prints to the `xcodebuild` log rather
than by a guessed lead-in, and `mise/scripts/preview_window.py` turns those markers into the offset
and duration ffmpeg trims to.

Two Python validators guard the result, each catching a different class of rejection before it
reaches Apple:

- `mise/scripts/preview_window.py` refuses a choreography that measured outside 15–30 seconds,
  *before* anything is trimmed. **A run outside that band fails the task; it is never truncated to
  fit.** Shipping a shortened story that stops before its own ending would be worse than failing loud.
- `mise/scripts/preview_check.py` refuses the finished file unless the resolution, duration, frame
  rate, H.264 profile and level, and audio track match what App Store Connect's specification
  requires, and the filename carries `IPHONE_67` — the same instinct as `verify_captures.py`: every
  limit here is published and stable, so the rejection belongs on a laptop, not a week into review.

Uploading is `mise run preview:upload` → `upload_previews` → `deliver`, and `ci:preview:upload` is
the same thing for CI. `release.yml` runs it between the screenshot upload and the submission: the
version has to exist first, which the metadata step creates, and everything has to be attached
before review is asked for. Unlike the screenshots there is nothing to render beforehand, because
the `.mp4` is committed.

Each listing language is its own recording, taken with the app launched in that language and the
choreography navigating by that language's labels: `mise run preview:record` for en-US, `mise run
preview:record de-DE` for German. The locale reaches the test through `TEST_RUNNER_PREVIEW_LOCALE`,
which xcodebuild forwards into the test runner's process — as an environment variable, not as a
command-line argument, where it is read as a build setting and silently ignored. That distinction
cost a full recording: the app launched in English, every English label matched, the test passed,
and an English video landed in the German directory. The test now reports the locale it resolved and
the recorder refuses a mismatch.

It was held back from the release flow at first, because whether Apple accepts simulator-captured
footage at all was an open question. The first upload settled it — App Store Connect created the
`IPHONE_67` preview set from the filename and took the video — so it ships with every release now.
Accepted at upload is not the same as accepted at review, so a rejection that names the preview is
the thing to watch for; if one ever comes, the recording stage is the only part that would need
replacing, since conform, validate and upload work the same for footage from a real device.

## `docker:seed` also seeds the permission scenario users

The seed creates one user per global-permission scenario the app has to get right — `perm-none`,
`perm-viewer`, `perm-editor`, `perm-deleter`, `perm-creator`, `perm-tags-only`, `perm-full`,
`perm-superuser` — so a permission question can be answered by logging into the dev instance rather
than by reading code. The matrix is `permission_users` in `docker/seed/seed.json`, one line of
`expect` per user saying what should be visible; they all share `permission_password`. Re-running
changes nothing, and `--verify` checks without writing.

Two invariants `verify()` enforces rather than documents, because both fail silently:

- **Everything the seed creates stays unowned.** paperless defaults `owner` to whoever creates an
  object and hides owned objects from everyone else, so entities seeded by the admin are invisible
  to every scenario user. Their lists then come up empty, which reads as *the gating hid
  everything* rather than as a broken fixture. `ensure_entities` and `ensure_saved_views` send
  `owner: null` explicitly and release any owner they find — the rule the documents already
  followed, now applied to the entities too.
- **Custom fields stay empty.** The empty-list *Create …* button is one of the gated affordances
  and is only reachable on an empty list, so one entity type has to stay empty for it to be
  testable. Custom fields draw the short straw because the corpus has no other use for them, and
  because the six entity screens are copies of each other — what this one cannot show, the other
  five can. Adding a `custom_fields` key to `seed.json` would quietly remove that coverage.

`perm-superuser` does **not** isolate the `is_superuser` bypass in `ServerPermissions.can`.
paperless expands a superuser's effective permissions into `ui_settings`, so that user arrives
holding all 162 and the ordinary `contains()` check already answers true. The bypass is belt and
braces against a server that stops doing that, and only the unit tests reach it.

## Both paperless stacks have AI suggestions, against a fake model

`paperless-dev` and `paperless-ci` run with `PAPERLESS_AI_ENABLED=true`. Their LLM is `fake-llm`
(`docker/fake-llm/server.py`): a small OpenAI-compatible server in the same compose project that
answers paperless's one tool call with deterministic suggestions. Each answer has the seed names
found in the document's content, which resolve to existing IDs, and one `Fake LLM …` name per kind,
which comes back as `suggested_*`. The first matched correspondent is misspelled just enough to
fuzzy-match, which paperless reports both as an ID and as a `suggested_*` name. The compose file
defaults `PAPERLESS_AI_ENABLED` to false; `docker:start` sets it for both stacks.

The app learns whether AI is on from `settings.ai_enabled` in `/api/ui_settings/`, the same flag
the paperless web UI reads. Do not probe `/api/documents/{id}/ai_suggestions/` for its 400.

To test the failure paths, put a marker in a document's content: `fake-llm:error` gives a 500 on
3.0.5, `fake-llm:timeout` gives a 503 after the OpenAI client's retries (about 90 s), and
`fake-llm:slow` adds a 20 s delay. paperless caches successful answers per document, so a document
that already has an answer cached ignores the marker until its `:1:doc_<id>_suggest` key in Redis is
deleted. The commands use `paperless-dev`; for CI the containers are `paperless-ci-*`.
