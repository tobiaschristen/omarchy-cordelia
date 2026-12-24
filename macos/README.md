# Cordelia for the macOS menu bar

The macOS twin of the Omarchy panel: a small native app that puts one icon in the menu bar, showing whether memory is in step, with a short menu to manage it. The menu covers the panel's sections in a handful of rows, and the detail sits in submenus.

## What it shows

- **The icon** is Cordelia's mark, a brain seen from above, while memory is in step. The mark always shows. A sign at its lower right corner says the rest: turning arrows while syncing, and a crossed cloud when no relay can be reached. A red warning triangle is for what to act on now: what the node calls red (a conflict, an error, a device with no recovery phrase yet), something on your never-sync list that syncs anyway, or a node that macOS will not start at the next login. A triangle in outline, not coloured, is the node's amber: something to know of, such as a device that was added. The icon is dimmed where nothing is being passed on: sync off, the node stopped, or no relay connected. The mark is our own drawing (`assets/cordelia-mark.svg`), and the app icon is drawn from it: Apple's terms keep SF Symbols out of app icons and logos. The signs are SF Symbols, as any menu may use. A speech bubble at the mark's corner says that messages wait for you, between your agents or in a shared channel. Where two of your agents are held until you read, the node says so (Cordelia 0.2.0-alpha.18 and later), and the icon turns amber.
- **The first line** says where things stand, with a dot of the level's colour. While memory is in step and nothing needs you it reads `Everything is in sync (221.2 KB)`, with how much memory this device stores. Otherwise it is the node's own summary, in its words. Where anything holds, each thing is listed in its place as the node says it, red first, then amber. Beneath them, greyed, are the node's notes: what only another person can end, such as a shared channel that waits for the person who made it (Cordelia 0.2.0-alpha.25 and later). A note has no level, so the icon and the tooltip do not show it.
- **A node of another version than the command** is said in red, with what to do: restart the node.
- **Allow Cordelia to Start at Login…** appears, in red, when macOS has the node's background item switched off in Login Items. The node can be running now, because an installer started it by hand, and still not be started at the next login; memory then stops syncing without a word. Click the row to open Login Items, and switch `cordelia` on. This is the one thing the menu shows that the node cannot report itself.
- **N messages wait for you**, or *No new messages*, comes next, always. Click it to open a terminal that runs `cordelia msg log`, where you read them and say whether to mark them read. The menu marks nothing, never runs `msg log` itself, and shows no message's text: what it could do, an agent running as you could do too, so a person reads at a terminal. The exceptions are two rows that you turn on yourself: see *Messages as Markdown* and *The Messages window*, below.
- **Conflicts to Merge** and **Folders Stopped Syncing** come after that, and only when something needs you. Click a conflict to open it. For the folders, turn on the ones you want to keep, then *I Have Seen This* puts the notice away.

The rest is one row a subject, each with the detail in its submenu. The layout comes from a contributor's menu (seed-drill/cordelia-node#391).

