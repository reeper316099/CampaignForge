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

## Loading

A broken pack is rejected with reasons. An unknown view falls back to `generic`
and an unknown validator is skipped; both are warnings.

The prompt section files for the `dnd5e-srd` pack, its rules validators, name
watchlist and attribution text are not written yet.
