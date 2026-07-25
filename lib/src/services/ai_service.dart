import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/conversation.dart';
import '../models/partner.dart';

/// BYOK providers, ordered A→Z. Tera is offline-first; this whole layer is a
/// quality-of-life feature and nothing else in the app depends on it.
enum AiProvider {
  anthropic,
  gemini,
  llamaCpp,
  openAi,
  openRouter;

  String get label => switch (this) {
    anthropic => 'Anthropic (Claude)',
    gemini => 'Gemini',
    llamaCpp => 'Llama.cpp Server',
    openAi => 'OpenAI',
    openRouter => 'OpenRouter',
  };

  /// A local llama.cpp server usually runs without a key.
  bool get requiresKey => this != llamaCpp;

  /// llama.cpp needs the server address; everyone else has a fixed endpoint.
  bool get requiresBaseUrl => this == llamaCpp;

  /// Suggested model ids (current as of writing — the field stays free-text
  /// so any model the provider serves works).
  List<String> get suggestedModels => switch (this) {
    anthropic => const [
      'claude-opus-4-8',
      'claude-sonnet-5',
      'claude-haiku-4-5',
    ],
    gemini => const ['gemini-2.5-pro', 'gemini-2.5-flash'],
    llamaCpp => const [],
    openAi => const ['gpt-5', 'gpt-5-mini', 'gpt-4o'],
    openRouter => const [],
  };

  String get modelHelperText => switch (this) {
    llamaCpp => 'Optional — llama.cpp serves whatever model it was '
        'started with.',
    openRouter => 'Any model slug from openrouter.ai/models.',
    _ => 'Any model id this provider serves.',
  };
}

class AiReply {
  const AiReply({required this.content, this.tokensUsed});

  final String content;
  final int? tokensUsed;
}

/// Thrown with a partner-themed [message] (spec § Error Handling) and the
/// raw [detail] for the curious.
class AiServiceException implements Exception {
  const AiServiceException(this.message, [this.detail]);

  final String message;
  final String? detail;

  @override
  String toString() => detail == null ? message : '$message ($detail)';
}

const _networkError =
    'The stars are not aligned. Check your connection and try again.';
const _authError = 'The gate is locked. Check your API key in Settings.';
const _rateLimitError = 'The heavens are busy. Wait a moment and try again.';

class AiService {
  AiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _timeout = Duration(seconds: 120);

