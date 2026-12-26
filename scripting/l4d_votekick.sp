#define PLUGIN_VERSION "6.2"

#pragma newdecls required
#pragma semicolon 1

#include <sourcemod>
#include <geoip>
#include <regex>
#include <sdktools_gamerules>

#define CVAR_FLAGS				FCVAR_NOTIFY

// Clean separation between immutable relative path constants (REL_FILE_*) and resolved full path buffers (g_sPath*) instead of using constants like FILE_BAN as source path and destination path later in BuildPath
#define REL_FILE_VOTE_BLOCK		"data/votekick_vote_block.txt"
#define REL_FILE_VOTE_REASON		"data/votekick_reason.txt"
#define REL_FILE_ADMIN_REASON			"data/votekick_admin_kick_reason.txt"
#define REL_FILE_ADMIN_BAN_DURATIONS	"data/votekick_admin_ban_duration.txt"
#define REL_FILE_BAN					"data/votekick_ban.txt"

// Maximum safe ban duration in minutes (INT_MAX / 60, preventing 32-bit signed second overflow) and sentinel value for sm_votekick_kicktime
#define MAX_SAFE_BAN_MINUTES			35791394
#define DURATION_CVAR_BANTIME			-1
#define REL_FILE_BAN_LASTWRITE	"data/votekick_ban_lastwrite.txt"
#define REL_FILE_ANC_1			"cfg/sourcemod/anc/newnames.ini" // old version naming
#define REL_FILE_ANC_2			"cfg/sourcemod/anc/newnames.txt"

public Plugin myinfo = 
{
	name = "[L4D] Votekick (Coop & Versus)",
	author = "alliedfront",
	description = "Vote to kick a player, with translucent menu",
	version = PLUGIN_VERSION,
	url = "https://github.com/Hubfront/L4D1-L4D2-Votekick-Coop-Versus"
};

/*
	Description:
	 - This plugin replaces the black screen kick vote by a translucent menu.
	 
	Features:

	 - *New* direct admin kick & temporary ban menu (sm_ak): kick/ban any player for a selectable duration (saved to banfile when sm_votekick_use_banfile = 1, otherwise kept in memory only) or lift active bans (anonymized as console by default, configurable via sm_votekick_admin_anonymous)
	 - ability to keep the vote initiator anonymous (all game modes) and to control the amount of vote information shown to the opposing team (Versus)
	 - full support for both game modes: Co-op and Versus (L4D1 & L4D2)
	 - prevents a serious vote kick exploit in the official L4D1 kick vote: A kick from a successful vote has no effect if the kicked player leaves the game shortly before the vote ends. Some players exploit this to disrupt other players' gameplay.
	 - the kick vote is now kept as short as possible (version 4.5): the vote of the initiator of the vote and the vote of the player to be kicked who is not inactive are cast automatically (similar to the official L4D behavior).
	 - simple temporary bans: ability to exclude a list of users you may not want to connect for a given time period. Excluded users receive the message "STEAM UserID is banned."
	 * See the file: data/votekick_ban.txt (created automatically when cvar sm_votekick_use_banfile = 1, enabled by default)
	 - translucent menu
	 - kick for 1 hour (adjustable) even if the player used a trick to quit from the game before the vote ends.
	 - un-kick (from the same menu)
	 - vote announcement
	 - no black screen
	 - flexible configuration of access rights
	 - kick reasons (with translation):
	 * See the file: data/votekick_reason.txt
	 - all actions are logged (who kick, whom kick, who tried to kick, ip/country/nick/SteamId, reason ...)
	 - ability to black list specific users (by SteamId or nickname) to prevent them from starting the vote:
	 * See the file: data/votekick_vote_block.txt
	
	Logfile location:
	 - logs/vote_kick.log
	 
	Data file:
	 - data/votekick_vote_block.txt - list of users you may want to exclude from the right to start voting
	 * (SteamId and nicknames with simple mask * are allowed).
	 - data/votekick_reason.txt - list of kick reasons (optionally, must be supplied with appropriate translation in file: l4d_votekick.phrases.txt).
	 - data/votekick_admin_kick_reason.txt - optional list of admin kick reasons for sm_ak (falls back to data/votekick_reason.txt if missing; entries must be supplied with appropriate translation in file: l4d_votekick.phrases.txt).
	 - data/votekick_admin_ban_duration.txt - optional list of selectable ban durations for sm_ak (supports d/h/m strings, plain minutes, or sm_votekick_kicktime; invalid entries are ignored; if missing/empty or containing only one entry, the duration menu is skipped and sm_votekick_kicktime or that entry is used).
	 - data/votekick_ban.txt - list of users you may want to exclude from connecting. Optional. Only read/created (if not present) if cvar sm_votekick_use_banfile = 1 (default: 1).
	 * Format: SteamId, Start (Unixtime), Minutes, Self note
	 - data/votekick_ban_lastwrite.txt - timestamp file. Optional. Only read/created (if not present) if cvar sm_votekick_use_banfile = 1 (default: 1).

	Permissions:
	 - by default, voting can be started by anyone (customizable): 
	   you could also restrict voting access, for example to players with the "k" (StartVote) flag (set cvar sm_votekick_accessflag to "k").
	 - by default, vote can be vetoed or force passed by player with "d" (Ban) flag (adjustable via sm_votekick_vetoflag).
	 - direct admin kick/ban and unban (sm_ak) uses the same admin flag configured in sm_votekick_vetoflag (by default "d").
	 - ability to set a minimum time to allow voting to be repeated.
	 - ability to set a minimum number of players to hold a vote.
	 - admins cannot target root admin.
	 - non-admins cannot target admins.
	 - users with lower immunity level cannot target users with higher level.
	
	Commands:
	
	- sm_vk (or sm_votekick) - Try to start vote for kick
	- sm_ak (or sm_adminkick) - Allow admin to directly kick/ban or unban a player via menu
	- sm_veto - Allow admin to veto current vote
	- sm_votepass (or sm_pass) - Allow admin to bypass current
	
	Requirements:
	 - GeoIP extension (included in SourceMod).
	
	Languages:
	 - Chinese (Simplified & Traditional)
	 - English
	 - French
	 - German
	 - Japanese
	 - Polish
	 - Portuguese (Brazilian & European)
	 - Russian
	 - Spanish
	 - Turkish
	 - Ukrainian
	 
	Installation:
	 - copy smx file to addons/sourcemod/plugins/
	 - copy files and folders in translations/ to addons/sourcemod/translations/
	 - Note: only addons/sourcemod/translations/l4d_votekick.phrases.txt is mandatory, other language files are optional.
	 - copy data/ .txt files to addons/sourcemod/data/
	 - Note: data/votekick_admin_kick_reason.txt (falls back to data/votekick_reason.txt if omitted) and data/votekick_admin_ban_duration.txt (falls back to sm_votekick_kicktime if omitted) are optional.
	 - banfile (enabled by default, sm_votekick_use_banfile = 1):
	 * file data/votekick_ban.txt will be created with next map start/change, if it not already exists.
	   There You can add a player's STEAM Id to exclude them from connection
	 * file data/votekick_ban_lastwrite.txt will be created with next map start/change, if it not already exists.	   
	 - banfile: to disable, set sm_votekick_use_banfile = 0 in the cfg file (effective with the next map change).

	Credits:
	 - D1maxa - for the initial plugin
	 - Dragokas – much thanks for his outstanding and inspiring work on which this plugin is based
	
	===================================================================================================
	
	ChangeLog:
	Fork by alliedfront:

	Plugin is forked from version 3.5 of the plugin "[L4D] Votekick (no black screen)" by Dragokas. 

	4.0 (21-09-2024)
	 Added simple temporary bans by a file-based solution (new feature)
	 - Ban entries will be deleted from both memory and file after they are expired
	 - Bans are active on the instances of the l4d_votekick plugin
	 - Uses the proven access / deny - functionality of the plugin 
	 - Ban entry format: Steam-ID,Start of ban (provide Unix timestanp or leave empty for now->Unix Timestamp),Duration in minutes,Self note (e.g. nickname of banned player)
	  * see autogenerated file data/votekick_ban.txt for format details
	  * autogenerated file data/votekick_ban_lastwrite.txt
	 - This feature can be completly switched on/off (default: off) in cfg-file
	 - The logging of attempts of file - banned players to join a server can be switched on/off in the cfg file (default: on)
	 - maximum ban time: 60 days
	 Bugfixes:
	 - Fixed a bug, where the wrong team could unkick a kicked player (Versus)
	 - Fixed a bug, where, in the case of g_bCvarShowKickReason == true, it would not properly check whether a vote was already running before starting another vote. 
	 - Fixed a bug, where a player could wrongly be a target by a kickvote, although he already had switched team (Versus)
	 - Fixed a bug, when the global variable g_iVoteInitiatorTeam contained the wrong team id of a previous vote, resulting of messages to the wrong team (Versus)
	 - Fixed a bug, where additional votes could be started by other players within g_hCvarAnnounceDelay (default 2 seconds) after initial vote
	 - Fixed a bug, when sReasonEng was not initialized before its use
	 Exploits:
	 - Fixed an exploit, where a kicked player could connect by offline authentification (no proper Steam ID retrieved)
	 Minor changes:
	 - If a player opened a KickReason menu and has chosen not to start voting (cancel), his 60 second penalty will be reduced, allowing him to reopen the VK menu after 2 seconds (2 seconds for anti-spam). 
	 Compatibility:
	 - Works also with version 3.5 .txt-files in data/ and translations/ directories

	4.1 (10-10-2024)
	 - Temporary bans via banfile: Removed restriction on ban period (previously 60 days)
	 - Temporary bans via banfile: duration can now also be defined by inserting a character string: e.g. "3d" for 3 days, "1d 12h" for 1 day 12 hours, "1h 90m" for 1 hour 90 minutes (previously only [Minutes]). 
	   * See the file votekick_ban.txt for details
	 - CVARS defaults changed. Reason: Easier access to voting
	   * sm_votekick_accessflag defaults to "" (previously "k")
	   * sm_votekick_minplayers defaults to "1" (previously "4")
	   * sm_votekick_minplayers_versus defaults to "1" (previously "4")

	4.2 (19-10-2024)
	 - Code optimizations
	 
	4.3 (29-Oct-2024)
	 - Fixed a bug where in some cases a game server restart was required to create data/votekick_ban.txt
	 - Updated description

	4.4 (18-May-2025)
	 - Improvement: Faster kick vote: in Coop and in Versus the counter vote for an active player is cast automatically 
	   After a period of inactivity, he can only vote manually (Coop: depends on server config, Versus: CVAR sm_votekick_versus_inactive_time (Default: 45 sec)
	   This behavior is similar to the official L4D kick behavior during voting in both L4D game modes
	   It is designed to keep the voting kick for the team as short as possible, especially helpful in competitive games
	   CVAR (Versus):
	   * sm_votekick_versus_inactive_time (Default: 45 sec)
	 Bugfixes:
	 - Fixed a bug where kickvoting wouldn't work in Coop mode if the player was inactive.
	 Minor changes:
	 - Code optimizations
	 - Cosmetic changes (banfile description)
	 - Updated phrases.txt
	 - Updated description

	4.5 (12-June-2025)
	 - Improvement: Now the initiator of the kickvote does cast his vote automatically.
	 - Improvement: If there are only two players on the team, the kick vote immediately ends in a tie unless the target is inactive.
	 - Improvement: If a dead player is the target of a kick vote, he always automatically votes against it.
	 - Added German translation
	 - Added Spanish translation
	 - The four translation languages are now organized according to the official recommendation, see also https://wiki.alliedmods.net/Translations_(SourceMod_Scripting)
	 Bugfixes:
	 - Fixed a bug where no result was displayed for a kick vote if no player pressed a button to vote.
	 Minor changes:
	 - Code optimizations
	 - Updated description

	4.6 (14-July-2025)
	 - Added French translation
	 Bugfixes:
	 - Fixed a bug where in case of a vote pass or veto, the corresponding message was sent to players twice and logged twice.

	4.7 (21-Aug-2025)
	 - Added Chinese translation
	 - Added Ukrainian translation
	 Bugfixes:
	 - Fixed a bug that caused the vote to unban to not work if no one other than the vote initiator pressed a key.
	 - Fixed a bug that caused abstentions to not be displayed in voting results.
	 - Fixed a bug that caused the voting result to be displayed in case of a pass or veto.
	 - Fixed a bug that prevented the voting results from being displayed to kicked player.
	 Minor changes:
	 - Code optimizations
	 - Updated description
	 Compatibility:
	 - This is the last version which will work with the old (version 3.5 of this plugin) translations/l4d_votekick.phrases.txt language file, which provides English & Russian translation in one file.
	 - Future versions (v5+) of the plugin will require updating at least the English translation file in translations/l4d_votekick.phrases.txt to addons/sourcemod/translations/l4d_votekick.phrases.txt with every new release.
	 - The language file addons/sourcemod/translations/l4d_votekick.phrases.txt is mandatory. 
	 - Other language files found in the subdirectories of the package's translations/ directory can be added to addons/sourcemod/translations/ if you want the respectitive languages to be supported by this plugin.
	 - E.g. copying translations/es/l4d_votekick.phrases.txt to addons/sourcemod/translations/es/l4d_votekick.phrases.txt for the Spanish translation. 
	 - For information about the new ( as of SourceMod 1.1 ) preferred method of shipping translations, see https://wiki.alliedmods.net/Translations_(SourceMod_Scripting) 

	5.0 (20-Sep-2025)
	 - * New * Ability to control the amount of information given to the opposing team via the kickvote message (Versus gamemode).
	   Setting the convar sm_votekick_otherteam_info_level to 0: the opposing team receives the same information as the team of the kickvote initiator ("Everything").
	   Setting the convar sm_votekick_otherteam_info_level to 1 or 2 limits the amount of information the opposing team receives about the kick vote of the team that initiated the vote ( 1: "Little"; 2: "Somewhat more"). 
	 - * New * Ability to control whether the initiator of the kickvote is mentioned or not (all game modes)
	   If you set the conversion variable sm_votekick_initiator_anonymous to 1, the initiator of the kickvote will not be mentioned.
	 - CVARS defaults changed. Reason: faster voting
	   * sm_votekick_announcedelay defaults to "0.0" (previously "2.0")
	 Bugfixes:
	 - Fixed a bug where the number of bots was not displayed in the voting result if the ConVar "sm_votekick_show_bots" was set to "1"
	 New ConVars:
	 - Added ConVar "sm_votekick_initiator_anonymous" - Should the initiator of the kickvote remain anonymous? (1 - Yes / 0 - No)
	 - Added ConVar "sm_votekick_otherteam_info_level" - Information level for the other team (Versus) (0 - Everything / 1 - Little / 2 - Somewhat more)
	 Language files:
	 - Updated language files with new phrases for the new functionalities
	 - Linguistic corrections/improvements
	 Compatibility with translation files of previous versions:
	 - This version (v5.X) is not compatible with language files of previous versions (v4.X, v3.X, etc.) anymore.
	 - Mandatory: English translation file: for this plugin to work properly, you need to copy the English translation file of this version in translations/l4d_votekick.phrases.txt to addons/sourcemod/translations/l4d_votekick.phrases.txt.
	 - Optionally, you may add additional language files located in the subdirectories of the translations/ package directory to addons/sourcemod/translations/.
	 - E.g. copying translations/es/l4d_votekick.phrases.txt to addons/sourcemod/translations/es/l4d_votekick.phrases.txt for the Spanish translation. 
	 Minor changes:
	 - Updated description

	5.1 (05-Oct-2025)
	 Bugfixes:
	 - Fixed a bug where, in rare cases, the detailed result of a vote was displayed to the wrong team (Versus)
	 CVARS defaults changed. Reason: more information about voting for the opposing team (Versus)
	   * sm_votekick_otherteam_info_level to "2" (previously "1")

	5.2 omitted (withdrawn due to a critical error)

	5.3 (03-May-2026)
	 Language files:
	 - added Polish translation
	 CVARS defaults changed (reverted):
	   * sm_votekick_otherteam_info_level back to "1" (previously "2")
	 Bugfixes:
	 - Fixed a bug that allowed a self-kick even though the ConVar "sm_votekick_show_self" was set to "0".
	 - Fixed a bug that, in rare cases, caused the subsequent Kickclient command to trigger a "Client Index 0" error.

	5.4 (28-Nov-2026)
	 Exploits:
	 - Fixed an exploit where players could initiate a kick vote against members of the opposing team via the console ("callvote Kick <userid>") (Versus).
	 - Fixed an exploit where the official L4D black-screen kick vote remained active after server start until "sv_vote_issue_kick_allowed" changed.
	 Bugfixes:
	 - Fixed a bug where spectators could initiate a kick vote in Versus mode, resulting in invalid team assignments.
	 - Fixed a bug where competitive two-team modes other than "versus" (e.g. Team Versus, Scavenge, Realism Versus) were treated as Co-op, allowing opposing teams to vote on each other's kicks.
	 - Fixed a bug where players could still start a kick or un-kick via an already open menu after switching teams or after the ban had expired (Versus).
	 - Fixed a bug where enabling "sm_votekick_use_banfile" mid-game via RCON caused a runtime error when the next player connected.
	 - Fixed a bug where the server's own bots or SourceTV could be kicked upon connecting during Steam ID validation.
	 - Fixed a bug where kicking an unauthenticated client triggered a runtime error while logging the connection attempt.
	 - Fixed a bug where bots, disconnected targets, or duplicate player entries were added to the voter list, causing "Client index 0 is invalid" errors or skewed vote counts.
	 - Fixed a bug where all subsequent votes remained permanently blocked ("Another vote is not over yet!") if a vote was vetoed or aborted during the announcement delay or across a map change.
	 - Fixed a bug where starting a new vote within 0.5 seconds after a passed vote could overwrite the target and kick the wrong player.
	 - Fixed a bug where the kick confirmation message was not shown in chat if the target disconnected shortly before the vote ended.
	 - Fixed a bug where menu and list handles were not freed on immediate 2-player ties, map changes, and banfile reloads, causing memory leaks.
	 - Fixed a bug where lines in "votekick_ban.txt" longer than 63 characters were truncated when reloading the ban list.
	 - Fixed a bug where removing an expired ban from "votekick_ban.txt" could accidentally delete active bans of other players whose Steam IDs shared the same prefix.
	 - Fixed a bug where an empty line or "//" comment in "votekick_vote_block.txt" or "votekick_reason.txt" blocked all players from voting or halted the plugin.
	 - Fixed a bug where exact nicknames in "votekick_vote_block.txt" were treated as partial matches while leading '*' wildcards did not match.
	 - Fixed a bug where Steam IDs in the block or ban list were not matched if their universe prefix ("STEAM_0:" vs. "STEAM_1:") differed.
	 - Fixed a bug where missing translation phrases in "votekick_reason.txt" were not detected when "sm_votekick_show_kick_reason" was enabled after plugin start.
	 - Fixed a bug where starting an un-kick vote in Versus mode notified only the opposing team in chat while the voting team saw no chat message.
	 - Fixed a bug where the initiator's name was printed to player consoles during an un-kick vote despite "sm_votekick_initiator_anonymous" being set to "1".
	 - Fixed a bug where detailed voting results were still displayed when a vote was vetoed or force-passed.
	 - Fixed a bug where two admins executing "!veto" or "!votepass" simultaneously caused duplicate chat messages and log entries.
	 - Fixed a bug where canceling the kick reason menu bypassed the 2-second anti-spam delay.
	 - Fixed a bug where a newly connected player inherited the vote cooldown and activity state of the previous player in the same client slot.
	 - Fixed a bug where a hot plugin reload left connected players with an uninitialized activity timestamp, treating active Versus players as AFK.
	 - Fixed a bug where kicked bots ("BOT") appeared as entries in the un-kick menu.
	 - Fixed a bug where spawned Infected bots were counted toward the minimum player requirement when "sm_votekick_show_bots" was set to "1".
	 - Fixed a bug where self-kicks (with "sm_votekick_show_self" set to "1") bypassed vote cooldown, minimum player count, and blocklist checks.
	 - Fixed a bug where log entries for bots or LAN players reused the country code of the previously logged player.
	 - Fixed a bug where long chat and hint messages (especially in Cyrillic languages) were cut off mid-character due to a 192-byte buffer limit.
	 - Fixed a bug where multibyte UTF-8 player names truncated at the maximum name length could cause an out-of-bounds array error.
	 - Fixed a bug where syntax errors and invalid format specifiers in the German, Chinese, and French translation files caused runtime errors or broken color tags.
	 - Fixed a bug where duplicated "#format" lines in the translation subdirectories caused SourceMod warnings on server startup.
	 Optimizations:
	 - Restricted AFK activity tracking to human players in Versus mode, eliminating thousands of unnecessary checks per minute for bots (and in Co-op mode).
	 - Replaced 6 parallel StringMaps and repeated integer-to-string conversions with 2 typed enum struct StringMaps (KickRecord & BanRecord).
	 - Resolved file paths upfront without overlapping BuildPath buffers, streamed banfile lines directly, and skipped GeoIP lookups for bots.
	 Minor changes:
	 - Added CheckCommandAccess support for "sm_veto" and "sm_votepass" to respect custom overrides in "admin_overrides.cfg".
	 - Allowed 3-column entries (without a trailing comma when omitting the note) and longer notes (up to 63 characters) in "data/votekick_ban.txt".
	 - Added leading '*' wildcards and format comments to the default entries in "data/votekick_vote_block.txt".
	 - Updated description.
	 Translations:
	 - Added Portuguese (Brazilian & European) translation
	 - Added Turkish translation
	 - Added Japanese translation
	 - Added Traditional Chinese translation
	 - Linguistic corrections/improvements

	6.0 (06-Dec-2026)
	 New Features:
	 - * New * Direct Admin Kick & Temporary Ban menu via command "sm_ak" (chat: "!ak" or "!sm_ak", alias: "sm_adminkick"):
	   * All connected human players regardless of game mode or team (Survivors, Infected, Spectators) are selectable for admin kick. Banned players can be selected in the same menu to remove their ban (at the bottom of the list).
	   * Enforces admin immunity rules (cannot target Root admins or admins with higher immunity level; self-kick respects sm_votekick_show_self).
	   * Optional admin kick reason selection loaded from "data/votekick_admin_kick_reason.txt" (Team switch, AFK, Team killing, Griefing, Bad language), controlled by ConVar "sm_votekick_show_admin_kick_reason".
	   * User-configurable ban duration menu loaded from "data/votekick_admin_ban_duration.txt" (defaults: sm_votekick_kicktime, 1d, 7d, 30d, 90d; supports plain minutes, d/h/m strings, and sm_votekick_kicktime; invalid entries are ignored automatically while a missing file halts the plugin).
	   * Access to both direct admin kick/ban and admin unban in "sm_ak" is controlled via ConVar "sm_votekick_vetoflag" (default: "d" = Ban; preventing regular players from lifting admin bans via "!vk").
	   * If "sm_votekick_use_banfile" is enabled ("1"), the temporary ban is automatically saved to the file "data/votekick_ban.txt"; otherwise, it remains only in the system memory and is lost when the plugin is reloaded.
	   * Announces to all players that the target was kicked by Admin <Name> (with optional reason) and notifies the kicked player ("Kicked by Admin", with optional reason).
	 CVARS defaults changed:
	   * sm_votekick_use_banfile defaults to "1" (previously "0")
	 New ConVars:
	 - Added ConVar "sm_votekick_show_admin_kick_reason" (default: "1") - Allow to select reason for kick by admin? (1 - Yes / 0 - No).
	 Language & Data Files:
	 - Added "data/votekick_admin_kick_reason.txt" for configurable admin kick reasons (required when sm_votekick_show_admin_kick_reason = 1).
	 - Added "data/votekick_admin_ban_duration.txt" for freely configurable admin ban durations.
	 - Added new v6.0 Admin Kick translation phrases across all 13 language files (note: v6.0 requires updating translations/l4d_votekick.phrases.txt and optional language subfolders).

	6.1 (22-Dec-2026)
	 Improvements:
	 - Admin Kick menu ("sm_ak"): Admin-kicked and banned players are now listed below regular player votekicks and sorted by the time of their kick/ban in descending order (starting with the most recent kick).
	 - Admin Kick menu ("sm_ak"): If "data/votekick_admin_ban_duration.txt" contains only a single entry, that duration is applied directly without showing the ban duration selection menu.
	 - Admin Kick menu ("sm_ak"): "data/votekick_admin_ban_duration.txt" is now optional; if the file is missing (logged as an info message) or if it is empty, the value of "sm_votekick_kicktime" is used without showing a ban duration selection menu.
	 - Admin Kick menu ("sm_ak"): "data/votekick_admin_kick_reason.txt" is now optional; if the file is missing, the entries from "data/votekick_reason.txt" are used instead.
	 - Admin Kick menu ("sm_ak"): The in-game admin kick and unban messages are now anonymized ("was kicked by console", "Kicked by console", and "ban removed by console"); admin actions continue to be logged with the admin's identity in "logs/vote_kick.log".
	 - Admin Kick menu ("sm_ak"): Removing a ban whose creation time is older than "sm_votekick_kicktime" no longer prints a public chat announcement to all players; instead, only the admin lifting the ban receives a confirmation message in green (still logged in "logs/vote_kick.log").
	 Translations:
	 - Updated Admin Kick chat and disconnect phrases ("ak_chat_kicked", "ak_chat_unkicked", "ak_kick_reason", "ak_kick_for") to use anonymized console wording and added "ak_chat_unkicked_admin" across all 13 language files (note: v6.1 requires updating translations/l4d_votekick.phrases.txt and optional language subfolders).

	6.2 (26-Dec-2026)
	 New ConVar:
	 - Added ConVar "sm_votekick_admin_anonymous" (default: "1") - Should admin kick and unban messages remain anonymous (as console)? (1 - Yes / 0 - No):
	   * When set to "1" (default; corresponds to the behavior of v6.1), in-game admin kick, disconnect, and unban messages remain anonymized as console ("was kicked by console", "Kicked by console", and "ban removed by console").
	   * When set to "0" (corresponds to the behavior of v6.0), in-game messages display the executing admin's name and admin attribution ("was kicked by admin <Name>", "Kicked by Admin", and "ban removed by admin <Name>").
	   * In both modes, lifting a ban whose creation time is older than "sm_votekick_kicktime" sends only a green confirmation message to the unbanning admin, and "logs/vote_kick.log" continues to record the executing admin's identity.
	 Translations:
	 - Added non-anonymous Admin Kick chat and disconnect phrases ("ak_chat_kicked_named", "ak_chat_unkicked_named", "ak_kick_reason_named", "ak_kick_for_named") across all 13 language files alongside the anonymous v6.1 phrases (note: v6.2 requires updating translations/l4d_votekick.phrases.txt and optional language subfolders).

	Please note: for completeness, the following changelog has been copied from Dragokas' plugin "[L4D] Votekick (no black screen)", version 3.5.

	"Plugin is initially based on the work of D1maxa.
	
	1.2
	 - converted to a new syntax and methodmaps
	 - added VIP immunity support (VIP-module by R1KO).
	 - added logging of kick action and kick attempts.
	 
	1.3
	 - added restriction for vote not often than 1 times on minute
	 - fixed IsClientAdmin() security issue
	 - added to server and console log about the person who started the vote
	 - VIP-module requirement is removed, replaced by "k" (Start Vote) admin flag.
	 - added !veto
	 - added !votepass
	 
	1.4
	 - Added logging of all "callvote" commands to logs/vote.log file.
	 
	1.5
	 - Potentially, fixed exploit for bypassing votekick (thanks to MasterMind420 and Powerlord).
	 - Added ConVars.
	 
	1.6 (07-May-2019)
	 - Plugin is simplified.
	 - Added "sm_votekick_accessflag" ConVar (by default: "k" StartVote flag).
	 - Prohibit "sv_vote_issue_kick_allowed" ConVar to prevent votekick exploit (thanks to SilverShot)
	
	1.7
	 - Some security fixes
	
	1.8 (09-Aug-2019)
	 - Fixed infinite "Vote is in progress"
	 - Fixed rare mem leak.
	
	2.0 (29-Mar-2021)
	 - Added un-kick ability. Use the same command - !vk. Kicked players will be displayed at the very end of the list with the "X" icon.
	 - Vote access is now also checked via inter-players immunity priority.
	 - Vote access is now also checked whether non-admin client try to target an admin (thanks to @Profanuch for suggestion).
	 - Do not display in vote menu the players from another team (in versus mode), except for "z" root admin and "!veto" admin (thanks to @toniex for suggestion).
	 - PRIVATE_STUFF is moved from source code to external file:
	  * "data/votekick_vote_block.txt" - for specific players you may want to block the vote ability (STEAM id and player nicknames are allowed).
	 - Added ConVar "sm_votekick_vetoflag" - Admin flag required to veto/votepass the vote.
	 - Improved blocking of "sv_vote_issue_kick_allowed" ConVar.
	 - Added missing FCVAR_NOTIFY flag to version ConVar for tracking the telemetry.
	 - Better log formatting.
	 
	2.1 (25-Apr-2021)
	 - Fixed exploit allowing players with the bad name to broke the menu.
	 
	2.2 (29-Apr-2021)
	 - Added ability to specify kick reasons with translation support (thanks to GoGetSomeSleep for donation support):
	  * see file data/votekick_reason.txt
	  * see file translations/l4d_votekick.phrases.txt (for adding new translation for kick reasons).
	 - Added ConVar "sm_votekick_show_kick_reason" - Allow to select kick reason? (1 - Yes / 0 - No)
	 - Added ConVar "sm_votekick_show_bots" - Allow to vote kick survivor bots? (1 - Yes / 0 - No)
	 - Added ConVar "sm_votekick_show_self" - Allow to self-kick (for debug purposes)? (1 - Yes / 0 - No)
	 - Performance optimizations.
	 - SM 1.9+ required.
	 
	2.3 (01-Jul-2022)
	 - Allowed to vote everybody against clients who located in deny list (regardless of vote access flag).
	 - Added compatibility with Auto-Name-Changer by Exle. "newnames.txt" file will be detected and merged to deny list.
	 - Fixed compilation warnings on SM 1.11.
	 
	2.4 (01-Jul-2022)
	 - Fix for previous update.
	 - Also, support for old version of Auto-Name-Changer with newnames.ini file name, instead of newnames.txt.
	
	2.5 (07-Jan-2024)
	 - Fixed exploit in kicking bots (coded by alliedfront).
	 
	2.6 (10-Jan-2024)
	 - Added basic support for versus.
	 
	3.0 (29-Jan-2024) by alliedfront
	 - Added full support for versus.
	 - Fixed unkick list overflowing with old players.
	 - Fixed invalid target errors.
	 - Added ConVar "sm_votekick_show_vote_details" - Allow to show mumber of yesVotes - noVotes? (1 - Yes / 0 - No)
	 - Added ConVar "sm_votekick_minplayers_versus" - Minimum players present in versus games to allow starting vote for kick
	 - Added details on count of yes/no/abstained vote results.
	 - Translation file is updated.
	 
	3.1 (30-Jan-2024)
	 - Code optimizations.
	 - Translation file is updated.
	 
	3.2 (30-Jan-2024) by alliedfront
	 - Fixed regression: unkick didn't work because of incorrect access check.
	 - Fixed access check to allow everybody to kick players if the flag string is empty.
	 - Fixed spelling.
	 - Translation file is updated.
	 
	3.3 (31-Jan-2024)
	 - Added kick reason "Team killer".
	 - Translation file is updated.
	 
	3.4 (02-Feb-2024)
	 - Added command alias "sm_pass".
	 - Added kick reason to hint message.
	 - Corrected un-kick message.
	 - Code is simplified.
	 
	3.5 (03-Feb-2024)
	 - Added more kick reasons (thanks to @[ru]In1ernal Error).
	 - Fixed ghost item in menu (thanks to @alliedfront)."
*/

