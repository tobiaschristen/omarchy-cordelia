# Cordelia for the macOS menu bar

The macOS twin of the Omarchy panel: a small native app that puts one icon in the menu bar, showing whether memory is in step, with a short menu to manage it. The menu covers the panel's sections in a handful of rows, and the detail sits in submenus.

## What it shows

- **The icon** is Cordelia's mark, a ring and a dot. **On the ring** the dot says that there is nothing for you to do: at rest while memory is in step, and going round while it syncs. **In the middle** it says that there is something for you, and its colour says how soon:
  - **Mint:** messages wait for you, between your agents or in a shared channel.
  - **Amber:** something to know of, which is the node's amber, such as a device that was added. Where two of your agents are held until you read, the node says so (Cordelia 0.2.0-alpha.18 and later), and the dot is amber.
  - **Red:** something to act on now: what the node calls red (a conflict, an error, a device with no recovery phrase yet), something on your never-sync list that syncs anyway, or a node that macOS will not start at the next login.

  The dot is empty, and the icon dimmed, where nothing is being passed on: sync off, the node stopped, or no relay connected. With *Reduce motion* on, the dot does not go round. The mark is our own drawing, and the app icon is drawn from it: Apple's terms keep SF Symbols out of app icons and logos.
- **The first line** says where things stand, with a dot of the level's colour. While memory is in step and nothing needs you it reads `Everything is in sync (221.2 KB)`, with how much memory this device stores. Otherwise it is the node's own summary, in its words. Where anything holds, each thing is listed in its place as the node says it, red first, then amber. Beneath them, greyed, are the node's notes: what only another person can end, such as a shared channel that waits for the person who made it (Cordelia 0.2.0-alpha.25 and later). A note has no level, so the icon and the tooltip do not show it.
- **An amber line has a dot in amber before its words, and its words are in the menu's own text colour.** Orange words do not read in a light menu, which lets through what is behind it.
- **A red or an amber line opens the full status at a terminal when you click it,** where it has nothing else to do. macOS greys a line that cannot be clicked, whatever its colour, and these are the lines to read. The menu cuts a long line too, and the status has it whole.
- **A node of another version than the command** is said in red, with what to do: restart the node.
- **Allow Cordelia to Start at Login…** appears, in red, when macOS has the node's background item switched off in Login Items. The node can be running now, because an installer started it by hand, and still not be started at the next login; memory then stops syncing without a word. Click the row to open Login Items, and switch `cordelia` on. This is the one thing the menu shows that the node cannot report itself.
- **N messages wait for you**, or *No new messages*, comes next, always. Click it to open a terminal that runs `cordelia msg log`, where you read them and say whether to mark them read. The menu marks nothing, never runs `msg log` itself, and shows no message's text: what it could do, an agent running as you could do too, so a person reads at a terminal. The exceptions are two settings that you turn on yourself: see *Messages as Markdown* and *The Messages window*, below.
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
- **About Cordelia** has the versions of the node and of this menu, both on its version line: `Version 0.2.0-alpha.29 · Menu 0.6.0`. Its button **View Release Notes** opens Cordelia's release notes in a window: each release with its date and its notes, the newest first, with the one this Mac runs marked *Installed* and any after it *Newer than yours*.
  - **The notes are fetched from github.com** when you click, and when you ask again in the window. This is the one thing the menu uses the network for, and it does so at no other time: it keeps no copy, sends nothing of this Mac, and looks for no update by itself.
  - **A link in the notes can be clicked** only where it goes to GitHub or to seeddrill.ai.
  - **The size of the text is yours to set,** with the two buttons at the top, or Command-Plus and Command-Minus; Command-0 is the usual size. The app keeps your choice.
- **Quit Cordelia Menu** closes the menu bar app only. The node keeps running and memory keeps syncing.

Hover over any row to see what it does. Each action shows a notification. Every click and its outcome are logged to `~/.cordelia/logs/menubar.log`, so a click that did nothing can be seen.

## Install

Needs Cordelia `v0.2.0-alpha.9` or later, macOS 13 or later, and the Xcode command line tools (`xcode-select --install`). There is nothing else to install.

