import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets/ledger_background.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const _greeting = 'Hi! Tell me about a sale, expense,\nor money owed.';
  static const _speech = MethodChannel('vocalledger/speech');

  final LedgerApi _api = LedgerApi();
  final TextEditingController _input = TextEditingController();

  ParsedEntry? _pending;
  String _state = 'idle';
  String _heard = '';
  String? _note;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _submit(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _state == 'processing') return;
    setState(() {
      _pending = null;
      _note = null;
      _state = 'processing';
    });
    _input.clear();

    try {
      final parsed = await _api.parse(trimmed);
      if (!mounted) return;
      if (!parsed.canSave) {
        setState(() {
          _heard = '';
          _state = 'idle';
          _note = parsed.message ??
              "Sorry, I didn't understand that. Try: Maya owes 1500 for cakes.";
        });
        return;
      }
      setState(() {
        _pending = parsed;
        _heard = '';
        _state = 'idle';
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _state = 'idle';
        _note = err.message;
      });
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
      setState(() {
        _pending = null;
        _state = 'idle';
        _note = liquid == null
            ? 'Transaction saved.'
            : 'Transaction saved. Liquid cash is now Rs. ${formatRupees(liquid as num)}.';
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _state = 'idle';
        _note = err.message;
      });
    }
  }

  Future<void> _toggleMic() async {
    if (_state == 'processing') return;
    if (_state == 'recording') return;
    setState(() {
      _pending = null;
      _note = null;
      _heard = '';
      _state = 'recording';
    });
    try {
      final text = await _speech.invokeMethod<String>('listen');
      if (!mounted) return;
      final heard = text?.trim() ?? '';
      setState(() {
        _heard = heard;
        _state = heard.isEmpty ? 'idle' : 'heard';
        if (heard.isNotEmpty) _input.text = heard;
      });
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _state = 'idle';
        _note = 'Microphone is not available on this phone. Type the transaction instead.';
      });
    }
  }

  bool get _showListening => _state == 'recording' || _state == 'heard' || _heard.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final recording = _state == 'recording';
    return LedgerBackground(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 28, 22, 12),
                child: Column(
                  children: [
                    _promptCard(),
                    if (_pending != null) ...[
                      const SizedBox(height: 16),
                      _confirmCard(_pending!),
                    ],
                    if (_note != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _note!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 15, color: AppColors.textPrimary),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            _inputRow(),
            const SizedBox(height: 18),
            _mic(recording),
            const SizedBox(height: 8),
            Text(
              recording ? 'Tap to stop' : 'Tap to start',
              style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'CHAT',
              style: TextStyle(
                color: AppColors.chatTitle,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'Listening state',
              style: TextStyle(fontSize: 16, color: AppColors.textPrimary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _promptCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          if (_state == 'processing')
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: SizedBox(
                height: 36,
                width: 36,
                child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.micGreen),
              ),
            )
          else
            const _Waveform(),
          const SizedBox(height: 14),
          Text(
            _showListening ? 'Listening...' : _greeting,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              height: 1.35,
              color: AppColors.textPrimary,
            ),
          ),
          if (_showListening && _heard.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '"$_heard"',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.35, color: AppColors.textPrimary),
            ),
          ],
        ],
      ),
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
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Is this right?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final row in rows) Text(row, style: const TextStyle(fontSize: 15, height: 1.4)),
          const SizedBox(height: 6),
          Text(
            entry.source == 'regex' ? 'Read by rules' : 'Read by AI',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton(
                onPressed: _state == 'processing' ? null : _save,
                style: FilledButton.styleFrom(backgroundColor: AppColors.micGreen),
                child: const Text('Save'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _state == 'processing' ? null : () => setState(() => _pending = null),
                child: const Text('Discard'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _inputRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              onChanged: (_) => setState(() {}),
              onSubmitted: _submit,
              textInputAction: TextInputAction.send,
              decoration: InputDecoration(
                hintText: 'Or type here, e.g. Sunil owes me 4000',
                hintStyle: const TextStyle(color: Color(0xFF9AA0A6), fontSize: 14),
                filled: true,
                fillColor: AppColors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: const BorderSide(color: Color(0xFFD5DDD4)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: const BorderSide(color: AppColors.micGreen),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Material(
            color: AppColors.micGreen,
            shape: const CircleBorder(),
            elevation: 2,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _state == 'processing' ? null : () => _submit(_input.text),
              child: const SizedBox(
                width: 46,
                height: 46,
                child: Icon(Icons.arrow_forward, color: AppColors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mic(bool recording) {
    return Material(
      color: recording ? AppColors.micOrange : AppColors.micGreen,
      shape: const CircleBorder(),
      elevation: 4,
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _state == 'processing' ? null : _toggleMic,
        child: const SizedBox(
          width: 78,
          height: 78,
          child: Icon(Icons.mic, color: AppColors.white, size: 36),
        ),
      ),
    );
  }
}

class _Waveform extends StatelessWidget {
  const _Waveform();

  static const _heights = [14.0, 22.0, 30.0, 18.0, 28.0, 12.0, 24.0, 16.0, 26.0, 10.0];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (final height in _heights)
            Container(
              width: 4,
              height: height,
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              decoration: BoxDecoration(
                color: AppColors.micGreen,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}