// Two compact enum structs (KickRecord & BanRecord) replace 6 parallel StringMaps, avoiding repeated int<->string conversions and keeping fields in sync
enum struct KickRecord
{
	int timestamp;
	int duration;     // 0 = use dynamic g_iCvarKickTime (vote kick), >0 = explicit duration in sec. (admin kick)
	int logicalTeam;
	bool isAdminKick; // true = kicked by admin via sm_ak (hidden from regular player !vk un-kick menu)
	char name[MAX_NAME_LENGTH];
}

enum struct BanRecord
{
	int startTime;
	int stopTime;
	char selfNote[64]; // Expanded from 22/32 bytes to 64 bytes to accommodate longer admin notes
}

// Per-admin session state for the multi-step !ak menu flow; captures SteamID/Name/IP upfront so bans still apply if the target disconnects mid-menu
#define AK_STEAM_LEN	64
#define AK_IP_LEN		32
#define AK_COUNTRY_LEN	4
#define AK_REASON_LEN	32

enum struct AdminKickSession
{
	int targetUserId;
	int duration;
	char targetSteam[AK_STEAM_LEN];
	char targetName[MAX_NAME_LENGTH];
	char targetIP[AK_IP_LEN];
	char targetCountry[AK_COUNTRY_LEN];
	char reason[AK_REASON_LEN];
}

enum struct AdminUnbanEntry
{
	int timestamp;
	char steam[AK_STEAM_LEN];
	char menuItem[128];
}

char g_sCharKicked[] = "☓";

char g_sPathVoteBlock[PLATFORM_MAX_PATH];
char g_sPathVoteReason[PLATFORM_MAX_PATH];
char g_sPathAdminReason[PLATFORM_MAX_PATH];
char g_sPathAdminBanDurations[PLATFORM_MAX_PATH];
char g_sPathBan[PLATFORM_MAX_PATH];
char g_sPathBanLastWrite[PLATFORM_MAX_PATH];
char g_sPathAncBlock[PLATFORM_MAX_PATH];
char g_sLog[PLATFORM_MAX_PATH];

ArrayList g_hArrayVoteBlock, g_hArrayVoteReason, g_hArrayAdminReason, g_hArrayAdminBanDurations;
StringMap g_hMapKicks, g_hMapBans;
AdminKickSession g_AdminKick[MAXPLAYERS + 1];
int g_iLastBanFileReadInstance = -2;
Regex g_hRegexSteamid, g_hRegexDigitsZero, g_hRegexDigits, g_hRegexStrDhm;

// Global handles for pending vote menu and announce-delay timer so both can be safely cleaned up in OnMapEnd()
Menu g_hPendingMenu;
Handle g_hVoteTimer;

char g_sSteam[64], g_sIP[32], g_sCountry[4], g_sName[MAX_NAME_LENGTH];
int g_iKickUserId, g_iInitiatorUserId, g_iReason, g_iVoteInitiatorLogicalTeam, g_iPendingVoters;
int g_iLastTime[MAXPLAYERS + 1], g_iKickTarget[MAXPLAYERS + 1], g_iTime_Offset[MAXPLAYERS + 1], g_iLastbuttons[MAXPLAYERS + 1];
// g_bVoteActionHandled prevents double post-vote execution; g_bTargetAutoNoVote separates automatic counter-votes from manual vote prompts
bool g_bVeto, g_bVotepass, g_bVoteInProgress, g_bVoteDisplayed, g_bVoteActionHandled, g_bIsVersus, g_bBanSystemInitialized, g_bConfigsExecuted;
bool g_bTargetAutoNoVote, g_bTargetManualVote, g_bVoteNoButtonPressed;

// ConVars
ConVar g_hCvarDelay, g_hCvarKickTime, g_hCvarAnnounceDelay, g_hCvarTimeout, g_hCvarLog, g_hMinPlayers, g_hCvarAccessFlag, g_hCvarVetoFlag;
ConVar g_hCvarGameMode, g_hCvarVoteKickAllowed, g_hCvarShowKickReason, g_hCvarShowBots, g_hCvarShowSelf, g_hCvarShowVoteDetails, g_hMinPlayersVersus;
ConVar g_hCvarUseBanfile, g_hCvarUseBanfileLog, g_hCvarVersusInactiveTime, g_hCvarInitiatorAnonymous, g_hCvarOtherTeamInfoLevel;
ConVar g_hCvarShowAdminKickReason, g_hCvarAdminAnonymous;

float g_fCvarAnnounceDelay;
int g_iCvarKickTime, g_iCvarDelay, g_iCvarTimeout, g_iMinPlayers, g_iCvarAccessFlag, g_iCvarVetoFlag, g_iMinPlayersVersus, g_iCvarVersusInactiveTime, g_iCvarVsOtherTeamInfoLevel;
bool g_bCvarLog, g_bCvarShowKickReason, g_bCvarShowAdminKickReason, g_bCvarShowBots, g_bCvarShowSelf, g_bCvarShowVoteDetails, g_bCvarUseBanfile, g_bCvarUseBanfileLog, g_bCvarInitiatorAnonymous, g_bCvarAdminAnonymous;

