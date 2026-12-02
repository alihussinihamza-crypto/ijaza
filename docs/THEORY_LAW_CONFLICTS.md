# Theory guide vs. the app's law: cross-check (2026-12-01)

Sources compared: `data/violations.json` and `data/law.json` (Traffic Law No. 8 of 2019 as held in the app, all records still `verified: false`), and the owner's facts of 2026-12-01 (ages, 10-year validity, renewal fine, fees).
Guide answers (`all.json`) are untouched. Our explanations keep teaching the guide's marked answer as the exam answer and add one sentence with the law's figure. Built by `scratchpad/apply_law.py`.

## Conflicts (explanation edited, `review` set or extended)

| id | Guide's figure | Official figure (source) | What we changed |
|---|---|---|---|
| g103 | No plates: fine only (rejects impound) | 200,000 IQD **and** car held until plates fitted (art. 25, `no_plates`) | Removed «لا حجز المركبة»; added law sentence |
| g220 | Tinted glass/curtains: fine only (rejects impound) | 200,000 IQD **and** car held until tint removed (art. 25, `tinted_glass`) | Removed «لا حجز المركبة»; added law sentence |
| g99 | Wrong way: fine only (rejects "fine + impound") | 200,000 IQD (art. 25); tier 25-1 impound up to 5 days (art. 28, `law.json vehicle_impound`) | Removed «فلا تختر حجز المركبة ولا الاثنين معاً»; added law sentence |
| g216 | Reckless driving: fine only (rejects impound) | 200,000 IQD (art. 25) + impound up to 5 days (art. 28) | Removed «ولا حجز المركبة»; added law sentence |
| g217 | Uncovered load: fine only (rejects impound) | 200,000 IQD (art. 25) + impound up to 5 days (art. 28) | Removed «لا حجز الحمولة ولا حجز المركبة»; added law sentence |
| g134 | Threaten/assault officer: up to 3 years | Insult/threat: prison ≤ 3 months; assault: prison ≤ 1 year (art. 38) | Added law sentence |
| g136 | Assault with injury: prison ≤ 5 years | Assault ≤ 1 year; "severe imprisonment" if injury, no term stated (art. 38); 5 years not in the law | Added law sentence |
| s67 | No licence: prison (rejects "prison and fine") | Prison 1–3 months **or** 200,000 IQD, impound ≤ 10 days (art. 32) | Added law sentence |
| g274 | Child on driver's lap: 40,000 IQD | Child ≤ 8 in front seat: 50,000 IQD (art. 25, `no_seatbelt`); no 40,000 in the law | Added law sentence |
| g234 | Opening left door unsafely: 15,000 IQD | No such item; lowest driver fine is 50,000 IQD (art. 25; nearest `moving_off_unsafely` 50,000) | Added sentence saying 15,000 is the guide's exam answer only |
| g268 | Children up to **10** in the back seat | Children up to **8** banned from front seat, 50,000 IQD (art. 25) | Added law sentence |
| g129 | Public vehicle licence: age 20 | Owner: 21 for large public vehicles, 24 for buses of 9+ (law.json art. 21: cat. B = 20, cat. C = 25) | Added owner's ages «حسب مديرية المرور العامة» |
| g55 | Temporary customs plate: 60 days after purchase | Registration within 30 days of sale/registration letter, else 50,000 IQD (art. 25, `registration_late`); may be a different rule | Added law sentence, flagged "possible conflict" |

## Matches (law cited briefly, no conflict)

| id | Guide | Law |
|---|---|---|
| g30, g98 | Fine | 200,000 IQD (art. 25); impound ≤ 5 days possible (art. 28). No impound option in these questions |
| g41 | Not renewing registration: fine | 50,000 IQD after the one-month grace (art. 25) |
| g56, g219 | Parking where forbidden: fine | 50,000 IQD (art. 25) |
| g69 | Throwing things from window: fine | Littering 50,000 IQD (art. 25) |
| g221, g222, g228 | Fine | 100,000 IQD each (art. 25) |
| g224, g230, g235 | Fine | 50,000 IQD each (art. 25) |
| s143 | Seat belt: fine | 50,000 IQD (art. 25) |
| g166 | DUI: prison or fine or both | Prison 3 months–1 year or 200,000–500,000 IQD or both (art. 34) |
| g273 | Lending car to unlicensed: prison or fine or both | Prison 1–3 months or 100,000–150,000 IQD or both (art. 33) |
| g133 | Private licence 18 | 18 (owner; law.json art. 21) |
| g131 | Construction licence 20 | 20 (law.json art. 21, cat. و) |
| g151 | Motorcycle 16 | 16 small/medium; owner adds 20 for large after 2 years (added) |
| g267 | Child in front seat: never | Law bans children ≤ 8 in front seat (cited; guide is stricter) |

## Chapters edited (chapters.json, Arabic and English)

- `driver_law` §0 (ages): added the owner's official ages.
- `driver_law` §2 (documents, 60-day customs plate): added 10-year validity (art. 23), renewal fine 50,000 (art. 25), 30-day registration fine 50,000 (art. 25).
- `driver_law` §5 (fines list): added impound for no plates / tinted glass (art. 25) and 200,000 + impound ≤ 5 days for the gravest (art. 28).
- `driver_law` §6 (15,000 / 40,000 / 3 and 5 years / prison for no licence): added the law's figures (arts. 25, 32, 38).
- `pedestrians_passengers` §5 (children up to 10): added the 8-year front-seat rule (art. 25).

## No official figure in the app's law (left as the guide says)

- Speed limits g15, g46, g48, g49, g140, g272, s51, s104 (law only fines speeding, 200,000, art. 25); following distances g37, g132, s107; reversing 10 m / 5 m (g111, g264); parking distances g112, s28, s35, s42; warning triangle s46, s149; load overhang g183, g188; widths g162, g236; idling g141, g145, g176, g242; rest g250.
- Emergency numbers g96 (115) and g280 (188): in neither source. Unresolved; review notes kept.
- Pass mark g24 (80%): law.json says pass marks are set by a statement of the Director General (2009 instructions art. 101), no figure.
- Penalty "fine" with no matching law item: g39 (technical inspection), g101 (no lights at night), g226, g233, g240; g239, g218 (no figure).

## Discrepancies inside the sources (for the owner)

- Bus age: owner says 24 for buses of 9+ passengers; `law.json` has category C = 25 and B = 20. Large public vehicles: owner 21.
- Early-payment halving: owner says within 72 **days**; `law.json fine_payment_rule` (art. 28) says 72 **hours**. Owner cites art. 25 for the renewal fine, law.json art. 28 for the payment rule. Not used in any text.
- Fees (application 20,000, eye exam 25,000, tests 30,000, printing 80,000): no guide question or chapter mentions fees; not added.