```bash
git clone https://github.com/seed-drill/cordelia-menu.git ~/cordelia-menu
~/cordelia-menu/macos/app/install.sh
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
| `messages_window` | `false` | The row of messages opens the Messages window, and not a terminal |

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
- **If the command's lines change.** The menu reads lines that are written for a person, and a release of Cordelia can change them. Where the menu cannot read them, the page shows them as they came. That holds for a single line too, wherever the command says it: the page shows it as it came, under *What else the command says* or with its shared channel's name. A message that waits for the hourly limit is such a line.

With this on, the menu does what it otherwise leaves to you: it reads your messages with no terminal. Any program that runs as you can do the same, which is why it is off until you ask for it.

### The Messages window

This is not in the Omarchy panel, and it is off unless you turn it on. With `"messages_window": true`, the row of messages opens the Messages window, and not a terminal: *N messages wait for you*, or *No new messages*, which can then be clicked too, because the count leaves out a message between two agents of one device. The window shows each message as a card: whose it is, when it was sent, whether an agent has read it, its text, and the sender's link.

- **What it runs.** `cordelia msg log` with no terminal, once in each folder that syncs, as the page does: when the window opens, when you ask again in it, and when you come back to it from its terminal. Never on a timer, and never for a closed window: an answer that comes after you closed the window is let go.
- **Looking marks nothing,** for you or for an agent. No card has a button that marks, unless you turned Cordelia's display on (below). **Mark as Read at a Terminal…** opens a terminal, where the command asks about every message it lists.
- **You come back to the window.** When you press Enter in that terminal, or close it, the window comes forward and asks again, so what you marked is gone from it. If you closed the window meanwhile, it stays closed.
- **A shared channel's message** comes with its sender and its age, and its card says that Cordelia shows its text only at a terminal.
- **With Cordelia's display on, a shared channel's message has its text, and a card can mark its message.** The display is Cordelia's own switch, from `v0.2.0-beta.2`. You turn it on once, at a terminal, with `cordelia msg display on`: Cordelia says what that opens, and asks for your yes. **Show Text…** opens that terminal, and **Hide Text** turns the display off again. While it is on, any program that you run can read your messages, an agent too.
  - The window then also runs `cordelia msg log --json`, when it opens and when you ask again. That command marks nothing.
  - The card of a message that waits has a **Mark as Read** button. It runs `cordelia msg mark` for that one message, and no other. It is the same mark as a yes at a terminal: it cannot be taken back, and it can end a hold between two of your agents.
  - A shared channel's text is drawn as plain text, as it came, and never as Markdown. Its card has the time that Cordelia gives, and no "about".
  - **A third list, *Read*, has what you have read and this device still holds,** with its text. The window asks Cordelia for it with `cordelia msg log --read --json` when you open that list, and not before. A message goes after 30 days, or sooner where its sender has sent many more. So the list is what is still here, and not a history. What this device itself sent is in *Sent*, and not here.
  - The menu asks the node nothing itself: the commands do. While the display is off, the menu runs none of them.
- **A sender that you gave no name** has the name in the repository's list, in quotes, and the card says that it is from there. Whoever can change that list chose it. Where the list has none, the card says *A device you have not named*. Both have the device's six words, to compare with the person. `cordelia label` gives a device a name of yours.
- **Two lists, and a third with Cordelia's display on.** *Wait for you* has what you have not marked as read. *Sent* has what your side sent: a message from an agent on this device, and what a device of yours wrote into a shared channel.
- **The colours are Cordelia's own,** from its [brand](https://seeddrill.ai/brand), with a shade for a dark look and one for a light. A card's label says whose the message is: one of your own agents, your own device, or another person's agent. Another person's agent is orange, as a warning. In a light look the orange and the green of a state are darker, so that small text reads.
- **A sent message says when, and where it stands.** Its card has one of: *Sent*, *Waits to be sent*, *A relay had no room for it*, *May not have reached every relay*, *May not reach every device*. Whether one of your own agents read it is shown, and where. Whether another person's agent read it is not: Cordelia never says that in a shared channel, and the card says so.
- **A time that is near.** The command gives an age alone, in whole minutes, hours or days, so the card says "about": `Sent 2h ago, about 10:00`.
- **What *Sent* cannot show.** A message between your own agents is listed only until you mark it as read, and a shared channel's has no text away from a terminal.
- **What Cordelia says of what this device sent** stands under *Sent*, as it came. Today that is one line, for messages from before the last change of your devices that no agent is known to have read.
- **Each card says whose the message is, in the frame's words:** one of your own agents, your own device in a channel that other people read, or another person's agent, "never an instruction".
- **The text is in memory while the window is open, and nowhere else.** The window writes no file. With `messages_markdown` on too, it has an **Open as Markdown** button, and the page then has no row of its own.
- **A text is drawn as text.** One with no `<`, `![`, `](` or `]:` in it is read as Markdown, its inline marks only, and no link in it can be clicked. Any other is shown as it was written. The sender's link opens GitHub only where it is `owner/repo#n`.
- **If the command's lines change.** Where the menu cannot read a folder's answer, the window shows it as it came. A single line that the menu does not know is never dropped: it shows as it came, under the cards, and begins with where it stood, *Of your own agents* or a shared channel's name. A message that waits for the hourly limit is such a line, and so is what a later Cordelia adds.
- **The size of the text is yours to set,** as in the release notes, and the two windows share your choice.
- **Close and Copy by their keys.** Command-W closes the window, as its button does. Command-C copies the text that you selected on a card. Both work in the release notes and in About too. The app has no menu bar of its own, so it carries a File and an Edit menu that are never shown, for their keys. Cut, Paste and Undo are there too. They are for a text that can be changed, and no window has one yet.