public void OnPluginStart()
{
	LoadTranslations("l4d_votekick.phrases");
	CreateConVar("l4d_votekick_version", PLUGIN_VERSION, "Version of L4D Votekick on this server", FCVAR_DONTRECORD | CVAR_FLAGS);

	g_hCvarDelay = CreateConVar(				"sm_votekick_delay",				"60",	"Minimum delay (in sec.) allowed between votes", CVAR_FLAGS);
	g_hCvarTimeout = CreateConVar(				"sm_votekick_timeout",				"10",	"How long (in sec.) does the vote last", CVAR_FLAGS);
	g_hCvarAnnounceDelay = CreateConVar(		"sm_votekick_announcedelay",		"0.0",	"Delay (in sec.) between announce and vote menu appearing", CVAR_FLAGS);
	g_hCvarKickTime = CreateConVar(				"sm_votekick_kicktime",				"3600",	"How long player will be kicked (in sec.)", CVAR_FLAGS);
	g_hMinPlayers = CreateConVar(				"sm_votekick_minplayers",			"1",	"Minimum players present in game to allow starting vote for kick", CVAR_FLAGS);
	g_hMinPlayersVersus = CreateConVar(			"sm_votekick_minplayers_versus",	"1",	"Minimum players present in team to allow starting vote for kick (Versus gamemode)", CVAR_FLAGS);
	g_hCvarAccessFlag = CreateConVar(			"sm_votekick_accessflag",			"",		"Admin flag required to start the vote (leave empty to allow for everybody)", CVAR_FLAGS);
	g_hCvarVetoFlag = CreateConVar(				"sm_votekick_vetoflag",				"d",	"Admin flag required to veto/votepass the vote and to use sm_ak (admin kick/unban)", CVAR_FLAGS);
	g_hCvarLog = CreateConVar(					"sm_votekick_log",					"1",	"Use logging? (1 - Yes / 0 - No)", CVAR_FLAGS);
	g_hCvarShowKickReason = CreateConVar(		"sm_votekick_show_kick_reason",		"0",	"Allow to select kick reason? (1 - Yes / 0 - No)", CVAR_FLAGS);
	g_hCvarShowBots = CreateConVar(				"sm_votekick_show_bots",			"0",	"Allow to vote kick survivor bots? (1 - Yes / 0 - No)", CVAR_FLAGS);
	g_hCvarShowSelf = CreateConVar(				"sm_votekick_show_self",			"0",	"Allow to self-kick (for debug purposes)? (1 - Yes / 0 - No)", CVAR_FLAGS);
	g_hCvarShowVoteDetails = CreateConVar(		"sm_votekick_show_vote_details",	"1",	"Allow to show number of yesVotes - noVotes? (1 - Yes / 0 - No)", CVAR_FLAGS);
	g_hCvarUseBanfile = CreateConVar(			"sm_votekick_use_banfile",			"1",	"Use file based temporary bans? (1 - Yes / 0 - No)", CVAR_FLAGS);
	g_hCvarUseBanfileLog = CreateConVar(		"sm_votekick_use_banfile_log",		"1",	"File based temporary bans: log attempts to join the server? (1 - Yes / 0 - No)", CVAR_FLAGS);
	g_hCvarVersusInactiveTime = CreateConVar(	"sm_votekick_versus_inactive_time",	"45",	"Time (in sec.) after which an inactive player is considered AFK. In a kick vote against him, he can then only vote manually", CVAR_FLAGS);
	g_hCvarInitiatorAnonymous = CreateConVar(	"sm_votekick_initiator_anonymous",	"1",	"Should the initiator of the kickvote remain anonymous? (1 - Yes / 0 - No)", CVAR_FLAGS);
	g_hCvarOtherTeamInfoLevel = CreateConVar(	"sm_votekick_otherteam_info_level",	"1",	"Amount of information provided to the other team (Versus) (0 - Everything / 1 - Little / 2 - Somewhat more)", CVAR_FLAGS);
	g_hCvarShowAdminKickReason = CreateConVar(	"sm_votekick_show_admin_kick_reason","1",	"Allow to select reason for kick by admin? (1 - Yes / 0 - No)", CVAR_FLAGS);
	g_hCvarAdminAnonymous = CreateConVar(		"sm_votekick_admin_anonymous",		"1",	"Should admin kick and unban messages remain anonymous (as console)? (1 - Yes / 0 - No)", CVAR_FLAGS);

	AutoExecConfig(true, "sm_votekick");

	// Null-safe lookup and immediate enforcement of sv_vote_issue_kick_allowed = 0 on startup instead of waiting for a ConVar change
	g_hCvarVoteKickAllowed = FindConVar("sv_vote_issue_kick_allowed");
	if( g_hCvarVoteKickAllowed != null )
	{
		g_hCvarVoteKickAllowed.SetInt(0);
		g_hCvarVoteKickAllowed.AddChangeHook(OnCvarChangedVoteKickMenu);
	}

	g_hCvarGameMode = FindConVar("mp_gamemode");

	RegConsoleCmd("sm_votekick",	Command_Votekick,	"Show menu to select player to vote for kick/unkick");
	RegConsoleCmd("sm_vk",			Command_Votekick,	"Show menu to select player to vote for kick/unkick");
	RegConsoleCmd("sm_ak",			Command_AdminKick,	"Show admin menu to directly kick or unban a player");
	RegConsoleCmd("sm_adminkick",	Command_AdminKick,	"Show admin menu to directly kick or unban a player");
	RegConsoleCmd("sm_veto",		Command_Veto,		"Allow admin to veto current vote.");
	RegConsoleCmd("sm_votepass",	Command_Votepass,	"Allow admin to bypass current vote.");
	RegConsoleCmd("sm_pass",		Command_Votepass,	"Allow admin to bypass current vote.");

	g_hMapKicks = new StringMap();
	g_hArrayVoteBlock = new ArrayList(ByteCountToCells(MAX_NAME_LENGTH));
	g_hArrayVoteReason = new ArrayList(ByteCountToCells(32));
	g_hArrayAdminReason = new ArrayList(ByteCountToCells(32));
	g_hArrayAdminBanDurations = new ArrayList();

	// Compile duration regexes upfront in OnPluginStart since they are shared by votekick_admin_ban_duration.txt and votekick_ban.txt
	g_hRegexDigits = CompileRegex("^\\d+$");
	g_hRegexStrDhm = CompileRegex("^(?:(\\d+)[ ]*[Dd])*[ ]*(?:(\\d+)[ ]*[Hh])*[ ]*(?:(\\d+)[ ]*[Mm])*$");

	// Resolve all file paths upfront in OnPluginStart using non-overlapping source constants (REL_FILE_*)
	BuildPath(Path_SM, g_sPathVoteBlock, sizeof(g_sPathVoteBlock), "%s", REL_FILE_VOTE_BLOCK);
	BuildPath(Path_SM, g_sPathVoteReason, sizeof(g_sPathVoteReason), "%s", REL_FILE_VOTE_REASON);
	BuildPath(Path_SM, g_sPathAdminReason, sizeof(g_sPathAdminReason), "%s", REL_FILE_ADMIN_REASON);
	BuildPath(Path_SM, g_sPathAdminBanDurations, sizeof(g_sPathAdminBanDurations), "%s", REL_FILE_ADMIN_BAN_DURATIONS);
	BuildPath(Path_SM, g_sPathBan, sizeof(g_sPathBan), "%s", REL_FILE_BAN);
	BuildPath(Path_SM, g_sPathBanLastWrite, sizeof(g_sPathBanLastWrite), "%s", REL_FILE_BAN_LASTWRITE);
	BuildPath(Path_SM, g_sLog, sizeof(g_sLog), "logs/vote_kick.log");

	if( FileExists(REL_FILE_ANC_2) )
		strcopy(g_sPathAncBlock, sizeof(g_sPathAncBlock), REL_FILE_ANC_2);
	else if( FileExists(REL_FILE_ANC_1) )
		strcopy(g_sPathAncBlock, sizeof(g_sPathAncBlock), REL_FILE_ANC_1);

	// Initialize activity timestamps for connected clients so a hot plugin reload does not leave g_iTime_Offset[] at 0 and treat everyone as AFK
	int now = GetTime();
	for( int i = 1; i <= MaxClients; i++ )
	{
		if( IsClientInGame(i) )
			g_iTime_Offset[i] = now;
	}

	g_hCvarDelay.AddChangeHook(OnCvarChanged);
	g_hCvarTimeout.AddChangeHook(OnCvarChanged);
	g_hCvarAnnounceDelay.AddChangeHook(OnCvarChanged);
	g_hCvarKickTime.AddChangeHook(OnCvarChanged);
	g_hMinPlayers.AddChangeHook(OnCvarChanged);
	g_hCvarAccessFlag.AddChangeHook(OnCvarChanged);
	g_hCvarVetoFlag.AddChangeHook(OnCvarChanged);
	g_hCvarLog.AddChangeHook(OnCvarChanged);
	g_hCvarShowKickReason.AddChangeHook(OnCvarChanged);
	g_hCvarShowBots.AddChangeHook(OnCvarChanged);
	g_hCvarShowSelf.AddChangeHook(OnCvarChanged);
	g_hCvarShowVoteDetails.AddChangeHook(OnCvarChanged);
	g_hMinPlayersVersus.AddChangeHook(OnCvarChanged);
	if( g_hCvarGameMode != null )
		g_hCvarGameMode.AddChangeHook(OnCvarChanged);
	g_hCvarUseBanfile.AddChangeHook(OnCvarChanged);
	g_hCvarUseBanfileLog.AddChangeHook(OnCvarChanged);
	g_hCvarVersusInactiveTime.AddChangeHook(OnCvarChanged);
	g_hCvarInitiatorAnonymous.AddChangeHook(OnCvarChanged);
	g_hCvarOtherTeamInfoLevel.AddChangeHook(OnCvarChanged);
	g_hCvarShowAdminKickReason.AddChangeHook(OnCvarChanged);
	g_hCvarAdminAnonymous.AddChangeHook(OnCvarChanged);

	GetCvars();
}

public void OnCvarChangedVoteKickMenu(ConVar convar, const char[] oldValue, const char[] newValue)
{
	if( convar.IntValue != 0 ) // prevents black screen vote kick exploit
		convar.SetInt(0);
}

public void OnCvarChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	GetCvars();
}

// Recognizes standard two-team Versus and Scavenge gamemodes across L4D1 and L4D2 instead of only checking for string "versus"
bool IsVersusGameMode(const char[] sMode)
{
	return (strcmp(sMode, "versus", false) == 0
		|| strcmp(sMode, "teamversus", false) == 0
		|| strcmp(sMode, "scavenge", false) == 0
		|| strcmp(sMode, "teamscavenge", false) == 0
		|| strcmp(sMode, "mutation12", false) == 0   // Realism Versus
		|| strcmp(sMode, "mutation13", false) == 0   // Follow the Liter
		|| strcmp(sMode, "mutation15", false) == 0   // Versus Survival
		|| strcmp(sMode, "mutation18", false) == 0   // Bleed Out Versus
		|| strcmp(sMode, "mutation19", false) == 0   // Taaannnk!!
		|| strcmp(sMode, "community6", false) == 0); // Confogl
}

// Functionality moved from OnConfigsExecuted() to init-function to prevent a null-handle error in OnClientAuthorized() in case of a sm_votekick_use_banfile = 1 enablement mid-game via RCON
void InitBanSystem()
{
	// When sm_votekick_use_banfile is set to "1" for the first time, regex is initiated once in the life of this plugin instance
	//
	if( g_bBanSystemInitialized )
		return;

	g_hMapBans = new StringMap();

	// Regex to detect incorrect ban file entries -> these entries are omitted
	g_hRegexSteamid = CompileRegex("^STEAM_[0-5]:[01]:\\d+$");
	g_hRegexDigitsZero = CompileRegex("^\\d{0,}$");
	g_bBanSystemInitialized = true;
}

void GetCvars()
{
	g_iCvarDelay = g_hCvarDelay.IntValue;
	g_iCvarTimeout = g_hCvarTimeout.IntValue;
	g_fCvarAnnounceDelay = g_hCvarAnnounceDelay.FloatValue;
	g_iCvarKickTime = g_hCvarKickTime.IntValue;
	g_iMinPlayers = g_hMinPlayers.IntValue;
	g_iMinPlayersVersus = g_hMinPlayersVersus.IntValue;
	g_bCvarLog = g_hCvarLog.BoolValue;
	g_bCvarShowBots = g_hCvarShowBots.BoolValue;
	g_bCvarShowSelf = g_hCvarShowSelf.BoolValue;
	g_bCvarShowVoteDetails = g_hCvarShowVoteDetails.BoolValue;
	g_bCvarUseBanfileLog = g_hCvarUseBanfileLog.BoolValue;
	g_iCvarVersusInactiveTime = g_hCvarVersusInactiveTime.IntValue;
	g_bCvarInitiatorAnonymous = g_hCvarInitiatorAnonymous.BoolValue;
	g_bCvarAdminAnonymous = g_hCvarAdminAnonymous.BoolValue;
	g_iCvarVsOtherTeamInfoLevel = g_hCvarOtherTeamInfoLevel.IntValue;

	char sReq[32];
	g_hCvarVetoFlag.GetString(sReq, sizeof(sReq));
	g_iCvarVetoFlag = (sReq[0] == '\0') ? 0 : ReadFlagString(sReq);

	g_hCvarAccessFlag.GetString(sReq, sizeof(sReq));
	g_iCvarAccessFlag = (sReq[0] == '\0') ? 0 : ReadFlagString(sReq);


	bool bShowReasonPrev = g_bCvarShowKickReason;
	g_bCvarShowKickReason = g_hCvarShowKickReason.BoolValue;
	if( g_bConfigsExecuted && g_bCvarShowKickReason && !bShowReasonPrev )
		LoadReasonList();

	bool bShowAdminReasonPrev = g_bCvarShowAdminKickReason;
	g_bCvarShowAdminKickReason = g_hCvarShowAdminKickReason.BoolValue;
	if( g_bConfigsExecuted && g_bCvarShowAdminKickReason && !bShowAdminReasonPrev )
		LoadAdminReasonList();

	// Safely initialize and load the ban list immediately if sm_votekick_use_banfile is toggled on at runtime
	bool bUseBanfilePrev = g_bCvarUseBanfile;
	g_bCvarUseBanfile = g_hCvarUseBanfile.BoolValue;
	if( g_bConfigsExecuted && g_bCvarUseBanfile && !bUseBanfilePrev )
	{
		InitBanSystem();
		LoadBanList();
	}

	if( g_hCvarGameMode != null )
	{
		char gt[32];
		g_hCvarGameMode.GetString(gt, sizeof(gt));
		g_bIsVersus = IsVersusGameMode(gt);
	}
}

// Skips empty lines and "//" comments when reading list files (preventing blank lines from matching all players) and supports non-fatal logging for optional files
bool ReadFileToArrayList(const char[] sPath, ArrayList list, bool bClearList = true, bool bFatalOnError = true)
{
	char str[256];
	File hFile = OpenFile(sPath, "r");
	if( hFile == null )
	{
		if( bFatalOnError )
			SetFailState("Failed to open file: \"%s\". Check your installation!", sPath);
		else
			LogError("Failed to open file: \"%s\".", sPath);
		return false;
	}

	if( bClearList )
		list.Clear();

	while( !hFile.EndOfFile() && hFile.ReadLine(str, sizeof(str)) )
	{
		TrimString(str);
		if( str[0] == '\0' || strncmp(str, "//", 2) == 0 )
			continue;

		list.PushString(str);
	}

	delete hFile;
	return true;
}

void LoadBlockList()
{
	static int ft_block = -2, ft_anc_block = -2;
	int ft1 = GetFileTime(g_sPathVoteBlock, FileTime_LastChange);
	int ft2 = (g_sPathAncBlock[0] != '\0') ? GetFileTime(g_sPathAncBlock, FileTime_LastChange) : -1;

	if( ft_block != ft1 || ft_anc_block != ft2 )
	{
		ft_block = ft1;
		ft_anc_block = ft2;
		ReadFileToArrayList(g_sPathVoteBlock, g_hArrayVoteBlock, true, true);
		if( g_sPathAncBlock[0] != '\0' && ft2 != -1 )
			ReadFileToArrayList(g_sPathAncBlock, g_hArrayVoteBlock, false, false); // append
	}
}

// Validates every reason key against loaded translations whenever votekick_reason.txt is read instead of only once in OnPluginStart()
void LoadReasonList()
{
	static int ft_reason = -2;
	if( !g_bCvarShowKickReason )
		return;

	int ft = GetFileTime(g_sPathVoteReason, FileTime_LastChange);
	if( ft != ft_reason )
	{
		ft_reason = ft;
		ReadFileToArrayList(g_sPathVoteReason, g_hArrayVoteReason, true, true);

		char sReason[32];
		for( int i = 0; i < g_hArrayVoteReason.Length; i++ )
		{
			g_hArrayVoteReason.GetString(i, sReason, sizeof(sReason));
			if( !TranslationPhraseExists(sReason) )
				SetFailState("Translation phrase is missing: '%s'", sReason);
		}
	}
}

// Loads admin kick reasons from data/votekick_admin_kick_reason.txt (falling back to data/votekick_reason.txt if missing) when sm_votekick_show_admin_kick_reason is enabled
void LoadAdminReasonList()
{
	static int ft_admin_reason = -2;
	static bool bUsingFallback = false;
	if( !g_bCvarShowAdminKickReason )
		return;

	int ft = GetFileTime(g_sPathAdminReason, FileTime_LastChange);
	bool bFallback = (ft == -1);
	if( bFallback )
		ft = GetFileTime(g_sPathVoteReason, FileTime_LastChange);

	if( ft != ft_admin_reason || bFallback != bUsingFallback )
	{
		ft_admin_reason = ft;
		bUsingFallback = bFallback;
		ReadFileToArrayList(bFallback ? g_sPathVoteReason : g_sPathAdminReason, g_hArrayAdminReason, true, true);

		char sReason[32];
		for( int i = 0; i < g_hArrayAdminReason.Length; i++ )
		{
			g_hArrayAdminReason.GetString(i, sReason, sizeof(sReason));
			if( !TranslationPhraseExists(sReason) )
				SetFailState("Translation phrase is missing: '%s'", sReason);
		}
	}
}

// Validates and converts a duration string (plain minutes or d/h/m string like "2d 3h 30m") into minutes using shared regexes
bool BanDurationToMinutes(const char[] sDuration, int &iMinutes)
{
	iMinutes = 0;
	if( sDuration[0] == '\0' )
		return false;

	bool bDigitsDuration = (g_hRegexDigits.Match(sDuration) > 0);
	bool bDhmDuration = (!bDigitsDuration && g_hRegexStrDhm.Match(sDuration) > 0);
	if( !bDigitsDuration && !bDhmDuration )
		return false;

	if( bDigitsDuration )
	{
		iMinutes = StringToInt(sDuration);
		if( iMinutes > MAX_SAFE_BAN_MINUTES )
			iMinutes = MAX_SAFE_BAN_MINUTES;
	}
	else
	{
		char sSub[16];
		sSub[0] = '\0';
		int iDays = (g_hRegexStrDhm.GetSubString(1, sSub, sizeof(sSub), 0) && sSub[0] != '\0') ? StringToInt(sSub) : 0;
		sSub[0] = '\0';
		int iHours = (g_hRegexStrDhm.GetSubString(2, sSub, sizeof(sSub), 0) && sSub[0] != '\0') ? StringToInt(sSub) : 0;
		sSub[0] = '\0';
		int iMins = (g_hRegexStrDhm.GetSubString(3, sSub, sizeof(sSub), 0) && sSub[0] != '\0') ? StringToInt(sSub) : 0;

		if( iDays > (MAX_SAFE_BAN_MINUTES / 1440) )
			iDays = MAX_SAFE_BAN_MINUTES / 1440;
		if( iHours > (MAX_SAFE_BAN_MINUTES / 60) )
			iHours = MAX_SAFE_BAN_MINUTES / 60;
		if( iMins > MAX_SAFE_BAN_MINUTES )
			iMins = MAX_SAFE_BAN_MINUTES;

		iMinutes = iDays * 1440 + iHours * 60 + iMins;
		if( iMinutes > MAX_SAFE_BAN_MINUTES )
			iMinutes = MAX_SAFE_BAN_MINUTES;
	}

	return (iMinutes > 0);
}

// Loads optional admin ban durations from data/votekick_admin_ban_duration.txt (logs an info message and falls back to sm_votekick_kicktime if missing; ignores invalid entries)
void LoadAdminBanDurationList()
{
	static int ft_admin_ban_durations = -2;
	int ft = GetFileTime(g_sPathAdminBanDurations, FileTime_LastChange);
	if( ft == ft_admin_ban_durations )
		return;

	g_hArrayAdminBanDurations.Clear();
	ft_admin_ban_durations = ft;

	if( ft == -1 )
	{
		LogMessage("Optional file \"%s\" not found. Falling back to sm_votekick_kicktime.", g_sPathAdminBanDurations);
		return;
	}

	File hFile = OpenFile(g_sPathAdminBanDurations, "r");
	if( hFile == null )
	{
		LogError("Failed to open file: \"%s\". Falling back to sm_votekick_kicktime.", g_sPathAdminBanDurations);
		return;
	}

	char sLine[128];
	while( !hFile.EndOfFile() && hFile.ReadLine(sLine, sizeof(sLine)) )
	{
		int commentPos = StrContains(sLine, "//");
		if( commentPos != -1 )
			sLine[commentPos] = '\0';
		TrimString(sLine);
		if( sLine[0] == '\0' )
			continue;

		if( strcmp(sLine, "sm_votekick_kicktime", false) == 0 )
		{
			g_hArrayAdminBanDurations.Push(DURATION_CVAR_BANTIME);
		}
		else
		{
			int iMinutes = 0;
			if( BanDurationToMinutes(sLine, iMinutes) )
				g_hArrayAdminBanDurations.Push(iMinutes * 60);
		}
	}
	delete hFile;
}

public void OnMapStart()
{
	LoadBlockList();
	LoadAdminBanDurationList();
}

// Clean up pending announce-delay timer, undisplayed vote menu handle, and active vote flags on map change to prevent handle leaks and stuck votes
public void OnMapEnd()
{
	delete g_hVoteTimer;
	delete g_hPendingMenu;
	g_bConfigsExecuted = false;
	g_bVoteInProgress = false;
	g_bVoteDisplayed = false;
	g_bVoteActionHandled = false;
	g_bVeto = false;
	g_bVotepass = false;
	g_bVoteNoButtonPressed = false;
}

public void OnConfigsExecuted()
{
	g_bConfigsExecuted = true;

	// Re-enforce sv_vote_issue_kick_allowed = 0 after server/gamemode configs execute
	if( g_hCvarVoteKickAllowed != null && g_hCvarVoteKickAllowed.IntValue != 0 )
		g_hCvarVoteKickAllowed.SetInt(0);

	LoadReasonList();
	LoadAdminReasonList();

	if( g_bCvarUseBanfile )
	{
		InitBanSystem();
		LoadBanList();
	}
}

