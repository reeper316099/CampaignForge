# Pack format

A system pack is a folder of data. It cannot contain code.

```
pack.yaml          id, version, name, description, accent, license,
                   types (ordered list), presets, attribution (optional file)
types/<key>.yaml   one per entity type
prompt/*.md        preset guidance
attribution.md     appended to exports (optional)
```

All YAML follows the same restricted subset as entity files.

## Type file

| Key | Meaning |
| --- | --- |
| `key`, `label` | id used in refs, and display name |
| `plural` | folder name under `entities/` |
| `icon` | a built-in Material icon name |
| `view` | `generic`, `statblock`, `encounter` or `map` |
| `list_columns` | field keys shown in lists |
| `validators` | names of advisory checks built into the app |
| `fields` | see below |
| `example` | `front_matter` and `body`; must be valid with no warnings |

## Fields

Attributes: `key`, `label`, `kind`, `required`, `default`, `min`, `max`, `help`,
`dm_only`, plus `values` (enum), `type` (ref target) and `fields` (object).

Kinds: `string`, `text`, `int`, `number`, `bool`, `enum`, `dice`, `ref`,
`object`, `list<kind>`, `map<string,kind>`. For `list<enum>`, `list<ref>` and
`list<object>`, put `values`, `type` or `fields` on the same field. `min` and
`max` apply to numbers.

Field keys cannot reuse a common key or a provenance key.

## Prompt keys in `pack.yaml`

- `presets`: list of `{key, label, file}`; `file` is Markdown guidance added to the
  prompt's TASK section.
- `prompt_rules`: Markdown file of extra rules appended to RULES.
- `prompt_check`: one sentence added to the SELF-CHECK section.
- `watchlist`: YAML file with `names:`, a list of names to warn about on import.
  A campaign can override it with `.forge/ip-watchlist.yaml`.

## The 5E pack's checks

All are advisory warnings worded "looks inconsistent with SRD guidance, verify".
Tables live in `lib/domain/pack/validators/dnd5e.dart`, copied from SRD 5.2.1 and
compared with the SRD text by `test/domain/srd_spot_test.dart` (which needs the
private `reference/srd.txt`, so CI skips it).

| Name | Checks |
| --- | --- |
| `abilities_in_range` | scores are 1 to 30 |
| `cr_xp_match` | XP equals the CR table (CR 0 accepts 0 or 10) |
| `pb_matches_cr` | Proficiency Bonus equals the CR band |
| `hp_matches_dice` | average = dice average rounded down + bonus; bonus = Constitution modifier x dice |
| `save_bonus_plausible` | a save is the modifier, or modifier + Proficiency Bonus |
| `skill_bonus_plausible` | a skill is the modifier, + bonus, or + 2x bonus (Expertise) |
| `passive_perception_matches` | 10 + Perception bonus (or Wisdom modifier) |

`attribution: "attribution.md"` in `pack.yaml` names the text added to exports and
shown in About. Faction attitudes use the SRD's own three: hostile, indifferent,
friendly. The encounter view shows only "Total XP from listed creatures".

## Maps and pins

A `map` entry has one picture (`image: "assets/..."`) and a `pins` list. Each pin
has `label`, and optionally `ref` (`type/slug`), `x` and `y`, `visibility`
(`dm` or `players`, default `dm`) and `note`. `x` and `y` are fractions of the
picture, 0.0 across/down from the top left, so pins stay correct at any zoom or
picture size. A pin with no coordinates, or only one, is "not placed": it waits
in the tray (AI replies can't see the picture, so they usually leave them out).
In the players' preview and the player-safe export, any list whose items have a
`visibility` field keeps only the items marked `players`, so DM-only pins never
leave the DM's view.

## Loading

A broken pack is rejected with reasons. An unknown view falls back to `generic`
and an unknown validator is skipped; both are warnings.

The prompt section files for the `dnd5e-srd` pack, its rules validators, name
watchlist and attribution text are not written yet.
