# [L4D1 & L4D2] Votekick (Co-op & Versus) – v6.2

## Description

This plugin replaces the official L4D black-screen kick vote with a translucent SourceMod menu and provides an integrated multi-step **Admin Kick & Temporary Ban** menu (`sm_ak`). It is a maintained fork of the discontinued plugin *"[L4D1 & L4D2] Votekick – no black screen (Coop & Versus)"* by Dragokas.

My motivation for the fork is mainly: fixing bugs, closing exploits, and continuing support. Added functionalities are often associated with a new major version.

## Features

- **Direct Admin Kick & Temporary Ban Menu (`sm_ak` / `!ak` / `!sm_ak` – *New in v6.0*):**
  - All connected human players **regardless of game mode or team** (Survivors, Infected, Spectators) are selectable for admin kick (gated by `sm_votekick_vetoflag`, default: `d` = Ban). Below active players and regular votekicks, admin-kicked/banned players are listed sorted by kick time (most recent first) to remove their ban.
  - Optional reason selection menu loaded from `data/votekick_admin_kick_reason.txt` (`Team switch`, `AFK`, `Team killing`, `Griefing`, `Bad language`; falls back to `data/votekick_reason.txt` if missing), controlled via `sm_votekick_show_admin_kick_reason`.
  - Optional user-configurable ban duration menu loaded from `data/votekick_admin_ban_duration.txt` (default entries: `sm_votekick_kicktime`, `1d`, `7d`, `30d`, `90d`; supports `d`/`h`/`m` strings analogous to `votekick_ban.txt`, plain minutes, and `sm_votekick_kicktime`; invalid entries are ignored automatically). If the file contains only one entry or is missing/empty, the duration selection menu is skipped and that single duration or `sm_votekick_kicktime` is applied directly.
  - If `sm_votekick_use_banfile` is enabled (`1`, default), the temporary ban is automatically saved to the file `data/votekick_ban.txt`; otherwise, it remains only in the system memory and is lost when the plugin is reloaded.
  - Configurable admin anonymity via `sm_votekick_admin_anonymous` (default: `1`, matching v6.1): announces kicks/unbans as console (`"was kicked by console"`, `"Kicked by console"`, `"ban removed by console"`) or, when set to `0` (matching v6.0), displays the admin's name (`"was kicked by admin <Name>"`, `"Kicked by Admin"`, `"ban removed by admin <Name>"`). Unbans of bans older than `sm_votekick_kicktime` only show a green confirmation message to the unbanning admin, while `logs/vote_kick.log` always records the executing admin.
  - Protects admin bans from being lifted by regular players in `!vk`, while allowing admins (via `sm_votekick_vetoflag`) to lift active kicks and bans in `!ak`.
- **Opposing Team Information Control (Versus):** Control how much information the opposing team receives about a kick vote via `sm_votekick_otherteam_info_level` (`0` = Everything, `1` = Little, `2` = Somewhat more).
- **Anonymous Initiator Option:** Optionally hide the name of the player who initiated a player kick vote across all game modes (`sm_votekick_initiator_anonymous`).
- **Full Co-op & Versus Support (L4D1 & L4D2):** Supports standard Co-op, Versus, Team Versus, Scavenge, Realism Versus (`mutation12`), and competitive community mutations.
- **Exploit Protection:**
  - Blocks the official L4D1 disconnect exploit where leaving shortly before a vote finishes bypasses the kick/ban (also protected during multi-step `!ak` admin menus).
  - Blocks cross-team votekicks in Versus (including direct `callvote Kick <userid>` console attempts) and restricts Versus vote initiation to active teams (Survivors / Infected).
  - Kicks unauthenticated / offline-SteamID bypass attempts on connect.
