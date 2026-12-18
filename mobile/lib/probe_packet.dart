import 'dart:convert';
import 'dart:typed_data';

enum ProbeKind { ping, receipt }

/// Synthetic transport packets contain no SOS, location or personal data.
final class ProbePacket {
  const ProbePacket(this.kind, this.id);

  final ProbeKind kind;
  final String id;

  Uint8List encode() => Uint8List.fromList(
    utf8.encode(jsonEncode({'v': 1, 'kind': kind.name, 'id': id})),
  );

  static ProbePacket decode(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > 256) {
      throw const FormatException('Invalid test packet size');
    }
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map<String, dynamic> ||
        data['v'] != 1 ||
        data['id'] is! String ||
        !RegExp(r'^[a-zA-Z0-9-]{1,80}$').hasMatch(data['id'] as String)) {
      throw const FormatException('Invalid test packet');
    }
    final kind = switch (data['kind']) {
      'ping' => ProbeKind.ping,
      'receipt' => ProbeKind.receipt,
      _ => throw const FormatException('Unknown test packet type'),
    };
    return ProbePacket(kind, data['id'] as String);
  }
}
