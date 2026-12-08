/// Who wrote each entity, kept in `.forge/provenance.json`.
///
/// Only the app writes this. Files, and therefore any AI, cannot set it.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../format/entity_ref.dart';
import '../format/front_matter.dart';

/// Where an entity's current content came from.
enum Origin {
  /// Written by the user.
  human('human'),

  /// Accepted from an AI and not yet reviewed.
  aiDraft('ai-draft'),

  /// Accepted from an AI and marked as read.
  aiReviewed('ai-reviewed'),

  /// From an AI, then changed.
  aiEdited('ai-edited');

  const Origin(this.id);

  /// The value stored in the file.
  final String id;
}

/// SHA-256 of the text with line endings normalized, so moving a file between
/// operating systems doesn't count as an edit.
String contentHash(String content) =>
    sha256.convert(utf8.encode(normalizeText(content).text)).toString();

/// The record for one entity.
class ProvenanceRecord {
  /// Creates a record.
  const ProvenanceRecord({
    required this.origin,
    this.importId,
    this.createdAt,
    this.acceptedAt,
    this.contentHash,
    this.reviewedAt,
    this.editedAt,
  });

  /// A new entity written by the user.
  factory ProvenanceRecord.human(DateTime now) =>
      ProvenanceRecord(origin: Origin.human, createdAt: now);

  /// A newly accepted AI item.
  factory ProvenanceRecord.accepted({
    required String importId,
    required String content,
    required DateTime now,
  }) => ProvenanceRecord(
    origin: Origin.aiDraft,
    importId: importId,
    createdAt: now,
    acceptedAt: now,
    contentHash: _hashOf(content),
  );

  /// Stored origin.
  final Origin origin;

  /// The import that brought it in.
  final String? importId;

  /// When the app first created the file.
  final DateTime? createdAt;

  /// When it was accepted.
  final DateTime? acceptedAt;

  /// Hash of the file as accepted.
  final String? contentHash;

  /// When it was marked reviewed.
  final DateTime? reviewedAt;

  /// When the app last saved a change to it.
  final DateTime? editedAt;

  /// What to show for a file whose hash is now [currentHash].
  Origin effective(String currentHash) =>
      origin != Origin.human &&
          contentHash != null &&
          contentHash != currentHash
      ? Origin.aiEdited
      : origin;

  /// After "Mark reviewed". Human entities are unaffected.
  ProvenanceRecord reviewed(DateTime now) => origin == Origin.human
      ? this
      : _copy(origin: Origin.aiReviewed, reviewedAt: now);

  /// After the app saved a change.
  ProvenanceRecord edited(DateTime now) => _copy(editedAt: now);

  /// After the app itself rewrote the file, such as updating a renamed link.
  /// That is not a human edit, so an untouched item stays untouched.
  ProvenanceRecord rewritten(String oldHash, String newHash) =>
      contentHash == oldHash ? _copy(contentHash: newHash) : this;

  ProvenanceRecord _copy({
    Origin? origin,
    String? contentHash,
    DateTime? reviewedAt,
    DateTime? editedAt,
  }) => ProvenanceRecord(
    origin: origin ?? this.origin,
    importId: importId,
    createdAt: createdAt,
    acceptedAt: acceptedAt,
    contentHash: contentHash ?? this.contentHash,
    reviewedAt: reviewedAt ?? this.reviewedAt,
    editedAt: editedAt ?? this.editedAt,
  );

  /// The JSON form.
  Map<String, Object?> toJson() => {
    'origin': origin.id,
    'importId': ?importId,
    'createdAt': ?createdAt?.toUtc().toIso8601String(),
    'acceptedAt': ?acceptedAt?.toUtc().toIso8601String(),
    'contentHash': ?contentHash,
    'reviewedAt': ?reviewedAt?.toUtc().toIso8601String(),
    'editedAt': ?editedAt?.toUtc().toIso8601String(),
  };

  /// Reads the JSON form, or null if the origin is unknown.
  static ProvenanceRecord? fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final origin = Origin.values
        .where((o) => o.id == raw['origin'])
        .firstOrNull;
    if (origin == null) return null;
    String? text(String key) => switch (raw[key]) {
      final String s => s,
      _ => null,
    };
    DateTime? time(String key) => DateTime.tryParse(text(key) ?? '');
    return ProvenanceRecord(
      origin: origin,
      importId: text('importId'),
      createdAt: time('createdAt'),
      acceptedAt: time('acceptedAt'),
      contentHash: text('contentHash'),
      reviewedAt: time('reviewedAt'),
      editedAt: time('editedAt'),
    );
  }
}

/// Top-level function so the factory above can reach it despite the field name.
String _hashOf(String content) => contentHash(content);

/// Reads the whole file. Returns null if it isn't the expected JSON.
Map<EntityRef, ProvenanceRecord>? decodeProvenance(String source) {
  final Object? json;
  try {
    json = jsonDecode(source);
  } on FormatException {
    return null;
  }
  if (json is! Map<String, Object?>) return null;
  final result = <EntityRef, ProvenanceRecord>{};
  for (final MapEntry(:key, :value) in json.entries) {
    final ref = EntityRef.tryParse(key);
    final record = ProvenanceRecord.fromJson(value);
    if (ref != null && record != null) result[ref] = record;
  }
  return result;
}

/// Writes the whole file, sorted so changes are easy to read.
String encodeProvenance(Map<EntityRef, ProvenanceRecord> records) {
  final keys = records.keys.toList()
    ..sort((a, b) => a.toString().compareTo(b.toString()));
  return '${const JsonEncoder.withIndent('  ').convert({for (final key in keys) '$key': records[key]?.toJson()})}\n';
}
