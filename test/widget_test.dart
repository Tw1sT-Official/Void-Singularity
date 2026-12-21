import 'package:flutter_test/flutter_test.dart';
import 'package:void_singularity/main.dart';
import 'package:void_singularity/models/singularity_models.dart';

void main() {
  testWidgets('Void Singularity launches cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const VoidSingularityApp(showSplash: false));
    expect(find.text('VOID SINGULARITY'), findsOneWidget);
  });

  test('UrlDetector recognizes supported video links', () {
    final yt = UrlDetector.detect('Check this out https://youtu.be/dQw4w9WgXcQ!');
    expect(yt?.platform, 'YouTube');
    final tt = UrlDetector.detect('https://vt.tiktok.com/ZS123456/');
    expect(tt?.platform, 'TikTok');
    expect(UrlDetector.detect('hello world'), isNull);
  });
}
