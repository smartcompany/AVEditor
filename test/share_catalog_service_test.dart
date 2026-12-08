import 'dart:io';

import 'package:aveditor/services/share_catalog_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('offline (DNS failure) returns null — no guessed default list', () async {
    final service = ShareCatalogService(
      client: MockClient(
        (_) async => throw const SocketException('Failed host lookup'),
      ),
    );
    expect(await service.load(), isNull);
  });

  test('server list is returned and kept for the session', () async {
    const body =
        '{"targets":[{"kind":"instagram","label":{"en":"IG"}},{"kind":"youtube"}]}';
    final online = ShareCatalogService(
      client: MockClient((_) async => http.Response(body, 200)),
    );
    final targets = await online.load();
    expect(targets!.map((t) => t.kind), [
      ShareTargetKind.instagram,
      ShareTargetKind.youtube,
    ]);
    expect(ShareCatalogService.current!.first.kind, ShareTargetKind.instagram);
  });

  test('server error status returns null', () async {
    final service = ShareCatalogService(
      client: MockClient((_) async => http.Response('oops', 500)),
    );
    expect(await service.load(), isNull);
  });
}