// Guard with (!g_bVeto && !g_bVotepass) to prevent duplicate chat announcements and log entries when two admins veto/pass simultaneously
public Action Command_Veto(int client, int args)
{
	if( g_bVoteInProgress && !g_bVeto && !g_bVotepass ) // IsVoteInProgress() is not working here (e.g. during AnnounceDelay before DisplayVote), sm bug?
	{
		if( !HasVetoAccessFlag(client) )
		{
			ReplyToCommand(client, "%t", "no_access");
			return Plugin_Handled;
		}
		g_bVeto = true;
		CPrintToChatAll("%t", "veto", client);
		LogVoteAction(client, "[VETO]");
		if( g_bVoteDisplayed )
			CancelVote();
	}
	return Plugin_Handled;
}

public Action Command_Votepass(int client, int args)
{
	if( g_bVoteInProgress && !g_bVeto && !g_bVotepass )
	{
		if( !HasVetoAccessFlag(client) )
		{
			ReplyToCommand(client, "%t", "no_access");
			return Plugin_Handled;
		}
		g_bVotepass = true;
		CPrintToChatAll("%t", "votepass", client);
		LogVoteAction(client, "[PASS]");
		if( g_bVoteDisplayed )
			CancelVote();
	}
	return Plugin_Handled;
}

public void OnAllPluginsLoaded()
{
	AddCommandListener(CheckVote, "callvote");
	if( !CommandExists("sm_voteban") )
		RegConsoleCmd("sm_voteban", Command_Votekick);
}

// Updated callback signature to match SourceMod's CommandListener typedef (const char[] command)
public Action CheckVote(int initiator, const char[] command, int args)
{
	if( initiator == 0 || !IsClientInGame(initiator) )
		return Plugin_Stop;

	char s[MAX_NAME_LENGTH];
	if( args >= 2 )
	{
		GetCmdArg(1, s, sizeof(s));
		if( strcmp(s, "Kick", false) == 0 )
		{
			GetCmdArg(2, s, sizeof(s));
			int userId = StringToInt(s);
			if( userId > 0 )
			{
				int target = GetClientOfUserId(userId);
				if( target > 0 && IsClientInGame(target) )
					StartVoteAccessCheck(initiator, target);
			}
			return Plugin_Stop;
		}
	}
	return Plugin_Continue;
}

// Restrict Versus vote initiation to active teams (Survivors / Infected) so Spectators cannot produce invalid logical team numbers
public Action Command_Votekick(int initiator, int args)
{
	if( initiator > 0 && IsClientInGame(initiator) )
	{
		if( g_bIsVersus && GetClientTeam(initiator) < 2 )
		{
			ReplyToCommand(initiator, "%t", "no_access");
			return Plugin_Handled;
		}
		CreateVotekickMenu(initiator);
	}
	return Plugin_Handled;
}

// Centralized Versus team check ensuring the initiator is on an active team (2 or 3) and the target is a teammate or Spectator, never an opponent
bool IsValidVersusTargetTeam(int initiator, int target)
{
	int iInitiatorTeam = GetClientTeam(initiator);
	if( iInitiatorTeam != 2 && iInitiatorTeam != 3 )
		return false;

	int iTargetTeam = GetClientTeam(target);
	return (iTargetTeam == iInitiatorTeam || iTargetTeam == 1); // allow to kick a spectator
}

void CreateVotekickMenu(int initiator)
{
	Menu menu = new Menu(Menu_Votekick, MENU_ACTIONS_DEFAULT);
	char name[MAX_NAME_LENGTH];
	char uid[12];
	char menuItem[96];
	char ip[32];
	char code[4];

	int iInitiatorTeam = GetClientTeam(initiator);

	for( int i = 1; i <= MaxClients; i++ )
	{
		if( !IsClientInGame(i) )
			continue;

		if( i == initiator && !g_bCvarShowSelf )
			continue;

		if( IsFakeClient(i) )
		{
			if( !g_bCvarShowBots || GetClientTeam(i) != 2 )
				continue;
		}

		if( g_bIsVersus && !IsValidVersusTargetTeam(initiator, i) ) // allow to kick teammates or a spectator
			continue;

		// Use IntToString instead of Format("%i", ...) and skip GetClientIP / GeoipCode3 lookups for bots
		IntToString(GetClientUserId(i), uid, sizeof(uid));
		if( GetClientName(i, name, sizeof(name)) )
		{
			NormalizeName(name, sizeof(name));

			if( !IsFakeClient(i) && GetClientIP(i, ip, sizeof(ip)) )
			{
				if( !GeoipCode3(ip, code) )
					strcopy(code, sizeof(code), "LAN");

				FormatEx(menuItem, sizeof(menuItem), " %s (%s)", name, code);
				menu.AddItem(uid, menuItem);
			}
			else
			{
				menu.AddItem(uid, name);
			}
		}
	}

	// Read active kick records directly as typed KickRecord structs from g_hMapKicks without string-to-int conversions
	char sSteam[64];
	KickRecord kickRecrd;
	int now = GetTime();
	int iInitiatorLogicalTeam = g_bIsVersus ? GetLogicalTeam(iInitiatorTeam) : 0;

	StringMapSnapshot hSnap = g_hMapKicks.Snapshot();
	if( hSnap != null )
	{
		for( int i = 0; i < hSnap.Length; i++ )
		{
			hSnap.GetKey(i, sSteam, sizeof(sSteam));
			if( !g_hMapKicks.GetArray(sSteam, kickRecrd, sizeof(KickRecord)) ) // active bans
				continue;

			int iRemaining = GetKickRemainingSeconds(kickRecrd, now);
			if( iRemaining < 0 ) // expired bans
			{
				g_hMapKicks.Remove(sSteam);
				continue;
			}

			// Hide admin kicks and active banfile entries from the regular !vk menu so only admins can lift them via !ak
			if( kickRecrd.isAdminKick )
				continue;

			if( g_bCvarUseBanfile && g_hMapBans != null )
			{
				BanRecord banRecrd;
				char sMatchedBanKey[64];
				if( FindBanEntry(sSteam, sMatchedBanKey, sizeof(sMatchedBanKey), banRecrd) && now < banRecrd.stopTime )
					continue;
			}

			// Add banned player to menu for possible unkick. Specific to Versus mode: Only the team (logical team number, see also GetLogicalTeam) that kicked the player can then unkick him again
			//
			if( !g_bIsVersus || iInitiatorLogicalTeam == kickRecrd.logicalTeam )
			{
				FormatEx(menuItem, sizeof(menuItem), "%s %s %T", g_sCharKicked, kickRecrd.name, "time_left", initiator, iRemaining / 60);
				menu.AddItem(sSteam, menuItem);
			}
		}
		delete hSnap;
	}

	// Delete menu handle if no eligible targets exist or if displaying the menu fails
	if( menu.ItemCount == 0 )
	{
		delete menu;
		CPrintToChat(initiator, "%t", "ak_no_targets");
		return;
	}

	menu.SetTitle("%T", "Player To Kick", initiator);
	if( !menu.Display(initiator, MENU_TIME_FOREVER) )
		delete menu;
}

public int Menu_Votekick(Menu menu, MenuAction action, int initiator, int target)
{
	switch( action )
	{
		case MenuAction_End:
			delete menu;

		case MenuAction_Select:
		{
			// Increased info buffer from 32 to 64 bytes to match SteamID key buffer size
			char info[64];
			if( menu.GetItem(target, info, sizeof(info)) )
			{
				if( strncmp(info, "STEAM_", 6, false) == 0 )
				{
					StartVoteAccessCheck_UnKick(initiator, info);
				}
				else
				{
					int userId = StringToInt(info);
					StartVoteAccessCheck(initiator, (userId > 0) ? GetClientOfUserId(userId) : 0);
				}
			}
		}
	}
	return 0;
}

// Re-verify kick expiration, admin/banfile protection, and initiator's logical team upon selection, and pass bSilentNoAccess by reference
void StartVoteAccessCheck_UnKick(int initiator, const char[] sSteam)
{
	if( IsVoteInProgress() || g_bVoteInProgress )
	{
		CPrintToChat(initiator, "%t", "other_vote");
		LogVoteAction(initiator, "[DENY] Reason: another vote is in progress.");
		return;
	}

	KickRecord kickRecrd;
	int now = GetTime();
	if( !g_hMapKicks.GetArray(sSteam, kickRecrd, sizeof(KickRecord)) || GetKickRemainingSeconds(kickRecrd, now) < 0 )
	{
		g_hMapKicks.Remove(sSteam);
		return;
	}

	if( kickRecrd.isAdminKick )
	{
		CPrintToChat(initiator, "%t", "no_access");
		return;
	}

	if( g_bCvarUseBanfile && g_hMapBans != null )
	{
		BanRecord banRecrd;
		char sMatchedBanKey[64];
		if( FindBanEntry(sSteam, sMatchedBanKey, sizeof(sMatchedBanKey), banRecrd) && now < banRecrd.stopTime )
		{
			CPrintToChat(initiator, "%t", "no_access");
			return;
		}
	}

	if( g_bIsVersus )
	{
		int iTeam = GetClientTeam(initiator);
		if( (iTeam != 2 && iTeam != 3) || GetLogicalTeam(iTeam) != kickRecrd.logicalTeam )
		{
			CPrintToChat(initiator, "%t", "no_access");
			return;
		}
	}

	bool bSilentNoAccess = false;
	if( !IsVoteAllowed(initiator, -1, bSilentNoAccess) )
	{
		if( bSilentNoAccess )
		{
			// silence, no need to inform everyone except the initiator (e.g. that he voted too often), this behavior is the same as the L4D votekick engine
			return;
		}
		else
		{
			CPrintToChatAll("%t", "no_access_specific_unkick", initiator, kickRecrd.name); // "%s tried to use votekick against %s, but has no access."
			LogVoteAction(initiator, "[NO ACCESS]");
			if( g_bCvarLog )
				LogToFileEx(g_sLog, "[TRIED] to un-kick against: %s", kickRecrd.name);
			return;
		}
	}

	StartVoteUnKick(initiator, sSteam, kickRecrd.name);
}

void StartVoteAccessCheck(int initiator, int target)
{
	if( IsVoteInProgress() || g_bVoteInProgress )
	{
		CPrintToChat(initiator, "%t", "other_vote");
		LogVoteAction(initiator, "[DENY] Reason: another vote is in progress.");
		return;
	}

	if( target <= 0 || !IsClientInGame(target) )
	{
		CPrintToChat(initiator, "%t", "not_in_game"); // "Client is already disconnected."
		return;
	}

	bool bSilentNoAccess = false;
	if( !IsVoteAllowed(initiator, target, bSilentNoAccess) )
	{
		if( bSilentNoAccess )
		{
			// silence, no need to inform everyone except the initiator (e.g. that he voted too often), this behavior is the same as the L4D votekick engine
			return;
		}
		else
		{
			char name[MAX_NAME_LENGTH];
			GetClientName(target, name, sizeof(name));
			CPrintToChatAll("%t", "no_access_specific", initiator, name); // "%s tried to use votekick against %s, but has no access."
			LogVoteAction(initiator, "[NO ACCESS]");
			LogVoteAction(target, "[TRIED] to kick against:");
			return;
		}
	}

	if( g_bCvarShowKickReason )
	{
		g_iKickTarget[initiator] = GetClientUserId(target);
		ShowMenuReason(initiator);
	}
	else
	{
		StartVoteKick(initiator, target);
	}
}

void ShowMenuReason(int initiator)
{
	char sReason[64];
	Menu menu = new Menu(Menu_Reason, MENU_ACTIONS_DEFAULT);

	for( int i = 0; i < g_hArrayVoteReason.Length; i++ )
	{
		g_hArrayVoteReason.GetString(i, sReason, sizeof(sReason));
		Format(sReason, sizeof(sReason), "%T", sReason, initiator);
		menu.AddItem("", sReason);
	}
	menu.SetTitle("%T:", "Reason_Menu", initiator);
	menu.Display(initiator, MENU_TIME_FOREVER);
}

public int Menu_Reason(Menu menu, MenuAction action, int initiator, int iReason)
{
	switch( action )
	{
		case MenuAction_End:
			delete menu;

		case MenuAction_Cancel:
		{
			// initiator (id: initiator) has decided not to start the vote (Cancel) -> 
			// his 60-second penalty set in IsVoteAllowed is therefore reduced, allowing him to reopen the VK menu shortly afterwards
			// The remaining delay is to avoid stressing the server (2 seconds should be enough) by intentionally spamming the command to open the menu.
			//
			// Offset g_iLastTime relative to GetTime() so 2 seconds of cooldown remain instead of setting Unix timestamp 2 (1970)
			if( initiator > 0 && IsClientInGame(initiator) && g_iCvarDelay > 2 )
				g_iLastTime[initiator] = GetTime() - g_iCvarDelay + 2;
		}

		case MenuAction_Select:
		{
			// In the case of g_bCvarShowKickReason == true, it is not properly checked whether a vote is already running. So let's take a look here before we start another one in parallel
			if( IsVoteInProgress() || g_bVoteInProgress )
			{
				CPrintToChat(initiator, "%t", "other_vote");
				LogVoteAction(initiator, "[DENY] Reason: another vote is in progress.");
				return 0;
			}

			int target = (g_iKickTarget[initiator] > 0) ? GetClientOfUserId(g_iKickTarget[initiator]) : 0;
			if( target <= 0 || !IsClientInGame(target) )
			{
				CPrintToChat(initiator, "%t", "not_in_game"); // "Client is already disconnected."
				return 0;
			}

			// Before voting starts, check also if target is still on the same team as initiator (or spectator), as the Reason menu can be open forever before initiator selects
			//
			// Use IsValidVersusTargetTeam() to allow kicking Spectators and reject votes if the initiator switched to Spectator while the menu was open
			if( g_bIsVersus && !IsValidVersusTargetTeam(initiator, target) )
				return 0;

			g_iReason = iReason;
			StartVoteKick(initiator, target);
		}
	}
	return 0;
}

// Clears the stored sm_ak menu selection state for the given admin slot
void ResetAdminKickSession(int client)
{
	g_AdminKick[client].targetUserId = 0;
	g_AdminKick[client].duration = 0;
	g_AdminKick[client].targetSteam[0] = '\0';
	g_AdminKick[client].targetName[0] = '\0';
	g_AdminKick[client].targetIP[0] = '\0';
	g_AdminKick[client].targetCountry[0] = '\0';
	g_AdminKick[client].reason[0] = '\0';
}

// Returns remaining seconds for an in-memory kick using either its explicit admin duration or g_iCvarKickTime
int GetKickRemainingSeconds(KickRecord kickRecrd, int now)
{
	int iLimit = (kickRecrd.duration > 0) ? kickRecrd.duration : g_iCvarKickTime;
	return iLimit - (now - kickRecrd.timestamp);
}

// Looks up an in-memory kick entry under both STEAM_0: and STEAM_1: universe prefixes
bool FindKickEntry(const char[] sSteam, char[] sMatchedKey, int keyMaxLen, KickRecord kickRecrd)
{
	if( g_hMapKicks.GetArray(sSteam, kickRecrd, sizeof(KickRecord)) )
	{
		strcopy(sMatchedKey, keyMaxLen, sSteam);
		return true;
	}

	if( strncmp(sSteam, "STEAM_", 6, false) == 0 && (sSteam[6] == '0' || sSteam[6] == '1') )
	{
		char sAlt[64];
		strcopy(sAlt, sizeof(sAlt), sSteam);
		sAlt[6] = (sSteam[6] == '1') ? '0' : '1';
		if( g_hMapKicks.GetArray(sAlt, kickRecrd, sizeof(KickRecord)) )
		{
			strcopy(sMatchedKey, keyMaxLen, sAlt);
			return true;
		}
	}
	return false;
}

// Strips commas, comment markers, and control characters from banfile self-notes to keep CSV parsing intact
void NormalizeBanfileSelfNote(char[] sSelfNote)
{
	ReplaceString(sSelfNote, 64, ",", ";");
	ReplaceString(sSelfNote, 64, "//", "/");
	int i = 0, j = 0;
	while( sSelfNote[i] != '\0' )
	{
		if( sSelfNote[i] >= 32 || (sSelfNote[i] & 0x80) != 0 )
			sSelfNote[j++] = sSelfNote[i];
		i++;
	}
	sSelfNote[j] = '\0';
	TrimString(sSelfNote);
}

// Formats remaining ban duration in days (>= 24h) or minutes (< 24h) for unban menu items
void FormatRemainingMenuTag(int client, int iRemainingSeconds, char[] sTag, int maxlen)
{
	if( iRemainingSeconds >= 86400 )
		FormatEx(sTag, maxlen, "%T", "ak_days_left", client, iRemainingSeconds / 86400);
	else
		FormatEx(sTag, maxlen, "%T", "time_left", client, iRemainingSeconds / 60);
}

// Enforces root protection, admin immunity comparison, and sm_votekick_show_self for sm_ak targets
bool IsAdminKickTargetAllowed(int admin, int target)
{
	if( admin == target )
		return g_bCvarShowSelf;

	if( IsClientRootAdmin(target) )
	{
		CPrintToChat(admin, "%t", "no_access_immunity");
		LogVoteAction(admin, "[ADMIN KICK DENY] Reason: target is root admin.");
		return false;
	}

	if( !IsClientRootAdmin(admin) )
	{
		int iAdminImmunity = GetImmunityLevel(admin);
		int iTargetImmunity = GetImmunityLevel(target);
		if( iAdminImmunity < iTargetImmunity )
		{
			CPrintToChat(admin, "%t", "no_access_immunity");
			LogVoteAction(admin, "[ADMIN KICK DENY] Reason: Target immunity (%i) is higher than admin (%i).", iTargetImmunity, iAdminImmunity);
			return false;
		}
	}
	return true;
}

// Entry point for sm_ak / sm_adminkick: verifies admin access (sm_votekick_vetoflag) and opens the menu
public Action Command_AdminKick(int admin, int args)
{
	if( admin == 0 )
	{
		ReplyToCommand(admin, "[SM] Command is in-game only.");
		return Plugin_Handled;
	}

	if( !IsClientInGame(admin) )
		return Plugin_Handled;

	if( !HasAdminKickAccessFlag(admin) )
	{
		CPrintToChat(admin, "%t", "no_access");
		LogVoteAction(admin, "[ADMIN KICK DENY] Reason: no access.");
		return Plugin_Handled;
	}

	CreateAdminKickMenu(admin);
	return Plugin_Handled;
}