  /// Some gateways (OpenRouter and other Cloudflare-fronted APIs) reject the
  /// default `Dart/<version>` user agent with a 400/403. Present as a browser.
  static const _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:135.0) '
      'Gecko/20100101 Firefox/135.0';

  /// Sends [history] to the provider and returns the partner's reply.
  /// [systemPrompt] is required — callers resolve the conversation override /
  /// partner prompt / generated default before getting here.
  Future<AiReply> generateReply({
    required AiProvider provider,
    required String model,
    required String apiKey,
    required String systemPrompt,
    required List<Message> history,
    String? baseUrl,
    double temperature = 0.7,
    int maxTokens = 300,
  }) async {
    final turns = _collapseHistory(history);
    try {
      return switch (provider) {
        AiProvider.anthropic => await _anthropic(
          model,
          apiKey,
          systemPrompt,
          turns,
          temperature,
          maxTokens,
        ),
        AiProvider.gemini => await _gemini(
          model,
          apiKey,
          systemPrompt,
          turns,
          temperature,
          maxTokens,
        ),
        AiProvider.llamaCpp => await _openAiCompatible(
          _joinUrl(baseUrl ?? 'http://127.0.0.1:8080', '/v1/chat/completions'),
          model,
          apiKey,
          systemPrompt,
          turns,
          temperature,
          maxTokens,
          maxTokensField: 'max_tokens',
        ),
        AiProvider.openAi => await _openAiCompatible(
          'https://api.openai.com/v1/chat/completions',
          model,
          apiKey,
          systemPrompt,
          turns,
          temperature,
          maxTokens,
          maxTokensField: 'max_completion_tokens',
          includeTemperature: !_openAiModelRejectsSampling(model),
        ),
        AiProvider.openRouter => await _openAiCompatible(
          'https://openrouter.ai/api/v1/chat/completions',
          model,
          apiKey,
          systemPrompt,
          turns,
          temperature,
          maxTokens,
          maxTokensField: 'max_tokens',
          // OpenRouter attribution headers (its docs recommend both).
          extraHeaders: const {
            'HTTP-Referer': 'https://github.com/AurielSolaris/Tera',
            'X-Title': 'Tera',
          },
        ),
      };
    } on AiServiceException {
      rethrow;
    } on SocketException catch (e) {
      throw AiServiceException(_networkError, e.message);
    } on TimeoutException {
      throw const AiServiceException(_networkError, 'request timed out');
    } on http.ClientException catch (e) {
      throw AiServiceException(_networkError, e.message);
    } on FormatException catch (e) {
      throw AiServiceException(
        'The reply arrived garbled. Try again.',
        e.message,
      );
    }
  }

  /// Cheap round-trip to validate key/endpoint. Returns the model's answer.
  Future<AiReply> testConnection({
    required AiProvider provider,
    required String model,
    required String apiKey,
    String? baseUrl,
  }) {
    return generateReply(
      provider: provider,
      model: model,
      apiKey: apiKey,
      baseUrl: baseUrl,
      systemPrompt: 'Reply with a single short greeting.',
      history: [
        Message()
          ..conversationId = 0
          ..sender = MessageSender.user
          ..content = 'Hello?',
      ],
      maxTokens: 32,
    );
  }

  // ── Providers ──

  Future<AiReply> _anthropic(
    String model,
    String apiKey,
    String system,
    List<({String role, String content})> turns,
    double temperature,
    int maxTokens,
  ) async {
    final body = <String, dynamic>{
      'model': model,
      'max_tokens': maxTokens,
      'system': system,
      'messages': [
        for (final t in turns) {'role': t.role, 'content': t.content},
      ],
      // Fable 5 / Opus 4.7+ / Sonnet 5 reject sampling params outright.
      if (!_anthropicModelRejectsSampling(model)) 'temperature': temperature,
    };
    final response = await _post(
      Uri.parse('https://api.anthropic.com/v1/messages'),
      headers: {
        'content-type': 'application/json',
        'x-api-key': apiKey,
        'anthropic-version': '2023-06-01',
      },
      body: body,
    );

    final json = _decode(response);
    final content = (json['content'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((b) => b['type'] == 'text')
        .map((b) => b['text'] as String? ?? '')
        .join();
    if (json['stop_reason'] == 'refusal' || content.isEmpty) {
      throw const AiServiceException(
        'The heavens declined to answer. Try rephrasing.',
      );
    }
    final usage = json['usage'] as Map<String, dynamic>?;
    return AiReply(
      content: content.trim(),
      tokensUsed: usage == null
          ? null
          : ((usage['input_tokens'] as int? ?? 0) +
                (usage['output_tokens'] as int? ?? 0)),
    );
  }

  Future<AiReply> _gemini(
    String model,
    String apiKey,
    String system,
    List<({String role, String content})> turns,
    double temperature,
    int maxTokens,
  ) async {
    final body = <String, dynamic>{
      'system_instruction': {
        'parts': [
          {'text': system},
        ],
      },
      'contents': [
        for (final t in turns)
          {
            'role': t.role == 'assistant' ? 'model' : 'user',
            'parts': [
              {'text': t.content},
            ],
          },
      ],
      'generationConfig': {
        'temperature': temperature,
        'maxOutputTokens': maxTokens,
      },
    };
    final response = await _post(
      Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/'
        '$model:generateContent',
      ),
      headers: {'content-type': 'application/json', 'x-goog-api-key': apiKey},
      body: body,
    );

    final json = _decode(response);
    final candidates = json['candidates'] as List? ?? const [];
    final parts = candidates.isEmpty
        ? const []
        : ((candidates.first as Map<String, dynamic>)['content']
                  as Map<String, dynamic>?)?['parts']
              as List? ??
          const [];
    final content = parts
        .whereType<Map<String, dynamic>>()
        .map((p) => p['text'] as String? ?? '')
        .join();
    if (content.isEmpty) {
      throw const AiServiceException(
        'The heavens declined to answer. Try rephrasing.',
      );
    }
    final usage = json['usageMetadata'] as Map<String, dynamic>?;
    return AiReply(
      content: content.trim(),
      tokensUsed: usage?['totalTokenCount'] as int?,
    );
  }

  /// OpenAI, OpenRouter, and llama.cpp all speak the same chat schema.
  Future<AiReply> _openAiCompatible(
    String url,
    String model,
    String apiKey,
    String system,
    List<({String role, String content})> turns,
    double temperature,
    int maxTokens, {
    required String maxTokensField,
    bool includeTemperature = true,
    Map<String, String> extraHeaders = const {},
  }) async {
    final body = <String, dynamic>{
      if (model.isNotEmpty) 'model': model,
      'messages': [
        {'role': 'system', 'content': system},
        for (final t in turns) {'role': t.role, 'content': t.content},
      ],
      maxTokensField: maxTokens,
      if (includeTemperature) 'temperature': temperature,
    };
    final response = await _post(
      Uri.parse(url),
      headers: {
        'content-type': 'application/json',
        if (apiKey.isNotEmpty) 'authorization': 'Bearer $apiKey',
        ...extraHeaders,
      },
      body: body,
    );

    final json = _decode(response);
    final choices = json['choices'] as List? ?? const [];
    final content = choices.isEmpty
        ? ''
        : (((choices.first as Map<String, dynamic>)['message']
                      as Map<String, dynamic>?)?['content']
                  as String? ??
              '');
    if (content.isEmpty) {
      throw const AiServiceException(
        'The heavens declined to answer. Try rephrasing.',
      );
    }
    final usage = json['usage'] as Map<String, dynamic>?;
    return AiReply(
      content: content.trim(),
      tokensUsed: usage?['total_tokens'] as int?,
    );
  }

  // ── Plumbing ──

  Future<http.Response> _post(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, dynamic> body,
  }) async {
    final response = await _client
        .post(
          uri,
          headers: {'user-agent': _userAgent, ...headers},
          body: jsonEncode(body),
        )
        .timeout(_timeout);
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw AiServiceException(_authError, _bodySnippet(response));
    }
    if (response.statusCode == 429) {
      throw AiServiceException(_rateLimitError, _bodySnippet(response));
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AiServiceException(
        'Something went wrong on the other side '
        '(HTTP ${response.statusCode}).',
        _bodySnippet(response),
      );
    }
    return response;
  }

  Map<String, dynamic> _decode(http.Response response) =>
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;

  String _bodySnippet(http.Response response) {
    final body = response.body;
    return body.length <= 200 ? body : body.substring(0, 200);
  }

  static String _joinUrl(String base, String path) {
    final trimmed = base.endsWith('/')
        ? base.substring(0, base.length - 1)
        : base;
    // Users may paste the full endpoint already.
    return trimmed.endsWith('/v1/chat/completions') ? trimmed : trimmed + path;
  }

  static bool _anthropicModelRejectsSampling(String model) => RegExp(
    r'(fable-5|mythos|opus-4-[7-9]|sonnet-5)',
  ).hasMatch(model);

  static bool _openAiModelRejectsSampling(String model) =>
      RegExp(r'^(o[134]|gpt-5)').hasMatch(model);

  /// user → user, partner → assistant, system (scene/OOC) → user narration.
  /// Consecutive same-role turns are merged, and the transcript is nudged to
  /// start and end on a user turn since most providers require it.
  static List<({String role, String content})> _collapseHistory(
    List<Message> history,
  ) {
    final turns = <({String role, String content})>[];
    for (final m in history) {
      final role = m.sender == MessageSender.partner ? 'assistant' : 'user';
      final content = m.sender == MessageSender.system
          ? '[Scene note: ${m.content}]'
          : m.content;
      if (content.trim().isEmpty) continue;
      if (turns.isNotEmpty && turns.last.role == role) {
        turns[turns.length - 1] = (
          role: role,
          content: '${turns.last.content}\n\n$content',
        );
      } else {
        turns.add((role: role, content: content));
      }
    }
    if (turns.isEmpty || turns.first.role != 'user') {
      turns.insert(0, (role: 'user', content: '(The conversation begins.)'));
    }
    if (turns.last.role != 'user') {
      // The 🎲 AI Reply button with an empty input asks for a continuation.
      turns.add((role: 'user', content: '(continue)'));
    }
    return turns;
  }
}

