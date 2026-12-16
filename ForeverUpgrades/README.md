# ForeverUpgrades

For **WoW: Forever 1.60.1**. Unzip into `World of Warcraft/<Forever client>/Interface/AddOns`. The AddOns directory should contain `ForeverUpgrades/ForeverUpgrades.toc`. Enable ForeverUpgrades and reload; open your bank once to build the per-character inventory snapshot.

- **Spec icons along the bottom:** a bag or bank item gets a Starfall icon for Balance, a Cat Form icon for Feral Cat, and a Bear Form icon for Feral Bear. Hover to see the matching specs. Forever Leveling BiS supplies the verdict when installed; otherwise, the addon compares equipped gear, bags, and cached bank itself. It never equips, moves, or sells anything.
- **Coin, top right:** an unbound item has a positive TSM `DBMarket` at or below 110% of its positive `VendorSell` value. The tooltip explains the marker. No usable TSM prices means no coin; it is not a sale recommendation and does not flag high-value items.
- `/fup toggle` switches both marks and tooltip lines on/off. `/fup refresh` rescores with the current weights and latest accessible bank contents. Closing the bank retains the last scanned contents; reopen it after bank changes made on another character.
- `/fup status` shows the version and the active scoring provider for each spec. Use `/fup debug <item link>` to see the item's score, competing owned gear, and any score that prevented a comparison.

The bag/bank overlay uses the EllesmereUI v10.1.4 painter API (suite or standalone). With no Ellesmere bag painter, the addon falls back to Blizzard's standard **bag** buttons; it does not paint the stock bank or character pane.

Loot rolls, the loot window, merchants and buyback, quest item rewards, the first item shown on an inbox row, open-mail attachments, and incoming trade slots show specs for gear that would improve the comparison setup if acquired. Each offer is compared as a new copy. Unusable items are not marked as upgrades. Vendor coins on these panels are limited to loot known to remain unbound and incoming tradable items; the coin does not assess merchant or buyback prices.

Use `/fup dungeons` (or `/fup dg`) and select a dungeon or raid to see upgrades grouped by boss. Hover an item for its normal tooltip. Each icon and gain reflects the corresponding configured Forever Leveling BiS (FLB) comparison, as if you acquired a new copy. The browser requires FLB; it updates as item data loads.

The browser combines FLB's named dungeon/raid drop sources for known item IDs with confirmed Forever drops from the bundled ForeverDB loot snapshot, including explicitly identified instance trash. It does not assume Classic drop tables or list unconfirmed clues, so an instance with incomplete source data may omit drops.

The selector sorts by minimum then maximum level, with dungeons before raids at the same range. Ranges come from the ForeverDB loot snapshot, with missing known ranges filled from FLB's Forever instance data.

## Scoring

The multi-spec tooltip headed **Forever Leveling BiS** comes from Thunder's addon, not edlsh's **ForeverBiS**. With Forever Leveling BiS API v4 or newer, ForeverUpgrades uses [`GetGain`](https://github.com/thunder426/ForeverLevelingBiS-API) for the first configured line for each of Balance, Feral Cat, and Feral Bear. FLB chooses the comparison gear (equipped, bags, bank, or equipment set) and handles paired slots, effects, and set bonuses. Select the scope and specs you want in FLB's tooltip settings. The original item link is passed through with its suffix intact.

Both the badges and ForeverUpgrades tooltip lines use this verdict. Positive gains at or above FLB's upgrade threshold are marked. For carried items in FLB's bags or bank scope, zero gain is also marked: FLB returns zero for an item already in that setup, but the public API cannot distinguish that result from an exact tie. Missing lines or unavailable verdicts get no badge. Only when a compatible FLB API is absent do we use the bundled scoring below.

For Druid weapons and held off-hands, ForeverUpgrades compares whole setups: a two-hander on its own, or a main hand plus the best usable off-hand. It uses FLB's verdict to check eligibility and its item scores from the same configured spec line for both setups. The upgrade gain is relative to the best weapon setup across equipped gear, bags, and the last scanned bank. A carried weapon can also be badged when it participates in that best setup. The sum of FLB item scores is not a full loadout simulation; it may differ from FLB's tooltip gain, which can model set changes.

edlsh's ForeverBiS v3.10.0 does not publish rankings or a multi-spec tracking setting. This companion enables the three Druid profiles above and reads the saved ForeverBiS weight mode when present; otherwise it uses Leveling below 60 and PvE at 60. Balance and Bear use the pinned ForeverDB Balance/Feral Combat weights, packed gear stats and effects, and published ladder scores where those meaningfully differ from the reconstructed score. Gear need not be on the ladder to be compared. Feral Cat uses the separately published [ForeverDB Cat simulator](https://foreverdb.net/sim/druid/feral) profile (AP scale), not Bear weights. Cat has one profile regardless of mode. If the pinned snapshot lacks an item, the addon falls back to mapped client item stats. For random suffixes it compares the unenchanted item-link stats to the base item's stats. If the client stat table omits the suffix's spell damage or spell power, the addon also checks the item tooltip.

This is an item-score comparison, not a simulator: it does not optimize full-set bonuses or stat caps, enchantment effects on ordinary items, or special effects absent from its dataset. It does not reproduce all of ForeverBiS's source and pick logic. Bank items that cannot currently be read or equipped cannot be reliably ranked; first visit the bank and refresh if the client is still loading item data.

**Data from ForeverDB.net (https://foreverdb.net)** — pinned to edlsh's v3.10.0 bundled snapshot, client build 1.60.1.71346, ForeverDB data version 2026-12-11.9e8e42fc, ForeverDB Helper 1.11.0. `Data/Gear.lua`, `Data/GearSources.lua`, `Data/Loot.lua`, and `Data/HelperGear.lua` (upstream Helper/Gear.lua) are shipped unchanged. See `Data/LICENSE.txt`, `Data/NOTICE.txt`, and `Data/COPYING.txt` for GPL-3.0 and attribution terms. ForeverUpgrades source is distributed under GPL-3.0.
