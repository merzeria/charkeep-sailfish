# SailSheet

Omasheet at the table, on a Sailfish OS phone: a D&D 5e character's hit
points, rolls for every number on the sheet, attacks, resources, hit dice,
rests, death saves and a dice tray; spells and slots, conditions, features,
equipment, guns and weapon mastery; a party page with initiative and
monsters; a session log; XP and level-ups with the Omasheet app's
steps (class or a new one, hit points, ability increase or feat, subclass,
weapon mastery, spells), written to the sheet; and syncing with Omasheet on
the computer over Wi-Fi.

Characters come from a character sheet PDF (D&D Beyond's export, or any
fillable 5e sheet), read by the [Omasheet](https://github.com/merzeria/omasheet)
app's own `sheet.py`, or from the Omasheet desktop app: share one there
(Ctrl+E, or ☰ → Share this character). Put the file in Downloads or
Documents on the phone, then pull down in SailSheet → Add character. They're
kept in `~/Documents/Omasheet`, the same folder and file format as on a
computer.

## Building

SailSheet is QML and Python (through PyOtherSide), with nothing to compile,
so one noarch RPM fits every Sailfish phone:

    bin/build-rpm          # RPMS/harbour-sailsheet-<version>-1.noarch.rpm

Copy the RPM to the phone and open it in the file manager to install (allow
untrusted software in Settings → Untrusted software first).

The rules (dice, resources, rests, characters) are the Omasheet bar plugin's,
and `python/sheet.py` is the Omasheet app's, all copied with `bin/sync`, which
also checks the JavaScript stays ES5 for Qt 5.6. `python/vendor` holds pypdf
(7.2 for Python 3.10 and later, 5.9 for 3.8 and 3.9) and typing_extensions,
each with its licence.

## Testing

    python3 -m unittest discover -s tests   # the Python side
    tests/run-qml                           # the real QML on stand-in Silica, Qt 5 in a container
