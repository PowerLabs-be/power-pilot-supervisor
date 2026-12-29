# Power Pilot Supervisor

The Supervisor is the part that updates everything on a Power Pilot device. **Normally our devices run the official one of Home Assistant**, and this repository has nothing to do.

When we need a fix in it that Home Assistant did not release yet, we make that fix here. The result is the official image plus our fix, published as our own version. Devices install it by themselves within a day. Later they go back to the official one by themselves, too. This branch holds only our fixes, not the source of Home Assistant.

Based on Home Assistant (Apache-2.0). Not affiliated with or endorsed by the Open Home Foundation or Nabu Casa, see [NOTICE](NOTICE).

## Is this the right place?

| What you want to change | Where |
|---|---|
| How updates, backups, apps, network or storage are managed | here, in `fixes/` |
| The interface | a normal commit in `power-pilot-frontend` |
| How Core or an integration works | `fixes/` in `power-pilot-core` |
| Drivers, packages or files of the operating system | `power-pilot-operating-system` |

A Supervisor that does not start is the worst thing that can happen to our customers: nobody can update or back up anything until we take it back, see [When it is bad](#when-it-is-bad). One that starts but can't update itself any more can't be repaired from a distance at all. So keep a fix small, and use this only when waiting for Home Assistant is worse.

## Our own fixes

**1. Start from what devices have now.** Look at `supervisor` in [stable.json](https://github.com/PowerLabs-be/power-pilot-version/blob/master/stable.json) and put that number in [pins.json](pins.json), with `rebuild` 1. The line `commit` is only for a development build (a number with `dev`): it is the commit that build was made from. Remove it for a normal version.

Is the number in `stable.json` already one of ours, because you now need a second fix? Then leave `supervisor` and `commit` as they are, and only raise `rebuild` by one.

**2. Make the fix**

```bash
./fixes.sh open     # puts the source of the Supervisor in work/
# change the code in work/ and commit it there. The commit message says why
./fixes.sh save     # writes fixes/0001-....patch
```

Or take over a change that Home Assistant made but did not release yet. On the page of the pull request, click the id in "merged commit ... into main" and copy the address. Not a commit from the Commits tab, that can be only a part of the fix.

```bash
./fixes.sh backport <address of the merged commit>
./fixes.sh save
```

**3. Publish it.** Open a pull request with `fixes/` and `pins.json`. All 4,700 tests of Home Assistant run on the result, and it starts and updates itself once. Merge, then open **Actions > Build > Run workflow**. That publishes.

**4. Give it to devices.** In `power-pilot-version`: **Actions > Release or update**, part `supervisor` and our number. First on `beta`, a day later on `stable`.

**5. Go back** as soon as Home Assistant has the fix. Every Monday a job compares, and opens an issue that says what to do: go back to the official one, or move the fix to the new version with `./fixes.sh update <version>`. After going back, delete the file in `fixes/`.

For each fix, the issue and `./fixes.sh check <version>` say one of these:

| | |
|---|---|
| `fits` | Not in there yet. The files it changes are exactly what they were when you saved it |
| `moved` | Not in there yet, and Home Assistant changed those files. Normal: update and save |
| `in upstream` | Home Assistant has it now, ours can go |
| `conflict` | Update and save, but git first asks you to solve something in `work/` |

Don't stay on our own version longer than needed. Devices get no other Supervisor updates in the meantime, also no security updates.

Is the fix useful for everybody? Then offer it to [Home Assistant](https://github.com/home-assistant/supervisor). Once they release it, you no longer have to maintain it.

### What a fix can't do

- **Change a library** (`requirements.txt`). The build says so. Wait for the official version.
- **Get more rights on the device.** Those are in the AppArmor profile, and devices always download that from Home Assistant.

## Version numbers

A device only looks at the number. When it is not higher than the one it has, it does nothing, even when the image has another name. So:

| | Example |
|---|---|
| Official version | 2026.12.5 |
| Ours: one number more. Raise `rebuild` for each new build | 2026.12.5.1, 2026.12.5.2 |
| The next official one is higher again, so going back works | 2026.12.6 or 2027.01.0 |
| Ours, based on a development build | 2026.12.5.dev1601 becomes 2026.12.5.dev160101 |

A published version never changes, and **never delete a published image that is in the version files**. A device that has to repair itself downloads it again, and without it that device does not start. Only delete one to stop a bad version, in the order below.

When a device can't download our image, it keeps the Supervisor it has. But it gets no other updates until it can: not for Core, the operating system or apps.

A backup can only be restored on the same or a newer Supervisor. So a backup from a device with 2026.12.5.1 does not restore on one with 2026.12.5. It says so, and works again after the next version.

## When it is bad

Every step is in the README of `power-pilot-version`, under [Stop a bad release](https://github.com/PowerLabs-be/power-pilot-version#stop-a-bad-release). In short, for a version that does not start on devices:

1. Tell customers **not to restart or unplug** the device yet. Core still runs, but does not start again without the Supervisor.
2. In `power-pilot-version`: withdraw the version, merge, and check that it is gone from `stable.json` and `beta.json`.
3. Delete that version from both packages, `amd64-power-pilot-supervisor` and `aarch64-power-pilot-supervisor`. Otherwise devices download the same one again.
4. Now devices take the good version by themselves, within six hours. In a hurry? Unplug the device and plug it in again.

Then repair it with a higher `rebuild`. Never use the bad number again.

## Build and test on your computer

You need Docker, Python, git and `jq`. A Mac with Apple silicon uses `aarch64`.

```bash
./build.sh aarch64
./test.sh aarch64               # about 4 minutes
tests/throwaway.sh aarch64      # the same, with a fix that is thrown away
```

| File | What it is |
|---|---|
| `pins.json` | The official version we build on, and our number |
| `fixes/`, `fixes.sh` | Our fixes, and the tool to make them. The tool is the same file in the Core and OS repositories |
| `apply.sh` | Puts the fixes in the official image. Stops when a fix does not fit exactly or would do nothing |
| `test.sh`, `tests/` | The tests |
| `ci/` | Steps of the workflows |

## Settings on GitHub

- Make `power-pilot` the default branch. The weekly check and publishing by hand only work there.
- Switch on issues. Without them the weekly check fails when there is news, and GitHub sends an email.
- Switch off the workflows of Home Assistant that are still in the old branches.
- The two packages `<amd64 or aarch64>-power-pilot-supervisor` must be public, because devices download them without a login. They are, since an older build.
- No secrets are needed.