// Builds the sm_ak target menu: active players -> unsorted votekicks -> admin kicks/bans sorted newest first
void CreateAdminKickMenu(int admin)
{
	Menu menu = new Menu(Menu_AdminKick_Player, MENU_ACTIONS_DEFAULT);
	char name[MAX_NAME_LENGTH];
	char uid[12];
	char menuItem[128];
	char ip[32];
	char code[4];
	char sTimeTag[32];

	// 1. Add all connected human players regardless of game mode or team
	for( int i = 1; i <= MaxClients; i++ )
	{
		if( !IsClientInGame(i) || IsFakeClient(i) )
			continue;

		if( i == admin && !g_bCvarShowSelf )
			continue;

		IntToString(GetClientUserId(i), uid, sizeof(uid));
		if( GetClientName(i, name, sizeof(name)) )
		{
			NormalizeName(name, sizeof(name));

			if( GetClientIP(i, ip, sizeof(ip)) )
			{
				if( !GeoipCode3(ip, code) )
					strcopy(code, sizeof(code), "LAN");

				FormatEx(menuItem, sizeof(menuItem), " %s (%s)", name, code);
				menu.AddItem(uid, menuItem);
			}
			else
			{
				menu.AddItem(uid, name);
			}
		}
	}

	// 2. Add active player votekicks unsorted, and collect in-memory admin kicks for sorting
	ArrayList hAdminBans = new ArrayList(sizeof(AdminUnbanEntry));
	AdminUnbanEntry unbanEntry;
	char sSteam[64];
	KickRecord kickRecrd;
	int now = GetTime();

	StringMapSnapshot hKickSnap = g_hMapKicks.Snapshot();
	if( hKickSnap != null )
	{
		for( int i = 0; i < hKickSnap.Length; i++ )
		{
			hKickSnap.GetKey(i, sSteam, sizeof(sSteam));
			if( !g_hMapKicks.GetArray(sSteam, kickRecrd, sizeof(KickRecord)) )
				continue;

			int iRemaining = GetKickRemainingSeconds(kickRecrd, now);
			if( iRemaining < 0 )
			{
				g_hMapKicks.Remove(sSteam);
				continue;
			}

			FormatRemainingMenuTag(admin, iRemaining, sTimeTag, sizeof(sTimeTag));
			FormatEx(menuItem, sizeof(menuItem), "%s %s %s", g_sCharKicked, kickRecrd.name, sTimeTag);
			if( !kickRecrd.isAdminKick )
			{
				menu.AddItem(sSteam, menuItem);
			}
			else
			{
				unbanEntry.timestamp = kickRecrd.timestamp;
				strcopy(unbanEntry.steam, sizeof(unbanEntry.steam), sSteam);
				strcopy(unbanEntry.menuItem, sizeof(unbanEntry.menuItem), menuItem);
				hAdminBans.PushArray(unbanEntry, sizeof(AdminUnbanEntry));
			}
		}
		delete hKickSnap;
	}

	// 3. Collect active file-based bans (when sm_votekick_use_banfile == 1), avoiding duplicates with g_hMapKicks
	if( g_bCvarUseBanfile && g_hMapBans != null )
	{
		BanRecord banRecrd;
		char sMatchedKickKey[64];
		StringMapSnapshot hBanSnap = g_hMapBans.Snapshot();
		if( hBanSnap != null )
		{
			for( int i = 0; i < hBanSnap.Length; i++ )
			{
				hBanSnap.GetKey(i, sSteam, sizeof(sSteam));
				if( !g_hMapBans.GetArray(sSteam, banRecrd, sizeof(BanRecord)) )
					continue;

				int iRemaining = banRecrd.stopTime - now;
				if( iRemaining <= 0 )
				{
					g_hMapBans.Remove(sSteam);
					SaveBanList(true, sSteam);
					continue;
				}

				if( FindKickEntry(sSteam, sMatchedKickKey, sizeof(sMatchedKickKey), kickRecrd) && GetKickRemainingSeconds(kickRecrd, now) >= 0 )
					continue;

				FormatRemainingMenuTag(admin, iRemaining, sTimeTag, sizeof(sTimeTag));
				unbanEntry.timestamp = banRecrd.startTime;
				strcopy(unbanEntry.steam, sizeof(unbanEntry.steam), sSteam);
				FormatEx(unbanEntry.menuItem, sizeof(unbanEntry.menuItem), "%s %s %s", g_sCharKicked, (banRecrd.selfNote[0] != '\0') ? banRecrd.selfNote : sSteam, sTimeTag);
				hAdminBans.PushArray(unbanEntry, sizeof(AdminUnbanEntry));
			}
			delete hBanSnap;
		}
	}

	// 4. Sort admin kicks/bans descending by kick timestamp (most recent first) and append below votekicks
	if( hAdminBans.Length > 1 )
		SortADTArrayCustom(hAdminBans, SortAdminUnbanDesc);

	for( int i = 0; i < hAdminBans.Length; i++ )
	{
		hAdminBans.GetArray(i, unbanEntry, sizeof(AdminUnbanEntry));
		menu.AddItem(unbanEntry.steam, unbanEntry.menuItem);
	}
	delete hAdminBans;

	if( menu.ItemCount == 0 )
	{
		delete menu;
		CPrintToChat(admin, "%t", "ak_no_targets");
		return;
	}

	menu.SetTitle("%T", "ak_player_title", admin);
	if( !menu.Display(admin, MENU_TIME_FOREVER) )
		delete menu;
}

public int SortAdminUnbanDesc(int index1, int index2, Handle array, Handle hndl)
{
	AdminUnbanEntry e1, e2;
	view_as<ArrayList>(array).GetArray(index1, e1, sizeof(AdminUnbanEntry));
	view_as<ArrayList>(array).GetArray(index2, e2, sizeof(AdminUnbanEntry));
	if( e1.timestamp > e2.timestamp )
		return -1;
	return (e1.timestamp < e2.timestamp) ? 1 : 0;
}

public int Menu_AdminKick_Player(Menu menu, MenuAction action, int admin, int item)
{
	switch( action )
	{
		case MenuAction_End:
			delete menu;

		case MenuAction_Select:
		{
			if( !IsClientInGame(admin) || !HasAdminKickAccessFlag(admin) )
				return 0;

			char info[64];
			if( !menu.GetItem(item, info, sizeof(info)) )
				return 0;

			if( strncmp(info, "STEAM_", 6, false) == 0 )
			{
				ExecuteAdminUnKick(admin, info);
			}
			else
			{
				int userId = StringToInt(info);
				int target = (userId > 0) ? GetClientOfUserId(userId) : 0;
				if( target <= 0 || !IsClientInGame(target) || IsFakeClient(target) )
				{
					CPrintToChat(admin, "%t", "not_in_game");
					return 0;
				}

				if( !IsAdminKickTargetAllowed(admin, target) )
					return 0;

				ResetAdminKickSession(admin);
				g_AdminKick[admin].targetUserId = GetClientUserId(target);
				GetClientName(target, g_AdminKick[admin].targetName, MAX_NAME_LENGTH);
				if( !GetClientAuthId(target, AuthId_Steam2, g_AdminKick[admin].targetSteam, AK_STEAM_LEN) )
					g_AdminKick[admin].targetSteam[0] = '\0';
				if( !GetClientIP(target, g_AdminKick[admin].targetIP, AK_IP_LEN) )
					strcopy(g_AdminKick[admin].targetIP, AK_IP_LEN, "0.0.0.0");
				if( !GeoipCode3(g_AdminKick[admin].targetIP, g_AdminKick[admin].targetCountry) )
					strcopy(g_AdminKick[admin].targetCountry, AK_COUNTRY_LEN, "LAN");

				if( g_bCvarShowAdminKickReason )
				{
					LoadAdminReasonList();
					if( g_hArrayAdminReason.Length > 0 )
					{
						ShowAdminReasonMenu(admin);
						return 0;
					}
				}
				ShowAdminBanDurationMenu(admin);
			}
		}
	}
	return 0;
}

// Displays the optional sm_ak kick reason menu populated from data/votekick_admin_kick_reason.txt (or data/votekick_reason.txt if missing)
void ShowAdminReasonMenu(int admin)
{
	Menu menu = new Menu(Menu_AdminKick_Reason, MENU_ACTIONS_DEFAULT);
	menu.ExitBackButton = true;

	char sKey[32], sDisplay[64];
	for( int i = 0; i < g_hArrayAdminReason.Length; i++ )
	{
		g_hArrayAdminReason.GetString(i, sKey, sizeof(sKey));
		FormatEx(sDisplay, sizeof(sDisplay), "%T", sKey, admin);
		menu.AddItem(sKey, sDisplay);
	}

	menu.SetTitle("%T:", "Reason_Menu", admin);
	if( !menu.Display(admin, MENU_TIME_FOREVER) )
		delete menu;
}

public int Menu_AdminKick_Reason(Menu menu, MenuAction action, int admin, int param2)
{
	switch( action )
	{
		case MenuAction_End:
			delete menu;

		case MenuAction_Cancel:
		{
			if( param2 == MenuCancel_ExitBack && admin > 0 && IsClientInGame(admin) && HasAdminKickAccessFlag(admin) )
				CreateAdminKickMenu(admin);
		}

		case MenuAction_Select:
		{
			if( !IsClientInGame(admin) || !HasAdminKickAccessFlag(admin) )
				return 0;

			char sKey[32];
			if( menu.GetItem(param2, sKey, sizeof(sKey)) )
			{
				strcopy(g_AdminKick[admin].reason, AK_REASON_LEN, sKey);
				ShowAdminBanDurationMenu(admin);
			}
		}
	}
	return 0;
}

// Appends a localized singular/plural duration component (e.g., "1 day" or "30 days") to sBuffer
void AppendDurationPart(int client, int iValue, const char[] sKeyOne, const char[] sKeyMany, char[] sBuffer, int maxlen)
{
	if( iValue <= 0 )
		return;

	char sPart[32];
	if( iValue == 1 )
		FormatEx(sPart, sizeof(sPart), "%T", sKeyOne, client);
	else
		FormatEx(sPart, sizeof(sPart), "%T", sKeyMany, client, iValue);

	if( sBuffer[0] != '\0' )
		StrCat(sBuffer, maxlen, " ");
	StrCat(sBuffer, maxlen, sPart);
}

// Formats an arbitrary duration in seconds into a localized human-readable label for the sm_ak ban duration menu
void FormatAdminBanDurationLabel(int client, int iSeconds, char[] sBuffer, int maxlen)
{
	sBuffer[0] = '\0';
	int iRem = iSeconds;

	int iDays = iRem / 86400;
	iRem %= 86400;
	int iHours = iRem / 3600;
	iRem %= 3600;
	int iMinutes = iRem / 60;
	int iSecs = iRem % 60;

	AppendDurationPart(client, iDays, "ak_unit_day_1", "ak_unit_days", sBuffer, maxlen);
	AppendDurationPart(client, iHours, "ak_unit_hour_1", "ak_unit_hours", sBuffer, maxlen);
	AppendDurationPart(client, iMinutes, "ak_unit_min_1", "ak_unit_mins", sBuffer, maxlen);
	AppendDurationPart(client, iSecs, "ak_unit_sec_1", "ak_unit_secs", sBuffer, maxlen);
}

// Displays the sm_ak ban duration menu populated from data/votekick_admin_ban_duration.txt (skipping the menu if missing, empty, or <= 1 unique entry)
void ShowAdminBanDurationMenu(int admin)
{
	LoadAdminBanDurationList();

	ArrayList hAddedSecs = new ArrayList();
	for( int i = 0; i < g_hArrayAdminBanDurations.Length; i++ )
	{
		int iRaw = g_hArrayAdminBanDurations.Get(i);
		int iSec = (iRaw == DURATION_CVAR_BANTIME) ? g_iCvarKickTime : iRaw;
		if( iSec <= 0 )
			continue;

		// Skip duplicate resolved durations (e.g. when sm_votekick_kicktime matches another configured entry)
		if( hAddedSecs.FindValue(iSec) != -1 )
			continue;

		hAddedSecs.Push(iSec);
	}

	// Skip the duration selection menu if votekick_admin_ban_duration.txt is missing/empty (use sm_votekick_kicktime) or contains only 1 entry
	if( hAddedSecs.Length <= 1 )
	{
		g_AdminKick[admin].duration = (hAddedSecs.Length == 1) ? hAddedSecs.Get(0) : g_iCvarKickTime;
		delete hAddedSecs;
		ExecuteAdminKick(admin);
		return;
	}

	Menu menu = new Menu(Menu_AdminKick_BanDuration, MENU_ACTIONS_DEFAULT);
	menu.ExitBackButton = true;

	char sSec[16], sDisplay[64];
	for( int i = 0; i < hAddedSecs.Length; i++ )
	{
		int iSec = hAddedSecs.Get(i);
		IntToString(iSec, sSec, sizeof(sSec));
		FormatAdminBanDurationLabel(admin, iSec, sDisplay, sizeof(sDisplay));
		menu.AddItem(sSec, sDisplay);
	}
	delete hAddedSecs;

	menu.SetTitle("%T", "ak_duration_title", admin);
	if( !menu.Display(admin, MENU_TIME_FOREVER) )
		delete menu;
}

public int Menu_AdminKick_BanDuration(Menu menu, MenuAction action, int admin, int param2)
{
	switch( action )
	{
		case MenuAction_End:
			delete menu;

		case MenuAction_Cancel:
		{
			if( param2 == MenuCancel_ExitBack && admin > 0 && IsClientInGame(admin) && HasAdminKickAccessFlag(admin) )
			{
				if( g_bCvarShowAdminKickReason && g_hArrayAdminReason.Length > 0 )
					ShowAdminReasonMenu(admin);
				else
					CreateAdminKickMenu(admin);
			}
		}

		case MenuAction_Select:
		{
			if( !IsClientInGame(admin) || !HasAdminKickAccessFlag(admin) )
				return 0;

			char sSec[16];
			if( menu.GetItem(param2, sSec, sizeof(sSec)) )
			{
				g_AdminKick[admin].duration = StringToInt(sSec);
				ExecuteAdminKick(admin);
			}
		}
	}
	return 0;
}

