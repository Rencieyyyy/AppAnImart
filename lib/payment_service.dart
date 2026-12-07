import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'main.dart'; // exposes `supabase`

/// Required share of the price paid up-front to secure a transaction.
const int kDownpaymentPercent = 20;

const String kDownpaymentNotice =
    'To secure this transaction and protect the seller from scams, a '
    '$kDownpaymentPercent% downpayment is required first.';

class PaymentMethod {
  final String id;
  final String userId;
  final String method;
  final String accountName;
  final String accountNumber;
  final String qrUrl;

  const PaymentMethod({
    required this.id,
    required this.userId,
    required this.method,
    required this.accountName,
    required this.accountNumber,
    required this.qrUrl,
  });

  factory PaymentMethod.fromMap(Map<String, dynamic> m) => PaymentMethod(
        id: m['id'] as String,
        userId: m['user_id'] as String,
        method: (m['method'] ?? 'other') as String,
        accountName: (m['account_name'] ?? '') as String,
        accountNumber: (m['account_number'] ?? '') as String,
        qrUrl: (m['qr_url'] ?? '') as String,
      );
}

class PaymentService {
  /// Users' own payment details. Not `payment_methods`, which holds the
  /// admin's GCash accounts for subscription payments.
  static const _table = 'user_payment_methods';
  static const _bucket = 'user-payment-qr';

  static Future<List<PaymentMethod>> fetchFor(String userId) async {
    final rows = await supabase
        .from(_table)
        .select()
        .eq('user_id', userId)
        .order('created_at');
    return (rows as List)
        .map((r) => PaymentMethod.fromMap(Map<String, dynamic>.from(r)))
        .toList();
  }

  /// Insert (id == null) or update. Uploads [qr] if one was picked.
  static Future<void> save({
    String? id,
    required String method,
    required String accountName,
    required String accountNumber,
    XFile? qr,
    String existingQrUrl = '',
  }) async {
    final uid = supabase.auth.currentUser!.id;
    var qrUrl = existingQrUrl;

    if (qr != null) {
      final bytes = await qr.readAsBytes();
      final ext = qr.name.contains('.') ? qr.name.split('.').last : 'jpg';
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await supabase.storage.from(_bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: 'image/$ext'),
          );
      qrUrl = supabase.storage.from(_bucket).getPublicUrl(path);
    }

    final data = {
      'user_id': uid,
      'method': method,
      'account_name': accountName.trim(),
      'account_number': accountNumber.trim(),
      'qr_url': qrUrl,
    };

    if (id == null) {
      await supabase.from(_table).insert(data);
    } else {
      await supabase.from(_table).update(data).eq('id', id);
    }
  }

  static Future<void> delete(String id) async {
    try {
      await supabase.from(_table).delete().eq('id', id);
    } catch (e) {
      debugPrint('Delete payment method failed: $e');
      rethrow;
    }
  }

  /// The chat message sent to the buyer.
  static String buildMessage(List<PaymentMethod> methods) {
    final b = StringBuffer()
      ..writeln('💳 Payment details')
      ..writeln(kDownpaymentNotice)
      ..writeln();
    for (final m in methods) {
      b.writeln(_methodLabel(m.method));
      if (m.accountName.isNotEmpty) b.writeln('Name: ${m.accountName}');
      if (m.accountNumber.isNotEmpty) b.writeln('Number: ${m.accountNumber}');
      if (m.qrUrl.isNotEmpty) b.writeln('QR: ${m.qrUrl}');
      b.writeln();
    }
    b.write('Please send your proof of payment here once done. Thank you!');
    return b.toString();
  }

  static String _methodLabel(String key) {
    switch (key) {
      case 'gcash':
        return 'GCash';
      case 'maya':
        return 'Maya';
      case 'bank':
        return 'Bank Transfer';
      case 'cash':
        return 'Cash';
      default:
        return 'Other';
    }
  }
}