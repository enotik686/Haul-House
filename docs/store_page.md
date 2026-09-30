# Steam store page (Phase 16 draft, the owner edits)

## Short description (EN, <= 300 chars)
Haunted house removals, 1-4 friends. Carry sofas, pianos and cursed dolls down
the stairs before dawn, together and in step. Every bump, drop and scream is
noise, and noise wakes whatever lives in the house. Proximity voice, clumsy
physics, clips made by the game itself.

## Короткое описание (RU)
Переезд из дома с привидениями, 1-4 друга. Вынесите диваны, рояли и
проклятых кукол до рассвета, вместе и в ногу. Каждый удар, падение и крик -
это шум, а шум будит того, кто живёт в доме. Голос по близости, неуклюжая
физика, клипы игра делает сама.

## About (EN)
- **Carry together:** a sofa has two ends. Walk in step, tilt it up the stairs,
  do not let your end drop.
- **Keep it quiet:** a noise meter for the whole house. Loud = something wakes.
- **Six monsters with tricks:** a blind Shadow that hears every step, a Fiddler
  whose tune pulls you in, a Mistress who moves only when unseen, a Mimic that
  looks like a cabinet, a Maid who puts everything back, a Ghost child who
  steals your tools.
- **Proximity voice:** whisper in the same room, the walls muffle you, the
  monsters hear you scream. Walkie-talkies for the brave.
- **Your company:** rent every week, a van, gear with a price in noise or speed,
  client orders and reviews, 1950s outfits.
- **Clips:** one key saves the last 30 s as a video, vertical for TikTok too.
- **Solo with Bob**, a bot mover who tries his best.

## Tags
Co-op, Online Co-Op, Horror, Comedy, Physics, Proximity Voice Chat, Cartoon,
Funny, Multiplayer, Local Co-Op.

## Screenshots (5+, from a windowed run, 1920x1080)
1. The pastel house cut open at night, crew with a sofa on the stairs.
2. A piano falling, the "REPLAY" banner with the culprit's name.
3. Glowing eyes in a dark room, the noise needle in the red.
4. The garage: van, gear, outfits, the review wall.
5. Dawn: the van drives off with the loot, the crew photo.

## Demo (Phase 16)
- Export preset "Windows Demo" (feature `demo`, or `--demo` on the command line):
  only the family house, no random or daily addresses, a Wishlist button in the
  menu (`SteamService.open_store_page`, project setting
  `haul_house/steam/full_app_id`). Saves are shared with the full game.
- The demo needs its own Steam app id (Steamworks: Demo), set in its build.
- Price $5-8, Next Fest and the wishlist push: owner decisions.