// Announces and executes the admin kick, stores the temporary ban in memory (and persists it to votekick_ban.txt when enabled), and logs the action
void ExecuteAdminKick(int admin)
{
	if( g_AdminKick[admin].targetName[0] == '\0' )
		return;

	bool bAdmKickReason = (g_bCvarShowAdminKickReason && g_AdminKick[admin].reason[0] != '\0');
	int iDuration = (g_AdminKick[admin].duration > 0) ? g_AdminKick[admin].duration : g_iCvarKickTime;
	int now = GetTime();

	bool bAdminAnon = (g_bCvarAdminAnonymous || !TranslationPhraseExists("ak_chat_kicked_named"));

	// 1. Announce kick to all players on the server (anonymized as console by default, or showing admin name when sm_votekick_admin_anonymous = 0)
	if( bAdminAnon )
	{
		if( bAdmKickReason )
			CPrintToChatAll("%t. %t %t", "ak_chat_kicked", g_AdminKick[admin].targetName, "Reason", g_AdminKick[admin].reason);
		else
			CPrintToChatAll("%t", "ak_chat_kicked", g_AdminKick[admin].targetName);
	}
	else
	{
		char sAdminName[MAX_NAME_LENGTH];
		if( !GetClientName(admin, sAdminName, sizeof(sAdminName)) )
			strcopy(sAdminName, sizeof(sAdminName), "Admin");

		if( bAdmKickReason )
			CPrintToChatAll("%t. %t %t", "ak_chat_kicked_named", g_AdminKick[admin].targetName, sAdminName, "Reason", g_AdminKick[admin].reason);
		else
			CPrintToChatAll("%t", "ak_chat_kicked_named", g_AdminKick[admin].targetName, sAdminName);
	}

	// 2. Store temporary ban in memory, and also save to votekick_ban.txt when sm_votekick_use_banfile is enabled (otherwise kept in memory only)
	bool bWrittenToBanfile = false;
	if( strncmp(g_AdminKick[admin].targetSteam, "STEAM_", 6, false) == 0 && iDuration > 0 )
	{
		// Clamp duration so 32-bit Unix stop timestamps never overflow past INT_MAX (year 2038)
		int iMaxSafeSec = 2147483647 - now;
		if( iDuration > iMaxSafeSec )
			iDuration = iMaxSafeSec;

		KickRecord kickRecrd;
		char sExistingKey[64];
		if( FindKickEntry(g_AdminKick[admin].targetSteam, sExistingKey, sizeof(sExistingKey), kickRecrd) )
			g_hMapKicks.Remove(sExistingKey);

		if( g_bCvarUseBanfile )
		{
			InitBanSystem();
			LoadBanList();

			BanRecord banRecrd;
			if( FindBanEntry(g_AdminKick[admin].targetSteam, sExistingKey, sizeof(sExistingKey), banRecrd) )
				g_hMapBans.Remove(sExistingKey);

			int iMinutes = (iDuration + 59) / 60;
			if( iMinutes < 1 )
				iMinutes = 1;
			if( iMinutes > (iMaxSafeSec / 60) )
				iMinutes = iMaxSafeSec / 60;

			banRecrd.startTime = now;
			banRecrd.stopTime = now + (iMinutes * 60);
			if( bAdmKickReason )
				FormatEx(banRecrd.selfNote, sizeof(banRecrd.selfNote), "%s [%s]", g_AdminKick[admin].targetName, g_AdminKick[admin].reason);
			else
				strcopy(banRecrd.selfNote, sizeof(banRecrd.selfNote), g_AdminKick[admin].targetName);
			NormalizeBanfileSelfNote(banRecrd.selfNote);

			g_hMapBans.SetArray(g_AdminKick[admin].targetSteam, banRecrd, sizeof(BanRecord), true);
			SaveBanList();
			bWrittenToBanfile = true;
		}
		else
		{
			kickRecrd.timestamp = now;
			kickRecrd.duration = iDuration;
			kickRecrd.logicalTeam = 0;
			kickRecrd.isAdminKick = true;
			strcopy(kickRecrd.name, sizeof(kickRecrd.name), g_AdminKick[admin].targetName);
			g_hMapKicks.SetArray(g_AdminKick[admin].targetSteam, kickRecrd, sizeof(KickRecord), true);
		}
	}

	// 3. Kick player after 0.5s delay so they receive the chat message first, passing the reason if enabled
	int iTarget = (g_AdminKick[admin].targetUserId > 0) ? GetClientOfUserId(g_AdminKick[admin].targetUserId) : 0;
	if( iTarget > 0 && IsClientInGame(iTarget) )
	{
		DataPack pack = new DataPack();
		pack.WriteCell(g_AdminKick[admin].targetUserId);
		pack.WriteCell(bAdminAnon ? 1 : 2); // 1 = Anonymous Admin Kick, 2 = Named Admin Kick
		pack.WriteString(bAdmKickReason ? g_AdminKick[admin].reason : "");
		CreateTimer(0.5, TimerKickClient, pack, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
	}

	// 4. Log admin kick action
	if( g_bCvarLog )
	{
		char sDurationText[128];
		FormatDuration(iDuration, sDurationText, sizeof(sDurationText));
		LogVoteAction(admin, "[ADMIN KICK] by");
		LogToFileEx(
			g_sLog,
			"[ADMIN KICKED] %s (%s | [%s] %s) | Duration: %s | Banfile: %s | Reason: %s",
			g_AdminKick[admin].targetName,
			(g_AdminKick[admin].targetSteam[0] != '\0') ? g_AdminKick[admin].targetSteam : "UNKNOWN",
			g_AdminKick[admin].targetCountry,
			g_AdminKick[admin].targetIP,
			sDurationText,
			bWrittenToBanfile ? "Yes" : "No",
			bAdmKickReason ? g_AdminKick[admin].reason : "N/A"
		);
	}

	ResetAdminKickSession(admin);
}

// Removes an active kick/ban from memory and/or votekick_ban.txt, announces the unban (publicly within sm_votekick_kicktime, otherwise privately in green to the admin), and logs the action
void ExecuteAdminUnKick(int admin, const char[] sSteam)
{
	KickRecord kickRecrd;
	char sMatchedKickKey[64];
	bool bFoundKick = FindKickEntry(sSteam, sMatchedKickKey, sizeof(sMatchedKickKey), kickRecrd);

	BanRecord banRecrd;
	char sMatchedBanKey[64];
	bool bFoundFileBan = (g_bCvarUseBanfile && g_hMapBans != null && FindBanEntry(sSteam, sMatchedBanKey, sizeof(sMatchedBanKey), banRecrd));

	if( !bFoundKick && !bFoundFileBan )
		return;

	char sRemovedName[64];
	sRemovedName[0] = '\0';
	int iBanCreatedTime = 0;

	if( bFoundKick )
	{
		strcopy(sRemovedName, sizeof(sRemovedName), kickRecrd.name);
		iBanCreatedTime = kickRecrd.timestamp;
		g_hMapKicks.Remove(sMatchedKickKey);
	}

	if( bFoundFileBan )
	{
		if( sRemovedName[0] == '\0' && banRecrd.selfNote[0] != '\0' )
			strcopy(sRemovedName, sizeof(sRemovedName), banRecrd.selfNote);
		if( !bFoundKick || banRecrd.startTime > iBanCreatedTime )
			iBanCreatedTime = banRecrd.startTime;
		g_hMapBans.Remove(sMatchedBanKey);
		SaveBanList(true, sMatchedBanKey);
	}

	if( sRemovedName[0] == '\0' )
		strcopy(sRemovedName, sizeof(sRemovedName), sSteam);

	if( (GetTime() - iBanCreatedTime) <= g_iCvarKickTime )
	{
		if( g_bCvarAdminAnonymous || !TranslationPhraseExists("ak_chat_unkicked_named") )
		{
			CPrintToChatAll("%t", "ak_chat_unkicked", sRemovedName);
		}
		else
		{
			char sAdminName[MAX_NAME_LENGTH];
			if( admin <= 0 || !IsClientInGame(admin) || !GetClientName(admin, sAdminName, sizeof(sAdminName)) )
				strcopy(sAdminName, sizeof(sAdminName), "Admin");

			CPrintToChatAll("%t", "ak_chat_unkicked_named", sRemovedName, sAdminName);
		}
	}
	else if( admin > 0 && IsClientInGame(admin) )
	{
		CPrintToChat(admin, "%t", "ak_chat_unkicked_admin", sRemovedName);
	}

	if( g_bCvarLog )
	{
		LogVoteAction(admin, "[ADMIN UN-KICK] by");
		LogToFileEx(g_sLog, "[ADMIN UN-KICKED] %s (%s)", sRemovedName, sSteam);
	}
}


int GetRealClientCount()
{
	int cnt = 0;
	for( int i = 1; i <= MaxClients; i++ )
	{
		// When sm_votekick_show_bots == 1, count only Survivor bots (Team 2) and exclude spawned Infected bots
		if( IsClientInGame(i) && (!IsFakeClient(i) || (g_bCvarShowBots && GetClientTeam(i) == 2)) )
			cnt++;
	}
	return cnt;
}

//	Versus: count members of initiator team
// 
int GetRealTeamClientCount(int iTeam)
{
	int cnt = 0;
	for( int i = 1; i <= MaxClients; i++ )
	{
		if( IsClientInGame(i) && GetClientTeam(i) == iTeam && (!IsFakeClient(i) || (g_bCvarShowBots && iTeam == 2)) ) // Versus: get only number of members of team of initiator of votekick
			cnt++;
	}
	return cnt;
}

// Enforces Versus team eligibility centrally (blocking "callvote Kick <userid>" console exploits against opponents) and returns bSilentNoAccess by reference
bool IsVoteAllowed(int initiator, int target, bool &bSilentNoAccess)
{
	bSilentNoAccess = false;

	if( g_bIsVersus )
	{
		int iInitiatorTeam = GetClientTeam(initiator);
		if( iInitiatorTeam != 2 && iInitiatorTeam != 3 )
		{
			CPrintToChat(initiator, "%t", "no_access");
			bSilentNoAccess = true;
			return false;
		}
		if( target != -1 && !IsValidVersusTargetTeam(initiator, target) )
			return false;
	}

	bool bHasVoteAccessFlagClient = HasVoteAccessFlag(initiator);

	if( target != -1 )
	{
		if( target <= 0 || !IsClientInGame(target) )
		{
			bSilentNoAccess = true;
			return false;
		}

		// Non-root self-kicks (when sm_votekick_show_self == 1) continue through cooldown, minplayers, and deny-list checks instead of returning true early
		if( initiator == target && !g_bCvarShowSelf )
		{
			bSilentNoAccess = true;
			return false;
		}

		if( initiator != target && IsClientRootAdmin(target) )
			return false;
	}

	if( IsClientRootAdmin(initiator) )
		return true;

	int now = GetTime();
	if( g_iLastTime[initiator] != 0 && (g_iLastTime[initiator] + g_iCvarDelay > now) )
	{
		CPrintToChat(initiator, "%t", "too_often"); // "You can't vote too often!"
		LogVoteAction(initiator, "[DENY] Reason: too often.");
		bSilentNoAccess = true;
		return false;
	}
	g_iLastTime[initiator] = now;

	// Check if there are enough players in order to vote for kick/unkick. 
	// Versus minimum may be set differently, cfg variable "sm_votekick_minplayers_versus"
	//
	int iClients = g_bIsVersus ? GetRealTeamClientCount(GetClientTeam(initiator)) : GetRealClientCount(); // Versus: only team of initiator is allowed to vote
	int iMinPlayers = g_bIsVersus ? g_iMinPlayersVersus : g_iMinPlayers;

	if( iClients < iMinPlayers )
	{
		CPrintToChat(initiator, "%t", "not_enough_players", iMinPlayers); // "Not enough players to start the vote. Required minimum: %i"
		LogVoteAction(initiator, "[DENY] Reason: Not enough players. Now: %i, required: %i.", iClients, iMinPlayers);
		bSilentNoAccess = true;
		return false;
	}

	if( target != -1 && initiator != target )
	{
		if( !g_bCvarShowBots && IsFakeClient(target) )
			return false;

		if( HasVoteAccessFlag(target) && !bHasVoteAccessFlagClient )
			return false;

		int iInitImmunity = GetImmunityLevel(initiator);
		int iTargetImmunity = GetImmunityLevel(target);
		if( iInitImmunity < iTargetImmunity )
		{
			CPrintToChat(initiator, "%t", "no_access_immunity");
			LogVoteAction(initiator, "[DENY] Reason: Target immunity (%i) is higher than vote initiator (%i)", iTargetImmunity, iInitImmunity);
			bSilentNoAccess = true;
			return false;
		}

		if( IsAdmin(target) && !IsAdmin(initiator) )
			return false;

		if( !IsFakeClient(target) && InDenyFile(target, g_hArrayVoteBlock) ) // allow to vote everybody against clients who located in deny list (regardless of vote access flag)
		{
			LogVoteAction(initiator, "[ALLOW] Reason: target is in deny list.");
			return true;
		}
	}

	if( InDenyFile(initiator, g_hArrayVoteBlock) )
	{
		LogVoteAction(initiator, "[DENY] Reason: player is in deny list.");
		return false;
	}

	return bHasVoteAccessFlagClient;
}

// Compares two Steam2 IDs while ignoring the universe digit (STEAM_0: vs. STEAM_1:) after validating prefix length
bool IsSameSteam2(const char[] sSteamA, const char[] sSteamB)
{
	if( strncmp(sSteamA, "STEAM_", 6, false) != 0 || strncmp(sSteamB, "STEAM_", 6, false) != 0 )
		return false;
	if( sSteamA[6] < '0' || sSteamA[6] > '5' || sSteamA[7] != ':' )
		return false;
	if( sSteamB[6] < '0' || sSteamB[6] > '5' || sSteamB[7] != ':' )
		return false;

	return (strcmp(sSteamA[8], sSteamB[8], false) == 0);
}

// Locale-safe, case-insensitive '*' wildcard matcher supporting masks at any position (e.g., "Dan*", "*Admin", "*by FreeTP*")
int AsciiToLower(int ch)
{
	return (ch >= 'A' && ch <= 'Z') ? (ch + 32) : ch;
}

bool MatchWildcard(const char[] sText, const char[] sPattern)
{
	int t = 0, p = 0, starIdx = -1, matchIdx = 0;
	while( sText[t] != '\0' )
	{
		if( sPattern[p] != '\0' && sPattern[p] != '*' && AsciiToLower(sText[t]) == AsciiToLower(sPattern[p]) )
		{
			t++;
			p++;
		}
		else if( sPattern[p] == '*' )
		{
			starIdx = p++;
			matchIdx = t;
		}
		else if( starIdx != -1 )
		{
			p = starIdx + 1;
			t = ++matchIdx;
		}
		else
		{
			return false;
		}
	}
	while( sPattern[p] == '*' )
		p++;

	return (sPattern[p] == '\0');
}

// Check StrContains(str, "*") != -1 explicitly (since -1 is truthy in SourcePawn) and delegate to MatchWildcard() and IsSameSteam2()
bool InDenyFile(int client, ArrayList list)
{
	char sName[MAX_NAME_LENGTH], str[MAX_NAME_LENGTH];
	char sSteam[64];

	bool bHasSteam = GetClientAuthId(client, AuthId_Steam2, sSteam, sizeof(sSteam));
	GetClientName(client, sName, sizeof(sName));

	for( int i = 0; i < list.Length; i++ )
	{
		list.GetString(i, str, sizeof(str));
		if( str[0] == '\0' )
			continue;

		if( strncmp(str, "STEAM_", 6, false) == 0 )
		{
			if( bHasSteam && IsSameSteam2(sSteam, str) )
				return true;
		}
		else if( StrContains(str, "*") != -1 ) // allow masks like "Dan*" to match "Danny and Danil"
		{
			if( MatchWildcard(sName, str) )
				return true;
		}
		else
		{
			if( strcmp(sName, str, false) == 0 )
				return true;
		}
	}
	return false;
}

void GetReason(char[] sReasonEng, int len)
{
	if( g_bCvarShowKickReason && g_iReason >= 0 && g_iReason < g_hArrayVoteReason.Length )
	{
		g_hArrayVoteReason.GetString(g_iReason, sReasonEng, len);
		return;
	}
	strcopy(sReasonEng, len, "kick_reason");
}

// Collects all eligible human voters in game without duplicate entries, bots, or invalid client index 0
int CollectEligibleVoters(int initiator, int target, bool bAllowTargetVote, int iVoteTeam, int[] iClients)
{
	int iCount = 0;
	for( int i = 1; i <= MaxClients; i++ )
	{
		if( !IsClientInGame(i) || IsFakeClient(i) )
			continue;
		if( g_bIsVersus && GetClientTeam(i) != iVoteTeam )
			continue;
		if( i == initiator )
			continue;
		if( target > 0 && i == target && !bAllowTargetVote )
			continue;

		iClients[iCount++] = i;
	}
	return iCount;
}

// The advanced vote handling callback receives detailed results of voting, 
// which will be displayed to the Team the initiator belongs to (versus) or to all (co-op), 
// if "sm_votekick_show_vote_details" is set to "1" ("0": vote results are not shown)
// This handler is set via Menu.VoteResultCallback property (see below). If this callback is set, 
// MenuAction_VoteEnd will not be called for menu.DisplayVoteToAll and menu.DisplayVote, which is no longer needed. 
// The use of Menu.VoteResultCallback was necessary, because on a tie, a random item is returned by menu.VoteDisplay()
// from a list of the tied items (confirmed in my tests: sometimes in case of a tie it returns 0 and player is kicked out, 
// which is of course not acceptable. Behavior may be due to intended use in the case of map voting).
//
public void Handle_VoteResults(	Menu menu,		// The menu being voted on.
				int num_votes,					// Number of votes tallied in total.
				int num_clients,				// Number of clients who could vote.
				const int[][] client_info,		// Array of clients.  Use VOTEINFO_CLIENT_ defines.
				int num_items,					// Number of unique items that were selected.
				const int[][] item_info )		// Array of items, sorted by count.  Use VOTEINFO_ITEM defines.
{
	// VoteResults handle not appears when nobody has voted at all, so we need to test only for cases: num_items >= 1

	int yesVotes = 0;
	int noVotes = 0;

	if( num_items == 1 )
	{
		// winner vote is array index 0

		if( item_info[0][VOTEINFO_ITEM_INDEX] == 0 )
			yesVotes = item_info[0][VOTEINFO_ITEM_VOTES];	// item_info[0][0] ="Yes" wins
		else
			noVotes = item_info[0][VOTEINFO_ITEM_VOTES];	// item_info[0][1] ="No" wins
	}
	else if( num_items > 1 )
	{
		if( item_info[0][VOTEINFO_ITEM_VOTES] == item_info[1][VOTEINFO_ITEM_VOTES] )	// Tie: #"Yes" = #"No"
		{
			yesVotes = noVotes = item_info[0][VOTEINFO_ITEM_VOTES];
		}
		else if( item_info[0][VOTEINFO_ITEM_INDEX] == 0 )
		{
			yesVotes = item_info[0][VOTEINFO_ITEM_VOTES];	// item_info[0][0] ="Yes" wins
			noVotes = item_info[1][VOTEINFO_ITEM_VOTES];
		}
		else
		{
			noVotes = item_info[0][VOTEINFO_ITEM_VOTES];	// item_info[0][1] ="No" wins
			yesVotes = item_info[1][VOTEINFO_ITEM_VOTES];
		}
	}

	int abstained = (num_clients > num_votes) ? (num_clients - num_votes) : 0;
	g_bVoteNoButtonPressed = false;
	VoteResultsDisplay(yesVotes, noVotes, abstained);
}

void VoteResultsDisplay(int yesVotes, int noVotes, int abstainedVotes)
{
	// Initiator votes "Yes" automatically
	//
	yesVotes++;

	// Target votes "No" automatically, if he is not idle (L4D behaviour)
	// If the target userid (g_iKickUserId) is -1, this is the result of a vote to "unkick" a suspended player who doesn't currently have a valid player id. In this case, there is no automatic no vote for that player.
	if( g_bTargetAutoNoVote )
		noVotes++;

	// Show vote result details, if "sm_votekick_show_vote_details" is set to "1" in cfg
	// don't show voting results in case of a votepass or veto
	//
	// Use (!g_bVotepass && !g_bVeto) instead of (!g_bVotepass || !g_bVeto) and pass exact abstainedVotes count
	if( g_bCvarShowVoteDetails && !g_bVotepass && !g_bVeto )
	{
		if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel > 0 )
			CPrintToChatTeam(GetClientTeamOfLogical(g_iVoteInitiatorLogicalTeam), "%t", "detailed_vote_results", yesVotes, noVotes, abstainedVotes);
		else
			CPrintToChatAll("%t", "detailed_vote_results", yesVotes, noVotes, abstainedVotes);
	}

	if( (yesVotes > noVotes || g_bVotepass) && !g_bVeto )
		Handler_PostVoteAction(true); // kick player
	else
		Handler_PostVoteAction(false); // vote failed

	g_bVoteInProgress = false;
}

// Helper to instantiate the Yes/No vote menu only after verifying that manual voters exist
Menu CreateVoteMenuObject()
{
	Menu menu = new Menu(Handle_Votekick, MenuAction_DisplayItem | MenuAction_Display);
	menu.VoteResultCallback = Handle_VoteResults;
	menu.AddItem("", "Yes");
	menu.AddItem("", "No");
	menu.ExitButton = false;
	return menu;
}

void StartVoteKick(int initiator, int target)
{
	g_iKickUserId = GetClientUserId(target);
	g_iInitiatorUserId = GetClientUserId(initiator);

	// Initialize target metadata with explicit "BOT" / "LAN" fallbacks so stale country codes from previous votes are never reused
	if( IsFakeClient(target) )
	{
		strcopy(g_sSteam, sizeof(g_sSteam), "BOT");
		strcopy(g_sIP, sizeof(g_sIP), "0.0.0.0");
		strcopy(g_sCountry, sizeof(g_sCountry), "BOT");
	}
	else
	{
		if( !GetClientAuthId(target, AuthId_Steam2, g_sSteam, sizeof(g_sSteam)) )
			g_sSteam[0] = '\0';
		if( !GetClientIP(target, g_sIP, sizeof(g_sIP)) )
			strcopy(g_sIP, sizeof(g_sIP), "0.0.0.0");
		if( !GeoipCode3(g_sIP, g_sCountry) )
			strcopy(g_sCountry, sizeof(g_sCountry), "LAN");
	}
	GetClientName(target, g_sName, sizeof(g_sName));

	LogVoteAction(initiator, "[KICK STARTED] by");
	LogVoteAction(target, "[KICK AGAINST] ");

	g_bVotepass = false;
	g_bVeto = false;
	g_bVoteDisplayed = false;
	g_bVoteActionHandled = false;

	// Update the global variable before CPrintHintTextToTeam to fix the bug, when the global variable g_iVoteInitiatorLogicalTeam contained the wrong team id of a previous vote
	int iTeam = GetClientTeam(initiator);
	g_iVoteInitiatorLogicalTeam = g_bIsVersus ? GetLogicalTeam(iTeam) : 0;

	// If the target is inactive, there is no passive vote in his favor against his expulsion, but the target must actively participate in the vote
	//
	// Exclude bots, self-kicks, and Versus spectators from counter-voting, while keeping dead teammates eligible for an automatic "No" vote
	if( IsFakeClient(target) || initiator == target )
	{
		g_bTargetAutoNoVote = false;
		g_bTargetManualVote = false;
	}
	else if( g_bIsVersus )
	{
		if( GetClientTeam(target) != iTeam )
		{
			g_bTargetAutoNoVote = false;
			g_bTargetManualVote = false;
		}
		else if( (GetTime() - g_iTime_Offset[target] >= g_iCvarVersusInactiveTime) && IsPlayerAlive(target) )
		{
			g_bTargetAutoNoVote = false;
			g_bTargetManualVote = true;
		}
		else
		{
			// No "inactive" state for a dead player (official L4D behavior)
			// -> automatic vote against kick vote
			//
			g_bTargetAutoNoVote = true;
			g_bTargetManualVote = false;
		}
	}
	else
	{
		if( GetClientTeam(target) == 2 && get_bot_of_idled(target) == 0 )
		{
			g_bTargetAutoNoVote = true;
			g_bTargetManualVote = false;
		}
		else
		{
			g_bTargetAutoNoVote = false;
			g_bTargetManualVote = true;
		}
	}

	if( g_bCvarShowKickReason )
	{
		char sReasonEng[32];
		GetReason(sReasonEng, sizeof(sReasonEng));
		LogVoteAction(0, "[REASON] %s", sReasonEng);

		// Msg to issuer team
		if( g_bCvarInitiatorAnonymous )
		{
			if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel > 0 )
				// vote_started_anonymous_initiator -- added to phrases.txt in v5.0
				CPrintToChatTeam(iTeam, "%t \x01(%t %t\x01)", "vote_started_anonymous_initiator", g_sName, "Reason", sReasonEng);
			else
				CPrintToChatAll("%t \x01(%t %t\x01)", "vote_started_anonymous_initiator", g_sName, "Reason", sReasonEng);
		}
		else
		{
			if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel > 0 )
				CPrintToChatTeam(iTeam, "%t \x01(%t %t\x01)", "vote_started", initiator, g_sName, "Reason", sReasonEng);
			else
				CPrintToChatAll("%t \x01(%t %t\x01)", "vote_started", initiator, g_sName, "Reason", sReasonEng);
		}

		// Msg to other team
		if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel == 2 )
			// vote_started_otherteam -- added to phrases.txt in v5.0
			CPrintToChatTeam(GetOppositeClientTeam(iTeam), "%t", "vote_started_otherteam");

		CPrintHintTextToTeam(iTeam, "%t\n(%t: %t)", "vote_started_announce", g_sName, "Reason_Menu", sReasonEng);
	}
	else
	{
		// Msg to issuer team
		if( g_bCvarInitiatorAnonymous )
		{
			if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel > 0 )
				CPrintToChatTeam(iTeam, "%t", "vote_started_anonymous_initiator", g_sName);
			else
				CPrintToChatAll("%t", "vote_started_anonymous_initiator", g_sName);
		}
		else
		{
			if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel > 0 )
				CPrintToChatTeam(iTeam, "%t", "vote_started", initiator, g_sName);
			else
				CPrintToChatAll("%t", "vote_started", initiator, g_sName);
		}

		// Msg to other team
		if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel == 2 )
			CPrintToChatTeam(GetOppositeClientTeam(iTeam), "%t", "vote_started_otherteam");

		CPrintHintTextToTeam(iTeam, "%t", "vote_started_announce", g_sName);
	}

	// Inform target how to vote against Kickvote (depends on whether he is considered active or inactive)
	//
	if( !IsFakeClient(target) && initiator != target && (!g_bIsVersus || GetClientTeam(target) == iTeam) )
	{
		if( g_bTargetAutoNoVote )
			CPrintToChat(target, "%t", "note_to_target_automatic_vote"); // "Note: Your vote against will be cast automatically" -- added to phrases.txt in v4.4
		else if( g_bTargetManualVote )
			CPrintToChat(target, "%t", "note_to_target_manual_vote"); // "Since you are inactive, you must manually vote against it" -- added to phrases.txt in v4.4
	}

	PrintToServer("Voting for Kick is started by: %N", initiator);
	if( g_bCvarInitiatorAnonymous )
		PrintToConsoleAll("A vote for Kick has been started");
	else
		PrintToConsoleAll("Voting for Kick is started by: %N", initiator);

	// Check eligible manual voters before allocating a Menu handle to prevent leaking a Menu handle on immediate 2-player ties
	int[] iClients = new int[MaxClients];
	int iInitialVoters = CollectEligibleVoters(initiator, target, g_bTargetManualVote, iTeam, iClients);

	if( iInitialVoters == 0 )
	{
		// Tie if there are only 2 players in the team and the target is not AFK (or immediate resolution if solo)
		VoteResultsDisplay(0, 0, 0);
	}
	else
	{
		// Due to the delay of the Timer_VoteDelayed function, g_bVoteInProgress must be set here, as it is possible (and has already happened) that a second vote will begin within g_hCvarAnnounceDelay (before vote starts with menu.DisplayVote), which of course will confuse players
		g_bVoteInProgress = true;
		g_bVoteNoButtonPressed = true;
		delete g_hPendingMenu;
		delete g_hVoteTimer;
		g_hPendingMenu = CreateVoteMenuObject();
		g_hVoteTimer = CreateTimer(g_fCvarAnnounceDelay, Timer_VoteDelayed);
	}
}

