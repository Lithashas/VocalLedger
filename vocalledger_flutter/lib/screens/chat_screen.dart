import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../theme.dart';
import 'dashboard_screen.dart';

class ChatMessage {
  ChatMessage({required this.role, required this.content});

  final String role;
  final String content;
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const _greeting = 'Hi! Tell me about a sale, expense, or money owed.';

  static const _speech = MethodChannel('vocalledger/speech');

  final LedgerApi _api = LedgerApi();
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  final List<ChatMessage> _messages = [
    ChatMessage(role: 'bot', content: _greeting),
  ];

  ParsedEntry? _pending;
  String _state = 'idle';

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _addMessage(String role, String content) {
    setState(() {
      _messages.add(ChatMessage(role: role, content: content));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _submit(String text, {bool fromVoice = false}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _state == 'processing') return;
    setState(() {
      _pending = null;
      _state = 'processing';
    });
    if (!fromVoice) _input.clear();
    _addMessage('user', fromVoice ? 'Voice: "$trimmed"' : trimmed);

    try {
      final parsed = await _api.parse(trimmed);
      if (!mounted) return;
      if (!parsed.canSave) {
        _addMessage(
          'bot',
          parsed.message ??
              "Sorry, I didn't understand that. Try: Maya owes 1500 for cakes.",
        );
        setState(() => _state = 'idle');
        return;
      }
      setState(() {
        _pending = parsed;
        _state = 'idle';
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      _addMessage('bot', err.message);
      setState(() => _state = 'idle');
    }
  }

  Future<void> _save() async {
    final pending = _pending;
    if (pending == null) return;
    setState(() => _state = 'processing');
    try {
      final saved = await _api.save(pending);
      if (!mounted) return;
      final cash = saved['cash_in_hand'];
      final liquid = cash is Map ? cash['liquid_cash'] : null;
      _addMessage(
        'bot',
        liquid == null
            ? 'Transaction saved.'
            : 'Transaction saved. Liquid cash is now Rs. ${formatRupees(liquid as num)}.',
      );
      setState(() {
        _pending = null;
        _state = 'idle';
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      _addMessage('bot', err.message);
      setState(() => _state = 'idle');
    }
  }

  Future<void> _toggleMic() async {
    if (_state == 'processing') return;
    setState(() {
      _pending = null;
      _state = 'recording';
    });
    try {
      final text = await _speech.invokeMethod<String>('listen');
      if (!mounted) return;
      setState(() => _state = 'idle');
      if (text != null && text.trim().isNotEmpty) {
        await _submit(text.trim(), fromVoice: true);
      }
    } on PlatformException {
      if (!mounted) return;
      setState(() => _state = 'idle');
      _addMessage(
        'bot',
        'Microphone is not available on this phone. Type the transaction instead.',
      );
    }
  }

  String get _instruction {
    if (_state == 'recording') {
      return 'Listening...';
    }
    if (_state == 'processing') return 'Processing... one moment.';
    return _greeting;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            Expanded(child: _messagesList()),
            _visualizer(),
            _inputBar(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'VocalLedger',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Ledger chat',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DashboardScreen()),
                  );
                },
                child: const Text('Dashboard >'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _messagesList() {
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      itemCount: _messages.length + (_pending != null ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _messages.length) return _confirmCard(_pending!);
        final message = _messages[index];
        final isUser = message.role == 'user';
        return Align(
          alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 280),
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isUser ? AppColors.primary : AppColors.white,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(isUser ? 15 : 0),
                topRight: Radius.circular(isUser ? 0 : 15),
                bottomLeft: const Radius.circular(15),
                bottomRight: const Radius.circular(15),
              ),
            ),
            child: Text(
              message.content,
              style: TextStyle(
                fontSize: 16,
                color: isUser ? AppColors.white : AppColors.textPrimary,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _confirmCard(ParsedEntry entry) {
    final rows = <String>[
      'Type: ${entry.intent}',
      'Amount: Rs. ${formatRupees(entry.amount ?? 0)}',
      if (entry.contactName != null) 'Person: ${entry.contactName}',
      if (entry.item != null) 'Item: ${entry.item}',
    ];
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Is this right?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(row, style: const TextStyle(fontSize: 15)),
            ),
          const SizedBox(height: 4),
          Text(
            entry.source == 'regex' ? 'Read by rules' : 'Read by AI',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton(
                onPressed: _state == 'processing' ? null : _save,
                style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                child: const Text('Save'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _state == 'processing'
                    ? null
                    : () => setState(() => _pending = null),
                child: const Text('Discard'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _visualizer() {
    final recording = _state == 'recording';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        children: [
          if (_state == 'processing')
            const SizedBox(
              height: 36,
              child: Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            )
          else
            SizedBox(
              height: 36,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 15; i++)
                    Container(
                      width: 4,
                      height: i % 3 == 0 ? 18 : (i % 2 == 0 ? 28 : 12),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: recording ? AppColors.primary : AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(
            _instruction,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _inputBar() {
    final hasText = _input.text.trim().isNotEmpty;
    final recording = _state == 'recording';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      color: AppColors.white,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              minLines: 1,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              onSubmitted: _submit,
              decoration: InputDecoration(
                hintText: 'Type a transaction, e.g. Kamal owes me 4000',
                filled: true,
                fillColor: AppColors.background,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: recording
                ? AppColors.secondary
                : AppColors.primary,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _state == 'processing'
                  ? null
                  : hasText
                      ? () => _submit(_input.text)
                      : _toggleMic,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(
                  hasText
                      ? Icons.arrow_upward
                      : recording
                          ? Icons.stop
                          : Icons.mic,
                  color: AppColors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