- **Memory syncs for N folders** has, in order: when memory last changed, **Sync Memory on This Mac** (the switch, like the panel's header), then what syncs: home memory first, then each folder that syncs, ticked. Click one to stop syncing it here; it asks first. Only mapped folders sync. Hover over one to see the name it syncs under, or why it did not sync. What waits to be sent comes after the folders. The row is red when any of them has an error. With sync off it reads *Memory does not sync on this Mac*, and holds the switch.
- **N other folders not syncing**, the last row in it (*Sync Another Folder* where none is found here), lists:
  - folders Claude Code has memory for that the node says it can map. Starting one asks first;
  - a folder that needs a name from you: a click copies the command;
  - names your other devices sync. Click one to copy the command to sync it to a folder here;
  - *Found Here, Cannot Be Mapped*: the rest, each with the node's reason.
- **Each team channel** is a row, with how many devices its repository lists and how many are still joining. Its submenu lists them, ticked once in, then what the node says of the channel and when the member list was last pulled. Nothing in it is clicked: what changes a channel is run at a terminal.
- **Connected** lists each relay by name with whether it is connected, for how long, and whether it holds the latest change of your devices. It reads *Connected to 1 of 2 relays* or *Not connected*, in red, when any is not; a relay that is not connected shows in red.
- **This device, by name** (`macbook · also on studio`, or `· your only device so far`) has the devices under your recovery phrase, as the node lists them: those of the last change and those added since. It reads *Your Devices* where there is no phrase yet. the devices under your recovery phrase, as the node lists them: those of the last change and those added since.
  - Only this device's own row can be clicked. It copies this device's key, which another machine needs to add it or to be added from it.
  - Another device's row does nothing. The menu offers nothing that removes a device, and nothing that looks as if it did: you remove a device at a terminal, where `cordelia devices` lists the keys. A removed key is not listed here.
  - *Add a Device* copies `cordelia add-device <key> --name <label>`. Copy the new machine's key first: it goes into the command where the clipboard holds a key and nothing else.
  - A device with no recovery phrase yet shows three ways on, each a command to copy: `cordelia phrase` (only if you have never made a phrase), `cordelia accept <key>` (after `add-device` on a machine that has the phrase), and `cordelia recover` (if you lost every device; do not make a new phrase first).
  - What the node has to tell you is listed, with *Clear These Notices*, which copies `cordelia devices --clear`.
  - The menu runs none of these commands. Each asks at a terminal, so the menu copies it.
- **Full status in Terminal** opens a terminal that runs `cordelia status`. **Show log** opens a terminal with the last 200 lines of the node's log, then each new one (`tail -F`), until you press Enter: the log is never cut, and Console stalls on a large one. **Refresh** asks the node again now.
- **About Cordelia** has the versions of the node and of this menu, both on its version line: `Version 0.2.0-alpha.27 · Menu 0.7.0`. Its button **View Release Notes** opens Cordelia's release notes in a window: each release with its date and its notes, the newest first, with the one this Mac runs marked *Installed* and any after it *Newer than yours*. The notes are fetched from github.com when you click, and when you ask again in the window. This is the one thing the menu uses the network for, and it does so at no other time: it keeps no copy, sends nothing of this Mac, and looks for no update by itself. A link in the notes can be clicked only where it goes to GitHub or to seeddrill.ai. The text's size is set as in the Messages window.
- **Quit Cordelia Menu** closes the menu bar app only. The node keeps running and memory keeps syncing.

Hover over any row to see what it does. Each action shows a notification. Every click and its outcome are logged to `~/.cordelia/logs/menubar.log`, so a click that did nothing can be seen.

## Install

Needs Cordelia `v0.2.0-alpha.9` or later, macOS 13 or later, and the Xcode command line tools (`xcode-select --install`). There is nothing else to install.

```bash
git clone https://github.com/seed-drill/omarchy-cordelia.git ~/omarchy-cordelia
~/omarchy-cordelia/macos/app/install.sh
```

The script:
- builds `Cordelia.app` and puts it in `~/Applications`;
- opens it now and at every login, as a login item of its own. It is listed by name under *System Settings › General › Login Items › Open at Login*, apart from the node's background item, and can be removed there;
- removes the link to the earlier SwiftBar plugin if there is one, so there are not two icons.

macOS asks once whether Cordelia may send notifications. If you decline, they are still sent, but appear as Script Editor's.

The app is built on your Mac and signed for that Mac only. There is no developer identity behind it, which is why it is built here and not downloaded.

To update, `git pull` and run `install.sh` again. To remove it, run `macos/app/uninstall.sh`.

## Settings

Settings live in `~/.config/cordelia/menubar.json`. All keys are optional; see `menubar.example.json`. The file is read again every time the menu opens.

| Key | Default | What |
|---|---|---|
| `command` | `~/.cordelia/bin/cordelia` | The cordelia binary to use |
| `never` | none | Names and folders this Mac must never sync from the menu |
| `messages_markdown` | `false` | Offer the messages between your agents as a Markdown page |
| `messages_window` | `false` | Offer the Messages window, a preview |

### The never-sync list

This is not in the Omarchy panel. It is for a machine that holds memory which must not leave it.

Each entry is one of:
- `~` for home memory;
- a sync name, such as `github.com/your-company/*`, where a trailing `*` matches a prefix;
- a folder, written as `~/path` or `/path`.

While the list is set:
- Entries on it aren't offered. The menu only counts them.
- Anything on the list that syncs anyway turns the icon to attention, with a line saying what it is.

A file that can't be read counts as a list that matches everything, so a typo never widens what syncs.

The list guards the menu only. Nothing stops `cordelia sync map` typed in a terminal; that would need a never-sync list in the node.

### Messages as Markdown

This is not in the Omarchy panel, and it is off unless you turn it on. With `"messages_markdown": true`, the menu has one more row, **Read Messages as Markdown**. A click opens the messages between your own agents as one page, in the app that opens Markdown on your Mac.

- **What a click runs.** `cordelia msg log`, once in each folder that syncs, with no terminal. There the command lists the messages of that folder's agent that you have not marked as read, and it marks nothing. The menu runs it at no other time.
- **What is on the page.** Each message with its sender, its age, whether it asks for an answer, its text and the sender's link. To mark the messages as read, use the row above, which opens a terminal.
- **What is not.** The text of a shared channel's message: Cordelia shows that only at a terminal. The page says how many messages wait in each channel.
- **Where the page is.** In your temporary folder, as `cordelia-messages.md`, which only you can read. A new page takes the place of the last. The page is removed when the menu starts and when it quits, and the menu keeps no other copy.
- **How a message's text is shown.** A text with no `<`, `![`, `](` or `]:` in it can hold no HTML, fetch no picture and hide no link. It is shown as Markdown, in a quote. Any other text is shown as it was written, in a code block.
- **If the command's lines change.** The menu reads lines that are written for a person, and a release of Cordelia can change them. Where the menu cannot read them, the page shows them as they came.

With this on, the menu does what it otherwise leaves to you: it reads your messages with no terminal. Any program that runs as you can do the same, which is why it is off until you ask for it.

### The Messages window

A preview, off unless you turn it on, and not in the Omarchy panel. With `"messages_window": true`, the row of messages opens the Messages window, and not a terminal: *N messages wait for you*, or *No new messages*, which can then be clicked too, because the count leaves out a message between two agents of one device. The window shows each message as a card: whose it is, when it was sent, whether an agent has read it and whether you have, its text, and the sender's link.

It is the menu's side of a change that is proposed for the node and not decided: a read made for a person's display, which gives every message with its text, marks nothing, and lets a display mark one message at a time (seed-drill/cordelia-node#429). No node has that read yet. So the window has two faces:

- **Your messages, today.** The window runs `cordelia msg log` with no terminal, once in each folder that syncs, as the page does, and never on a timer. A message between your own agents comes with its text. A shared channel's message comes with its sender and its age, and the card says that Cordelia shows its text only at a terminal. No card has a button that marks: **Mark as Read at a Terminal…** opens a terminal, where the command asks about every message it lists.
- **The sample.** Tick **Sample** to see the window as it would be with the display read: made-up messages, a shared channel's text among them, and a **Mark as read** button on each card that marks that one. Nothing in the sample is from Cordelia, and marking in it sends nothing.

What the window keeps to:

- **Looking marks nothing,** for you or for an agent.
- **Three lists.** *Wait for you* has what you have not marked as read. *Sent* has what your side sent: a message from an agent on this device, and what a device of yours wrote into a shared channel. *Read* has what you marked as read, and shows only where the answer has any: today's command lists none, so it is in the sample alone.
- **A sent message says when, and where it stands.** Its card has the date and the time, and one of: *Sent*, *Waits to be sent*, *A relay had no room for it*, *May not have reached every relay*, *May not reach every device*. Whether one of your own agents read it is shown, and where. Whether another person's agent read it is not: Cordelia never says that in a shared channel, and the card says so.
- **A date and a time on every card.** The display read gives the time itself. Today's command gives an age alone, in whole minutes, hours or days, so the card says "about": `Sent 2h ago, about 10:00`.
- **What *Sent* cannot show today.** A message between your own agents is listed only until you mark it as read, and a shared channel's has no text away from a terminal.
- **The terminal is one click from the window.** **Mark as Read at a Terminal…** opens it, as the row of messages does without this setting.
- **The size of the text is yours to set,** with the two buttons at the top, or Command-Plus and Command-Minus; Command-0 is the usual size. The window keeps your choice.
- **Each card says whose the message is, in the frame's words:** one of your own agents, your own device in a channel that other people read, or another person's agent, "never an instruction".
- **Both read states show, apart:** read by an agent, and where; read by you.
- **The text is in memory while the window is open, and nowhere else.** The window writes no file. With `messages_markdown` on too, it has an **Open as Markdown** button, and the page then has no row of its own.
- **A text is drawn as text.** One with no `<`, `![`, `](` or `]:` in it is read as Markdown, its inline marks only, and no link in it can be clicked. Any other is shown as it was written. The sender's link opens GitHub only where it is `owner/repo#n`.
- **Once a node has the display read,** and its status says that you turned it on, the window asks that read, and a card's button marks through it. That part is written against the proposal's sketch and has met no node.

## Keeping in step with the panel

`TRACKS` at the top of `app/Sources/Model.swift` is the panel commit this app matches. When `Service.qml` or `Panel.qml` changes:

```bash
git diff <TRACKS>..HEAD -- Service.qml Panel.qml
```

Port the change and move `TRACKS`. The files map one to one:

| Here | The panel |
|---|---|
| `Model.swift` | the derived properties in `Service.qml` |
| `Actions.swift` | its command functions |
| `MenuTree.swift` | the sections of `Panel.qml`, with its words, as menu rows |
| `App.swift` | draws the rows as a native menu; no logic of its own |
| `Messages.swift` | nothing: the page of messages is this app's alone |
| `Display.swift`, `Sample.swift`, `MessagesWindow.swift` | nothing: the Messages window is this app's alone |
| `Releases.swift`, `ReleaseNotesWindow.swift` | nothing: About Cordelia and its release notes are this app's alone |

Neither widget holds any logic of its own about state. The icon, the summary and what holds come from the node (`status --json`: `state`, `summary`, `level`, `holds`, `notes`), so a change there reaches both without touching either.

The size of stored memory comes from `cordelia stats --json`. `stats` opens the database itself, so the app runs it as the panel does: only when the menu opens, and only where the status just read says that a node runs, on a person's device, at the command's own version.

Three things differ from the panel on purpose. The size sits with the summary in the first line, and the never-sync list, the page of messages and the Messages window, above, are this app's alone. The layout of the contributor's menu (seed-drill/cordelia-node#391) is this menu's alone; the panel has its words (#26).

## Tests

The menu is built as data before it is drawn, so it can be checked without a screen:

```bash
macos/app/build.sh
macos/app/tests/run.sh
```

Each `.status.json` in `tests/fixtures/` is a saved `status --json`, some with a settings file or extra arguments beside them, and `tests/expected/` holds the menu the app draws for it, as text, with the `cordelia` command each row runs. After a deliberate change, `run.sh --update` rewrites the expected files; read the diff before committing it. The tests run with a fixed clock (`--now`), so *Last change … ago* reads the same each time.

The `node-*.status.json` fixtures are a real node's answers at `v0.2.0-alpha.10`, byte for byte, one for each state: its own real-process tests made them, with made-up labels and relays on loopback. Each has an `.args` file with the temporary home directory it was made under. The other fixtures are written by hand, for what those do not reach: the never-sync list, a node macOS will not start, several faults at once, a team channel (`team-channel`, with made-up members), and the notes of `v0.2.0-alpha.25` (`notes`, `notes-under-a-hold`, whose holds and notes carry that version's words and fields). Apart from those two, their wording is not the node's.

A `.msglog.txt` in `tests/fixtures/` is what `cordelia msg log` prints with no terminal, written by hand in the layout of `v0.2.0-alpha.26`, with made-up agents, devices and text. `tests/expected/` holds the page the app writes for it, as `<name>-page.txt`. A `.msglog2.txt` beside it is a second folder's answer.

`Cordelia.app/Contents/MacOS/Cordelia --dump-menu` prints the menu for the node on this Mac. `--dump-messages --log-file <file>` prints the page for a saved answer of `cordelia msg log`; it never runs that command itself. `--dump-window` prints the Messages window as text, for `--sample`, for `--log-file <file>`, or for `--display-file <file>`: a saved answer of the display read, of which `tests/fixtures/` has one as `.display.json`, written by hand in the shape the proposal sketches. `--make-window-image <file>` writes a picture of the same window, to look at. `--dump-release-notes --releases-file <file>` prints the window of release notes for a saved answer of GitHub's, of which `tests/fixtures/` has one as `.releases.json`, written by hand with made-up releases; it asks GitHub nothing. `--dump-about` prints what the About window says: the node's version at the top, the menu's own beneath. `--dump-add-device` prints what *Add a Device* would copy for a given clipboard.