/// Auto-generated character prompt (spec § Auto-Generated System Prompt).
/// Used whenever partner.systemPrompt and the conversation override are null.
/// [relationshipName] is the partner's relationship-type name from the
/// registry (e.g. "Monogamy", "Idol", or a custom type).
String generateDefaultSystemPrompt(
  Partner partner, {
  String? relationshipName,
}) {
  final name = partner.displayName ?? partner.name;
  final description = _plainDescription(partner.description);
  final buffer = StringBuffer()
    ..write('You are $name')
    ..write(partner.race != null ? ', a ${partner.race}.' : '.')
    ..write(partner.gender != null ? ' Your gender is ${partner.gender}.' : '')
    ..write(
      partner.pronouns != null ? ' Your pronouns are ${partner.pronouns}.' : '',
    )
    ..write(partner.age != null ? ' You are ${partner.age} old.' : '')
    ..writeln();
  if (description.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('Character description:')
      ..writeln(
        description.length > 800 ? description.substring(0, 800) : description,
      );
  }
  buffer
    ..writeln()
    ..write(
      'You are in a ${(relationshipName ?? 'devoted').toLowerCase()} '
      'relationship with the user.',
    );
  final label = partner.relationshipLabel?.trim();
  if (label != null && label.isNotEmpty) {
    buffer.write(' They call you $label.');
  }
  if (partner.anniversary != null) {
    final a = partner.anniversary!;
    buffer.write(
      ' Your anniversary is ${_monthNames[a.month - 1]} ${a.day}.',
    );
  }
  buffer
    ..writeln()
    ..writeln()
    ..write(
      'Speak in character. Be consistent. Keep responses concise '
      '(1-3 paragraphs max). Respond as ${partner.name} would.',
    );
  return buffer.toString();
}

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Plain text of a Quill Delta JSON description ('' when empty). Duplicated
/// from the widget layer so this service stays free of Flutter imports.
String _plainDescription(String description) {
  if (description.isEmpty) return '';
  try {
    final ops = jsonDecode(description) as List;
    return ops
        .whereType<Map<String, dynamic>>()
        .map((op) => op['insert'])
        .whereType<String>()
        .join()
        .trim();
  } catch (_) {
    return description.trim();
  }
}
