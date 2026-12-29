import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/vault.dart';

class ReceiptImage extends StatefulWidget {
  final String id;
  final double height;
  const ReceiptImage(this.id, {super.key, required this.height});
  @override
  State<ReceiptImage> createState() => _ReceiptImageState();
}

class _ReceiptImageState extends State<ReceiptImage> {
  late Future<Uint8List?> image = Receipts.read(widget.id);
  @override
  void didUpdateWidget(ReceiptImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.id != oldWidget.id) image = Receipts.read(widget.id);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
      future: image,
      builder: (context, state) {
        if (state.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        const missing =
            Text('Receipt unavailable. Attach the image again to replace it.');
        if (state.data == null) return missing;
        return Image.memory(state.data!,
            height: widget.height,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => missing);
      });
}
