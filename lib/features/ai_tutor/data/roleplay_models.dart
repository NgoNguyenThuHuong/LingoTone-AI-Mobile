import '../../../core/errors/app_exception.dart';

/// Typed AI API result preserving the Backend's transparent `isFallback` flag.
class AiEnvelopeResult<T> {
  const AiEnvelopeResult({
    required this.data,
    required this.isFallback,
    required this.message,
  });

  final T data;
  final bool isFallback;
  final String message;
}

/// Roleplay scenario returned by `GET /api/v1/ai/roleplay/scenarios`.
class RoleplayScenario {
  const RoleplayScenario({
    required this.id,
    required this.title,
    required this.description,
    required this.hskLevel,
    required this.context,
    required this.expectedDialogue,
  });

  final int id;
  final String title;
  final String description;
  final int hskLevel;
  final String context;
  final String expectedDialogue;

  factory RoleplayScenario.fromJson(Map<String, dynamic> json) {
    return RoleplayScenario(
      id: _readInt(json, 'id'),
      title: _readString(json, 'title'),
      description: _readString(json, 'description', defaultValue: ''),
      hskLevel: _readInt(json, 'hskLevel', defaultValue: 1),
      context: _readString(json, 'context', defaultValue: ''),
      expectedDialogue: _readString(json, 'expectedDialogue', defaultValue: ''),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoleplayScenario &&
          id == other.id &&
          title == other.title &&
          description == other.description &&
          hskLevel == other.hskLevel &&
          context == other.context &&
          expectedDialogue == other.expectedDialogue;

  @override
  int get hashCode =>
      Object.hash(id, title, description, hskLevel, context, expectedDialogue);
}

/// Conversation turn sent in `history` of `POST /api/v1/ai/roleplay/chat`.
class RoleplayHistoryTurn {
  const RoleplayHistoryTurn({required this.role, required this.content});

  final String role; // 'user' | 'assistant'
  final String content;

  Map<String, dynamic> toJson() => {'role': role, 'content': content};
}

/// AI tutor reply returned by `POST /api/v1/ai/roleplay/chat`.
class RoleplayAiReply {
  const RoleplayAiReply({
    required this.replyHanzi,
    required this.replyPinyin,
    required this.replyVietnamese,
    this.correction,
    required this.suggestion,
    required this.isCompleted,
    this.fallbackReason,
    this.isFallback = false,
  });

  final String replyHanzi;
  final String replyPinyin;
  final String replyVietnamese;
  final String? correction;
  final String suggestion;
  final bool isCompleted;
  final String? fallbackReason;
  final bool isFallback;

  factory RoleplayAiReply.fromJson(
    Map<String, dynamic> json, {
    bool isFallback = false,
  }) {
    final hanzi = _readString(json, 'replyHanzi');
    if (hanzi.trim().isEmpty) {
      throw const AppException(
        'Phản hồi hội thoại AI thiếu nội dung replyHanzi.',
        type: AppErrorType.invalidResponse,
      );
    }

    return RoleplayAiReply(
      replyHanzi: hanzi,
      replyPinyin: _readString(json, 'replyPinyin', defaultValue: ''),
      replyVietnamese: _readString(json, 'replyVietnamese', defaultValue: ''),
      correction: _readNullableString(json['correction']),
      suggestion: _readString(json, 'suggestion', defaultValue: ''),
      isCompleted: json['isCompleted'] == true,
      fallbackReason: _readNullableString(json['fallbackReason']),
      isFallback: isFallback || json['fallbackReason'] != null,
    );
  }
}

/// Chat bubble item rendered in `RoleplayChatPage`.
class RoleplayChatMessage {
  const RoleplayChatMessage({
    required this.id,
    required this.isUser,
    required this.hanzi,
    this.pinyin = '',
    this.vietnamese = '',
    this.correction,
    this.suggestion = '',
    this.isFallback = false,
    this.fallbackReason,
    required this.timestamp,
  });

  final String id;
  final bool isUser;
  final String hanzi;
  final String pinyin;
  final String vietnamese;
  final String? correction;
  final String suggestion;
  final bool isFallback;
  final String? fallbackReason;
  final DateTime timestamp;
}

/// Server-confirmed XP & level result returned by `POST /api/v1/ai/roleplay/complete`.
class RoleplayCompletionResult {
  const RoleplayCompletionResult({
    required this.scenarioId,
    required this.turnsCompleted,
    required this.xpEarned,
    required this.totalXp,
    required this.level,
  });

  final int scenarioId;
  final int turnsCompleted;
  final int xpEarned;
  final int totalXp;
  final int level;

  factory RoleplayCompletionResult.fromJson(Map<String, dynamic> json) {
    return RoleplayCompletionResult(
      scenarioId: _readInt(json, 'scenarioId'),
      turnsCompleted: _readInt(json, 'turnsCompleted'),
      xpEarned: _readInt(json, 'xpEarned'),
      totalXp: _readInt(json, 'totalXp'),
      level: _readInt(json, 'level'),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoleplayCompletionResult &&
          scenarioId == other.scenarioId &&
          turnsCompleted == other.turnsCompleted &&
          xpEarned == other.xpEarned &&
          totalXp == other.totalXp &&
          level == other.level;

  @override
  int get hashCode =>
      Object.hash(scenarioId, turnsCompleted, xpEarned, totalXp, level);
}

int _readInt(Map<String, dynamic> json, String key, {int? defaultValue}) {
  final raw = json[key];
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  final parsed = raw == null ? null : int.tryParse(raw.toString());
  if (parsed != null) return parsed;
  if (defaultValue != null) return defaultValue;
  throw AppException(
    'Thiếu hoặc sai định dạng trường "$key".',
    type: AppErrorType.invalidResponse,
  );
}

String _readString(
  Map<String, dynamic> json,
  String key, {
  String? defaultValue,
}) {
  final raw = json[key];
  if (raw != null) return raw.toString();
  if (defaultValue != null) return defaultValue;
  throw AppException(
    'Thiếu trường "$key" trong phản hồi AI.',
    type: AppErrorType.invalidResponse,
  );
}

String? _readNullableString(Object? raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  return s.isEmpty ? null : s;
}
