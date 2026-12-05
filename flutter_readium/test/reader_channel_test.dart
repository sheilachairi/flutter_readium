import 'package:flutter/services.dart';
import 'package:flutter_readium/flutter_readium.dart';
import 'package:flutter_readium/reader_channel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ReadiumReaderChannel channelWith(
    void Function(InternalLinkEvent) onInternalLinkActivated,
  ) => ReadiumReaderChannel(
    'test',
    onReaderReady: (_) {},
    onPageChanged: (_) {},
    onInternalLinkActivated: onInternalLinkActivated,
  );

  test('onInternalLinkActivated decodes locator and link json strings', () async {
    InternalLinkEvent? received;
    final channel = channelWith((final event) => received = event);

    await channel.onMethodCall(
      const MethodCall('onInternalLinkActivated', {
        'from': '{"href":"ch1.xhtml","type":"application/xhtml+xml","locations":{"progression":0.5}}',
        'target': '{"href":"notes.xhtml#n1","type":"application/xhtml+xml"}',
      }),
    );

    expect(received!.from?.href, 'ch1.xhtml');
    expect(received!.from?.locations?.progression, 0.5);
    expect(received!.target.href, 'notes.xhtml#n1');
  });

  test('onInternalLinkActivated accepts a missing from locator', () async {
    InternalLinkEvent? received;
    final channel = channelWith((final event) => received = event);

    await channel.onMethodCall(
      const MethodCall('onInternalLinkActivated', {
        'from': null,
        'target': '{"href":"notes.xhtml#n1","type":"application/xhtml+xml"}',
      }),
    );

    expect(received!.from, isNull);
    expect(received!.target.href, 'notes.xhtml#n1');
  });

  test('onInputTurn says the direction and whether the turn moved (Mundibook ADR 0184)', () async {
    final received = <InputTurnEvent>[];
    final channel = ReadiumReaderChannel(
      'test',
      onReaderReady: (_) {},
      onPageChanged: (_) {},
      onInputTurn: received.add,
    );

    // As the platform codecs deliver a native dictionary: keys and values untyped.
    await channel.onMethodCall(const MethodCall('onInputTurn', <Object?, Object?>{'forward': true, 'moved': false}));
    await channel.onMethodCall(const MethodCall('onInputTurn', <Object?, Object?>{'forward': false, 'moved': true}));

    expect(received, const [
      InputTurnEvent(forward: true, moved: false),
      InputTurnEvent(forward: false, moved: true),
    ]);
  });

  group('page curl (Mundibook ADR 0171)', () {
    late List<MethodCall> sent;
    Object? reply;

    setUp(() {
      sent = [];
      reply = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('test'),
        (final call) async {
          sent.add(call);
          return reply;
        },
      );
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('test'),
        null,
      ),
    );

    // Before this, the widget dropped `animated` and every turn slid, also under the curl.
    test('goForward and goBackward pass animated on to the native side', () async {
      final channel = channelWith((_) {});

      await channel.goForward(animated: false);
      await channel.goBackward(animated: false);

      expect(
        [for (final call in sent) (call.method, call.arguments)],
        [
          ('goForward', false),
          ('goBackward', false),
        ],
      );
    });

    // The curl turns with the finger down and has to know at once whether there was a page to turn
    // to; before this, the answer the native side gives was dropped.
    test('goForward and goBackward say whether the page moved', () async {
      final channel = channelWith((_) {});

      reply = true;
      expect(await channel.goForward(animated: false), isTrue);
      reply = false;
      expect(await channel.goBackward(animated: false), isFalse);
      reply = null;
      expect(await channel.goForward(), isFalse);
    });

    test('snapshot reads the size and the pixels the native side sends', () async {
      reply = {'width': 2, 'height': 1, 'pixels': Uint8List.fromList(List.filled(8, 7))};

      final snapshot = await channelWith((_) {}).snapshot();

      expect(snapshot?.width, 2);
      expect(snapshot?.height, 1);
      expect(snapshot?.pixels, hasLength(8));
      expect(snapshot?.rowBytes, 8);
      expect(snapshot?.bgra, isFalse);
    });

    // WebKit's own bytes go as they are: BGRA, with rows padded. Read as RGBA and unpadded, the
    // page would come out blue and sheared.
    test('snapshot reads the row length and the channel order of the image', () async {
      reply = {
        'width': 2,
        'height': 1,
        'rowBytes': 16,
        'format': 'bgra',
        'pixels': Uint8List.fromList(List.filled(16, 7)),
      };

      final snapshot = await channelWith((_) {}).snapshot();

      expect(snapshot?.rowBytes, 16);
      expect(snapshot?.bgra, isTrue);
    });

    test('snapshot is null where the native side does not capture', () async {
      expect(await channelWith((_) {}).snapshot(), isNull);
    });

    test('setDragTurnsPages sends the flag', () async {
      await channelWith((_) {}).setDragTurnsPages(false);

      expect(sent.single.method, 'setDragTurnsPages');
      expect(sent.single.arguments, false);
    });
  });
}
