# Poleward for iPhone

Poleward blocks what sets you back: pornography, gambling and distracting apps. Once protection is active, only the password opens it again, and that password is meant to be kept by a person you trust.

## What it does

- **Pornography:** a bundled list of more than 130,000 known domains is blocked in Safari.
- **Casino:** online casinos, sports betting and poker are blocked in Safari, by list and by words in the address.
- **Word filter:** search terms and suspicious words in addresses are caught; websites you add yourself live here too.
- **Screen Time:** with Screen Time access, Apple's filter for adult websites also applies in other browsers and in apps, selected apps are blocked, and apps cannot be deleted while Poleward is blocking.
- **Password:** pausing, unlocking and removing blocks need the password. It is stored as a salted PBKDF2 value in the local keychain. Without the old password a reset takes 7 days.
- **Ultimate Lock:** replaces the password with a random code nobody knows. The only way back is the 7-day reset.
- **Languages:** English by default, German can be chosen in the app.

## Limits

Screen Time access and the Safari extensions can be switched off in the iOS settings on your own iPhone. Poleward notices this the next time it is opened and records it in the log, but cannot prevent it. Unknown websites can get through: no list is complete.

## Privacy

Poleward has no account, no tracking and no server. Settings, blocks and the log stay on the device. About once a week the app fetches the public blocklist from GitHub; nothing personal is sent.

## Building

There is no Mac involved: GitHub Actions builds and tests the app.

- `CI` runs the Python data checks, the Swift tests and an unsigned simulator build on every push.
- `TestFlight` builds, signs and uploads to App Store Connect. It is started by hand and needs the repository secrets.
- `Bildschirmfotos` renders screenshots in the simulator. It is started by hand.

After changing Swift files or data:

```
python tools/prepare_data.py --project .
python tools/make_xcode_project.py
python -m pytest -q Tests/test_pipeline.py
```

## A note on names

The project started under the working title "Omen". The bundle identifier, the Xcode project and many names in the code still carry it. The product is called Poleward everywhere a user can see it.

## Third-party data

- **HaGeZi DNS blocklists** (NSFW and gambling lists), published under GPL-3.0: https://github.com/hagezi/dns-blocklists
- **Public Suffix List**, published under MPL-2.0: https://publicsuffix.org

Details, revisions and checksums: [docs/QUELLEN.md](docs/QUELLEN.md) (German).

## More

[Technical notes](docs/TECHNIK.md) · [iPhone test plan](docs/IPHONE-TESTPLAN.md) · [Sources and licences](docs/QUELLEN.md) · Website: https://umar-nazeer.github.io/poleward/
