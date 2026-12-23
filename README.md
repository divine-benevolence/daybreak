<p align="center">
  <img src="docs/images/hero.png" alt="Daybreak: resume building. The sun rises, climbs and clouds over across a 5-hour window, beside a panel with 34% of the window and 52% of the week used" width="100%">
</p>

<h1 align="center">Daybreak</h1>

<p align="center">
  Your Claude usage in the Mac menu bar, and a ping the moment your limit resets.
</p>

<p align="center">
  <a href="https://github.com/divine-benevolence/daybreak/actions/workflows/ci.yml"><img src="https://github.com/divine-benevolence/daybreak/actions/workflows/ci.yml/badge.svg" alt="Build status"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-111111" alt="macOS 13 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-111111" alt="MIT license"></a>
</p>

You hit the limit, close the laptop and forget to come back. Daybreak watches the clock for you: a rising sun when the 5-hour window is fresh, clouds when you've run out, and a sound you know when it's time to resume building.

<table>
  <tr>
    <td width="50%"><img src="docs/images/states.png" alt="The four icons: sunrise for a fresh window, sun while in use, sun and cloud when running low, clouds when the limit is reached"></td>
    <td width="50%"><img src="docs/images/ping.png" alt="A notification that says Claude is ready again"></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/icons.png" alt="A table of icon presets, Sky, Battery and Emoji, and a set of your own"></td>
    <td width="50%"><img src="docs/images/private.png" alt="What Daybreak uses and what it never touches"></td>
  </tr>
</table>

<p align="center"><img src="docs/images/poster.png" alt="Daybreak, fresh start, in full flow, running low, limit reached, resume building" width="100%"></p>

<sub>Illustrations with sample numbers. On your Mac, Daybreak uses the standard macOS look.</sub>

## What it does

- **Shows your usage.** Click the icon for your 5-hour window and your week, with the time to each reset.
- **Pings you at the reset.** A notification, plus a system sound or your own audio file. You can limit it to the times you had hit the limit.
- **Looks how you like.** Give each state any emoji or [SF Symbol](https://developer.apple.com/sf-symbols/), or pick a preset.
- **Stays out of the way.** It lives in the menu bar only: no Dock icon and no windows.

## Install

You need a Mac with macOS 13 or later, and a Claude plan.

**1. Get Claude Code and sign in.** Daybreak asks Claude Code for your usage, so it has to be on your Mac. If you don't have it, [install it](https://claude.com/claude-code) first.

```bash
claude update
claude auth login
```

Sign in with your Claude subscription, not an API key. `claude auth status` should then say `"loggedIn": true`. The Claude desktop app has its own sign-in, which doesn't count here.

**2. Get Daybreak.** With [Homebrew](https://brew.sh):

```bash
brew tap divine-benevolence/daybreak https://github.com/divine-benevolence/daybreak
brew install --cask divine-benevolence/daybreak/daybreak
```

Or download the zip from the [latest release](https://github.com/divine-benevolence/daybreak/releases/latest), open it and move Daybreak to your Applications folder. It runs on Apple silicon and Intel.

**3. Open it.** macOS blocks it the first time, because Apple hasn't checked this app. Go to System Settings > Privacy & Security, scroll down and click **Open Anyway**. This happens whether you used Homebrew or the zip.

Look for the icon in the menu bar.

### Or build it yourself

macOS doesn't block an app that you build on your own Mac. You need Apple's Command Line Tools (`xcode-select --install`), but not Xcode.

```bash
git clone https://github.com/divine-benevolence/daybreak.git
cd daybreak
./build.sh --install
```

This puts Daybreak in the Applications folder inside your home folder.

## Set up

1. Allow notifications when macOS asks.
2. Click the icon. Your numbers should match `/usage` in Claude Code.
3. Open the gear, choose your sound and press **Send a Test Ping**.
4. Choose your icons, and what shows next to them: the percentage, the time to the reset, or nothing.
5. Turn on **Open at login** if you want Daybreak to be there every day.

**To update,** run `brew upgrade --cask daybreak` if you used Homebrew. Otherwise, quit Daybreak and replace it with the one from the latest release. If you built it, run `git pull` and `./build.sh --install` again.

**To remove it,** turn off **Open at login**, quit Daybreak and delete it from your Applications folder. With Homebrew, `brew uninstall --cask daybreak` does that, and `brew uninstall --zap --cask daybreak` also deletes what it saved. Otherwise, to delete what it saved as well:

```bash
defaults delete io.github.divine-benevolence.daybreak
rm -r ~/Library/Application\ Support/Daybreak
```

## What it uses on your Mac

Daybreak uses as little as it can. It has no server, no account and no analytics, and it makes no network requests of its own.

### Needed

| What | Why | Where it goes |
| --- | --- | --- |
| Percent used and reset times | To show your usage and time the ping. It gets them by running `claude -p "/usage"`. | The latest reading is saved on your Mac, so that a reset during sleep isn't missed |
| Where `claude` is installed | To run it. Daybreak looks in the usual folders. | Kept in memory only |
| Your Daybreak settings | To remember your icons, sound and choices | Saved on your Mac |

### Only in some cases

| What | When |
| --- | --- |
| `PATH` and `CLAUDE_CONFIG_DIR` from your shell | Only if Claude Code isn't found, or isn't signed in, without them. Your shell's startup files run when this happens. |
| Mouse clicks outside the panel | Only while the panel is open, to close it. Daybreak doesn't record them. |
| An audio file | Only if you choose one as your sound |
| Notifications | Only if you allow them. Without them, you still get the sound. |
| Opening at login | Only if you turn it on |

### Not needed, and never read

- Your password, sign-in tokens, API keys or browser cookies
- Your chats, prompts, code or project files
- Your name, email, contacts, calendar or location
- What you type, or what's on your screen

Claude Code does the talking to Anthropic, with your own settings, under [Anthropic's privacy policy](https://www.anthropic.com/legal/privacy). If you have hooks that start with each session, they run at each check too.

## How it works

Every 5 minutes, or as often as you choose, Daybreak runs this:

```bash
claude -p "/usage" --output-format json --no-session-persistence
```

Claude Code answers `/usage` itself, so no model runs and it uses none of your limit. All of Claude shares the same limits, so what you use on your phone or on the web counts as well.

The ping comes from the reset time and not from the next check. If your Mac is asleep at that moment, it comes when the Mac wakes. Claude Code leaves out the seconds, so Daybreak adds a minute and never pings early.

## If something's wrong

| You see | Try this |
| --- | --- |
| "Claude Code answered without any plan usage" | Run `claude auth login` and choose your subscription |
| "Claude Code isn't on this Mac" | Run `which claude` and paste the path into Settings |
| "Your Claude Code is too old" | Run `claude update`, then press Refresh |
| No notification | Open System Settings > Notifications > Daybreak and allow them |

For anything else, run `./diagnose.sh`. It shows what Claude Code answers and leaves out your email and tokens. It does include your usage and folder names, so read it before you post it in an issue.

## Coming soon

- **Codex and other AI tools,** next to Claude in the same panel
- **Windows support**

Have an idea? [Open an issue](https://github.com/divine-benevolence/daybreak/issues).

## Contribute

`Sources/DaybreakCore` holds the logic and `Sources/Daybreak` the interface. Run `swift test` before you open a pull request; it needs Xcode. GitHub Actions runs the tests and builds the app on each one.

## License

[MIT](LICENSE). Daybreak is an unofficial project, not made or endorsed by Anthropic. Claude is a trademark of Anthropic.
