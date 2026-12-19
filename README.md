# SailSheet

Omasheet at the table, on a Sailfish OS phone: a D&D 5e character's hit
points, rolls for every number on the sheet, attacks, resources, hit dice,
rests, death saves and a dice tray; spells and slots (and spells of one's
own), conditions, features, equipment (armor, weapons, magic items and
attunement, gear), bonuses, feats, proficiencies, traits and resources of
one's own, guns and weapon mastery; a rules reference; a party page with initiative, monsters
and their stat blocks, concentration and group rolls; a session log; a
character builder (species, background, ability scores, skills, fighting
style, equipment and spells, for the 2014 or 2024 rules); XP and level-ups
with the Omasheet app's steps (class or a new one, hit points, ability
increase or feat, subclass, weapon mastery, spells), written to the sheet;
syncing with Omasheet on the computer over Wi-Fi; sharing a character as an
`.omasheet` file; choosing a portrait or full picture from the gallery or
the camera, and the round token's crop; a picture prompt for any image
generator; a printable character card and spell cards (PDFs written by
`python/cards.py`, measured with `python/helvetica.json` from
`bin/font-widths`); hiding a sheet's features; the class guide; and the
app's sample characters to try it out with; a printable sheet for a character without one (the
official 5e sheet, filled in), and changes written back onto a sheet;
putting a backup of the list back; and the phone at the table: the screen
kept on, shake to roll, and a buzz on rolls (each a switch in Options).

Characters come from a character sheet PDF (D&D Beyond's export, or any
fillable 5e sheet), read by the [Omasheet](https://github.com/merzeria/omasheet)
app's own `sheet.py`, or from the Omasheet desktop app: share one there
(Ctrl+E, or ☰ → Share this character). Put the file in Downloads or
Documents on the phone, then pull down in SailSheet → Add character. Or make
one on the phone: pull down → New character. They're kept in
`~/Documents/Omasheet`, the same folder and file format as on a computer.

## Permissions

Sailfish OS asks you to allow these when SailSheet first starts. What each
is for:

- **Documents:** the characters live in `Documents/Omasheet`, and printable
  sheets and cards are saved there.
- **Downloads:** to add a character sheet PDF or a shared `.omasheet` file
  you put in Downloads.
- **Pictures:** to use a photo from your gallery or camera as a portrait.
- **Media indexing:** the gallery picker needs it to list your photos;
  without it, it opens blank.
- **Internet:** to look up spells, monsters and magic items (Open5e and the
  D&D wikis), and to sync with Omasheet on your computer over Wi-Fi. Nothing
  about you is sent anywhere.
- **Sensors:** for shake to roll on the dice tray.

Keeping the screen on and the buzz on rolls need no permission. Those two
and shake to roll can each be switched off in Options.

## Building

SailSheet is QML and Python (through PyOtherSide), with nothing to compile,
so one noarch RPM fits every Sailfish phone:

    bin/build-rpm          # RPMS/harbour-sailsheet-<version>-1.noarch.rpm

Copy the RPM to the phone and open it in the file manager to install (allow
untrusted software in Settings → Untrusted software first).

The rules (dice, resources, rests, characters) are the Omasheet bar plugin's,
and `python/sheet.py` and `python/rules.json` are the Omasheet app's, all
copied with `bin/sync`, which also checks the JavaScript stays ES5 for Qt 5.6.
`python/rules.py` is the app's rules engine (`Character::derive`, the numbers a
character comes to, and the builder) ported to Python, so a character made
or levelled up on the phone has the app's numbers at once. `python/vendor` holds pypdf
(7.2 for Python 3.10 and later, 5.9 for 3.8 and 3.9) and typing_extensions,
each with its licence.

## Testing

    python3 -m unittest discover -s tests   # the Python side
    tests/run-qml                           # the real QML on stand-in Silica, Qt 5 in a container

`rules.py` was checked against the app's C++ by fuzzing: thousands of random
characters (every class, species and background, both rules, multiclassing,
feats, styles, armor, magic items, masteries, sheets and bonuses) through a
small harness linked to the app's `libomasheet_core.a`, with the same output
for each. `tests/fuzz/run` does it again, after a change to the app's rules.
