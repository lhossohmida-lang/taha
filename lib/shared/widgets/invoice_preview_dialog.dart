import 'dart:typed_data';

import 'package:pdf/pdf.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/data/settings_repository.dart';

import '../../features/sales/domain/models/sale_model.dart';
import '../utils/print_service.dart';
import '../utils/receipt_service.dart';
import '../../features/settings/data/print_design_repository.dart';

/// يعرض صورة للفاتورة كما تُطبع، مع إمكانية إعادة طباعتها.
Future<void> showInvoicePreview(BuildContext context, Sale sale) {
  return showDialog(
    context: context,
    builder: (_) => InvoicePreviewDialog(sale: sale),
  );
}

class InvoicePreviewDialog extends ConsumerStatefulWidget {
  final Sale sale;

  const InvoicePreviewDialog({super.key, required this.sale});

  @override
  ConsumerState<InvoicePreviewDialog> createState() => _InvoicePreviewDialogState();
}

class _InvoicePreviewDialogState extends ConsumerState<InvoicePreviewDialog> {
  Uint8List? _pdfBytes;
  PdfPageFormat? _pdfFormat;
  Uint8List? _imageBytes;
  String? _error;
  bool _loading = true;
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final settings = ref.read(printSettingsProvider);
      final pdf = await ReceiptService.buildReceipt(widget.sale,
          settings: settings, design: ref.read(printDesignProvider));
      final png = await PrintService.rasterizeFirstPage(pdf.bytes);
      if (!mounted) return;
      setState(() {
        _pdfBytes = pdf.bytes;
        _pdfFormat = pdf.format;
        _imageBytes = png;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _reprint() async {
    if (_pdfBytes == null) return;
    setState(() => _printing = true);
    try {
      final silent = await PrintService.printPdf(
        bytes: _pdfBytes!,
        name: 'Facture_${ReceiptService.invoiceNumber(widget.sale)}',
        format: _pdfFormat!,
        printerName: ref.read(printSettingsProvider).receiptPrinter,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(silent ? 'تمت إعادة الطباعة ✓' : 'تم إرسال الفاتورة إلى الطابعة'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في الطباعة: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      title: Row(
        children: [
          const Icon(Icons.receipt_long, color: Color(0xFFA2829F)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'فاتورة ${ReceiptService.invoiceNumber(widget.sale)}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: _buildBody(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إغلاق'),
        ),
        ElevatedButton.icon(
          onPressed: _pdfBytes == null || _printing ? null : _reprint,
          icon: _printing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.print),
          label: const Text('إعادة الطباعة'),
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text('تعذّر إنشاء الفاتورة: $_error',
            style: const TextStyle(color: Colors.red)),
      );
    }

    if (_imageBytes == null) {
      // المنصّة لا تدعم تحويل الـ PDF إلى صورة: نعرض ملخصاً نصياً بدل ذلك.
      return _TextFallback(sale: widget.sale);
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        color: Colors.white,
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Image.memory(_imageBytes!, fit: BoxFit.fitWidth),
    );
  }
}

class _TextFallback extends StatelessWidget {
  final Sale sale;

  const _TextFallback({required this.sale});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if ((sale.customerName ?? '').isNotEmpty)
            Text('الزبون: ${sale.customerName}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('طريقة الدفع: ${sale.paymentMethod}'),
          const Divider(),
          ...sale.items.map(
            (item) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(child: Text(item.product.name)),
                  Text('${item.quantity} × ${item.unitPrice.toStringAsFixed(2)}'),
                  const SizedBox(width: 8),
                  Text('${item.total.toStringAsFixed(2)} د.ج',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.bold)),
              Text('${sale.totalAmount.toStringAsFixed(2)} د.ج',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
        ],
      ),
    );
  }
}