// Reset target vote flags, route Versus un-kick announcements to the initiating team (and opposing team only at info level 2), and respect anonymous console output
void StartVoteUnKick(int initiator, const char[] sSteam, const char[] sTargetName)
{
	g_iKickUserId = -1;
	g_iInitiatorUserId = GetClientUserId(initiator);

	strcopy(g_sSteam, sizeof(g_sSteam), sSteam);
	strcopy(g_sName, sizeof(g_sName), sTargetName);
	g_sIP[0] = '\0';
	g_sCountry[0] = '\0';

	g_bVotepass = false;
	g_bVeto = false;
	g_bVoteDisplayed = false;
	g_bVoteActionHandled = false;
	g_bTargetAutoNoVote = false;
	g_bTargetManualVote = false;

	int iTeam = GetClientTeam(initiator);
	g_iVoteInitiatorLogicalTeam = g_bIsVersus ? GetLogicalTeam(iTeam) : 0;

	// Msg to issuer team
	if( g_bCvarInitiatorAnonymous )
	{
		// vote_started_unkick_anonymous_initiator -- added to phrases.txt in v5.0
		if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel > 0 )
			CPrintToChatTeam(iTeam, "%t", "vote_started_unkick_anonymous_initiator", g_sName); // A vote to un-kick {cyan}%s{white} has been started.
		else
			CPrintToChatAll("%t", "vote_started_unkick_anonymous_initiator", g_sName); // A vote to un-kick {cyan}%s{white} has been started.
	}
	else
	{
		if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel > 0 )
			CPrintToChatTeam(iTeam, "%t", "vote_started_unkick", initiator, g_sName); // %N is started vote for un-kick: %s
		else
			CPrintToChatAll("%t", "vote_started_unkick", initiator, g_sName); // %N is started vote for un-kick: %s
	}

	// Msg to other team
	if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel == 2 )
		// vote_started_unkick_otherteam -- added to phrases.txt in v5.0
		CPrintToChatTeam(GetOppositeClientTeam(iTeam), "%t", "vote_started_unkick_otherteam", g_sName);

	PrintToServer("Vote for un-kick is started by: %N", initiator);
	if( g_bCvarInitiatorAnonymous )
		PrintToConsoleAll("A vote for un-kick has been started");
	else
		PrintToConsoleAll("Vote for un-kick is started by: %N", initiator);

	LogVoteAction(initiator, "[UN-KICK STARTED] by");
	LogVoteAction(0, "[UN-KICK] ");

	CPrintHintTextToTeam(iTeam, "%t", "vote_started_announce_unkick", g_sName);

	int[] iClients = new int[MaxClients];
	int iInitialVoters = CollectEligibleVoters(initiator, 0, false, iTeam, iClients);

	if( iInitialVoters == 0 )
	{
		VoteResultsDisplay(0, 0, 0);
	}
	else
	{
		// Due to the delay of the Timer_VoteDelayed function, g_bVoteInProgress must be set here, as it is possible (and has already happened) that a second vote will begin within g_hCvarAnnounceDelay (before vote starts with menu.DisplayVote), which of course will confuse players
		g_bVoteInProgress = true;

		// Required because the initiator's vote was not counted and the vote had no effect if no one pressed a vote button.
		g_bVoteNoButtonPressed = true;

		delete g_hPendingMenu;
		delete g_hVoteTimer;
		g_hPendingMenu = CreateVoteMenuObject();
		g_hVoteTimer = CreateTimer(g_fCvarAnnounceDelay, Timer_VoteDelayed);
	}
}

// Reset g_bVoteInProgress and delete the pending menu on all early-exit paths to prevent vote deadlocks, and resolve via auto-votes if iCount drops to 0
public Action Timer_VoteDelayed(Handle timer)
{
	g_hVoteTimer = null;
	Menu menu = g_hPendingMenu;
	g_hPendingMenu = null;

	if( menu == null )
	{
		g_bVoteInProgress = false;
		return Plugin_Stop;
	}

	if( g_bVotepass || g_bVeto )
	{
		if( g_bVotepass )
			Handler_PostVoteAction(true);
		g_bVoteInProgress = false;
		delete menu;
		return Plugin_Stop;
	}

	if( IsVoteInProgress() )
	{
		g_bVoteInProgress = false;
		delete menu;
		return Plugin_Stop;
	}

	int target = (g_iKickUserId > 0) ? GetClientOfUserId(g_iKickUserId) : 0;
	int initiator = (g_iInitiatorUserId > 0) ? GetClientOfUserId(g_iInitiatorUserId) : 0;
	int iVoteTeam = g_bIsVersus ? GetClientTeamOfLogical(g_iVoteInitiatorLogicalTeam) : 0;

	int[] iClients = new int[MaxClients];
	int iCount = CollectEligibleVoters(initiator, target, g_bTargetManualVote, iVoteTeam, iClients);

	if( iCount > 0 && menu.DisplayVote(iClients, iCount, g_iCvarTimeout) )
	{
		g_iPendingVoters = iCount;
		g_bVoteDisplayed = true;
	}
	else
	{
		delete menu;
		if( iCount == 0 )
			VoteResultsDisplay(0, 0, 0);
		else
			g_bVoteInProgress = false;
	}
	return Plugin_Stop;
}

public int Handle_Votekick(Menu menu, MenuAction action, int player, int param2)
{
	static char display[64], buffer[255];

	switch( action )
	{
		case MenuAction_End:
		{
			g_bVoteDisplayed = false;
			g_bVoteInProgress = false;
			delete menu;

			// Guard with !g_bVoteActionHandled against double execution on same-tick !votepass and pass g_iPendingVoters as exact abstention count

			// in case vote is passed with CancelVote(), so MenuAction_VoteEnd is not called.
			//
			if( g_bVotepass && !g_bVoteActionHandled )
			{
				Handler_PostVoteAction(true);
			}
			// The voting result should not be displayed in case of a pass or veto
			//
			else if( g_bVoteNoButtonPressed && !g_bVeto && !g_bVoteActionHandled )
			{
				// Initiator automatically votes against target
				// Target votes automatically unless it is AFK
				// Even if no one presses a button, there is at least one vote
				//
				g_bVoteNoButtonPressed = false;
				VoteResultsDisplay(0, 0, g_iPendingVoters);
			}

			// does currently nothing, just in case
			/*
			if ( player == MenuEnd_VotingCancelled )
			{
				PrintToServer("No Votes or Vote Cancelled!");
			}
			else if ( player == MenuEnd_VotingDone )
			{
				PrintToServer("Voting Done!");
			}
			*/
		}

		case MenuAction_DisplayItem:
		{
			menu.GetItem(param2, "", 0, _, display, sizeof(display));
			FormatEx(buffer, sizeof(buffer), "%T", display, player);
			return RedrawMenuItem(buffer);
		}

		case MenuAction_Display:
		{
			FormatEx(buffer, sizeof(buffer), "%T", (g_iKickUserId == -1) ? "vote_started_announce_unkick" : "vote_started_announce", player, g_sName); // "Do you want to kick: %s ?"
			menu.SetTitle(buffer);
		}
	}
	return 0;
}

// Show vote_success chat even if the kicked target disconnected early, and guard against duplicate execution via g_bVoteActionHandled
void Handler_PostVoteAction(bool bVoteSuccess)
{
	if( g_bVoteActionHandled )
		return;
	g_bVoteActionHandled = true;

	int iVoteInitiatorClientTeam = g_bIsVersus ? GetClientTeamOfLogical(g_iVoteInitiatorLogicalTeam) : 0;

	if( g_iKickUserId == -1 )
	{
		if( bVoteSuccess )
		{
			g_hMapKicks.Remove(g_sSteam);
			LogVoteAction(0, "[UN-KICKED]");
			CPrintToChatAll("%t", "vote_success_unkick", g_sName);
		}
		else
		{
			LogVoteAction(0, "[NOT ACCEPTED]");
			if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel == 1 )
				CPrintToChatTeam(iVoteInitiatorClientTeam, "%t", "vote_failed_unkick", g_sName);
			else
				CPrintToChatAll("%t", "vote_failed_unkick", g_sName);
		}
	}
	else
	{
		if( bVoteSuccess )
		{
			char sReasonEng[32];

			// initialize sReasonEng here, in case IsClientInGame(iTarget) == false (e.g. target timed out in the meantime or immediately disconnected by intention, in that case SM would throw an error later in CPrintToChatAll below: "Language phrase "" not found (arg 6)")
			if( g_bCvarShowKickReason )
				GetReason(sReasonEng, sizeof(sReasonEng));

			if( g_bCvarShowKickReason )
			{
				if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel > 0 )
				{
					CPrintToChatTeam(iVoteInitiatorClientTeam, "%t. %t %t", "vote_success", g_sName, "Reason", sReasonEng);
					// vote_success_otherteam -- added to phrases.txt in v5.0
					CPrintToChatTeam(GetOppositeClientTeam(iVoteInitiatorClientTeam), "%t", "vote_success_otherteam", g_sName);
				}
				else
				{
					CPrintToChatAll("%t. %t %t", "vote_success", g_sName, "Reason", sReasonEng);
				}
			}
			else
			{
				if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel > 0 )
				{
					CPrintToChatTeam(iVoteInitiatorClientTeam, "%t", "vote_success", g_sName);
					CPrintToChatTeam(GetOppositeClientTeam(iVoteInitiatorClientTeam), "%t", "vote_success_otherteam", g_sName);
				}
				else
				{
					CPrintToChatAll("%t", "vote_success", g_sName);
				}
			}

			int iTarget = (g_iKickUserId > 0) ? GetClientOfUserId(g_iKickUserId) : 0;
			if( iTarget > 0 && IsClientInGame(iTarget) )
			{
				// Timer required because a kicked player did not receive the chat message
				// Pass target UserId, kick type, and reason via DataPack to prevent race conditions on global g_iKickUserId
				DataPack pack = new DataPack();
				pack.WriteCell(g_iKickUserId);
				pack.WriteCell(0); // 0 = Regular Vote Kick
				pack.WriteString(g_bCvarShowKickReason ? sReasonEng : "");
				CreateTimer(0.5, TimerKickClient, pack, TIMER_FLAG_NO_MAPCHANGE | TIMER_DATA_HNDL_CLOSE);
			}

			// Only store real Steam2 IDs in g_hMapKicks so kicked bots ("BOT") do not appear in the un-kick menu
			if( strncmp(g_sSteam, "STEAM_", 6, false) == 0 )
			{
				KickRecord kickRecrd;
				kickRecrd.timestamp = GetTime();
				kickRecrd.duration = 0; // 0 = dynamically uses g_iCvarKickTime
				kickRecrd.logicalTeam = g_iVoteInitiatorLogicalTeam;
				kickRecrd.isAdminKick = false;
				strcopy(kickRecrd.name, sizeof(kickRecrd.name), g_sName);
				g_hMapKicks.SetArray(g_sSteam, kickRecrd, sizeof(KickRecord), true);
			}

			LogVoteAction(0, "[KICKED]");
		}
		else
		{
			LogVoteAction(0, "[NOT ACCEPTED]");

			if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel == 2 )
			{
				CPrintToChatTeam(iVoteInitiatorClientTeam, "%t", "vote_failed");
				// vote_failed_otherteam -- added to phrases.txt in v5.0
				CPrintToChatTeam(GetOppositeClientTeam(iVoteInitiatorClientTeam), "%t", "vote_failed_otherteam");
			}
			else if( g_bIsVersus && g_iCvarVsOtherTeamInfoLevel == 1 )
			{
				CPrintToChatTeam(iVoteInitiatorClientTeam, "%t", "vote_failed");
			}
			else
			{
				CPrintToChatAll("%t", "vote_failed");
			}
		}
	}
	g_bVoteInProgress = false;
}

// This function is required to delay the expulsion by a minimum of 0.1 seconds. Otherwise, the expelled user won't see the voting results.
//
public Action TimerKickClient(Handle timer, any hPack)
{
	DataPack pack = view_as<DataPack>(hPack);
	pack.Reset();
	int userId = pack.ReadCell();
	int iKickType = pack.ReadCell(); // 0 = Regular Vote Kick, 1 = Anonymous Admin Kick, 2 = Named Admin Kick
	char sReasonEng[32];
	pack.ReadString(sReasonEng, sizeof(sReasonEng));

	int iTarget = (userId > 0) ? GetClientOfUserId(userId) : 0;
	if( iTarget > 0 && IsClientInGame(iTarget) )
	{
		if( iKickType == 2 && TranslationPhraseExists("ak_kick_reason_named") && TranslationPhraseExists("ak_kick_for_named") )
		{
			if( sReasonEng[0] != '\0' )
				KickClient(iTarget, "%t: %t", "ak_kick_for_named", sReasonEng);
			else
				KickClient(iTarget, "%t", "ak_kick_reason_named"); // Kicked by Admin
		}
		else if( iKickType != 0 )
		{
			if( sReasonEng[0] != '\0' )
				KickClient(iTarget, "%t: %t", "ak_kick_for", sReasonEng);
			else
				KickClient(iTarget, "%t", "ak_kick_reason"); // Kicked by console
		}
		else
		{
			if( sReasonEng[0] != '\0' )
				KickClient(iTarget, "%t: %t", "kick_for", sReasonEng);
			else
				KickClient(iTarget, "%t", "kick_reason"); // You have been kicked from session
		}
	}
	return Plugin_Stop;
}

public void OnClientPutInServer(int client)
{
	g_iTime_Offset[client] = GetTime();
}

// Reset per-slot tracking arrays and admin kick session state on disconnect so newly joining players do not inherit stale slot data
public void OnClientDisconnect(int client)
{
	g_iLastTime[client] = 0;
	g_iKickTarget[client] = 0;
	g_iTime_Offset[client] = 0;
	g_iLastbuttons[client] = 0;
	ResetAdminKickSession(client);
}

// Early exit for non-Versus modes and bots to avoid thousands of unnecessary GetTime() calls per minute
public void OnPlayerRunCmdPost(int client, int buttons)
{
	if( !g_bIsVersus || IsFakeClient(client) )
		return;

	if( buttons != g_iLastbuttons[client] )
	{
		g_iTime_Offset[client] = GetTime();
		g_iLastbuttons[client] = buttons;
	}
}

// Look up ban entries under both STEAM_0: and STEAM_1: universe prefixes
bool FindBanEntry(const char[] sSteam, char[] sMatchedKey, int keyMaxLen, BanRecord banRecrd)
{
	if( g_hMapBans.GetArray(sSteam, banRecrd, sizeof(BanRecord)) )
	{
		strcopy(sMatchedKey, keyMaxLen, sSteam);
		return true;
	}

	if( strncmp(sSteam, "STEAM_", 6, false) == 0 && (sSteam[6] == '0' || sSteam[6] == '1') )
	{
		char sAlt[64];
		strcopy(sAlt, sizeof(sAlt), sSteam);
		sAlt[6] = (sSteam[6] == '1') ? '0' : '1';
		if( g_hMapBans.GetArray(sAlt, banRecrd, sizeof(BanRecord)) )
		{
			strcopy(sMatchedKey, keyMaxLen, sAlt);
			return true;
		}
	}
	return false;
}

// Ignore bots/SourceTV upfront before Steam2 validation and pass all required format arguments to LogToFileEx on invalid SteamID kicks
public void OnClientAuthorized(int client, const char[] auth)
{
	if( IsFakeClient(client) || strcmp(auth, "BOT") == 0 )
		return;

	// After the client connects, first check whether he is properly authenticated with its Steam ID. If not, kick him immediately.
	// Explanation: only clients who properly authenticate with their Steam ID are allowed to participate in the game to prevent banned clients from avoiding a ban
	// Exploit example: https://forums.alliedmods.net/showthread.php?t=293984
	//
	char sSteam[64];
	if( !GetClientAuthId(client, AuthId_Steam2, sSteam, sizeof(sSteam)) || strncmp(sSteam, "STEAM_", 6, false) != 0 ) // didn't retrieve a proper Steam ID
	{
		if( g_bCvarLog )
		{
			char sIP[32];
			if( !GetClientIP(client, sIP, sizeof(sIP)) )
				strcopy(sIP, sizeof(sIP), "0.0.0.0");
			LogToFileEx(g_sLog, "[DENY] %N (%s) cannot join because kicked. Reason: no proper Steam ID retrieved (%s).", client, sIP, auth);
		}
		KickClient(client, "%t", "kick_reason"); // You have been kicked from session
		return;
	}

	// did retrieve a proper Steam ID
	int now = GetTime();

	if( g_bCvarUseBanfile && g_hMapBans != null )
	{
		BanRecord banRecrd;
		char sBanKey[64];
		if( FindBanEntry(sSteam, sBanKey, sizeof(sBanKey), banRecrd) )
		{
			if( now >= banRecrd.startTime ) // Start value is in the past -> ban active if stop value is in the future
			{
				if( now < banRecrd.stopTime ) // Stop value is in the future -> Ban is active -> kick player
				{
					if( g_bCvarLog && g_bCvarUseBanfileLog )
					{
						char sDuration[128];
						FormatDuration(banRecrd.stopTime - now, sDuration, sizeof(sDuration));
						LogToFileEx(g_sLog, "[DENY] %N | %s cannot join because temporary banned. Time left = %s.", client, sSteam, sDuration);
					}

					if( TranslationPhraseExists("steamid_is_banned") )
						KickClient(client, "%t", "steamid_is_banned", sSteam); // "STEAM UserID STEAM_1:1:123456789 is banned." added to phrases.txt in v4.0
					else
						KickClient(client, "STEAM UserID %s is banned", sSteam); // You have been kicked from session, compatibility with v3.5 phrases.txt
					return;
				}
				else // Stop value is in the past -> Ban has expired -> delete ban from memory and also from ban list file
				{
					g_hMapBans.Remove(sBanKey);
					SaveBanList(true, sBanKey);
				}
			}
		}
	}

	KickRecord kickRecrd;
	char sKickKey[64];
	if( FindKickEntry(sSteam, sKickKey, sizeof(sKickKey), kickRecrd) )
	{
		int iRemaining = GetKickRemainingSeconds(kickRecrd, now);
		if( iRemaining > 0 )
		{
			if( kickRecrd.isAdminKick )
			{
				if( g_bCvarLog )
				{
					char sDuration[128];
					FormatDuration(iRemaining, sDuration, sizeof(sDuration));
					LogToFileEx(g_sLog, "[DENY] %N | %s cannot join because kicked by admin. Time left = %s.", client, sSteam, sDuration);
				}
				if( !g_bCvarAdminAnonymous && TranslationPhraseExists("ak_kick_reason_named") )
					KickClient(client, "%t", "ak_kick_reason_named"); // Kicked by Admin
				else
					KickClient(client, "%t", "ak_kick_reason"); // Kicked by console
			}
			else
			{
				if( g_bCvarLog )
					LogToFileEx(g_sLog, "[DENY] %N | %s cannot join because kicked. Time left = %i min.", client, sSteam, iRemaining / 60);
				KickClient(client, "%t", "kick_reason"); // You have been kicked from session
			}
			return;
		}
		else
		{
			g_hMapKicks.Remove(sKickKey);
		}
	}
}

