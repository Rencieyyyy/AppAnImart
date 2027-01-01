import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'friendly_error.dart';
import 'main.dart'; // for `supabase`
import 'payment_service.dart';
import 'widgets/top_message.dart';

const _brand = Color(0xFF0B5E3B);
const _brandDark = Color(0xFF16AE4A);

// ── Mode-of-payment icons ────────────────────────────────────────────────────
class PayMode {
  final String key;
  final String label;
  final IconData icon;
  final Color color;
  const PayMode(this.key, this.label, this.icon, this.color);
}

const kPayModes = [
  PayMode('gcash', 'GCash', Icons.account_balance_wallet_outlined, Color(0xFF007DFE)),
  PayMode('maya', 'Maya', Icons.account_balance_wallet_outlined, Color(0xFF00B14F)),
  PayMode('bank', 'Bank Transfer', Icons.account_balance_outlined, Color(0xFF6D4C41)),
  PayMode('cash', 'Cash', Icons.payments_outlined, Color(0xFF43A047)),
  PayMode('other', 'Other', Icons.credit_card_outlined, Color(0xFF757575)),
];

PayMode payModeOf(String key) =>
    kPayModes.firstWhere((m) => m.key == key, orElse: () => kPayModes.last);

// ═════════════════════════════════════════════════════════════════════════════
// Bottom sheet opened by the payment icon beside the send button
// ═════════════════════════════════════════════════════════════════════════════
class PaymentSheet extends StatefulWidget {
  final String otherUserId;
  final String otherName;

  /// Sends [text] as a chat message (wire this to your ChatService).
  final Future<void> Function(String text) onSend;

  const PaymentSheet({
    super.key,
    required this.otherUserId,
    required this.otherName,
    required this.onSend,
  });

  static Future<void> show(
    BuildContext context, {
    required String otherUserId,
    required String otherName,
    required Future<void> Function(String text) onSend,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => PaymentSheet(
        otherUserId: otherUserId,
        otherName: otherName,
        onSend: onSend,
      ),
    );
  }

