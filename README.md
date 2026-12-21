# Character Keeper for Sailfish OS

A D&D 5e character sheet for Sailfish OS phones. Keep hit points, spells,
resources and conditions at the table, roll for anything on the sheet, run
the party's fights in initiative order, and level up one step at a time. It
works on its own, and also as a companion to
[Character Keeper on the computer](https://github.com/merzeria/charkeep): the two
sync over Wi-Fi and share the same characters.

Both the 2014 and the 2024 rules are supported, chosen per character.

## Getting started

Pull down on the first page for three ways in:

- **Add character:** a character sheet PDF (D&D Beyond's export, or the
  official fillable sheet), or a character shared from Character Keeper as a
  `.charkeep` file. Put the file in Downloads or Documents on the phone first.
- **New character:** build one on the phone, step by step.
- **Sync with computer:** bring over every character from Character Keeper on the
  computer.

To look around first, push up → Options → **Try the sample characters**.
They live in a folder of their own; your own characters are left as they are.

## At the table

- **Hit points**, temporary hit points, death saves, conditions and
  exhaustion, concentration.
- **Rolls** for every ability, save, skill and attack, with advantage or
  disadvantage. A **dice tray** for anything else, with dice notation like
  `4d6kh3` or `2d8+1d6+3`.
- **Spells and spell slots**, prepared spells and spells of your own, with
  their full text.
- **Resources** such as Rage, Ki or Channel Divinity, hit dice, and **short
  and long rests** that give back what they should.
- **Weapon mastery** and **guns**: shots, reloading and misfires, and
  ammunition if your table counts it.
- **Equipment:** armor, weapons, magic items and attunement, gear and coins,
  with armor class and attacks worked out.
- **A rules reference:** conditions, exhaustion, cover, typical DCs.

### The phone at the table

- **The screen stays on** while Character Keeper is open.
- **Shake to roll** on the dice tray.
- **A buzz on every roll**, and a longer one on a natural 20 or 1.
- **The cover** shows the character's token, hit points and the last roll,
  and rolls a d20. During a fight it shows the round, whose turn it is and
  who's next, and passes the turn.

Each of the first three can be switched off in Options.

## The party and the fight

A party page with initiative order for everyone at the table. Add monsters
from [Open5e](https://open5e.com) and see their stat blocks, roll their
attacks and damage, call for group saves or checks, and track concentration.

## Building and levelling up

- **A character builder** for either rules: class, species, background,
  ability scores (standard array, point buy, rolled with up to two rerolls,
  or typed in from your own dice), skills, fighting
  style, equipment and spells. Species and backgrounds come from the books
  or from the D&D wikis and Open5e.
- **Level-ups** step by step: a class (or a new one, for multiclassing), hit
  points, ability increases or feats, subclass, weapon mastery and spells.
  XP or milestone levelling.
- **Bonuses, feats, proficiencies and traits** of your own, for whatever the
  sheet doesn't have.
- Changes can be **written back onto the character's PDF sheet**, and a
  character without a sheet can get one: the official sheet, filled in.

## Pictures and printing

- **A portrait and a full picture** from the gallery or the camera, with a
  round token cut from the portrait. A **picture prompt** to describe the
  character to an image generator.
- **A character card** and **spell cards** to print and cut out (PDF).

## Keeping track

- **A session log** of what happened to everyone, session by session.
- **Backups** before every sync and import, which can be put back.
- **Share a character** as one `.charkeep` file, sheet and pictures included.
- **A guide** to playing the class, from rpgbot.net.

## Installing

Download the RPM from the [latest release](https://github.com/merzeria/charkeep-sailfish/releases/latest)
on the phone and tap it to install. Sailfish OS must allow it first: Settings
→ Untrusted software.

For updates, add `https://github.com/merzeria/charkeep-sailfish` in
[Harpoon](https://github.com/JuhaniLehtimaeki/Harpoon). It tells you when a
new version is out and installs it for you.

Every package is built and signed by this repository's release workflow on
GitHub. For Harpoon to refuse any package that wasn't, set Character Keeper's
**Check build provenance** to "Refuse unless verified", the workflow to
`release.yml` and the refs to `refs/tags/.*`.

One package fits every phone (`noarch`). Character Keeper is made for Sailfish OS 5
and has been used on 5.2.

## Permissions

Sailfish OS asks you to allow these when Character Keeper first starts. What each
is for:

- **Documents:** the characters live in `Documents/CharKeep`, and printable
  sheets and cards are saved there.
- **Downloads:** to add a character sheet PDF or a shared `.charkeep` file
  you put in Downloads.
- **Pictures:** to use a photo from your gallery or camera as a portrait.
- **Media indexing:** the gallery picker needs it to list your photos;
  without it, it opens blank.
- **Internet:** to look up spells, monsters and magic items (Open5e and the
  D&D wikis), and to sync with Character Keeper on your computer over Wi-Fi.
- **Sensors:** for shake to roll on the dice tray.

Keeping the screen on and the buzz on rolls need no permission.

## Privacy

There's no account and no server of Character Keeper's own. Your characters stay on
the phone, in `Documents/CharKeep`. The internet is used only to look up
rules text (spells, monsters, magic items, species and backgrounds) and to
sync with your own computer on your home network; nothing about you is sent
anywhere.

## Where things come from

Rules text is looked up when needed from [Open5e](https://open5e.com) (openly
licensed content), [dnd5e.wikidot.com](https://dnd5e.wikidot.com),
[dnd2024.wikidot.com](https://dnd2024.wikidot.com) and the
[D&D 5e Wiki](https://dnd-5e.fandom.com). Class guides link to
[rpgbot.net](https://rpgbot.net). Character Keeper isn't affiliated with any of
them, nor with Wizards of the Coast or D&D Beyond.

## For developers

Character Keeper is QML and Python (through PyOtherSide), with nothing to compile,
so one noarch RPM fits every Sailfish phone:

    bin/build-rpm          # RPMS/harbour-charkeep-<version>-1.noarch.rpm

The rules (dice, resources, rests, characters) are shared with the Omasheet bar
plugin, and `python/sheet.py` and `python/rules.json` with the desktop app;
`bin/sync` copies them, and checks the JavaScript stays ES5 for Qt 5.6.
`python/rules.py` is the desktop app's rules engine ported to Python, so a
character made or levelled up on the phone has the same numbers at once.
`python/cards.py` writes the card PDFs by hand, measured with
`python/helvetica.json` (from `bin/font-widths`). `python/vendor` holds pypdf
(7.2 for Python 3.10 and later, 5.9 for 3.8 and 3.9) and typing_extensions,
each with its licence.

### Releasing

Raise `VERSION`, add a section for it to `CHANGELOG.md`, and push a tag
`v<version>`. The release workflow (`.github/workflows/release.yml`) runs
the tests, builds the RPM, signs it with a build attestation and publishes
the release with that section as its notes.

### Testing

    python3 -m unittest discover -s tests   # the Python side
    tests/run-qml                           # the real QML on stand-in Silica, Qt 5 in a container

`rules.py` was checked against the app's C++ by fuzzing: thousands of random
characters (every class, species and background, both rules, multiclassing,
feats, styles, armor, magic items, masteries, sheets and bonuses) through a
small harness linked to the app's `libcharkeep_core.a`, with the same output
for each. `tests/fuzz/run` does it again after a change to the app's rules.

## Licence

MIT. See [LICENSE](LICENSE).
