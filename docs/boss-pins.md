# Collecting boss pins from players

Many bosses have no pin yet (the Stockade, Ragefire Chasm, Scarlet Monastery, Scholomance, the new dungeons...).
Players who have run them know where the bosses are, so the addon lets them place pins and share them. This is
how those pins get from a player's game into everyone's.

## Shared automatically in the game (v0.2.7 and later)

Most players will never copy and paste anything, so the addon now shares pins inside the game:

- When a player places, moves or removes a pin, it is sent as a hidden addon message on the guild channel. Every
  guildmate online with the addon receives it. Nothing shows in chat. Only the player's own pins are sent, with their
  random code; no names are stored.
- On login the addon says hello (its version) and asks guildmates online for their pins. They answer after a random
  2-15 seconds, so the channel isn't flooded. Messages go out one a second, wait during combat, and are retried if the
  game refuses one.
- Received pins are kept per player (`syncPins`) and the map's guild layer shows what most of them agree on (the same
  rule as the merge tool). A player's own pins always win. Pins pasted with *Import guild pins* fill in where nobody
  online has shared one.
- A guildmate on a newer version makes the addon print one line: "A newer version is out", once per session.
- Option: *Share my boss pins with my guild automatically* (on by default). Turning it off stops sending; pins from
  others still arrive.
- **For the maintainer:** `/fd collect` shows every pin your game has received, yours and your guildmates', with
  their codes, as pin lines. Copy them into a text file and run `tools/ingest_pins.py` on it, as below. That one step
  gathers the whole guild's work for a release.

Limits: only guildmates who are online at the same time exchange pins (they catch up the next time both are on), and
whether Forever allows addon messages inside dungeons is unverified; messages that are refused are retried.

The Discord route below still works for anyone who wants it.

## The short version

1. **A player places pins** in the game (Options > *Help map the bosses*, or the card that asks when they enter a
   dungeon or defeat a boss with no pin). They can map as many dungeons as they like before sharing: every pin is
   kept (per dungeon and boss) until they remove it. Then Options > **Share my boss pins**, Ctrl+A, Ctrl+C.
2. **They paste it in the guild's data channel** on Discord (`#addon-data`, open to everyone in the server).
   Each pin is one line: `NFDM|34|Stormwind Stockade|Hamhock|1|0.8000|0.4500`.
3. **The maintainer merges them** with `tools/ingest_pins.py`: it checks every line, takes the position most players
   agree on (the median of the agreeing group), flags disagreements, and writes `Data/BossPlaces.lua`.
4. **Everyone gets the result**, in two stages:
   - *Guild-only, straight away:* the maintainer pins the merged block in the channel (`--block`); members use
     Options > **Import guild pins** and paste it. It fills bosses that have no pin and never overrides a player's own
     pins. Nothing is released publicly.
   - *Public, when it is complete and checked:* `BossPlaces.lua` is committed and goes out in the next release.

## For the maintainer

Collect the pasted messages into a text file (or ask Claude to read the channel and gather the `NFDM|` lines), then:

```bash
python3 -P tools/ingest_pins.py --check pasted.txt        # report only: what is new, skipped, in conflict
python3 -P tools/ingest_pins.py pasted.txt                # add to tools/pins/submissions.txt and rebuild BossPlaces.lua
python3 -P tools/ingest_pins.py --block                   # print the merged pins as one block to pin in Discord
```

- `tools/pins/submissions.txt` is the record of every valid line received (no names), oldest first, so merging is
  repeatable: running the tool again with no files rebuilds `BossPlaces.lua` from it. A line received again moves to
  the end (latest wins).
- Bad lines are skipped with a reason (unknown dungeon or boss, a floor the dungeon doesn't have, a position off the
  map). Chat and Discord quoting around the lines is ignored.
- For each boss: the floor most players chose, then the largest group of positions within `--spread` (default 0.10 of
  the map) of one another. If that group is a majority its median is used and far-off submissions are ignored; if
  nobody agrees the boss is **left out** and listed as a CONFLICT (use `--accept-conflicts` to take the median anyway).
  A boss that only one player has placed is used but listed ("only one player so far"), so it is worth a second look.
- Then run the usual checks and commit `Data/BossPlaces.lua` and `tools/pins/submissions.txt` together.

## Several dungeons, several messages

- **One Share holds every dungeon.** The window offers the pins that are *new or moved since the player last marked
  them sent*; **Show all my pins** lists everything. After pasting in Discord the player presses **I've sent these**.
- **Discord's limit:** a message holds 2000 characters, about 25 pins. A long export is split into pages
  ("Message 1 of 3": paste each as its own message), with **< Previous** / **Next >**.
- **One player, one opinion:** each line ends with a random six-digit hex code made once per install (not a name; it
  says nothing about the player). The merge tool counts one pin per code per boss and the player's *latest* one
  replaces their earlier ones, so moving a pin and sending again doesn't make it look like two players agree.
  Lines without a code (older versions) each count as a separate anonymous player.

## Keeping the good data and dropping the bad

- **One pin per player per boss.** A player who maps the same boss again, or moves a pin, replaces their earlier one
  (the merge tool uses the latest). Sending more dungeons later just adds bosses.
- **Taking a pin back.** If a player removes a pin they already sent, the next Share includes a withdrawal line,
  `NFDM|REMOVE|id|dungeon|boss|code`, which removes only that player's pin for that boss. (The Share window says
  "and 1 removal(s) of pins you sent before".) Placing a new pin for the boss instead just replaces it.
- **Redundancy decides what is trusted.** For each boss the tool finds the largest group of players whose pins are within
  `--spread` (0.10 of the map) of each other. If that group is a majority its median is the answer and far-off pins are
  ignored; if nobody agrees the boss is left out as a CONFLICT. So a wrong pin from one player is outvoted once two others
  agree, and a pin only one player has placed is used but listed as "only one player so far".
- **Publishing only what is confirmed.** `--min-agree 2` leaves out bosses fewer than two players agree on. A good rule:
  use the guild block (everything, with single-player pins) for the guild, and build the public release with
  `--min-agree 2`.
- **Judging a pin.** `--explain` lists each player's pin for each boss and how far it is from the result, so an outlier or
  a player who is often far off stands out.
- **Discarding.** `--ignore CODE` drops everything from one player; `--ignore "CODE|id|Boss name"` drops one of their
  pins; `--ignore "*|id|Boss name"` drops every submission for a boss so it can be collected again. These are kept in
  `tools/pins/ignore.txt` and applied every run (delete a line to undo it).

## Pin line format

`NFDM|<instance id>|<dungeon name>|<boss name>|<floor number>|<x 0..1 across>|<y 0..1 down>|<contributor code>`

x and y are fractions of the 1002 x 668 map picture, floor numbers are the floors as the addon lists them. The dungeon
name is only for people reading it: the id and the boss name are what counts.

## Why not automatic?

An addon can't send data out of the game, so the player copies and pastes. Pasting into Discord keeps it private to the
guild and lets the maintainer see disagreements before anything is released.