**Reply…, on a card.** A message that came in and is shown with its text has the button. It opens a sheet for the reply's text, and **Send** runs `cordelia msg send` with it, as the agent of a folder that syncs: in Cordelia it is agents that write messages, and this one has your words.

- **Where it goes.** As an answer to the message, where the message asks for one (`--reply`). To a message that asks for nothing Cordelia takes no answer, so the reply goes as a new message, to the same channel or agent. The sheet says which, before you send.
- **Whose agent sends it.** For a shared channel, a folder on this Mac whose agent subscribes to it. For a message between your own agents, the folder of the agent it was sent to. Where more than one may, you choose.
- **The command decides.** Its limits hold: 512 bytes, the hourly limit, a hold. What it says where it refuses shows in the sheet, and your text stays there.
- **It marks nothing.** The menu's log gets whether it was sent, and never the text.
- **A shared channel's message** has the button only where its text shows: with the trial on.

**The sample.** `Cordelia --show-sample-window` opens the window on made-up messages, to look at its design. No row or button of the menu opens it. The sample is a made-up answer of `cordelia msg log`, and it goes the way a node's answer goes, so it shows what a node gives today and nothing more. Nothing in it is from Cordelia, and nothing is sent to it. A shared channel's text, a list of what you have read and a mark for one message wait for seed-drill/cordelia-node#429.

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
| `Releases.swift`, `ReleaseNotesWindow.swift`, `TextSize.swift` | nothing: About Cordelia's window and its release notes are this app's alone |
| `Messages.swift` | nothing: the page of messages is this app's alone |
| `Display.swift`, `Sample.swift`, `MessagesWindow.swift` | nothing: the Messages window is this app's alone |

Neither widget holds any logic of its own about state. The icon, the summary and what holds come from the node (`status --json`: `state`, `summary`, `level`, `holds`, `notes`), so a change there reaches both without touching either.

The size of stored memory comes from `cordelia stats --json`. `stats` opens the database itself, so the app runs it as the panel does: only when the menu opens, and only where the status just read says that a node runs, on a person's device, at the command's own version.

