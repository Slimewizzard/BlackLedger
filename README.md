A flagging addon for WoW Forever that lets you keep a list of player characters and alerts you when one of them joins your party or raid, invites you or whispers you, along with a note explaining why they were added.

# Black Ledger

**What it is**
Black Ledger is a notebook for the players you want to remember for the wrong reasons: the scammer who never paid, the ninja looter, the griefer. You write them down once, and the addon reminds you next time you meet them.
It only reminds. It never blocks, kicks, declines invites or hides anything. What you do is up to you.

## How it reminds you

- **Tooltip:** hover or target someone in your ledger and you see your note

<img width="449" height="224" alt="Tooltip showing a Black Ledger note" src="https://github.com/user-attachments/assets/d6b306f1-6957-4789-8188-81ea8315e346" />

- **Pop-up** when they join your group or invite you, with a warning sound

<img width="485" height="157" alt="Pop-up card for a flagged player" src="https://github.com/user-attachments/assets/3ac5d14f-2e55-4299-911a-a15e17d2572e" />

- **Whispers** from them get a small `[Black Ledger: AVOID]` tag. The message still shows.
- **Optional:** put a skull marker on them when they join (off by default)

## Install

1. Click **Code > Download ZIP** on this page.
2. Extract it into `World of Warcraft\_forever_\Interface\AddOns\`
3. Rename the folder from `BlackLedger-main` to `BlackLedger`. The file `BlackLedger.toc` should sit directly inside `AddOns\BlackLedger\`.
4. Start the game and make sure Black Ledger is ticked in the AddOns list.

To update, do the same again and replace the old folder. Your lists are kept, they live in your SavedVariables, not in the addon folder.

Open Black Ledger with the **skull button** on the minimap (left-click opens, right-click opens settings, drag to move it), the addon button next to the minimap, or `/blackledger`.

## Your ledger

Right-click a player → *Flag with Black Ledger*, pick how serious it is and write a one-line reason. Optionally note **where** it happened; the **Here** button fills in your current zone. It's stored only on your own computer.

<img width="602" height="303" alt="The Flag a player dialog" src="https://github.com/user-attachments/assets/af3e2e30-0229-42bc-b177-8e0b1ea15421" />

<img width="948" height="693" alt="The Black Ledger main window" src="https://github.com/user-attachments/assets/326c025d-422a-41aa-802b-242ca2fe402b" />

- **Severity:** WATCH (be careful, yellow) or AVOID (don't group, red)
- **Categories:** scam, grief, ninja, toxic, other
- **Reason:** one line, up to 120 characters. It shows in tooltips and alerts.

Every entry needs first name + surname, since first names alone aren't unique on Forever.

You can also target a player and type `/blackledger flag`, or use **Flag player…** in the window. To change or remove a flag, select it on the **My list** tab.

## The master list

Besides your own list there is a shared **master list**, kept by the guild's curator. You import it; you can't edit it, so it always matches what the curator published.

**Getting it:** on the **Master list** tab press **Get latest list…**, then:
1. Copy the link (Ctrl+C) and open it in your browser.
2. Select the whole page and copy it (Ctrl+A, Ctrl+C).
3. Press **Open Import**, paste (Ctrl+V), press **Check** to see what changes, then **Import**.

**Staying up to date:** when someone in your guild or group has a newer master list than you, you get a message in chat. Click **[Get the new list]** in it and do the same steps.

The master list lives here: https://github.com/Slimewizzard/BlackLedger-MasterList

### Your curator: updates without the browser

You can pick **one** player in your guild as your curator, usually whoever keeps the master list. When your curator has a newer list, Black Ledger fetches it from them in game and asks:

> Your curator **Isharith Nightwalker** has a new master list: v7, +2 new, -1 removed. Import it?
> **Import** / **Review** / **Not now**

**Review** opens Import / Export with the changes listed first. Nothing is ever imported without your click.

To set your curator, right-click them and choose **Set as my curator**, or type their name in **Settings > Curator** (or `/blackledger curator First Surname`). Setting a curator asks them for their list right away. To ask again later, press **Ask curator** on the Master list tab.

Some ground rules keep this safe:
- Lists only arrive over **guild** chat and only from **your own** curator. The game sets the sender, so nobody else can send you a list, and a list can't leave the guild.
- Players never pass a list on. It only ever comes straight from the curator, so it works while your curator is online. The rest of the time, use **Get latest list…**
- A curator's addon sends the list at most once every two minutes, however many people ask. Curators can switch sending off in **Settings > Curator**.

## Suggesting someone for the master list

Right-click the player and choose **Suggest for master list…** (or press **Save & suggest…** when you flag them).

- **When / where** starts with the date and place of your flag. Change it if needed, it goes into the master line.
- Write what happened, tick the chat lines from them you want as proof (Black Ledger remembers recent chat from players around you), use **Add my group** for witnesses and **Screenshot** for proof.
- Press **Create post**, copy it and paste it into your guild's suggestion channel on Discord, with your screenshots attached.

To ask for someone to be removed from the master list, right-click them and choose **Suggest removal…**

## Sharing your own list

`/blackledger export` selects your whole list, ready to copy and send. To add a list someone sent you: `/blackledger import`, paste, **Check**, then **Merge into my list**. Your own entries are kept unless you tick **Replace**.

## Commands

| Command | What it does |
|---|---|
| `/blackledger` | open the window |
| `/blackledger flag [First Surname]` | flag a player (or your target) |
| `/blackledger check First Surname` | is this player flagged? |
| `/blackledger scan` | list flagged players in your group |
| `/blackledger suggest [First Surname]` | suggest a player for the master list |
| `/blackledger remove First Surname` | remove from your list |
| `/blackledger add First Surname ; avoid ; scam ; reason` | quick flag without the window |
| `/blackledger snap` | take a screenshot for a suggestion |
| `/blackledger import` / `export` | open Import / Export |
| `/blackledger settings` | open settings |
| `/blackledger status` | which master list version you have |
| `/blackledger curator [First Surname \| clear]` | show, set or clear your curator |
| `/blackledger help` | all commands |

## Settings

- **Alerts:** alert for WATCH and AVOID or AVOID only, mute whole categories, how long the pop-up stays, move it, test it.
- **Interface:** tooltip lines, minimap button, auto-skull.
- **Recording:** which chat is remembered for suggestion proof. Forgotten on logout unless you choose to keep it for 24 hours. Public channels are off by default.
- **Lists & data:** export, clear or delete your lists.
- **Curator:** pick your curator, and as a curator, whether your addon sends your list to guild members.

## Privacy

Everything Black Ledger keeps is stored on your own computer, in `WTF\Account\...\SavedVariables\BlackLedger.lua`. Your flags, suggestions and recorded chat are never sent anywhere. What is shared with your guild or group: which master list version you have, and, if guild members chose you as their curator, the master list you imported.

## For curators: the list format

The master list is a plain text file:

```
#BLACKLEDGER-MASTER2 v5 2026-12-11
# Name ; severity ; category ; added by ; date ; location ; reason
Some Player ; avoid ; ninja ; Your Name ; 2026-11-29 ; Stratholme ; Ninjaed a BoE and left the group
```

- The header holds the format (`MASTER2`), the **version** and the date. **Bump the version on every change**, that is what tells everyone a new list is out.
- Fields are separated by `;`. The location may be empty (`2026-11-29 ;  ; reason`). The reason comes last and may itself contain `;`.
- Lines starting with `#` are comments.
- Suggestion posts end with a ready-made **Master line** you can paste straight into the file.

**Older lists:** lists in the old format (`#BLACKLEDGER-MASTER`, without location) still import. To convert one, import it, then press **Export master** in Import / Export: you get the list in the current format as the next version, ready to replace the file. Black Ledger 0.2.0 and older can't read the new format, so make sure your guild has updated before you publish one.
