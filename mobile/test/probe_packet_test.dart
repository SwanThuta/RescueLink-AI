import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rescuelink/probe_packet.dart';

void main() {
  test('a receipt can reuse the exact ping ID', () {
    const ping = ProbePacket(ProbeKind.ping, 'peer-1');
    final decodedPing = ProbePacket.decode(ping.encode());
    final receipt = ProbePacket(ProbeKind.receipt, decodedPing.id);
    final decodedReceipt = ProbePacket.decode(receipt.encode());
    expect(decodedPing.kind, ProbeKind.ping);
    expect(decodedReceipt.kind, ProbeKind.receipt);
    expect(decodedReceipt.id, ping.id);
  });

  test('unrecognized or oversize messages cannot become probes', () {
    Uint8List bytes(String value) => Uint8List.fromList(utf8.encode(value));
    expect(
      () => ProbePacket.decode(bytes('{"v":1,"kind":"sos","id":"a"}')),
      throwsFormatException,
    );
    expect(
      () => ProbePacket.decode(bytes('{"v":2,"kind":"ping","id":"a"}')),
      throwsFormatException,
    );
    expect(
      () => ProbePacket.decode(bytes('{"v":1,"kind":"ping","id":123}')),
      throwsFormatException,
    );
    expect(() => ProbePacket.decode(Uint8List(257)), throwsFormatException);
  });
}