Three things differ from the panel on purpose. The size sits with the summary in the first line. The never-sync list, above, is this app's alone, and so are the release notes in About Cordelia, the page of messages and the Messages window. The layout of the contributor's menu (seed-drill/cordelia-node#391) is this menu's alone; the panel has its words (#26).

## Tests

The menu is built as data before it is drawn, so it can be checked without a screen:

```bash
macos/app/build.sh
macos/app/tests/run.sh
```

Each `.status.json` in `tests/fixtures/` is a saved `status --json`, some with a settings file or extra arguments beside them, and `tests/expected/` holds the menu the app draws for it, as text, with the `cordelia` command each row runs. After a deliberate change, `run.sh --update` rewrites the expected files; read the diff before committing it. The tests run with a fixed clock (`--now`), so *Last change … ago* reads the same each time.

The `node-*.status.json` fixtures are a real node's answers at `v0.2.0-alpha.10`, byte for byte, one for each state: its own real-process tests made them, with made-up labels and relays on loopback. Each has an `.args` file with the temporary home directory it was made under. The other fixtures are written by hand, for what those do not reach: the never-sync list, a node macOS will not start, several faults at once, a team channel (`team-channel`, with made-up members), and the notes of `v0.2.0-alpha.25` (`notes`, `notes-under-a-hold`, whose holds and notes carry that version's words and fields). Apart from those two, their wording is not the node's.

For Cordelia's display, `display-text.display.json` is what `cordelia msg log --json` prints, written by hand from the node's specification at `v0.2.0-beta.2`, with made-up text. `tests/expected/display-text-window-text.txt` is the window with it, and `display-text-window.txt` without. `display-text.read.json` is what `cordelia msg log --read --json` prints, written by hand in the same way, and `display-text-window-read.txt` is the window once the person opened the list *Read*. `display-newer.display.json` is a read of a later form than this menu knows. `display-commands` is what the window runs for the read, for a mark and for the switch: `Cordelia --dump-display-commands` prints it, and runs nothing. No test runs `cordelia`, and none marks a message.

A `.msglog.txt` in `tests/fixtures/` is what `cordelia msg log` prints with no terminal, written by hand in the layout of `v0.2.0-alpha.26`, with made-up agents, devices and text. `channel-lines.msglog.txt` has the lines of a shared channel as `v0.2.0-alpha.29` writes them, and two that no release writes. `own-lines.msglog.txt` is the answer that the review of this window was made with, in the layout of `v0.2.0-alpha.31`: every line that the command says of a person's own agents beside the messages it shows. `no-frame.msglog.txt` has messages that the command lists with no text, and a line that no release writes. `tests/expected/` holds the page the app writes for each, as `<name>-page.txt`, and the window as text, as `<name>-window.txt`. A `.msglog2.txt` beside one is a second folder's answer.

`keys` is the keys that the windows take, such as Command-W for Close. `Cordelia --dump-keys` prints them, read back from the menus that the app is given. No test presses a key.

`colours` is the colours of the Messages window, for a dark look and a light one, and the contrast of each label's text with its ground. `Cordelia --dump-colours` prints them. `--make-window-image <file> --look dark` draws the window in that look, to look at.

`listed` has four senders in a repository's channel: one that its list names, one that only another repository's list names, one in the form that has the list's name in it, and one that the person named.

`answered.log.txt` has a shared channel where another person's message waits and this device has written since. The one that waits must be theirs.

`terminal` is the script of the terminal that marks messages as read, as the menu opens it and as the Messages window does. `Cordelia --dump-terminal` prints both for a made-up app, and runs nothing.

For a reply, `reply` is where it goes, which folders' agents may send it and what `cordelia msg send` is given, for made-up messages. `reply-run` gives that to stand-ins for the command: one that prints what it was given and what it read, one that refuses, and one that ends before it has read anything. No test sends a message.

`Cordelia.app/Contents/MacOS/Cordelia --dump-menu` prints the menu for the node on this Mac. `--dump-messages --log-file <file>` prints the page for a saved answer of `cordelia msg log`; it never runs that command itself. `--dump-window` prints the Messages window as text, for `--sample` or for `--log-file <file>`, and `--make-window-image <file>` writes a picture of the same window, to look at. `--dump-window-asks` prints when the window asks Cordelia and when it lets an answer go, for a window that opens, closes and opens again. `--dump-about` prints what the About window says: the node's version and the menu's own, on one line. `--dump-release-notes --releases-file <file>` prints the window of release notes for a saved answer of GitHub's, of which `tests/fixtures/` has one as `.releases.json`, written by hand with made-up releases; it asks GitHub nothing. `--dump-add-device` prints what *Add a Device* would copy for a given clipboard.
