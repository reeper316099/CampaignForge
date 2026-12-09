/// Assembles the text the user copies into their own AI. Everything about the
/// format is generated from the pack, so prompt and validator cannot drift.
library;

import '../campaign/campaign_model.dart';
import '../pack/entity_file.dart';
import '../pack/field_kinds.dart';
import '../pack/pack_model.dart';
import 'context_pack.dart';

/// Whether the AI writes new entries or changes existing ones.
enum PromptMode {
  /// New entries.
  create,

  /// Changed versions of chosen entries.
  revise,
}

/// Above this many characters the app warns, unless the user changes it.
const int defaultPromptWarnLength = 60000;

/// A rough guess at tokens; real tokenizers differ.
int roughTokens(String text) => (text.length / 4).ceil();

/// Describes a kind of value in words.
String describeKind(FieldKind kind) => switch (kind) {
  StringKind() => 'one line of text',
  TextKind() => 'Markdown text',
  IntKind() => 'whole number',
  NumberKind() => 'number',
  BoolKind() => 'true or false',
  EnumKind(:final values) => 'one of ${values.map((v) => '"$v"').join(', ')}',
  DiceKind() => 'dice such as "2d6+3"',
  RefKind(:final type) => 'reference "${type ?? 'type'}/id"',
  ListKind(:final element) => 'list of: ${describeKind(element)}',
  MapKind(:final value) => 'group of name: ${describeKind(value)}',
  ObjectKind(:final fields) =>
    'group with keys ${fields.map((f) => '${f.key} (${describeKind(f.kind)}'
        '${f.required ? ', required' : ''}${_range(f)})').join(', ')}',
};

String _range(FieldDefinition f) => switch ((f.min, f.max)) {
  (null, null) => '',
  (final min?, null) => ', at least $min',
  (null, final max?) => ', at most $max',
  (final min?, final max?) => ', $min to $max',
};

String _cell(String text) => text.replaceAll('|', r'\|').replaceAll('\n', ' ');

String _fieldTable(TypeDefinition type) => [
  '| key | value | required | DM only | notes |',
  '| --- | --- | --- | --- | --- |',
  for (final f in type.fields)
    '| ${f.key} | ${_cell('${describeKind(f.kind)}${_range(f)}')} | '
        '${f.required ? 'yes' : 'no'} | ${f.dmOnly ? 'yes' : 'no'} | '
        '${_cell(f.help ?? f.label)} |',
].join('\n');

/// One file in the paste format, as an illustration.
String _fileBlock(String path, String content) =>
    '=====FORGE FILE: $path=====\n${content.trimRight()}\n'
    '=====END FORGE FILE=====';

const String _formatRules = '''
Reply with one block per file, exactly like this:

=====FORGE FILE: entities/<folder>/<id>.md=====
---
<YAML front matter>
---
<Markdown body>
=====END FORGE FILE=====

Keys every file has:

| key | rules |
| --- | --- |
| forge | the number 1 |
| type | the type key below; must match the folder |
| id | lowercase words joined by hyphens, 64 characters at most; same as the file name |
| name | 1 to 120 characters |
| summary | one line, 200 characters at most |
| tags | list of up to 12; lowercase letters, digits and hyphens |
| visibility | "dm" or "players" |
| links | list of "type/id" or {ref: "type/id", rel: "short label"} |
| images | leave this out; you cannot attach images |
| image_prompt | optional text for an image generator |

YAML: only maps, lists, text, numbers, true/false and null. No anchors, aliases or tags. No key twice.

Body: headings 1 to 4, paragraphs, bold, italic, strikethrough, inline code, bullet, numbered and task lists, quotes, fenced code, horizontal rules, http/https/mailto links and wikilinks. No tables, no HTML.''';

const String _linkAndSafetyRules = '''
- Every `links` entry, reference field and [[wikilink]] must point to an entry listed in the campaign data or one you create in this same reply.
- Write a wikilink as [[type/id]] or [[type/id|display text]].
- Secrets only the Game Master may see go in a quote whose first line is exactly `> [!dm]`.
- No remote images and no HTML.
- Put every YAML string in double quotes.
- Leave visibility as "dm" unless the request says otherwise.
- Never write campaign.yaml or anything outside entities/.
- Do not add fields about who wrote or reviewed a file.
- Invent original names and flavor. Do not copy text from published books.''';