- **Fast Voting:** Both the vote initiator's *Yes* vote and an active target's *No* counter-vote are cast automatically (matching official L4D behavior). Inactive/AFK targets must vote manually; dead teammates always cast an automatic counter-vote.
- **Simple File-Based Temporary Bans:** Exclude players for a configurable duration via `data/votekick_ban.txt` (`sm_votekick_use_banfile`, enabled by default). Excluded players receive `"STEAM UserID ... is banned"`.
- **Translucent Menu & Un-Kick:** Kick for 1 hour (adjustable) and un-kick suspended players from the same `!vk` menu (in Versus, only the logical team that kicked the player can un-kick them).
- **Selectable Kick Reasons (Translated):** Optional reason selection menus configured via `data/votekick_reason.txt` (player votes) and `data/votekick_admin_kick_reason.txt` (admin kicks).
- **Comprehensive Logging:** Logs player votes, admin kicks, un-kicks, vetoes, passes, denied attempts, SteamIDs, IPs, GeoIP country codes, durations, and reasons to `logs/vote_kick.log`.
- **Deny List & Auto-Name-Changer Integration:** Block specific SteamIDs or nicknames (with `*` wildcards) from starting votes via `data/votekick_vote_block.txt`, with automatic merging of `newnames.txt` / `newnames.ini` from Exle's *Auto-Name-Changer*.

## Files & Data Formats

- **Log file:** `addons/sourcemod/logs/vote_kick.log`
- **Deny list:** `addons/sourcemod/data/votekick_vote_block.txt`
  - Players listed here cannot start votes, and anyone can start a vote against them regardless of `sm_votekick_accessflag`.
  - Supports Steam2 IDs (`STEAM_1:0:12345678`), exact nicknames, and `*` wildcard masks (e.g. `Player*`, `*Tag*`). Lines starting with `//` and blank lines are ignored.
- **Vote kick reasons:** `addons/sourcemod/data/votekick_reason.txt`
  - One translation phrase key per line for player votekicks (`sm_votekick_show_kick_reason 1`).
- **Admin kick reasons (optional):** `addons/sourcemod/data/votekick_admin_kick_reason.txt` *(falls back to `data/votekick_reason.txt` if omitted; entries must have matching translations in `l4d_votekick.phrases.txt`)*
  - One translation phrase key per line for `sm_ak` admin kicks (`sm_votekick_show_admin_kick_reason 1`). Default entries: `Team switch`, `AFK`, `Team killing`, `Griefing`, `Bad language`.
- **Admin ban durations (optional):** `addons/sourcemod/data/votekick_admin_ban_duration.txt` *(invalid entries are ignored automatically; if omitted/empty, `sm_votekick_kicktime` is used without a duration menu)*
  - One ban duration per line for `sm_ak` using the same duration syntax as `votekick_ban.txt` (defaults: `sm_votekick_kicktime`, `1d`, `7d`, `30d`, `90d`; supports `d`/`h`/`m` strings such as `1d 12h` or `2h 30m`, plain minutes like `60`, and `sm_votekick_kicktime`). Duplicate resolved durations are skipped automatically; if only a single entry remains, the duration selection menu is skipped.
- **Temporary ban list (optional):** `addons/sourcemod/data/votekick_ban.txt` *(created automatically when `sm_votekick_use_banfile` is set to `1`, enabled by default)*
  - Format: `SteamID, Start (Unix timestamp or empty for current file time), Duration (minutes or d/h/m string such as 3d, 1d 12h, 1h 90m), Self note`
  - Timestamp helper file: `addons/sourcemod/data/votekick_ban_lastwrite.txt`

## Permissions & Rules

