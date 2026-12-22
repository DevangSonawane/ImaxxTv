import '../api/api_client.dart';
import '../auth/session.dart';

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
List<Map<String, dynamic>> _maps(Object? v) => [...(v is List ? v : const []).whereType<Map<String, dynamic>>()];
Map<String, dynamic> _obj(Object? v) => v is Map<String, dynamic> ? v : const {};

class FaqGroup {
  const FaqGroup({required this.category, required this.items});
  final String category;
  final List<({String question, String answer})> items;
}

/// "Report a problem" with a title or episode.
enum ReportReason {
  notPlaying('not_playing', 'It doesn\'t play'),
  buffering('buffering', 'It keeps buffering'),
  audioOutOfSync('audio_out_of_sync', 'Sound is out of sync'),
  wrongSubtitles('wrong_subtitles', 'Subtitles are wrong'),
  wrongAudio('wrong_audio_language', 'Wrong audio language'),
  poorQuality('poor_quality', 'Poor picture quality'),
  inappropriate('inappropriate_content', 'Inappropriate content'),
  wrongInfo('wrong_information', 'Wrong title information'),
  other('other', 'Something else');

  const ReportReason(this.code, this.label);
  final String code, label;
}

enum TicketCategory {
  playback('Playback'),
  payment('Payment'),
  account('Account'),
  content('Movies & shows'),
  device('Device'),
  other('Something else');

  const TicketCategory(this.label);
  final String label;

  static TicketCategory parse(Object? v) => values.firstWhere((c) => c.name == v, orElse: () => other);
}

class TicketMessage {
  const TicketMessage({required this.author, required this.body, this.staffName, this.createdAt});

  /// `user`, `staff` or `system`.
  final String author, body;
  final String? staffName;
  final DateTime? createdAt;

  factory TicketMessage.fromJson(Map<String, dynamic> j) => TicketMessage(
    author: '${j['author']}',
    body: (j['body'] as String?) ?? '',
    staffName: _obj(j['staff'])['name'] as String?,
    createdAt: _date(j['createdAt']),
  );
}

class Ticket {
  const Ticket({
    required this.id,
    this.number = 0,
    this.category = TicketCategory.other,
    this.subject = '',
    this.status = 'open',
    this.staffRepliedLast = false,
    this.lastMessageAt,
    this.messages = const [],
  });
  final String id, subject, status;
  final int number;
  final TicketCategory category;
  final bool staffRepliedLast;
  final DateTime? lastMessageAt;

  /// Only on the ticket itself, not in the list.
  final List<TicketMessage> messages;

  bool get isClosed => status == 'closed';

  String get statusLabel => switch (status) {
    'open' => 'Open',
    'in_progress' => 'In progress',
    'waiting_on_user' => 'Waiting for you',
    'resolved' => 'Resolved',
    'closed' => 'Closed',
    _ => status,
  };

  factory Ticket.fromJson(Map<String, dynamic> j) => Ticket(
    id: '${j['id']}',
    number: (j['number'] as num?)?.toInt() ?? 0,
    category: TicketCategory.parse(j['category']),
    subject: (j['subject'] as String?) ?? '',
    status: (j['status'] as String?) ?? 'open',
    staffRepliedLast: j['lastReplyBy'] == 'staff',
    lastMessageAt: _date(j['lastMessageAt']),
    messages: [for (final m in _maps(j['messages'])) TicketMessage.fromJson(m)],
  );
}

class TicketPage {
  const TicketPage({this.items = const [], this.page = 1, this.hasMore = false});
  final List<Ticket> items;
  final int page;
  final bool hasMore;
}

/// FAQs, support requests and problem reports. The server attaches the device, platform
/// and app version by itself.
class SupportApi {
  SupportApi([this._own]);
  final ApiClient? _own;
  ApiClient get _api => _own ?? session.api;

  static String _seg(String s) => Uri.encodeComponent(s);

  /// No login needed. [query] searches questions and answers.
  Future<List<FaqGroup>> faqs([String query = '']) async {
    final q = query.trim();
    final d = await _api.get(
      q.isEmpty ? '/faqs' : '/faqs?q=${Uri.encodeQueryComponent(q.length > 100 ? q.substring(0, 100) : q)}',
      auth: false,
    );
    return [
      for (final g in _maps(d))
        FaqGroup(
          category: (g['category'] as String?) ?? 'General',
          items: [
            for (final i in _maps(g['items'])) (question: '${i['question'] ?? ''}', answer: '${i['answer'] ?? ''}'),
          ],
        ),
    ];
  }

  /// `429 TOO_MANY_REPORTS` after 10 in an hour.
  Future<void> report(String titleId, ReportReason reason, {String? episodeId, String? message}) {
    final text = message?.trim() ?? '';
    return _api.post(
      '/reports',
      auth: true,
      body: {'titleId': titleId, 'episodeId': ?episodeId, 'reason': reason.code, if (text.isNotEmpty) 'message': text},
    );
  }

  /// [open]: only open or only closed ones; null = all.
  Future<TicketPage> tickets({bool? open, int page = 1}) async {
    final status = open == null ? '' : '&status=${open ? 'open' : 'closed'}';
    final d = _obj(await _api.get('/support/tickets?page=$page&limit=20$status'));
    final limit = (d['limit'] as num?)?.toInt() ?? 20, total = (d['total'] as num?)?.toInt() ?? 0;
    return TicketPage(
      items: [for (final t in _maps(d['items'])) Ticket.fromJson(t)],
      page: page,
      hasMore: page * limit < total,
    );
  }

  Future<Ticket> ticket(String id) async => Ticket.fromJson(_obj(await _api.get('/support/tickets/${_seg(id)}')));

  /// [titleId] for a playback problem, [paymentId] (from `/me/billing`) for a payment one.
  Future<Ticket> create({
    required TicketCategory category,
    required String subject,
    required String message,
    String? titleId,
    String? paymentId,
  }) async => Ticket.fromJson(
    _obj(
      await _api.post(
        '/support/tickets',
        auth: true,
        body: {
          'category': category.name,
          'subject': subject.trim(),
          'message': message.trim(),
          'titleId': ?titleId,
          'paymentId': ?paymentId,
        },
      ),
    ),
  );

  /// Reopens a resolved request. `409 TICKET_CLOSED`: start a new one.
  Future<Ticket> reply(String id, String message) async => Ticket.fromJson(
    _obj(await _api.post('/support/tickets/${_seg(id)}/messages', auth: true, body: {'message': message.trim()})),
  );

  Future<Ticket> close(String id) async =>
      Ticket.fromJson(_obj(await _api.post('/support/tickets/${_seg(id)}/close', auth: true)));
}

SupportApi support = SupportApi();