String _brief(CampaignInfo info) {
  final b = info.brief;
  final lines = [
    'Campaign: ${info.title}',
    if (info.description.isNotEmpty) 'Description: ${info.description}',
    if (b.setting.isNotEmpty) 'Setting: ${b.setting}',
    if (b.tone.isNotEmpty) 'Tone: ${b.tone}',
    if (b.partySize != null) 'Party size: ${b.partySize}',
    if (b.partyLevel != null) 'Party level: ${b.partyLevel}',
    if (b.themes.isNotEmpty) 'Themes: ${b.themes.join(', ')}',
    if (b.avoid.isNotEmpty) 'Avoid: ${b.avoid.join(', ')}',
    if (b.houseRules.isNotEmpty) 'House rules: ${b.houseRules}',
  ];
  return lines.join('\n');
}

/// Builds the whole prompt. [context] is the output of [buildContextPack];
/// [revising] holds the entries to change in [PromptMode.revise].
String buildPrompt({
  required PackDefinition pack,
  required CampaignInfo info,
  required PromptMode mode,
  required String request,
  PresetDefinition? preset,
  String context = '',
  List<ContextEntry> revising = const [],
  bool excludeDm = false,
}) {
  final contract = StringBuffer()
    ..writeln(_formatRules)
    ..writeln()
    ..writeln(
      'Types you may create (key and folder): '
      '${pack.types.map((t) => '${t.key} → entities/${t.plural}/').join(', ')}.',
    )
    ..writeln()
    ..writeln(
      'The examples show the shape only. Their ids do not exist in this '
      'campaign.',
    );
  for (final type in pack.types) {
    final id = type.exampleData['id'];
    contract
      ..writeln()
      ..writeln('### ${type.label} (type: "${type.key}")');
    if (type.fields.isNotEmpty) {
      contract
        ..writeln()
        ..writeln(_fieldTable(type));
    }
    contract
      ..writeln()
      ..writeln(
        _fileBlock(
          'entities/${type.plural}/${id is String ? id : 'example'}.md',
          serializeEntity(type, type.exampleData, type.exampleBody),
        ),
      );
  }

  final targets = revising.toList()
    ..sort((a, b) => '${a.ref}'.compareTo('${b.ref}'));
  final task = [
    if (mode == PromptMode.create)
      'Create new entries. Do not reuse an id that already exists.'
    else
      'Revise the entries below. Return each with the SAME id and path, as a '
          'complete file. Keep every key and secret you were not asked to '
          'change.',
    if (preset != null) preset.guidance,
    if (request.trim().isNotEmpty) 'Request:\n${request.trim()}',
    if (mode == PromptMode.revise)
      for (final entry in targets)
        if (pack.type(entry.ref.type) case final type?)
          '$contextStart\n$contextWarning\n\n${guardDataLines(_fileBlock('entities/${type.plural}/${entry.ref.slug}.md', contextFileText(pack, entry, excludeDm: excludeDm)))}\n$contextEnd',
  ].join('\n\n');

  final sections = <(String, String)>[
    (
      'ROLE',
      'You are helping a Game Master build a campaign for ${pack.name}. '
          'You produce files, not chat.',
    ),
    ('OUTPUT CONTRACT', contract.toString().trimRight()),
    (
      'RULES',
      [
        _linkAndSafetyRules,
        if (pack.promptRules.isNotEmpty) pack.promptRules,
      ].join('\n'),
    ),
    ('CAMPAIGN BRIEF', _brief(info)),
    if (context.isNotEmpty) ('CONTEXT', context),
    ('TASK', task),
    (
      'SELF-CHECK',
      [
        'Before answering, check:',
        '- every id is unique and matches its file name;',
        '- required fields are present and choices are spelled exactly;',
        '- every link and wikilink resolves;',
        '- every YAML string is double-quoted;',
        if (pack.promptCheck.isNotEmpty) '- ${pack.promptCheck}',
      ].join('\n'),
    ),
    (
      'OUTPUT RULES',
      'Reply with the file blocks only, then at most 5 lines under the heading '
          'AI NOTES stating assumptions.',
    ),
  ];
  return '${sections.map((s) => '## ${s.$1}\n\n${s.$2}').join('\n\n')}\n';
}
