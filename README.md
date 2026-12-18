# SailSheet

Omasheet at the table, on a Sailfish OS phone: a D&D 5e character's hit
points, rolls for every number on the sheet, attacks, resources, hit dice,
rests, death saves and a dice tray.

Characters come from the [Omasheet](https://github.com/merzeria/omasheet)
desktop app. Share one there (Ctrl+E, or ☰ → Share this character), copy the
`.omasheet` file into Downloads or Documents on the phone, then pull down in
SailSheet → Import character. They're kept in `~/Documents/Omasheet`, the
same folder and file format as on a computer.

## Building

SailSheet is QML and Python (through PyOtherSide), with nothing to compile,
so one noarch RPM fits every Sailfish phone:

    bin/build-rpm          # RPMS/harbour-sailsheet-<version>-1.noarch.rpm

Copy the RPM to the phone and open it in the file manager to install (allow
untrusted software in Settings → Untrusted software first).

The rules (dice, resources, rests, characters) are the Omasheet bar plugin's,
copied with `bin/sync-js`, which also checks they stay ES5 for Qt 5.6.

## Testing

    python3 -m unittest discover -s tests   # the Python side
    tests/run-qml                           # the real QML on stand-in Silica, Qt 5 in a container
