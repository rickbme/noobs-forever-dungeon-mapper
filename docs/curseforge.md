# Publishing on CurseForge (as a beta)

CurseForge removes the two things that stop players today: there is no Windows warning (the CurseForge app
installs the addon, not our `.exe`), and the app keeps the addon updated by itself. We publish as **Beta**
files until the guild has tested it more.

Nothing reaches CurseForge unless the maintainer starts it and approves it (AGENTS.md rule 5).

## Once: set up the project (the maintainer)

1. **Account.** Sign in to the CurseForge author console (console.curseforge.com) with a CurseForge or Overwolf
   account, and turn on two-factor login.
2. **Create the project.** Game: World of Warcraft. Type: Addons. Then fill in:
   - **Name:** Noobs Forever Dungeon Mapper
   - **Summary** and **Description:** copy them from the "Listing text" section below.
   - **Categories:** Map & Minimap (main); Boss Encounters as an additional one. Not Artwork (that is for UI art
     and texture packs).
   - **Allow Comments:** on (the description asks players to report problems in the comments).
   - **License:** MIT License.
   - **Source code:** https://github.com/rickbme/noobs-forever-dungeon-mapper
   - **Issues:** https://github.com/rickbme/noobs-forever-dungeon-mapper/issues
   - **Logo:** `art/logo/painted-portal-400.png` (400 x 400; `painted-portal-1024.png` if it asks for bigger).
     The guild's chosen logo. The other files in `art/logo/` are spares.
3. **Author rewards: opt out** (or ask Santiago Reyes first). His maps may only be used in non-commercial projects,
   and CurseForge's rewards pay authors for downloads. Opting this project out keeps us clearly inside his terms.
4. **Wait for approval.** CurseForge reviews new projects before they go public; it can take a few days. You can
   upload the first file while it waits (see "First upload").
5. **Tell the addon its project id.** The project's page shows a number, the *Project ID*. Add it to the toc as
   `## X-Curse-Project-ID: <that number>` (or ask Claude to). The upload script reads it from there.

## Once: let GitHub upload for you (optional, saves the manual upload each time)

1. **Token.** CurseForge: your account > API Tokens > generate one. GitHub: the repo's Settings > Secrets and
   variables > Actions > *New repository secret*, named `CF_API_KEY`, with the token as its value.
2. **The approval step.** GitHub: the repo's Settings > Environments > *New environment* named `curseforge` >
   *Required reviewers*: you. Do this **before** the first run: without it GitHub makes the environment itself
   the first time, with no approval step.
3. **Game version.** The upload tags the file with the game version CurseForge names after the toc's
   `## Interface:` (16001 -> 1.60.1). If CurseForge names it differently, the dry run stops and says so: then add a
   repository *variable* (not a secret) `CF_GAME_VERSIONS` with CurseForge's id for it.

## First upload

Either way works:

- **By hand:** build the zip with `python3 -P tools/package.py v0.2.8-beta --curseforge` (Claude can do this),
  then on the project's *Files* page upload `dist/NoobsForeverDungeonMapper-v0.2.8-beta-curseforge.zip`, release
  type **Beta**, the WoW Forever game version, and a short changelog.
- **From GitHub** (after the optional setup): as in "Each release" below.

Use `...-curseforge.zip`, not the normal zip: CurseForge's app unpacks the zip straight into `AddOns`, so it must
hold only the addon folder (the normal zip also has `HOW-TO-INSTALL.txt`).

## Each release

1. Release as usual: bump `## Version:` in the toc, then tag and push (the GitHub release gets the zip and the
   Windows installer).
2. **To CurseForge, once you approve it:** GitHub > Actions > *release* > *Run workflow*, type the tag
   (`v0.2.8-beta`). The `curseforge` job waits for your approval, runs the checks, builds the CurseForge zip, does a
   dry run (project, game version, file, changelog) and then uploads it as a Beta file (Alpha for `-alpha` tags,
   Release for tags without either).
3. CurseForge processes the file (a few minutes, sometimes longer while a person checks it). Then players' apps
   offer the update.

By hand, the same thing: `python3 -P tools/package.py <tag> --curseforge`, then
`python3 -P tools/curseforge.py <tag> --dry-run`, then with `CF_API_KEY=...` set, without `--dry-run`.

## For players

Install the CurseForge app, search for *Noobs Forever Dungeon Mapper* under World of Warcraft (the Forever
version), and click Install. Because our files are Beta, a player may need to set the addon's release type to
*Beta* in the app (right-click the addon) if it doesn't offer it. Check this once the project is live and
put the result in the Discord post.

---

## Listing text

### Summary (one line)

> Dungeon maps for WoW Forever that open by themselves when you walk in, with boss pins and kill tracking.

(CurseForge wants one clear English sentence here.)

### Description (paste into the project's description, Markdown)

Paste `docs/curseforge-description.md` (the same text, ready to copy). Switch the description editor from
*WYSIWYG* to *Markdown* first (tested 2026-12-13: pasting HTML through `</>` did not work) (the dropdown above the editor), or the
`#` and `[links](...)` show up as plain text. Each paragraph and bullet below is one line on purpose: line breaks
inside them show up on the page.

```markdown
# Noobs Forever Dungeon Mapper

**Walk into a dungeon and its map opens by itself.** Every floor, skull pins for the bosses, and which ones you've already killed. Made by the Noobs Forever guild for WoW Forever, where the game has no dungeon maps of its own.

No typing needed: everything has a button, and every option is in *Esc > Options > AddOns*.

## What it does

- **Dungeon maps that open by themselves**, on the right floor, and close when you leave.
- **Boss pins and progress:** skull pins numbered like the boss list. The next boss glows gold, defeated ones turn grey with a tick, and gold lines show the order to take them in.
- **Maps for Forever's new dungeons**, drawn by Santiago Reyes and used with his permission.
- **A world map** with every dungeon and raid entrance. Outside a dungeon it opens on your continent with a marker where you are. Click an entrance to open that dungeon's map; scroll to zoom between Azeroth and the continents.
- **Your quests for the dungeon:** the Quests button lists the quests in your log that belong to it, and puts a gold ! on the bosses they name.
- **Level colours:** dungeons are coloured by difficulty for your level, like quests.
- **See where you're going:** the map turns see-through while you walk, and solid again when you stop.
- **Help map the bosses:** some bosses have no pin yet. If you know where one is, place it with a click. Pins are shared with guildmates who have the addon, automatically, inside the game (no names, nothing in chat).

## Beta

This is a beta: expect rough edges, and please tell us about anything that looks wrong (a screenshot helps a lot) in the comments or on GitHub.

## Credits

- **Santiago Reyes** ([sreyesmaps.com](https://sreyesmaps.com)): the maps of Forever's new dungeons, from his Atlas de Azeroth: Forever project. Thank you!
- **[OpenMap](https://github.com/openmap-world/openmap)** (MIT): this addon is modelled on it and reuses some of its tools and data.
- Map art and game data: Blizzard Entertainment, from the game itself.

## Open source

The code is on GitHub: [rickbme/noobs-forever-dungeon-mapper](https://github.com/rickbme/noobs-forever-dungeon-mapper) (MIT licence). Bug reports and ideas are welcome there.
```

Optional, if you want to say so on the page (OpenMap does): *"Built with help from Claude (Anthropic's AI) as a
coding partner; the maps and data come from the game and from Santiago Reyes."*
