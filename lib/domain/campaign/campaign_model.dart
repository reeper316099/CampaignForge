/// `campaign.yaml`: the app-owned description of one campaign.
library;

import 'dart:math';

import '../format/front_matter.dart';
import '../format/issue.dart';
import '../format/slug.dart';
import '../format/yaml_subset.dart';
import '../format/yaml_writer.dart';

/// The GM's notes about the campaign, used later to build prompts.
class CampaignBrief {
  /// Creates a brief; everything is optional.
  const CampaignBrief({
    this.setting = '',
    this.tone = '',
    this.partySize,
    this.partyLevel,
    this.themes = const [],
    this.avoid = const [],
    this.houseRules = '',
  });

  /// Where and when.
  final String setting;

  /// Mood.
  final String tone;

  /// Number of player characters.
  final int? partySize;

  /// Their level.
  final int? partyLevel;

  /// Things to include.
  final List<String> themes;

  /// Things to leave out.
  final List<String> avoid;

  /// Table rules.
  final String houseRules;

  /// The YAML form, without empty values.
  Map<String, Object?> toMap() => {
    if (setting.isNotEmpty) 'setting': setting,
    if (tone.isNotEmpty) 'tone': tone,
    if (partySize != null || partyLevel != null)
      'party': {'size': ?partySize, 'level': ?partyLevel},
    if (themes.isNotEmpty) 'themes': themes,
    if (avoid.isNotEmpty) 'avoid': avoid,
    if (houseRules.isNotEmpty) 'house_rules': houseRules,
  };

  /// Reads a brief, ignoring values of the wrong kind.
  static CampaignBrief fromValue(Object? raw) {
    if (raw is! Map<String, Object?>) return const CampaignBrief();
    String text(String key) => switch (raw[key]) {
      final String s => s,
      _ => '',
    };
    List<String> list(String key) => switch (raw[key]) {
      final List<Object?> l => l.whereType<String>().toList(),
      _ => const [],
    };
    final party = raw['party'];
    int? number(String key) => party is Map<String, Object?>
        ? switch (party[key]) {
            final int n => n,
            _ => null,
          }
        : null;
    return CampaignBrief(
      setting: text('setting'),
      tone: text('tone'),
      partySize: number('size'),
      partyLevel: number('level'),
      themes: list('themes'),
      avoid: list('avoid'),
      houseRules: text('house_rules'),
    );
  }
}

/// Everything stored in `campaign.yaml`.
class CampaignInfo {
  /// Creates the description.
  const CampaignInfo({
    required this.id,
    required this.title,
    required this.packId,
    required this.packVersion,
    required this.created,
    this.description = '',
    this.cover,
    this.brief = const CampaignBrief(),
    this.extra = const {},
  });

  /// Random id that survives moving the folder.
  final String id;

  /// Display title.
  final String title;

  /// System pack id.
  final String packId;

  /// Pack version the campaign was made with.
  final int packVersion;

  /// ISO 8601 creation time.
  final String created;

  /// Short description for the dashboard.
  final String description;

  /// Optional image path under `assets/`.
  final String? cover;

  /// GM notes.
  final CampaignBrief brief;

  /// Keys this version doesn't know, kept as they are.
  final Map<String, Object?> extra;

  /// Copy with the user-editable parts replaced.
  CampaignInfo copyWith({
    String? title,
    String? description,
    String? cover,
    CampaignBrief? brief,
  }) => CampaignInfo(
    id: id,
    title: title ?? this.title,
    packId: packId,
    packVersion: packVersion,
    created: created,
    description: description ?? this.description,
    cover: cover ?? this.cover,
    brief: brief ?? this.brief,
    extra: extra,
  );
}

const List<String> _keys = [
  'forge', 'id', 'title', 'pack', 'pack_version', 'created', 'description', //
  'cover', 'brief',
];

/// Result of reading `campaign.yaml`; [info] is null if it was unusable.
typedef CampaignParse = ({CampaignInfo? info, List<Issue> issues});

/// Reads `campaign.yaml` with the same restricted YAML as entity files.
CampaignParse parseCampaignYaml(String source) {
  switch (parseYamlSubset(normalizeText(source).text)) {
    case YamlRejected(:final issue):
      return (info: null, issues: [issue]);
    case YamlOk(:final data):
      final issues = <Issue>[];
      String? required(String key) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) return value;
        issues.add(Issue.error('campaign.$key', '$key: is required'));
        return null;
      }

      if (data['forge'] != 1) {
        issues.add(const Issue.error('campaign.forge', 'forge: must be 1'));
      }
      final id = required('id');
      final title = required('title');
      final pack = required('pack');
      if (pack != null && !isValidSlug(pack)) {
        issues.add(const Issue.error('campaign.pack', 'pack: not a pack id'));
      }
      if (id == null || title == null || pack == null || hasErrors(issues)) {
        return (info: null, issues: issues);
      }
      return (
        info: CampaignInfo(
          id: id,
          title: title,
          packId: pack,
          packVersion: switch (data['pack_version']) {
            final int n => n,
            _ => 1,
          },
          created: switch (data['created']) {
            final String s => s,
            _ => '',
          },
          description: switch (data['description']) {
            final String s => s,
            _ => '',
          },
          cover: switch (data['cover']) {
            final String s => s,
            _ => null,
          },
          brief: CampaignBrief.fromValue(data['brief']),
          extra: {
            for (final e in data.entries)
              if (!_keys.contains(e.key)) e.key: e.value,
          },
        ),
        issues: issues,
      );
  }
}

/// Builds the text of `campaign.yaml`. Deterministic.
String writeCampaignYaml(CampaignInfo info) {
  final brief = info.brief.toMap();
  return writeYaml({
    'forge': 1,
    'id': info.id,
    'title': info.title,
    'pack': info.packId,
    'pack_version': info.packVersion,
    'created': info.created,
    'description': info.description,
    'cover': ?info.cover,
    if (brief.isNotEmpty) 'brief': brief,
    ...info.extra,
  });
}

/// A random version 4 UUID.
String newUuid([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => source.nextInt(256));
  bytes[6] = (bytes[6] & 0x0F) | 0x40;
  bytes[8] = (bytes[8] & 0x3F) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
