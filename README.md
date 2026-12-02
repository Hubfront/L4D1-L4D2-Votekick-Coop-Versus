# [L4D1 & L4D2] Votekick (Co-op & Versus)

## Description

This plugin replaces the official L4D black-screen kick vote with a translucent SourceMod menu. It is a maintained fork of the discontinued plugin *"[L4D1 & L4D2] Votekick – no black screen (Coop & Versus)"* by Dragokas.

My motivation for the fork is mainly: fixing bugs, closing exploits, and continuing support. Added functionalities are often associated with a new major version.

## Features

- **Opposing Team Information Control (Versus):** Control how much information the opposing team receives about a kick vote via `sm_votekick_otherteam_info_level` (`0` = Everything, `1` = Little, `2` = Somewhat more).
- **Anonymous Initiator Option:** Optionally hide the name of the player who initiated the kick vote across all game modes (`sm_votekick_initiator_anonymous`).
- **Full Co-op & Versus Support (L4D1 & L4D2):** Supports standard Co-op, Versus, Team Versus, Scavenge, Realism Versus (`mutation12`), and competitive community mutations.
- **Exploit Protection:**
  - Blocks the official L4D1 disconnect exploit where leaving shortly before a vote finishes bypasses the kick/ban.
  - Blocks cross-team votekicks in Versus (including direct `callvote Kick <userid>` console attempts) and restricts Versus vote initiation to active teams (Survivors / Infected).
  - Kicks unauthenticated / offline-SteamID bypass attempts on connect.
- **Fast Voting:** Both the vote initiator's *Yes* vote and an active target's *No* counter-vote are cast automatically (matching official L4D behavior). Inactive/AFK targets must vote manually; dead teammates always cast an automatic counter-vote.
- **Simple File-Based Temporary Bans:** Optionally exclude players for a configurable duration via `data/votekick_ban.txt` (`sm_votekick_use_banfile 1`). Excluded players receive `"STEAM UserID ... is banned"`.
- **Translucent Menu & Un-Kick:** Kick for 1 hour (adjustable) and un-kick suspended players from the same `!vk` menu (in Versus, only the logical team that kicked the player can un-kick them).
- **Selectable Kick Reasons (Translated):** Optional reason selection menu configured via `data/votekick_reason.txt`.
- **Comprehensive Logging:** Logs kick votes, un-kicks, vetoes, passes, denied attempts, SteamIDs, IPs, GeoIP country codes, and reasons to `logs/vote_kick.log`.
- **Deny List & Auto-Name-Changer Integration:** Block specific SteamIDs or nicknames (with `*` wildcards) from starting votes via `data/votekick_vote_block.txt`, with automatic merging of `newnames.txt` / `newnames.ini` from Exle's *Auto-Name-Changer*.

## Files & Data Formats

- **Log file:** `addons/sourcemod/logs/vote_kick.log`
- **Deny list:** `addons/sourcemod/data/votekick_vote_block.txt`
  - Players listed here cannot start votes, and anyone can start a vote against them regardless of `sm_votekick_accessflag`.
  - Supports Steam2 IDs (`STEAM_1:0:12345678`), exact nicknames, and `*` wildcard masks (e.g. `Player*`, `*Tag*`). Lines starting with `//` and blank lines are ignored.
- **Kick reasons:** `addons/sourcemod/data/votekick_reason.txt`
  - One translation phrase key per line. To add a custom reason, add the key to `data/votekick_reason.txt` and add matching translations to `translations/l4d_votekick.phrases.txt` (and optional language subfolders).
- **Temporary ban list (optional):** `addons/sourcemod/data/votekick_ban.txt` *(created automatically when `sm_votekick_use_banfile` is set to `1`)*
  - Format: `SteamID, Start (Unix timestamp or empty for current file time), Duration (minutes or d/h/m string such as 3d, 1d 12h, 1h 90m), Self note`
  - Timestamp helper file: `addons/sourcemod/data/votekick_ban_lastwrite.txt`

## Permissions & Rules

- By default, **everyone** can start a vote (`sm_votekick_accessflag ""`). To restrict vote initiation (e.g. to the `k` StartVote flag), set `sm_votekick_accessflag "k"`.
- By default, players with the `d` (Ban) admin flag (or an `sm_veto` command override in `admin_overrides.cfg`) can veto or force-pass an active vote.
- Admins cannot target root admins (`z`), non-admins cannot target admins, and players with lower admin immunity cannot target players with higher immunity.
- Everyone can start a vote against players listed in `data/votekick_vote_block.txt` regardless of `sm_votekick_accessflag`.
- In Versus modes, only active team members (Survivors / Infected) can initiate votes, and players cannot target members of the opposing team.