  @override
  State<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<PaymentSheet> {
  List<PaymentMethod> _theirs = [];
  List<PaymentMethod> _mine = [];
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final myId = supabase_uid();
      final res = await Future.wait([
        PaymentService.fetchFor(widget.otherUserId),
        PaymentService.fetchFor(myId),
      ]);
      if (!mounted) return;
      setState(() {
        _theirs = res[0];
        _mine = res[1];
        _loading = false;
      });
    } catch (e) {
      debugPrint('Load payment methods failed: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendMine() async {
    if (_mine.isEmpty) return;
    setState(() => _sending = true);
    try {
      await widget.onSend(PaymentService.buildMessage(_mine));
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      debugPrint('Send payment details failed: $e');
      if (!mounted) return;
      setState(() => _sending = false);
      showTopMessage(
        context,
        friendlyError(e,
            action: 'send_payment',
            fallback: 'Could not send payment details.'),
      );
    }
  }

  Future<void> _manage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PaymentMethodsPage()),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text('Payment',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              const _DownpaymentBanner(),
              const SizedBox(height: 16),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(color: _brand, strokeWidth: 2.5),
                  ),
                )
              else ...[
                Text('Pay ${widget.otherName}',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (_theirs.isEmpty)
                  const Text(
                    'They have not added payment details yet. '
                    'Ask them in the chat.',
                    style: TextStyle(fontSize: 13, color: Colors.black54),
                  )
                else
                  ..._theirs.map((m) => PaymentMethodCard(method: m)),
                const SizedBox(height: 18),
                const Divider(height: 1),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _mine.isEmpty || _sending ? null : _sendMine,
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: Text(
                      _mine.isEmpty
                          ? 'Add your payment details first'
                          : 'Send my payment details to chat',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _brandDark,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: TextButton.icon(
                    onPressed: _manage,
                    icon: const Icon(Icons.edit_outlined,
                        size: 16, color: _brandDark),
                    label: const Text('Edit my payment methods',
                        style: TextStyle(color: _brandDark)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String supabase_uid() => supabase.auth.currentUser!.id;

class _DownpaymentBanner extends StatelessWidget {
  const _DownpaymentBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6E5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, size: 20, color: Color(0xFFFB8F24)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              kDownpaymentNotice,
              style: TextStyle(fontSize: 12.5, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// One payment method (icon, name, number with copy, QR)
// ═════════════════════════════════════════════════════════════════════════════
class PaymentMethodCard extends StatelessWidget {
  final PaymentMethod method;
  final Widget? trailing;
  const PaymentMethodCard({super.key, required this.method, this.trailing});

  @override
  Widget build(BuildContext context) {
    final mode = payModeOf(method.method);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFE6E6E6)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: mode.color.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(mode.icon, color: mode.color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(mode.label,
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w700)),
                if (method.accountName.isNotEmpty)
                  Text(method.accountName,
                      style: const TextStyle(
                          fontSize: 12.5, color: Colors.black54)),
                if (method.accountNumber.isNotEmpty)
                  Row(
                    children: [
                      Flexible(
                        child: Text(method.accountNumber,
                            style: const TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w600)),
                      ),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(
                              ClipboardData(text: method.accountNumber));
                          showTopMessage(context, 'Number copied',
                              isError: false);
                        },
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(Icons.copy_rounded,
                              size: 15, color: _brandDark),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          InkWell(
            onTap: () => showDialog(
              context: context,
              builder: (_) => Dialog(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: InteractiveViewer(
                    child: method.qrUrl.isNotEmpty
                        ? Image.network(method.qrUrl, fit: BoxFit.contain)
                        : Image.asset(
                            'images/animartLOGO.png',
                            fit: BoxFit.contain,
                          ),
                  ),
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: method.qrUrl.isNotEmpty
                  ? const Icon(Icons.qr_code_2_rounded,
                      size: 34, color: Colors.black87)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.asset(
                        'images/animartLOGO.png',
                        width: 34,
                        height: 34,
                        fit: BoxFit.cover,
                      ),
                    ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Seller screen: add / edit / delete payment methods
// ═════════════════════════════════════════════════════════════════════════════
class PaymentMethodsPage extends StatefulWidget {
  const PaymentMethodsPage({super.key});

  @override
  State<PaymentMethodsPage> createState() => _PaymentMethodsPageState();
}

class _PaymentMethodsPageState extends State<PaymentMethodsPage> {
  List<PaymentMethod> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await PaymentService.fetchFor(supabase_uid());
      if (!mounted) return;
      setState(() {
        _items = rows;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Load payment methods failed: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([PaymentMethod? m]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _MethodEditor(existing: m),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(PaymentMethod m) async {
    try {
      await PaymentService.delete(m.id);
      if (!mounted) return;
      setState(() => _items.removeWhere((x) => x.id == m.id));
    } catch (e) {
      if (!mounted) return;
      showTopMessage(
        context,
        friendlyError(e,
            action: 'delete_payment',
            fallback: 'Could not delete. Please try again.'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: Colors.black87,
        title: const Text('Payment methods',
            style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        backgroundColor: _brandDark,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _brand))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
              children: [
                const _DownpaymentBanner(),
                const SizedBox(height: 14),
                if (_items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: Center(
                      child: Text(
                        'No payment methods yet.\nTap Add to set up your QR and number.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black45, height: 1.5),
                      ),
                    ),
                  ),
                ..._items.map(
                  (m) => PaymentMethodCard(
                    method: m,
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) => v == 'edit' ? _edit(m) : _delete(m),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _MethodEditor extends StatefulWidget {
  final PaymentMethod? existing;
  const _MethodEditor({this.existing});

  @override
  State<_MethodEditor> createState() => _MethodEditorState();
}

class _MethodEditorState extends State<_MethodEditor> {
  late String _method = widget.existing?.method ?? 'gcash';
  late final _name = TextEditingController(text: widget.existing?.accountName);
  late final _number =
      TextEditingController(text: widget.existing?.accountNumber);
  XFile? _qr;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _number.dispose();
    super.dispose();
  }

  Future<void> _pickQr() async {
    final f = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (f != null) setState(() => _qr = f);
  }

  Future<void> _save() async {
    if (_number.text.trim().isEmpty && _qr == null &&
        (widget.existing?.qrUrl.isEmpty ?? true)) {
      showTopMessage(context, 'Add an account number or a QR code.');
      return;
    }
    setState(() => _saving = true);
    try {
      await PaymentService.save(
        id: widget.existing?.id,
        method: _method,
        accountName: _name.text,
        accountNumber: _number.text,
        qr: _qr,
        existingQrUrl: widget.existing?.qrUrl ?? '',
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Save payment method failed: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      showTopMessage(
        context,
        friendlyError(e,
            action: 'save_payment',
            fallback: 'Could not save. Please try again.'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasQr = _qr != null || (widget.existing?.qrUrl.isNotEmpty ?? false);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.existing == null ? 'Add payment method' : 'Edit payment method',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kPayModes.map((m) {
                  final on = m.key == _method;
                  return ChoiceChip(
                    selected: on,
                    onSelected: (_) => setState(() => _method = m.key),
                    avatar: Icon(m.icon,
                        size: 16, color: on ? Colors.white : m.color),
                    label: Text(m.label),
                    labelStyle:
                        TextStyle(color: on ? Colors.white : Colors.black87),
                    selectedColor: _brandDark,
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                    labelText: 'Account name', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _number,
                keyboardType: TextInputType.text,
                decoration: const InputDecoration(
                    labelText: 'Account / mobile number',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickQr,
                icon: Icon(hasQr ? Icons.check_circle : Icons.qr_code_2_rounded,
                    color: _brandDark),
                label: Text(hasQr ? 'QR added (tap to change)' : 'Upload QR code',
                    style: const TextStyle(color: Colors.black87)),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brandDark,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Text('Save',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}