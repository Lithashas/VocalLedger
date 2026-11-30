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

  static const _types = {
    'debt': 'Debt (owed to you)',
    'income': 'Income',
    'expense': 'Expense',
  };
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  final LedgerApi _api = LedgerApi();
  final TextEditingController _input = TextEditingController();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _item = TextEditingController();
  final FocusNode _inputFocus = FocusNode();

  ParsedEntry? _pending;
  String _state = 'idle';
  String _mode = 'idle';
  String _heard = '';
  String? _userText;
  String? _note;
  String _type = 'debt';
  bool _editing = false;
  String _errorBody = 'I could not find a name or an amount.';
  Map<String, dynamic>? _balance;
  int? _receivableId;

  @override
  void dispose() {
    _input.dispose();
    _name.dispose();
    _amount.dispose();
    _item.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  Future<void> _submit(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _state == 'processing') return;
    final asked = balanceName(trimmed);
    setState(() {
      _pending = null;
      _note = null;
      _heard = '';
      _userText = trimmed;
      _editing = false;
      _state = 'processing';
      _mode = 'idle';
    });
    _input.clear();

    try {
      if (asked != null) {
        final data = await _api.balance(asked);
        if (!mounted) return;
        _applyBalance(data);
        return;
      }
      final parsed = await _api.parse(trimmed);
      if (!mounted) return;
      if (!parsed.canSave) {
        setState(() {
          _state = 'idle';
          _mode = 'error';
          _errorBody = 'I could not find a name or an amount.';
        });
        return;
      }
      _fillForm(parsed);
      setState(() {
        _pending = parsed;
        _state = 'idle';
        _mode = 'confirm';
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      if (asked != null) {
        setState(() {
          _state = 'idle';
          _mode = 'balance';
          _balance = {
            'contact_name': asked,
            'owed': 0,
            'open_items': <dynamic>[],
            'missing': true,
          };
          _receivableId = null;
          _note = null;
        });
        return;
      }
      setState(() {
        _state = 'idle';
        _mode = 'error';
        _errorBody = err.message;
      });
    }
  }

  void _fillForm(ParsedEntry parsed) {
    _type = _types.containsKey(parsed.intent) ? parsed.intent : 'debt';
    _name.text = parsed.contactName ?? '';
    _amount.text = 'Rs. ${formatRupees(parsed.amount ?? 0)}';
    final item = parsed.item ?? '';
    _item.text = item.isEmpty ? '' : item[0].toUpperCase() + item.substring(1);
  }

  void _applyBalance(Map<String, dynamic> data) {
    final items = data['open_items'];
    Map<String, dynamic>? first;
    if (items is List && items.isNotEmpty && items.first is Map) {
      first = Map<String, dynamic>.from(items.first as Map);
    }
    setState(() {
      _balance = data;
      _receivableId = (first?['receivable_id'] as num?)?.toInt();
      _state = 'idle';
      _mode = 'balance';
    });
  }

  ParsedEntry _entryFromForm() {
    final raw = _amount.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final amount = double.tryParse(raw);
    final name = _name.text.trim();
    final item = _item.text.trim();
    return ParsedEntry(
      intent: _type,
      amount: amount,
      contactName: _type == 'debt' && name.isNotEmpty ? name : null,
      item: item.isEmpty ? null : item,
      source: _pending?.source,
    );
  }

  Future<void> _save() async {
    final entry = _entryFromForm();
    if (entry.intent == 'debt' && (entry.contactName == null || entry.contactName!.isEmpty)) {
      setState(() => _note = 'A debt needs a name.');
      return;
    }
    if (!entry.canSave) {
      setState(() => _note = 'Enter an amount greater than 0 before confirming.');
      return;
    }
    setState(() => _state = 'processing');
    try {
      final saved = await _api.save(entry);
      if (!mounted) return;
      final cash = saved['cash_in_hand'];
      final liquid = cash is Map ? cash['liquid_cash'] : null;
      setState(() {
        _pending = null;
        _userText = null;
        _mode = 'idle';
        _state = 'idle';
        _editing = false;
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

  Future<void> _markPaid() async {
    final id = _receivableId;
    final name = _balance?['contact_name'] as String?;
    if (id == null || name == null) return;
    setState(() => _state = 'processing');
    try {
      await _api.markPaid(id);
      final data = await _api.balance(name);
      if (!mounted) return;
      _applyBalance(data);
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _state = 'idle';
        _note = err.message;
      });
    }
  }

  void _cancelCard() {
    setState(() {
      _pending = null;
      _userText = null;
      _mode = 'idle';
      _editing = false;
      _note = null;
      _balance = null;
    });
  }

  Future<void> _toggleMic() async {
    if (_state == 'processing') return;
    if (_state == 'recording') return;
    setState(() {
      _pending = null;
      _note = null;
      _heard = '';
      _userText = null;
      _mode = 'idle';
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
                    if (_userText != null) ...[
                      _userBubble(_userText!),
                      const SizedBox(height: 16),
                    ],
                    if (_state == 'recording' || _state == 'heard' || _mode == 'idle')
                      _promptCard()
                    else if (_mode == 'confirm')
                      _confirmCard()
                    else if (_mode == 'error')
                      _errorCard()
                    else if (_mode == 'balance')
                      _balanceCard(),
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

  String get _subtitle {
    if (_mode == 'confirm') return 'Say or type an entry';
    if (_mode == 'error') return 'Error state';
    if (_mode == 'balance') return 'Balance question';
    return 'Listening state';
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'CHAT',
              style: TextStyle(
                color: AppColors.chatTitle,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _subtitle,
              style: const TextStyle(fontSize: 16, color: AppColors.textPrimary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _userBubble(String text) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.micGreen,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          text,
          style: const TextStyle(color: AppColors.white, fontSize: 15, height: 1.3),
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

  Widget _confirmCard() {
    return _sheet(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Did I get this right?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          _formRow(
            'Type',
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _types.containsKey(_type) ? _type : 'debt',
                isExpanded: true,
                alignment: Alignment.centerRight,
                items: [
                  for (final entry in _types.entries)
                    DropdownMenuItem(value: entry.key, child: Text(entry.value, textAlign: TextAlign.right)),
                ],
                onChanged: _state == 'processing'
                    ? null
                    : (value) {
                        if (value == null) return;
                        setState(() => _type = value);
                      },
              ),
            ),
          ),
          _formRow('Name', _valueField(_name, green: false)),
          _formRow('Amount', _valueField(_amount, green: true)),
          _formRow('Item', _valueField(_item, green: false)),
          const SizedBox(height: 14),
          Row(
            children: [
              _outlineButton('Cancel', _state == 'processing' ? null : _cancelCard),
              const SizedBox(width: 8),
              _outlineButton('Edit', _state == 'processing' ? null : () => setState(() => _editing = true)),
              const Spacer(),
              _filledButton('Confirm', AppColors.micGreen, _state == 'processing' ? null : _save),
            ],
          ),
        ],
      ),
    );
  }

  Widget _errorCard() {
    const red = Color(0xFFD32F2F);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: red),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "I didn't understand that",
            style: TextStyle(color: red, fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Text(_errorBody, style: const TextStyle(fontSize: 15, height: 1.35)),
          const SizedBox(height: 10),
          const Text('Try saying it like:', style: TextStyle(fontSize: 15)),
          const SizedBox(height: 4),
          const Text('"Kamala owes me 1500"', style: TextStyle(fontSize: 15)),
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton(
                onPressed: () => _inputFocus.requestFocus(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: red,
                  side: const BorderSide(color: red),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Type instead'),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _state == 'processing' ? null : _toggleMic,
                style: FilledButton.styleFrom(
                  backgroundColor: red,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Try again'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _balanceCard() {
    final name = (_balance?['contact_name'] as String?) ?? 'They';
    final owed = (_balance?['owed'] as num?) ?? 0;
    final items = _balance?['open_items'];
    Map<String, dynamic>? first;
    if (items is List && items.isNotEmpty && items.first is Map) {
      first = Map<String, dynamic>.from(items.first as Map);
    }
    final since = first == null ? '' : _sinceLine(first);
    final hasDebt = owed > 0 && _receivableId != null;
    return _sheet(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Answer', style: TextStyle(fontSize: 15, color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          Text(
            _balance?['missing'] == true
                ? "I don't have $name in the ledger yet."
                : hasDebt
                    ? '$name owes you Rs. ${formatRupees(owed)}'
                    : '$name does not owe you anything right now.',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          if (hasDebt && since.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(since, style: const TextStyle(fontSize: 14, color: AppColors.textSecondary)),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              _outlineButton('Edit', () {
                _input.text = _userText ?? '';
                _inputFocus.requestFocus();
              }),
              const Spacer(),
              if (hasDebt)
                _filledButton('Mark as paid', AppColors.micGreen, _state == 'processing' ? null : _markPaid),
            ],
          ),
        ],
      ),
    );
  }

  String _sinceLine(Map<String, dynamic> item) {
    final raw = (item['created_at'] ?? item['due_date'] ?? '').toString();
    final date = DateTime.tryParse(raw);
    final when = date == null ? '' : '${_months[date.month - 1]} ${date.day}';
    final goods = (item['item'] as String?)?.trim() ?? '';
    if (when.isEmpty && goods.isEmpty) return '';
    if (goods.isEmpty) return 'Since $when';
    if (when.isEmpty) return 'For $goods';
    return 'Since $when, for $goods';
  }

  Widget _sheet({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE4E4E4)),
      ),
      child: child,
    );
  }

  Widget _formRow(String label, Widget value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE8E8E8))),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 78,
            child: Text(label, style: const TextStyle(fontSize: 15, color: AppColors.textSecondary)),
          ),
          Expanded(child: Align(alignment: Alignment.centerRight, child: value)),
        ],
      ),
    );
  }

  Widget _valueField(TextEditingController controller, {required bool green}) {
    final style = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: green ? AppColors.micGreen : AppColors.textPrimary,
    );
    if (!_editing) {
      return Text(controller.text.isEmpty ? '—' : controller.text, textAlign: TextAlign.right, style: style);
    }
    return TextField(
      controller: controller,
      textAlign: TextAlign.right,
      style: style,
      decoration: const InputDecoration(isDense: true, border: InputBorder.none),
    );
  }

  Widget _outlineButton(String label, VoidCallback? onPressed) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.micGreen,
        side: const BorderSide(color: AppColors.micGreen),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ),
      child: Text(label),
    );
  }

  Widget _filledButton(String label, Color color, VoidCallback? onPressed) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: color,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ),
      child: Text(label),
    );
  }

  Widget _inputRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: [
          Expanded(
            child:             TextField(
              controller: _input,
              focusNode: _inputFocus,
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
