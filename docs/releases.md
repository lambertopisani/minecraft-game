# Giving a new version to the family

1. Raise `BUILD` in `game/net/updates.gd` by one. (`NetProtocol.VERSION` only when a message between PCs changed.)
2. If something is saved in another way than before, add the folder of a game of the last version to `game/tests/old_data`, with a test that opens it.
3. When all tests are green, make the installer:

   ```
   python tools/make_installer.py --key <secret key> --out <folder of all installers>
   ```

   It needs Godot 4.8 with the export templates, `makensis` (`apt install nsis`, or [NSIS](https://nsis.sourceforge.io/) on Windows) and `openssl`.
   It stops if the version is not newer than those in the folder, or if the key does not fit `PUBLIC_KEY`.
   Next to the installer it leaves a `.zip` with the installer and `Credits and licenses.txt`. **Give friends the zip**, never the `.exe` alone:
   the licences of Godot and its parts ask for their text in every copy. The checksum it prints goes into the install manual for friends.
4. If something in `nas/` changed, give the files to the grown-up as well, see [nas/README.md](../nas/README.md). PCs and NAS do not have to change on the same day.
5. Run it on one PC. The others get it from there (see the README).

## The secret key

Whoever has it can make installers that the PCs of the family run without asking. So it is never in the repository, in a log, in a chat or on GitHub, and the tests make keys of their own.
Keep a copy in a safe place, such as a password manager.

If it is **lost**: make a new one, put its public half in `PUBLIC_KEY`, and install that version by hand once on every PC.
If somebody else **has** it: do the same, at once.

```
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out key.pem
openssl pkey -in key.pem -pubout
```
