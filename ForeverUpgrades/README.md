# ForeverUpgrades

For **WoW: Forever 1.60.1**. Unzip into `World of Warcraft/<Forever client>/Interface/AddOns`. The AddOns directory should contain `ForeverUpgrades/ForeverUpgrades.toc`. Enable ForeverUpgrades and reload; open your bank once to build the per-character inventory snapshot.

- **Gold star, top left:** the bag or bank copy is part of the highest-scoring gear you own for Balance, Feral Cat, or Feral Bear. Hover to see the spec names. Equipped gear is part of the comparison, and equipped copies win ties. The addon compares two compatible rings or trinkets and compares two-handers against legal one-hand/off-hand combinations. It never equips, moves, or sells anything.
- **Coin, top right:** an unbound item has a positive TSM `DBMarket` at or below 110% of its positive `VendorSell` value. The tooltip explains the marker. No usable TSM prices means no coin; it is not a sale recommendation and does not flag high-value items.
- `/fup toggle` switches both marks and tooltip lines on/off. `/fup refresh` rescores with the current weights and latest accessible bank contents. Closing the bank retains the last scanned contents; reopen it after bank changes made on another character.

The bag/bank overlay uses the EllesmereUI v10.1.4 painter API (suite or standalone). With no Ellesmere bag painter, the addon falls back to Blizzard's standard **bag** buttons; it does not paint the stock bank, character pane, or other add-ons' item buttons.

## Scoring

edlsh's ForeverBiS v3.10.0 does not publish rankings or a multi-spec tracking setting. This companion enables the three Druid profiles above and reads the saved ForeverBiS weight mode when present; otherwise it uses Leveling below 60 and PvE at 60. Balance and Bear use the pinned ForeverDB Balance/Feral Combat weights, packed gear stats and effects, and published ladder scores where those meaningfully differ from the reconstructed score. Gear need not be on the ladder to be compared. Feral Cat uses the separately published [ForeverDB Cat simulator](https://foreverdb.net/sim/druid/feral) profile (AP scale), not Bear weights. Cat has one profile regardless of mode. If the pinned snapshot lacks an item, the addon falls back to mapped client item stats. For random suffixes it compares the full-link client stats to the base item's client stats; without both it skips the suffix item rather than applying the base score to all variants.

This is an item-score comparison, not a simulator: it does not optimize full-set bonuses or stat caps, enchantment effects on ordinary items, or special effects absent from its dataset. It does not reproduce all of ForeverBiS's source and pick logic. Bank items that cannot currently be read or equipped cannot be reliably ranked; first visit the bank and refresh if the client is still loading item data.

**Data from ForeverDB.net (https://foreverdb.net)** — pinned to edlsh's v3.10.0 bundled snapshot, client build 1.60.1.71346, ForeverDB data version 2026-12-11.9e8e42fc, ForeverDB Helper 1.11.0. `Data/Gear.lua`, `Data/GearSources.lua`, and `Data/HelperGear.lua` (upstream Helper/Gear.lua) are shipped unchanged. See `Data/LICENSE.txt`, `Data/NOTICE.txt`, and `Data/COPYING.txt` for GPL-3.0 and attribution terms. ForeverUpgrades source is distributed under GPL-3.0.
