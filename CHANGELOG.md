# Changes

## 2.0.0

SailSheet is now **Character Keeper for Sailfish OS**, with the same name as Character Keeper on the computer (Omasheet before).

- **A new name.** The app is Character Keeper, its package is `harbour-charkeep`, and it installs as a new app beside SailSheet, which can be removed.
- **Characters are kept in `Documents/CharKeep`**, where Character Keeper on the computer keeps them, so the two share characters again.
- **Shared characters are `.charkeep` files**, the same as Character Keeper on the computer makes and opens.
- Sync with the computer works as before, with Character Keeper 3.0.0 or later there.

## 1.2.0

- **Reroll ability scores.** Roll 4d6 can be rolled up to three times. Each roll replaces the one before for good, so there's no going back to an earlier set. A moment to change your mind comes before each reroll.
- **Your own rolls.** A fourth way to set ability scores, for scores rolled with physical dice: type each one in (3 to 18), or set it with − and +.
- **Moving rolled scores works with ties.** With two equal scores, − and + could do nothing; they now give a score the next higher or lower number, past any equal to it.

## 1.1.0

- **The cover follows the fight.** While a fight is on, the cover on the home screen shows the round, whose turn it is with their hit points, and who's next. Its ▶ action passes the turn without opening the app.
- **The cover shows the character's token** above their name and hit points when there's no fight.

## 1.0.1

Packages are now built and signed by SailSheet's release workflow on GitHub. Nothing else has changed.

In [Harpoon](https://github.com/JuhaniLehtimaeki/Harpoon), you can make SailSheet's updates install only if they were built there: set **Check build provenance** to "Refuse unless verified", the workflow to `release.yml` and the refs to `refs/tags/.*`.

## 1.0.0

The first release of SailSheet, a D&D 5e character sheet for Sailfish OS phones, and a companion to [Omasheet](https://github.com/merzeria/omasheet) on the computer.

- **At the table:** hit points, conditions, death saves, concentration, rolls for everything on the sheet, a dice tray, spells and slots, resources and rests, equipment, weapon mastery and guns, and a rules reference.
- **The party and the fight:** initiative order, monsters from Open5e with their stat blocks and attacks, group rolls.
- **Building and levelling up:** a character builder for the 2014 or 2024 rules, and level-ups step by step, multiclassing included.
- **Pictures and printing:** a portrait and full picture with a round token, a picture prompt, and printable character and spell cards.
- **Keeping track:** a session log, backups, and sharing a character as one file.
- **The phone at the table:** the screen stays on, shake to roll, and a buzz on rolls.
- **Sync with Omasheet** on your computer over Wi-Fi.

**Installing:** tap the RPM below on the phone (Settings → Untrusted software must allow it). For updates, add `https://github.com/merzeria/sailsheet` in [Harpoon](https://github.com/JuhaniLehtimaeki/Harpoon). The [README](https://github.com/merzeria/sailsheet#permissions) explains what each permission is for.
