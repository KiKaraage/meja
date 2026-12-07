# Legacy keyring fixture

`login.keyring` is a gnome-keyring v0 login keyring. The pam scenario copies it into the throwaway user's `~/.local/share/keyrings` and checks that oo7 migrates it to a v1 keyring and reads the item.

- Password: `mejat3st` (the test password, not a real secret).
- Item: label `Meja migrate test`, attribute `meja.migrate.test=1`, value `migrated-legacy-value`.
- Format: gnome-keyring v0, 306 bytes, built once with `gnome-keyring-daemon --unlock` and `secret-tool`. gnome-keyring is not in the Meja image, so the fixture is committed rather than generated at test time.

The fixture holds no real secret and no personal data. Do not reuse the password anywhere. The scenario copies the file, so the fixture itself is never modified.
