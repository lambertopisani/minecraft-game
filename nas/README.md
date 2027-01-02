# The phone page

What each child played today, on your phone. A small program on something that is always on, such as a Synology NAS, collects it.

```
each PC ---- minutes, every 5 seconds while the game is open ----> NAS ----> page on your phone
```

**Why a NAS:** the PCs of the children are often off. The NAS remembers the last thing each of them said, so the page also works then.
If the NAS is off, the page is gone for a while, and the game goes on as always.

**Example:** "Anna, playing now, 25 of 45 min. Leo, game closed since 17:10, 10 of 30 min."

The page only shows. To change something, use the pages for grown-ups in the game.

## Set it up once (Synology, about 10 minutes)

You need the package **Container Manager**, and the game in version 5 or later.

1. **Give the NAS a fixed address.** In the settings of your router, reserve the address that the NAS has now (often called "DHCP reservation"). You see the
   address in **Control Panel > Network > Network Interface**, for example `192.168.1.20`.
   *Why: phones and PCs look for this address. If it changes, they do not find the page.*
2. **Copy the program.** In **File Station**, open the shared folder `docker`, make a folder `block-island` in it, and upload these files there:
   `block_island.py`, `page.html`, `icon.png`, `manifest.json` and `docker-compose.yml`.
3. **Start it.** In **Container Manager > Project > Create**, type the name `block-island`, and as path choose the folder `docker/block-island`. Use the
   `docker-compose.yml` that is there. Click through to the end without a web portal. The first start fetches Python from the internet, which takes a minute.
4. **Open the page** on a phone in your home Wi-Fi: `http://192.168.1.20:24685`, with the address of your NAS. It shows an address and a code.
5. **Link the game.** On one PC: **Grown-ups > Phone page**, the PIN, then that address and that code.
6. **Put it on the home screen.** In the browser of the phone: menu, **Add to Home screen**. The second phone only needs steps 4 and 6.

The linked PCs get the address from the first one as soon as the game is open on both. A PC that you never linked with the others needs a code of its own:
**Link another PC** at the bottom of the page.

| It does not work | Try this |
| --- | --- |
| The page does not open | Is the project running in Container Manager? Is the phone on the home Wi-Fi, not on mobile data or a guest network? If the firewall of the NAS is on, allow port 24685 for your home network. |
| The project does not start | Look at its log. If port 24685 is taken, change the **first** of the two numbers in `docker-compose.yml`, for example `"24690:24685"`. The address then ends in `:24690`. |
| A child is missing | The PC of that child needs version 5, and has to meet a linked PC once. **Grown-ups > Phone page** there says whether it works. |

## Update it

Replace the files in `docker/block-island` and restart the project in Container Manager. If `docker-compose.yml` changed too, stop the project and build it again.
The minutes and the link stay: they are in `block-island-data`, which Docker keeps apart. Only removing that volume deletes them.

The program understands reports from older and newer versions of the game, so PCs and NAS do not have to change on the same day.

## What is safe, and what is not

- **Only at home.** Nothing is sent to the internet. Do not forward port 24685 in your router.
- **Everybody in your Wi-Fi can look.** The page shows names and minutes and has no PIN. It cannot change anything.
- **Nobody can invent minutes without the key.** Each report is signed with a key that a PC gets once, for the code. But the page shows a code to everybody at home who asks.
- **Not encrypted.** Who is able to listen to your Wi-Fi could read names and minutes, and the key while a PC is being linked.
- The key and the minutes are not in a shared folder, so they cannot be opened from a PC.

## For who changes it

`python3 nas/test_block_island.py` tests the program, and `python3 tools/phone_test.py path/to/godot` tests it together with the game.
`game/net/phone_link.gd` is the other end. How it all fits: [docs/architecture.md](../docs/architecture.md#the-phone-page).