## Settings (ConVars)

Auto-generated config file: `cfg/sourcemod/sm_votekick.cfg`

| ConVar | Default | Description |
| :--- | :---: | :--- |
| `sm_votekick_delay` | `60` | Minimum delay (in sec.) allowed between votes |
| `sm_votekick_timeout` | `10` | How long (in sec.) the vote lasts |
| `sm_votekick_announcedelay` | `0.0` | Delay (in sec.) between announcement and vote menu appearing |
| `sm_votekick_kicktime` | `3600` | How long (in sec.) a kicked player remains blocked from rejoining |
| `sm_votekick_minplayers` | `1` | Minimum players present in game to allow starting a vote (Co-op) |
| `sm_votekick_minplayers_versus` | `1` | Minimum players present in team to allow starting a vote (Versus) |
| `sm_votekick_accessflag` | `""` | Admin flag required to start a vote (leave empty to allow everybody) |
| `sm_votekick_vetoflag` | `"d"` | Admin flag required to veto / force-pass a vote |
| `sm_votekick_log` | `1` | Enable logging to `logs/vote_kick.log`? (`1` = Yes, `0` = No) |
| `sm_votekick_show_kick_reason` | `0` | Allow selecting a kick reason? (`1` = Yes, `0` = No) |
| `sm_votekick_show_bots` | `0` | Allow vote-kicking Survivor bots? (`1` = Yes, `0` = No) |
| `sm_votekick_show_self` | `0` | Allow self-kick (for debugging)? (`1` = Yes, `0` = No) |
| `sm_votekick_show_vote_details` | `1` | Display detailed Yes / No / Unanswered vote counts? (`1` = Yes, `0` = No) |
| `sm_votekick_use_banfile` | `0` | Enable file-based temporary bans via `data/votekick_ban.txt`? (`1` = Yes, `0` = No) |
| `sm_votekick_use_banfile_log` | `1` | Log connection attempts by file-banned players? (`1` = Yes, `0` = No) |
| `sm_votekick_versus_inactive_time` | `45` | Time (in sec.) without input before a live Versus player is considered AFK and must vote manually |
| `sm_votekick_initiator_anonymous` | `1` | Keep the vote initiator anonymous? (`1` = Yes, `0` = No) |
| `sm_votekick_otherteam_info_level` | `1` | Information shown to the opposing team in Versus (`0` = Everything, `1` = Little, `2` = Somewhat more) |

## Commands

- `sm_vk` / `sm_votekick` *(and `sm_voteban` if not registered by another plugin)* – Open menu to select a player to kick or un-kick
- `sm_veto` – Veto the current vote (admin)
- `sm_votepass` / `sm_pass` – Force-pass the current vote (admin)

## Requirements

- SourceMod **1.10+**
- GeoIP extension *(included with SourceMod)*

## Supported Languages

- Chinese – Simplified (`chi`) & Traditional (`zho`)
- English (`en` – mandatory base file)
- French (`fr`)
- German (`de`)
- Japanese (`jp`)
- Polish (`pl`)
- Portuguese – Brazilian (`pt`) & European (`pt_p`)
- Russian (`ru`)
- Spanish (`es`)
- Turkish (`tr`)
- Ukrainian (`ua`)

## Installation

1. Compile `scripting/l4d_votekick.sp` (or copy `l4d_votekick.smx`) to `addons/sourcemod/plugins/`.
2. Copy `translations/l4d_votekick.phrases.txt` (mandatory) and any desired language subfolders (`chi`, `de`, `es`, `fr`, `jp`, `pl`, `pt`, `pt_p`, `ru`, `tr`, `ua`, `zho`) to `addons/sourcemod/translations/`.
3. Copy `data/votekick_reason.txt` and `data/votekick_vote_block.txt` to `addons/sourcemod/data/`.
4. *(Optional)* To use temporary file bans, set `sm_votekick_use_banfile "1"` in `cfg/sourcemod/sm_votekick.cfg`. `data/votekick_ban.txt` and `data/votekick_ban_lastwrite.txt` will be created automatically.

## Credits

- **D1maxa** – For the initial plugin
- **Dragokas** – Much thanks for his outstanding and inspiring work on *"[L4D] Votekick (no black screen)"* on which this fork is based
- **alliedfront** – Versus support, temporary banfile system, auto-voting, anonymity & opposing-team info controls

## References

- AlliedModders Thread: https://forums.alliedmods.net/showthread.php?t=349341
- GitHub Repository: https://github.com/Hubfront/L4D1-L4D2-Votekick-Coop-Versus
