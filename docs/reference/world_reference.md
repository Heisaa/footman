# The world beside real squads

How the generated world's men compare with real first-division squads: age,
height and foot by role, who stands in the flank slots, and how good a man is
for his age. A reference for whether the world reads like football to someone
who follows it. It is not a target: a lower-division world of its own may sit
off these numbers, as long as nothing in it looks wrong.

- **Real:** the open Transfermarkt dataset (dcaribou/transfermarkt-datasets,
  `players.csv.gz`), players in the latest season's squads of the first
  divisions it covers, 22,036 men. Age is on 1 September. Read with
  `python3 tools/reference/tm_world.py runs/realdata/tm/players.csv.gz`.
- **World:** `tools/_world_reference_probe.gd`, 40 leagues of nine clubs from
  `WorldGen.league`, 6,480 men. "Switches on" is
  `--exp WorldGen.age_by_role=true,WorldGen.height_by_role=true,WorldGen.flanks_by_foot=true`.

Transfermarkt only has first divisions. The big five and the rest differ
little in any of this, so a lower division probably does too.

## Age

Share aged 35 and over, per thousand, then share 33 and over.

| | Real | World | World, switches on |
|---|---|---|---|
| GK | 77, 14% | 21, 5% | 57, 11% |
| CB | 34, 8% | 31, 9% | 38, 10% |
| FB | 24, 6% | 18, 5% | 11, 3% |
| CM | 23, 5% | 24, 7% | 22, 7% |
| W | 17, 4% | 24, 6% | 16, 4% |
| ST | 35, 7% | 31, 8% | 26, 8% |

Median age is 23-25 in real squads and 25-26 in the world. Real squads carry
academy teenagers, which a world squad of eighteen does not.

## Height

Mean in cm, and the share 1.90 or taller / under 1.75.

| | Real | World | World, switches on |
|---|---|---|---|
| GK | 189.7, 52% / 0% | 184.5, 21% / 9% | 189.4, 47% / 0% |
| CB | 187.2, 33% / 1% | 184.0, 20% / 9% | 187.0, 34% / 5% |
| FB | 178.5, 2% / 21% | 179.0, 6% / 26% | 178.8, 6% / 27% |
| CM | 179.2, 4% / 20% | 178.8, 5% / 30% | 179.0, 5% / 28% |
| W | 176.8, 1% / 33% | 178.8, 5% / 27% | 177.2, 3% / 38% |
| ST | 183.9, 19% / 6% | 179.5, 7% / 25% | 183.5, 16% / 10% |

## Foot

About a quarter of men are left-footed, in both (real 25%, world 25%).
Where they stand is the difference:

| left-footed | Real | World | World, switches on |
|---|---|---|---|
| left-back | 92% | 34% | 52% |
| right-back | 0% | 29% | 10% |
| left winger | 16% | 31% | 31% |
| right winger | 45% | 35% | 34% |
| keeper | 12% | 20% | 21% |

The world's foot is drawn in `SimAttributes.left_foot_chance` from the
flank a man is drawn for, and sim/ is not changed here, so a left-back still
comes out left-footed about two times in three at best.

## Quality by age

Real is median market value in the big five, which is a price and carries
resale, so it peaks early: 25-26 for most roles, 23-24 for wingers and
holding midfielders, and falls by half or more past 30. The world's rating
for his role is close to flat from 21 to 33 in every role, a little lower
at 17-19.

## Where the world reads wrong

- **Full-backs on the wrong foot.** A left-footed right-back is about as
  common as a left-footed left-back, because a full-back's flank is a coin
  toss and the eleven never looks at his foot. It shows on the pitch: the
  cross, the bend and the side a man opens up on all come off the foot.
  `WorldGen.flanks_by_foot` pairs the full-backs left and right and puts the
  left-footer on the left.
- **No old keepers, too many old wingers.** Every role draws its age off
  one curve. `WorldGen.age_by_role` stretches a keeper's career and shortens
  a wide man's.
- **Short keepers, no target men.** One keeper in eleven is under 1.75 and
  half the real share is 1.90 or over; strikers are no taller than wingers.
  `WorldGen.height_by_role` gives each role its own mean and a keeper a
  narrower spread. Height reaches the match (`SimPlayer.height`, the head's
  reach), so this one changes aerial duels in `--world` matches.
- **Youth is as good as experience.** An 18-year-old is about as good for
  his role as a 28-year-old, apart from the physical age curve. Real
  footballers get better through their early twenties. Not changed: what a
  young player is worth, and whether he improves, is a question for the run
  structure, not for this reference.
- **Wingers are conventional.** Real wingers are mostly on the side
  opposite their foot (a right-footer on the left); the world draws them
  like full-backs. Left as it is: it is a style, and the inverted winger
  reading as a manager's choice is what `SimAttributes` wants.