- By default, **everyone** can start a player votekick (`sm_votekick_accessflag ""`). To restrict vote initiation (e.g. to the `k` StartVote flag), set `sm_votekick_accessflag "k"`.
- By default, players with the `d` (Ban) admin flag (configurable via `sm_votekick_vetoflag`, or via `sm_veto` / `sm_ak` overrides in `admin_overrides.cfg`) can veto or force-pass an active vote as well as directly kick/ban and unban players via `sm_ak`.
- Admins cannot target root admins (`z`), non-admins cannot target admins, and users with lower admin immunity cannot target users with higher immunity (applies to both `!vk` and `!ak`).
- Everyone can start a vote against players listed in `data/votekick_vote_block.txt` regardless of `sm_votekick_accessflag`.
- In Versus modes, player votekicks (`!vk`) can only be initiated by active team members (Survivors / Infected) against their own team or Spectators, whereas Admin Kicks (`!ak`) work across all teams and game modes.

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
| `sm_votekick_vetoflag` | `"d"` | Admin flag required to veto / force-pass a vote and to use `sm_ak` (admin kick/unban) |
| `sm_votekick_log` | `1` | Enable logging to `logs/vote_kick.log`? (`1` = Yes, `0` = No) |
| `sm_votekick_show_kick_reason` | `0` | Allow selecting a kick reason for player votes? (`1` = Yes, `0` = No) |
| `sm_votekick_show_admin_kick_reason` | `1` | Allow selecting a kick reason for admin kicks (`sm_ak`)? (`1` = Yes, `0` = No) |
| `sm_votekick_show_bots` | `0` | Allow vote-kicking Survivor bots? (`1` = Yes, `0` = No) |
| `sm_votekick_show_self` | `0` | Allow self-kick (for debugging)? (`1` = Yes, `0` = No) |
| `sm_votekick_show_vote_details` | `1` | Display detailed Yes / No / Unanswered vote counts? (`1` = Yes, `0` = No) |
| `sm_votekick_use_banfile` | `1` | Enable file-based temporary bans via `data/votekick_ban.txt`? (`1` = Yes, `0` = No) |
| `sm_votekick_use_banfile_log` | `1` | Log connection attempts by file-banned players? (`1` = Yes, `0` = No) |
| `sm_votekick_versus_inactive_time` | `45` | Time (in sec.) without input before a live Versus player is considered AFK and must vote manually |
| `sm_votekick_initiator_anonymous` | `1` | Keep the vote initiator anonymous in player votes? (`1` = Yes, `0` = No) |
| `sm_votekick_admin_anonymous` | `1` | Keep admin kick and unban messages anonymous (as console)? (`1` = Yes, `0` = No) |
| `sm_votekick_otherteam_info_level` | `1` | Information shown to the opposing team in Versus (`0` = Everything, `1` = Little, `2` = Somewhat more) |

## Commands

- `sm_vk` / `sm_votekick` *(and `sm_voteban` if not registered by another plugin)* – Open menu to select a player to vote-kick or un-kick
- `sm_ak` / `sm_adminkick` *(chat: `!ak` or `!sm_ak`)* – Open admin menu to directly kick/ban or unban a player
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

## Installation & Upgrade Notes

1. Compile `scripting/l4d_votekick.sp` (or copy `l4d_votekick.smx`) to `addons/sourcemod/plugins/`.
2. **Mandatory for v6.2:** Copy `translations/l4d_votekick.phrases.txt` and any desired language subfolders (`chi`, `de`, `es`, `fr`, `jp`, `pl`, `pt`, `pt_p`, `ru`, `tr`, `ua`, `zho`) to `addons/sourcemod/translations/`.
3. Copy `data/votekick_reason.txt`, `data/votekick_vote_block.txt`, and optionally `data/votekick_admin_kick_reason.txt` *(falls back to `data/votekick_reason.txt` if omitted)* and `data/votekick_admin_ban_duration.txt` *(falls back to `sm_votekick_kicktime` if omitted)* to `addons/sourcemod/data/`.
4. *(Optional)* Update an existing `cfg/sourcemod/sm_votekick.cfg` (note: `sm_votekick_admin_anonymous` was added in v6.2; `sm_votekick_show_admin_kick_reason` was added in v6.0 and `sm_votekick_use_banfile` defaults to `"1"`) or let SourceMod regenerate it.
5. *(Optional)* File-based temporary bans are now enabled by default (`sm_votekick_use_banfile "1"`), creating `data/votekick_ban.txt` and `data/votekick_ban_lastwrite.txt` automatically on map start. Set `sm_votekick_use_banfile "0"` in `cfg/sourcemod/sm_votekick.cfg` to store bans in memory only.

## Credits

- **D1maxa** – For the initial plugin
- **Dragokas** – Much thanks for his outstanding and inspiring work on *"[L4D] Votekick (no black screen)"* on which this fork is based
- **alliedfront** – Versus support, temporary banfile system, auto-voting, anonymity, opposing-team info controls & direct Admin Kick system

## References

- AlliedModders Thread: https://forums.alliedmods.net/showthread.php?t=349341
- GitHub Repository: https://github.com/Hubfront/L4D1-L4D2-Votekick-Coop-Versus