stock bool IsClientRootAdmin(int client)
{
	return ((GetUserFlagBits(client) & ADMFLAG_ROOT) != 0);
}

bool HasVoteAccessFlag(int client)
{
	int iUserFlag = GetUserFlagBits(client);
	if( (iUserFlag & ADMFLAG_ROOT) != 0 )
		return true;
	if( g_iCvarAccessFlag == 0 )
		return true; // sm_votekick_accessflag="" (leave empty to allow for everybody)
	return ((iUserFlag & g_iCvarAccessFlag) != 0);
}

// Use CheckCommandAccess() to support server console (client == 0) and command overrides in configs/admin_overrides.cfg
bool HasVetoAccessFlag(int client)
{
	if( client == 0 )
		return true;
	int iRequiredFlags = (g_iCvarVetoFlag != 0) ? g_iCvarVetoFlag : ADMFLAG_ROOT;
	return CheckCommandAccess(client, "sm_veto", iRequiredFlags, true);
}

// Uses sm_votekick_vetoflag (default "d") for both admin kick/ban and admin unban via sm_ak (while supporting sm_ak command overrides)
bool HasAdminKickAccessFlag(int client)
{
	if( client == 0 )
		return true;
	int iRequiredFlags = (g_iCvarVetoFlag != 0) ? g_iCvarVetoFlag : ADMFLAG_ROOT;
	return CheckCommandAccess(client, "sm_ak", iRequiredFlags, true);
}

// Provide explicit "BOT", "UNKNOWN", and "LAN" fallbacks so static buffers never retain values from previous log calls
void LogVoteAction(int client, const char[] format, any ...)
{
	if( !g_bCvarLog )
		return;

	static char sSteam[64];
	static char sIP[32];
	static char sCountry[4];
	static char sName[MAX_NAME_LENGTH];
	static char buffer[256];

	VFormat(buffer, sizeof(buffer), format, 3);

	if( client > 0 && IsClientInGame(client) )
	{
		if( IsFakeClient(client) )
		{
			strcopy(sSteam, sizeof(sSteam), "BOT");
			strcopy(sIP, sizeof(sIP), "0.0.0.0");
			strcopy(sCountry, sizeof(sCountry), "BOT");
		}
		else
		{
			if( !GetClientAuthId(client, AuthId_Steam2, sSteam, sizeof(sSteam)) )
				strcopy(sSteam, sizeof(sSteam), "UNKNOWN");
			if( !GetClientIP(client, sIP, sizeof(sIP)) )
				strcopy(sIP, sizeof(sIP), "0.0.0.0");
			if( !GeoipCode3(sIP, sCountry) )
				strcopy(sCountry, sizeof(sCountry), "LAN");
		}
		GetClientName(client, sName, sizeof(sName));
		LogToFileEx(g_sLog, "%s %s (%s | [%s] %s)", buffer, sName, sSteam, sCountry, sIP);
	}
	else
	{
		LogToFileEx(g_sLog, "%s %s (%s | [%s] %s)", buffer, g_sName, g_sSteam, g_sCountry, g_sIP);
	}
}

stock void ReplaceColor(char[] message, int maxLen)
{
	ReplaceString(message, maxLen, "{white}", "\x01", false);
	ReplaceString(message, maxLen, "{cyan}", "\x03", false);
	ReplaceString(message, maxLen, "{orange}", "\x04", false);
	ReplaceString(message, maxLen, "{green}", "\x05", false);
}

// Use 254-byte formatting buffers in CPrintToChat* / CPrintHintText* to prevent multibyte UTF-8 truncation in Cyrillic translations
stock void CPrintToChat(int iClient, const char[] format, any ...)
{
	char buffer[254];
	SetGlobalTransTarget(iClient);
	VFormat(buffer, sizeof(buffer), format, 3);
	ReplaceColor(buffer, sizeof(buffer));
	PrintToChat(iClient, "\x01%s", buffer);
}

stock void CPrintToChatAll(const char[] format, any ...)
{
	char buffer[254];
	for( int i = 1; i <= MaxClients; i++ )
	{
		if( IsClientInGame(i) && !IsFakeClient(i) )
		{
			SetGlobalTransTarget(i);
			VFormat(buffer, sizeof(buffer), format, 2);
			ReplaceColor(buffer, sizeof(buffer));
			PrintToChat(i, "\x01%s", buffer);
		}
	}
}

// Versus: msg only to members of iTeam (client team number)
//
stock void CPrintToChatTeam(int iTeam, const char[] format, any ...)
{
	char buffer[254];
	for( int i = 1; i <= MaxClients; i++ )
	{
		if( IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) == iTeam )
		{
			SetGlobalTransTarget(i);
			VFormat(buffer, sizeof(buffer), format, 3);
			ReplaceColor(buffer, sizeof(buffer));
			PrintToChat(i, "\x01%s", buffer);
		}
	}
}

stock void CPrintHintTextToAll(const char[] format, any ...)
{
	static char buffer[254];
	for( int i = 1; i <= MaxClients; i++ )
	{
		if( IsClientInGame(i) && !IsFakeClient(i) )
		{
			SetGlobalTransTarget(i);
			VFormat(buffer, sizeof(buffer), format, 2);
			PrintHintText(i, buffer);
		}
	}
}

// Versus: msg only to members of iTeam (client team number)
//
stock void CPrintHintTextToTeam(int iTeam, const char[] format, any ...)
{
	static char buffer[254];
	int iTarget = (g_iKickUserId > 0) ? GetClientOfUserId(g_iKickUserId) : 0;
	int iInitiator = (g_iInitiatorUserId > 0) ? GetClientOfUserId(g_iInitiatorUserId) : 0;

	for( int i = 1; i <= MaxClients; i++ )
	{
		if( !IsClientInGame(i) || IsFakeClient(i) )
			continue;
		if( g_bIsVersus && GetClientTeam(i) != iTeam )
			continue;

		if( i != iInitiator && (i != iTarget || g_bTargetManualVote) )
		{
			SetGlobalTransTarget(i);
			VFormat(buffer, sizeof(buffer), format, 3);
			PrintHintText(i, buffer);
		}
	}
}

int GetImmunityLevel(int client)
{
	AdminId id = GetUserAdmin(client);
	if( id != INVALID_ADMIN_ID )
		return GetAdminImmunityLevel(id);
	return 0;
}

bool IsAdmin(int client)
{
	return (GetUserAdmin(client) != INVALID_ADMIN_ID);
}

// Validate destination buffer capacity and UTF-8 continuation bytes before copying to prevent out-of-bounds reads on truncated names
void NormalizeName(char[] name, int len)
{
	int i = 0, j = 0, bytes;
	char sNew[MAX_NAME_LENGTH];

	while( name[i] != '\0' && j < sizeof(sNew) - 1 )
	{
		bytes = GetCharBytes(name[i]);
		if( bytes > 1 )
		{
			if( j + bytes >= sizeof(sNew) )
				break;

			bool bValid = true;
			for( int k = 1; k < bytes; k++ )
			{
				if( name[i + k] == '\0' )
				{
					bValid = false;
					break;
				}
			}
			if( !bValid )
				break;

			for( int k = 0; k < bytes; k++ )
				sNew[j++] = name[i++];
		}
		else
		{
			if( name[i] >= 32 )
				sNew[j++] = name[i];
			i++;
		}
	}
	sNew[j] = '\0';
	strcopy(name, len, sNew);
}

// A team's logical team number (1 or 2) does not change during the game and is derived from the current 
// client team number (1=spectator, 2=survivor, 3=zombie), which may change with the next map (here iClientTeam). 
// Requires to include sdktools_gamerules (included in SM). https://forums.alliedmods.net/showthread.php?t=282369
//
int GetLogicalTeam(int iClientTeam)
{
	return (iClientTeam ^ GameRules_GetProp("m_bAreTeamsFlipped", 1)) - 1;
}

// Reverse function of GetLogicalTeam()
//
int GetClientTeamOfLogical(int iLogicalTeam)
{
	return (iLogicalTeam + 1) ^ GameRules_GetProp("m_bAreTeamsFlipped", 1);
}

// Returns client team number of the opposite team
//
int GetOppositeClientTeam(int iTeam)
{
	return (iTeam == 2) ? 3 : 2;
}

// Seconds to days, hours, minutes
//
// Write formatted duration directly into a caller-provided buffer instead of returning a stack-allocated char array
void FormatDuration(int iSeconds, char[] sBuffer, int maxlen)
{
	if( iSeconds < 0 )
		iSeconds = 0;

	int iDays = iSeconds / 86400;
	int iHours = (iSeconds % 86400) / 3600;
	int iMinutes = (iSeconds % 3600) / 60;

	FormatEx(sBuffer, maxlen, "%i days %i hours %i minutes", iDays, iHours, iMinutes);
}

// Null-checked helper using the File methodmap to update the ban timestamp file safely
void TouchBanTimestampFile()
{
	File hStamp = OpenFile(g_sPathBanLastWrite, "w"); // Set new timestamp. Prevents writing the same ban entries again.
	if( hStamp != null )
		delete hStamp;
}

// Stream ban lines directly into a 256-byte buffer (fixing the ArrayList leak and 64-byte truncation) and check Regex.Match() > 0 explicitly
void LoadBanList()
{
	if( !FileExists(g_sPathBan) ) // write ban file if not exist
	{
		// Delete all entries from memory before
		g_hMapBans.Clear();
		SaveBanList();
	}
	if( !FileExists(g_sPathBanLastWrite) ) // write ban file timestamp file if not exist
		TouchBanTimestampFile();

	// if there is a timestamp difference of ban file to g_iLastBanFileReadInstance (= probably due to changed ban entries)
	// -> reload ban file into memory. Rewrite ban file (e.g. adding human-readable Information) then, if its timestamp differs from FILE_BAN_LASTWRITE
	int ft = GetFileTime(g_sPathBan, FileTime_LastChange);
	if( ft == -1 || g_iLastBanFileReadInstance == ft )
		return;

	File hFile = OpenFile(g_sPathBan, "r");
	if( hFile == null )
	{
		LogError("Failed to open ban file for reading: \"%s\"", g_sPathBan);
		return;
	}

	int ftLastWrite = GetFileTime(g_sPathBanLastWrite, FileTime_LastChange);
	bool bSaveBanFile = (ftLastWrite < ft || (ftLastWrite - ft) > 1); // ban file has been changed, add human-readable information using SaveBanList()
	if( !bSaveBanFile )
	{
		// Another server instance of this plugin had loaded the ban file and had called SaveBanList() in order to add human-readable information to the file
		// This instance still needs to load the ban file, but no longer needs to call SaveBanList() 
		// g_iLastBanFileReadInstance = ft; to prevent this instance from reloading the ban file next time a map change occurs
		g_iLastBanFileReadInstance = ft;
	}

	// Delete all entries from memory before reloading the ban file
	g_hMapBans.Clear();

	char sBuffer[256], sPair[4][64];
	int now = GetTime();

	while( !hFile.EndOfFile() && hFile.ReadLine(sBuffer, sizeof(sBuffer)) )
	{
		TrimString(sBuffer);
		if( sBuffer[0] == '\0' || StrContains(sBuffer, "//") != -1 )
			continue;

		int numParts = ExplodeString(sBuffer, ",", sPair, sizeof(sPair), sizeof(sPair[]));
		if( numParts < 3 )
		{
			bSaveBanFile = true; // delete wrong format ban from file
			continue;
		}
		if( numParts == 3 )
			sPair[3][0] = '\0';

		// remove leading and trailing whitespaces from strings
		TrimString(sPair[0]);
		TrimString(sPair[1]);
		TrimString(sPair[2]);
		TrimString(sPair[3]);

		int iMinutes = 0;

		// Regex to detect incorrect ban entries -> these entries are omitted
		if( sPair[2][0] != '\0'
			&& g_hRegexSteamid.Match(sPair[0]) > 0
			&& g_hRegexDigitsZero.Match(sPair[1]) > 0
			&& BanDurationToMinutes(sPair[2], iMinutes) )
		{
			// Start time
			int iStartTime;
			if( sPair[1][0] == '\0' ) // no Unix time specified -> start of the ban for the player is the timestamp of the ban file
			{
				iStartTime = ft;
				bSaveBanFile = true;
			}
			else
			{
				iStartTime = StringToInt(sPair[1]);
			}

			// Rewrite ban file if duration was entered as a d/h/m string rather than plain minutes
			if( g_hRegexDigits.Match(sPair[2]) <= 0 )
				bSaveBanFile = true;

			int iMaxSafeMins = (iStartTime < 2147483647) ? ((2147483647 - iStartTime) / 60) : 0;
			if( iMinutes > iMaxSafeMins )
				iMinutes = iMaxSafeMins;
			int iStopTime = iStartTime + (iMinutes * 60);
			if( iMinutes > 0 && iStopTime > now ) // Ban period has not expired or is in the future
			{
				BanRecord banRecrd;
				banRecrd.startTime = iStartTime;
				banRecrd.stopTime = iStopTime;
				strcopy(banRecrd.selfNote, sizeof(banRecrd.selfNote), sPair[3]);
				g_hMapBans.SetArray(sPair[0], banRecrd, sizeof(BanRecord), true);
			}
			else
			{
				bSaveBanFile = true; // delete expired ban from file
			}
		}
		else
		{
			bSaveBanFile = true; // delete wrong format ban from file
		}
	}
	delete hFile;

	if( bSaveBanFile )
	{
		SaveBanList(); // Rewrites the ban file from memory: Adds a Unix timestamp for start if not specified. Adds information about the start and end of the ban in a human-readable format. Delete expired bans.
		g_iLastBanFileReadInstance = GetFileTime(g_sPathBan, FileTime_LastChange); // Updates g_iLastBanFileReadInstance to prevent this plugin instance from reading the same ban entries into memory a second time
	}
}

// Null-check all File handles, free temporary ArrayList, and match the exact first CSV column when deleting expired bans to avoid SteamID substring collisions
void SaveBanList(bool bDelExpiredBan = false, const char[] sExpiredBanSteamId = "")
{
	if( bDelExpiredBan ) // delete expired ban from file, called by OnClientAuthorized
	{
		File hRead = OpenFile(g_sPathBan, "r");
		if( hRead == null )
			return;

		ArrayList hLines = new ArrayList(ByteCountToCells(256));
		char sLine[256], sFirstCol[64];

		while( !hRead.EndOfFile() && hRead.ReadLine(sLine, sizeof(sLine)) )
		{
			TrimString(sLine);
			if( sLine[0] != '\0' && strncmp(sLine, "//", 2) != 0 )
			{
				int commaPos = FindCharInString(sLine, ',');
				if( commaPos > 0 )
				{
					int copyLen = (commaPos + 1 < sizeof(sFirstCol)) ? (commaPos + 1) : sizeof(sFirstCol);
					strcopy(sFirstCol, copyLen, sLine);
					TrimString(sFirstCol);
					if( strcmp(sFirstCol, sExpiredBanSteamId, false) == 0 || IsSameSteam2(sFirstCol, sExpiredBanSteamId) )
						continue;
				}
			}
			hLines.PushString(sLine);
		}
		delete hRead;

		File hWrite = OpenFile(g_sPathBan, "wt");
		if( hWrite != null )
		{
			for( int i = 0; i < hLines.Length; i++ )
			{
				hLines.GetString(i, sLine, sizeof(sLine));
				hWrite.WriteLine("%s", sLine);
			}
			delete hWrite;
			TouchBanTimestampFile(); // Set new timestamp. Prevents writing the same ban entries again.
			g_iLastBanFileReadInstance = GetFileTime(g_sPathBan, FileTime_LastChange);
		}
		delete hLines;
		return;
	}

	File hFile = OpenFile(g_sPathBan, "wt");
	if( hFile == null )
	{
		LogError("Failed to open ban file for writing: \"%s\"", g_sPathBan);
		return;
	}

	hFile.WriteLine("//	l4d_votekick: simple temporary bans");
	hFile.WriteLine("//");
	hFile.WriteLine("//	Format:");
	hFile.WriteLine("//	[Steam-ID],[Empty]OR[Unix timestamp],[Minutes]OR[d h m]OR[dhm],[Empty]OR[Self note]");
	hFile.WriteLine("//");
	hFile.WriteLine("//	Explanation:");
	hFile.WriteLine("//	Steam-ID,Begin of ban[If empty -> automatically set to the Unix timestamp of the file time],Duration of the ban in minutes OR dhm-String,Self note");
	hFile.WriteLine("//	l4d_votekick sets the begin of the ban to a Unix timestamp and automatically adds human readable");
	hFile.WriteLine("//	information to each entry: ', (Begin YYYY-MM-DD HH:MM:SS <-> End YYYY-MM-DD HH:MM:SS)'");
	hFile.WriteLine("//");
	hFile.WriteLine("//	Examples of entries:");
	hFile.WriteLine("//	STEAM_1:0:12345678,,360,				= Begin of ban: now, duration: 360 minutes (6h), self note: none");
	hFile.WriteLine("//	STEAM_1:0:12345678,,360m,				= same result as above");
	hFile.WriteLine("//	STEAM_1:0:12345678,,1440,Dagobert			= Begin of ban: now, duration 1440m (1d), self note: Dagobert");
	hFile.WriteLine("//	STEAM_1:0:12345678,,1d,Dagobert				= same result as above");
	hFile.WriteLine("//	STEAM_1:0:12345678,,24h,Dagobert			= same result as above");
	hFile.WriteLine("//	STEAM_1:1:12345678,1713214999,4320,Donald 		= Begin 2024-04-15 23:03:19, duration: 4320m (3d), self note: Donald");
	hFile.WriteLine("//	STEAM_1:1:12345678,1713214999,2d 24h,Donald 		= same result as above");
	hFile.WriteLine("//	STEAM_1:1:12345678,1713214999,1d 24h 1440m,Donald	= same result as above");
	hFile.WriteLine("//");
	hFile.WriteLine("////////////////////////////////");

	StringMapSnapshot hSnap = g_hMapBans.Snapshot();
	if( hSnap != null )
	{
		char sSteam[64], sStartDate[24], sStopDate[24];
		BanRecord banRecrd;

		for( int i = 0; i < hSnap.Length; i++ )
		{
			hSnap.GetKey(i, sSteam, sizeof(sSteam));
			if( !g_hMapBans.GetArray(sSteam, banRecrd, sizeof(BanRecord)) )
				continue;

			FormatTime(sStartDate, sizeof(sStartDate), "%Y-%m-%d %H:%M:%S", banRecrd.startTime);
			FormatTime(sStopDate, sizeof(sStopDate), "%Y-%m-%d %H:%M:%S", banRecrd.stopTime);
			int iMinutes = (banRecrd.stopTime - banRecrd.startTime) / 60;

			hFile.WriteLine("%s,%i,%i,%s, (Begin %s <-> End %s)", sSteam, banRecrd.startTime, iMinutes, banRecrd.selfNote, sStartDate, sStopDate);
		}
		delete hSnap;
	}
	delete hFile;

	TouchBanTimestampFile(); // Set new timestamp. Prevents writing the same ban entries again.
	g_iLastBanFileReadInstance = GetFileTime(g_sPathBan, FileTime_LastChange);
}

// Validate userId > 0 before calling GetClientOfUserId() and consistently return 0 when no spectator is linked
int get_idled_of_bot(int bot)
{
	if( !HasEntProp(bot, Prop_Send, "m_humanSpectatorUserID") )
		return 0;

	int userId = GetEntProp(bot, Prop_Send, "m_humanSpectatorUserID");
	return (userId > 0) ? GetClientOfUserId(userId) : 0;
}

int get_bot_of_idled(int client)
{
	for( int i = 1; i <= MaxClients; i++ )
	{
		if( i != client && IsClientInGame(i) && IsFakeClient(i) && GetClientTeam(i) == 2 && get_idled_of_bot(i) == client )
			return i;
	}
	return 0;
}
