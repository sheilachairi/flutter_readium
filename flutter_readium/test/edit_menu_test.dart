import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_readium/flutter_readium.dart';
import 'package:flutter_readium/reader_channel.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mundibook ADR 0183: the selection menu with submenus, colours and a mark, and the menu of a
/// decoration anchored to it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const underline = SelectionAction(
    id: 'underline',
    title: 'Subrayar',
    children: [
      SelectionAction(id: 'yellow', title: 'Amarillo', color: 0xFFF5C84C, checked: true),
      SelectionAction(id: 'line', title: 'Línea', symbol: SelectionSymbol.underline),
    ],
  );

  group('SelectionAction', () {
    test('a submenu with a colour, a symbol and a mark goes and comes back whole', () {
      final back = SelectionAction.fromJson(
        json.decode(json.encode(underline.toJson())) as Map<String, dynamic>,
      );

      expect(back.id, 'underline');
      expect(
        [for (final c in back.children) (c.id, c.title, c.color, c.symbol, c.checked)],
        [
          ('yellow', 'Amarillo', 0xFFF5C84C, null, true),
          ('line', 'Línea', null, SelectionSymbol.underline, false),
        ],
      );
    });

    // A newer side may send a symbol this one does not know: the action stays, with its title.
    test('an unknown symbol leaves the action without one', () {
      final back = SelectionAction.fromJson({'id': 'strike', 'title': 'Tachar', 'symbol': 'strikethrough'});

      expect((back.id, back.title, back.symbol), ('strike', 'Tachar', null));
    });

    // The native side of an older fork reads only these two: a plain action must not change.
    test('a plain action sends only its id and its title', () {
      expect(const SelectionAction(id: 'copy', title: 'Copiar').toJson(), {'id': 'copy', 'title': 'Copiar'});
    });
  });

  ReadiumReaderChannel channel({void Function(DecorationInteractionEvent)? onDecoration}) => ReadiumReaderChannel(
    'test',
    onReaderReady: (_) {},
    onPageChanged: (_) {},
    onDecorationInteraction: onDecoration,
  );

  group('the tapped decoration', () {
    test('says where it is', () async {
      DecorationInteractionEvent? received;
      await channel(onDecoration: (e) => received = e).onMethodCall(
        MethodCall(
          'onDecorationInteraction',
          json.encode({
            'decorationId': 'a1',
            'group': 'user-highlight',
            'type': 'tap',
            'rect': {'x': 10, 'y': 20.5, 'width': 100, 'height': 18},
          }),
        ),
      );

      expect(received?.rect, const Rect.fromLTWH(10, 20.5, 100, 18));
    });

    test('without a rect, the engine did not say', () async {
      DecorationInteractionEvent? received;
      await channel(onDecoration: (e) => received = e).onMethodCall(
        MethodCall('onDecorationInteraction', json.encode({'decorationId': 'a1', 'group': 'g', 'type': 'tap'})),
      );

      expect(received?.decorationId, 'a1');
      expect(received?.rect, isNull);
    });
  });

  group('showMenu', () {
    late List<MethodCall> sent;
    late Future<Object?> Function(MethodCall) answer;

    setUp(() {
      sent = [];
      answer = (_) async => null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('test'),
        (call) {
          sent.add(call);
          return answer(call);
        },
      );
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('test'),
        null,
      ),
    );

    test('sends where and what, and returns the id chosen', () async {
      answer = (_) async => 'yellow';

      final chosen = await channel().showMenu(const Rect.fromLTWH(10, 20, 100, 18), [underline]);

      expect(chosen, 'yellow');
      expect(sent.single.method, 'showMenu');
      expect(sent.single.arguments, {
        'rect': {'x': 10.0, 'y': 20.0, 'width': 100.0, 'height': 18.0},
        'actions': [underline.toJson()],
      });
    });

    test('closed without a choice is null', () async {
      expect(await channel().showMenu(Rect.zero, [underline]), isNull);
    });

    // iOS 15 and PDF: the app shows its own menu, so it has to tell this from a menu closed.
    test('where the native side has none, it is an UnsupportedError', () async {
      answer = (_) async => throw PlatformException(code: 'UNSUPPORTED');

      await expectLater(channel().showMenu(Rect.zero, [underline]), throwsUnsupportedError);
    });

    test('any other native error stays what it is', () async {
      answer = (_) async => throw PlatformException(code: 'InvalidArgument');

      await expectLater(channel().showMenu(Rect.zero, [underline]), throwsA(isA<PlatformException>()));
    });
  });
}
