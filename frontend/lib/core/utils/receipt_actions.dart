import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tikepay/models/sale.dart';

/// Shares the receipt using Android's native share sheet, with clipboard fallback.
Future<void> shareReceipt(BuildContext context, Receipt receipt) async {
  try {
    await Share.share(
      receipt.receiptText,
      subject: 'Comprobante TikePay ${receipt.folio}',
    );
  } catch (_) {
    try {
      await Clipboard.setData(ClipboardData(text: receipt.receiptText));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Comprobante copiado al portapapeles.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo compartir el comprobante.')),
        );
      }
    }
  }
}
